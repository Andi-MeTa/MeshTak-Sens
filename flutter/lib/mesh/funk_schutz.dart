// Funk-Schutz (Andi 29.11.): Sens funkt nie über einen offenen Kanal – also keinen, den jeder mit einem
// Meshtastic-Gerät mitlesen kann (Standardschlüssel AQ==, „LongFast“, ganz ohne Schlüssel).
// - Ohne Kopplung mit der Atemschutzüberwachung sendet Sens gar nichts und richtet auch keinen Kanal ein.
// - Gekoppelt: Platz 7 mit dem Schlüssel der Überwachung. Bringt die Kopplung den Einsatzkanal mit (kanal0), kommt er
//   auf Platz 0 (Primärkanal) – darüber sendet das Funkgerät seinen eigenen Standort, Akku und Namen. Dazu Standort
//   mit voller Genauigkeit und „Smart Position“ (spätestens alle 3 Minuten, ab 100 m, frühestens alle 30 Sekunden).
// - Sens richtet nie selbst einen offenen Kanal ein.
// Gleiche Regeln und Werte wie MeshTAK (flutter/lib/mesh/funk_schutz.dart und einsatzkanal.dart im MeshTak-Repo).
// Alles hier ist reine Rechnung ohne Bluetooth – testbar in test/funk_schutz_test.dart.
import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;

import '../nfc/chip.dart' show KopplungChip;
import 'meshtastic.dart';
import 'pb.dart';

const kanalPlatz = 7;
const standardKanal = 'MTAK-PA';

/// Der öffentliche Standardschlüssel von Meshtastic (`AQ==` ausgeschrieben). Die Kurz-Schlüssel 1–10 sind dieser
/// Schlüssel mit anderem letzten Byte – alle allgemein bekannt.
const standardSchluessel = [0xd4, 0xf1, 0xbb, 0x3a, 0x20, 0x29, 0x07, 0x59, 0xf0, 0xbc, 0xff, 0xab, 0xcf, 0x4e, 0x69, 0x01];

/// true = Schlüssel ist allgemein bekannt oder fehlt – jeder kann mitlesen.
bool schluesselOffen(List<int> psk) {
  if (psk.length < 16) return true; // leer = unverschlüsselt, 1 Byte = öffentlicher Kurz-Schlüssel
  if (psk.length != 16 && psk.length != 32) return true; // kein gültiger AES-Schlüssel
  if (psk.every((b) => b == 0)) return true;
  if (psk.length == 16 && List.generate(15, (i) => psk[i] == standardSchluessel[i]).every((x) => x)) return true;
  return false;
}

/// Anzeigename eines Kanals; ein Primärkanal ohne Namen heißt im Funkgerät wie seine Voreinstellung (meist „LongFast“).
String kanalAnzeige(MeshChannel c) => c.name.isNotEmpty ? c.name : c.idx == 0 ? 'LongFast' : 'Kanal ${c.idx}';

/// Smart Position: spätestens alle 3 Minuten, sonst sobald 100 m bewegt, frühestens alle 30 Sekunden.
const positionSpaetestensSek = 180, positionMeter = 100, positionFruehestensSek = 30;

/// Volle Genauigkeit des Standorts im Einsatzkanal (ModuleSettings.position_precision, 32 = ungerundet)
const positionGenau = 32;

/// ChannelSettings für einen privaten Kanal: Schlüssel, Name, auf Wunsch Standort mit voller Genauigkeit
List<int> kanalEinstellungen(String name, List<int> psk, {bool standort = false}) => [
      ...PB.fBytes(2, psk),
      ...PB.fBytes(3, utf8.encode(name)),
      if (standort) ...PB.fBytes(7, PB.fVar(1, positionGenau)), // module_settings.position_precision
    ];

/// Felder einer Protobuf-Nachricht (roh) ersetzen; alle anderen bleiben Byte für Byte erhalten.
/// Wichtig für Config.position: `set_config` ersetzt die ganze Einstellung – fehlende Felder wären sonst 0
/// (z. B. gps_mode 0 = GPS aus).
List<int> pbFelderErsetzen(List<int> roh, Map<int, List<int>> neu) {
  final out = <int>[];
  var i = 0;
  int rv() {
    var r = 0, s = 0;
    int b;
    do {
      if (i >= roh.length) throw const FormatException('pb');
      b = roh[i++];
      r |= (b & 127) << s;
      s += 7;
    } while (b & 128 != 0);
    return r;
  }

  while (i < roh.length) {
    final start = i;
    final k = rv(), f = k >> 3, wt = k & 7;
    if (wt == 0) {
      rv();
    } else if (wt == 1) {
      i += 8;
    } else if (wt == 2) {
      i += rv();
    } else if (wt == 5) {
      i += 4;
    } else {
      throw FormatException('pb wt $wt');
    }
    if (i > roh.length) throw const FormatException('pb len');
    if (!neu.containsKey(f)) out.addAll(roh.sublist(start, i));
  }
  for (final e in neu.values) {
    out.addAll(e);
  }
  return out;
}

/// Config.position (roh vom Funkgerät) mit Smart Position – alles andere (GPS an/aus, fester Standort …) bleibt.
List<int> positionSmart(List<int> roh) => pbFelderErsetzen(roh, {
      1: PB.fVar(1, positionSpaetestensSek), // position_broadcast_secs
      2: PB.fVar(2, 1), // position_broadcast_smart_enabled
      10: PB.fVar(10, positionMeter), // broadcast_smart_minimum_distance
      11: PB.fVar(11, positionFruehestensSek), // broadcast_smart_minimum_interval_secs
    });

/// steht Smart Position schon so im Funkgerät?
bool positionIstSmart(List<int>? roh) {
  if (roh == null) return false;
  try {
    final p = PB.parse(roh);
    return p.i(1) == positionSpaetestensSek && p.i(2) == 1 && p.i(10) == positionMeter && p.i(11) == positionFruehestensSek;
  } catch (_) {
    return false;
  }
}

/// Ein Kanal, den Sens schreiben will. settings leer + Rolle 0 = Platz leeren.
typedef KanalSchreiben = ({int idx, List<int> settings, int role, String name});

/// Was Sens nach dem Verbinden (oder Koppeln) am Funkgerät tun muss.
class Einrichtung {
  /// Kanäle in dieser Reihenfolge schreiben
  final List<KanalSchreiben> kanaele;

  /// neue Config.position (Smart Position) – null = nichts ändern
  final List<int>? position;

  /// darf Sens danach auf Platz 7 senden?
  final bool senden;

  /// Platz 0 bleibt offen (Kopplung ohne Einsatzkanal) – das Funkgerät sendet Standort/Akku dann offen
  final bool platz0Offen;

  /// kurze Hinweise für die Oberfläche
  final List<String> hinweise;

  const Einrichtung({this.kanaele = const [], this.position, required this.senden, this.platz0Offen = false, this.hinweise = const []});
}

MeshChannel? _platz(List<MeshChannel> ch, int idx) => ch.where((c) => c.idx == idx && c.role != 0).firstOrNull;

/// Rechnet aus, was am Funkgerät einzurichten ist ([channels] und [positionRoh] wie vom Funkgerät gemeldet).
Einrichtung einrichtung(List<MeshChannel> channels, KopplungChip? k, List<int>? positionRoh) {
  final c7 = _platz(channels, kanalPlatz);
  // Ungekoppelt: nichts senden, nichts Offenes einrichten. Nur einen offenen MTAK-PA von früher (alte Sens-Version)
  // wegräumen – ein fremder Kanal auf Platz 7 bleibt unangetastet.
  if (k == null || schluesselOffen(k.psk)) {
    final alt = c7 != null && c7.name == standardKanal && schluesselOffen(c7.psk);
    return Einrichtung(
      senden: false,
      kanaele: [if (alt) (idx: kanalPlatz, settings: const [], role: 0, name: '')],
      hinweise: ['Nicht gekoppelt – erst mit der Atemschutzüberwachung koppeln'],
    );
  }
  final kanaele = <KanalSchreiben>[];
  final hinweise = <String>[];
  if (c7 == null || c7.name != k.kanal || !listEquals(c7.psk, k.psk)) {
    // MTAK-PA mit altem Schlüssel (früherer Einsatz, andere Kopplung) wird ohne Hinweis erneuert
    if (c7 != null && c7.name != k.kanal) hinweise.add('Kanal 7 war belegt (${c7.name.isEmpty ? 'ohne Namen' : c7.name}) – überschrieben mit ${k.kanal}');
    kanaele.add((idx: kanalPlatz, settings: kanalEinstellungen(k.kanal, k.psk), role: 2, name: k.kanal));
  }
  final c0 = _platz(channels, 0);
  List<int>? position;
  var offen = false;
  final n0 = k.kanal0, p0 = k.psk0;
  if (n0 != null && p0 != null) {
    if (c0 == null || c0.role != 1 || c0.name != n0 || !listEquals(c0.psk, p0)) {
      kanaele.add((idx: 0, settings: kanalEinstellungen(n0, p0, standort: true), role: 1, name: n0));
      hinweise.add('Einsatzkanal „$n0“ als Primärkanal eingerichtet');
    }
    // Smart Position nur mit der vollständigen Einstellung vom Gerät – sonst würden fehlende Felder 0 (GPS aus)
    if (positionRoh != null && !positionIstSmart(positionRoh)) position = positionSmart(positionRoh);
  } else if (c0 == null || schluesselOffen(c0.psk)) {
    offen = true;
    hinweise.add('Platz 0 ist offen (${c0 == null ? 'leer' : kanalAnzeige(c0)}) – das Funkgerät sendet Standort und Akku offen. '
        'Mit einer neueren Atemschutzüberwachung neu koppeln.');
  }
  return Einrichtung(kanaele: kanaele, position: position, senden: true, platz0Offen: offen, hinweise: hinweise);
}
