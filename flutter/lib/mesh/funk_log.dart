// Logdatei aller technischen Daten zwischen Sens und dem Funkgerät (Meshtastic über Bluetooth).
// Eine Zeile je Paket als JSON („JSON-Zeilen“, Datei funk_log.jsonl), in beide Richtungen:
//   {"t":"2026-11-28T14:53:10.123Z","r":"aus","art":"atemschutz","bytes":26,"funk":true,"kanal":7,"port":256,
//    "nutzlast":4,"an":"!ffffffff","text":"D296"}
// r: "aus" = Handy → Funkgerät, "ein" = Funkgerät → Handy.
// funk: true = geht bzw. kam über LoRa (Luft). false = nur zwischen Handy und Funkgerät (Bluetooth),
//   z. B. Einstellungen lesen, Kanal einrichten, Bluetooth-Lebenszeichen.
// bytes: Größe des Bluetooth-Pakets. nutzlast: Größe der eigentlichen Nachricht (das, was über LoRa geht, ohne Kopf).
// Die Datei wird bei 2 MB zu funk_log_alt.jsonl (nur eine alte Datei bleibt). Teilen: Funk-Protokoll → „Logdatei teilen“.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'meshtastic.dart';
import 'pb.dart';

const logDatei = 'funk_log.jsonl', logDateiAlt = 'funk_log_alt.jsonl';
const logMaxBytes = 2 * 1024 * 1024;

/// Namen der Meshtastic-Ports (portnums.proto)
const portNamen = {
  0: 'unbekannt',
  1: 'text',
  3: 'position',
  4: 'nodeinfo',
  5: 'routing',
  6: 'admin',
  8: 'wegpunkt',
  32: 'antwort',
  34: 'paxcounter',
  64: 'seriell',
  65: 'store_forward',
  66: 'reichweitentest',
  67: 'telemetrie',
  70: 'traceroute',
  71: 'nachbarn',
  73: 'kartenbericht',
  256: 'atemschutz',
};

/// Felder von FromRadio (mesh.proto), die nicht über LoRa kommen – nur Auskunft des eigenen Funkgeräts
const _fromRadioArten = {
  3: 'mein_geraet',
  4: 'knoten',
  5: 'einstellung',
  6: 'geraete_log',
  7: 'einstellungen_fertig',
  8: 'neustart',
  9: 'modul_einstellung',
  10: 'kanal',
  11: 'warteschlange',
  13: 'geraete_daten',
  16: 'geraete_hinweis',
};

String _hex(int n) => hexId(n);

/// MeshPacket (ohne Kopf) auswerten: Ziel, Kanal, Port, Nutzlast, Text
Map<String, Object?> _paket(Map<int, List<Object>> mp, {required bool aus}) {
  final e = <String, Object?>{};
  if (!aus && mp.has(1)) e['von'] = _hex(mp.i(1)!);
  e['an'] = _hex(mp.i(2) ?? broadcast);
  e['kanal'] = mp.i(3) ?? 0;
  if (!mp.has(4)) {
    // fremder Kanal, den das Funkgerät nicht entschlüsseln kann
    e['art'] = 'verschluesselt';
    e['nutzlast'] = mp.b(5)?.length ?? 0;
    return e;
  }
  final d = PB.parse(mp.b(4)!);
  final port = d.i(1) ?? 0, nutz = d.b(2) ?? Uint8List(0);
  e['art'] = portNamen[port] ?? 'port_$port';
  e['port'] = port;
  e['nutzlast'] = nutz.length;
  if (port == 1 || port == 256) e['text'] = utf8.decode(nutz, allowMalformed: true);
  if (!aus) {
    if (mp.has(15) && mp.has(9)) e['sprung'] = mp.i(15)! - mp.i(9)!;
    if (mp.has(8)) e['snr'] = double.parse(f32(mp.i(8)!).toStringAsFixed(1));
  }
  return e;
}

/// Was geht vom Handy ans Funkgerät? (ToRadio: packet=1, want_config_id=3, heartbeat=7)
Map<String, Object?> beschreibeAus(List<int> bytes, {int? myNode}) {
  final e = <String, Object?>{'r': 'aus', 'bytes': bytes.length};
  try {
    final m = PB.parse(bytes);
    if (m.has(1)) {
      final mp = PB.parse(m.b(1)!);
      final p = _paket(mp, aus: true);
      final an = mp.i(2) ?? broadcast;
      // an das eigene Gerät (Kanal einrichten, Standort) geht nicht über LoRa
      return {...e, 'art': p['art'], 'funk': myNode == null ? an == broadcast : an != myNode, ...p..remove('art')};
    }
    if (m.has(3)) return {...e, 'art': 'einstellungen_anfragen', 'funk': false};
    if (m.has(7)) return {...e, 'art': 'bluetooth_lebenszeichen', 'funk': false};
    return {...e, 'art': 'unbekannt', 'funk': false};
  } catch (_) {
    return {...e, 'art': 'nicht_lesbar', 'funk': false};
  }
}

/// Was kommt vom Funkgerät ans Handy? (FromRadio: packet=2, sonst Auskunft des Geräts)
Map<String, Object?> beschreibeEin(List<int> bytes, {int? myNode}) {
  final e = <String, Object?>{'r': 'ein', 'bytes': bytes.length};
  try {
    final m = PB.parse(bytes);
    if (m.has(2)) {
      final mp = PB.parse(m.b(2)!);
      final p = _paket(mp, aus: false);
      final von = mp.i(1) ?? 0;
      // eigene Pakete (z. B. Bestätigungen des eigenen Geräts) kamen nicht über die Luft
      return {...e, 'art': p['art'], 'funk': von != 0 && von != myNode, ...p..remove('art')};
    }
    for (final f in m.keys) {
      final a = _fromRadioArten[f];
      if (a != null) return {...e, 'art': a, 'funk': false};
    }
    return {...e, 'art': 'unbekannt', 'funk': false};
  } catch (_) {
    return {...e, 'art': 'nicht_lesbar', 'funk': false};
  }
}

/// Ein Paket über LoRa, für die Zusammenfassung
typedef LuftPaket = ({DateTime t, bool aus, int nutzlast});

class FunkLog extends ChangeNotifier {
  final DateTime Function() _uhr;
  FunkLog({DateTime Function()? uhr}) : _uhr = uhr ?? DateTime.now;

  /// Logdatei schreiben (Einstellung). Die Zusammenfassung läuft immer.
  bool an = true;
  Directory? _ordner;
  IOSink? _sink;
  int _groesse = 0;

  /// letzte Zeilen (für Tests und als Puffer, falls kein Ordner da ist)
  final zeilen = <String>[];
  final _luft = <LuftPaket>[];
  int zeilenGesamt = 0;

  File? get datei => _ordner == null ? null : File('${_ordner!.path}/$logDatei');
  File? get dateiAlt => _ordner == null ? null : File('${_ordner!.path}/$logDateiAlt');
  int get groesse => _groesse;

  Future<void> oeffnen(Directory ordner) async {
    _ordner = ordner;
    final f = datei!;
    _groesse = await f.exists() ? await f.length() : 0;
    _sink = f.openWrite(mode: FileMode.append);
  }

  void ausgehend(List<int> bytes, {int? myNode}) => _eintragen(beschreibeAus(bytes, myNode: myNode));
  void eingehend(List<int> bytes, {int? myNode}) => _eintragen(beschreibeEin(bytes, myNode: myNode));

  void _eintragen(Map<String, Object?> e) {
    final t = _uhr();
    if (e['funk'] == true) {
      _luft.add((t: t, aus: e['r'] == 'aus', nutzlast: (e['nutzlast'] as int?) ?? 0));
      final grenze = t.subtract(const Duration(hours: 1));
      _luft.removeWhere((p) => p.t.isBefore(grenze));
    }
    zeilenGesamt++;
    if (an) {
      final z = jsonEncode({'t': t.toUtc().toIso8601String(), ...e});
      zeilen.add(z);
      if (zeilen.length > 200) zeilen.removeAt(0);
      _schreiben(z);
    }
    notifyListeners();
  }

  void _schreiben(String z) {
    final s = _sink;
    if (s == null) return;
    s.writeln(z);
    _groesse += utf8.encode(z).length + 1;
    if (_groesse > logMaxBytes) _drehen();
  }

  /// volle Datei wird zur alten, neue beginnt leer
  Future<void> _drehen() async {
    final s = _sink, f = datei, alt = dateiAlt;
    if (s == null || f == null || alt == null) return;
    _sink = null;
    _groesse = 0;
    try {
      await s.close();
      if (await alt.exists()) await alt.delete();
      await f.rename(alt.path);
    } catch (_) {}
    _sink = f.openWrite(mode: FileMode.append);
  }

  /// alles auf die Platte schreiben (vor dem Teilen)
  Future<void> sichern() async => _sink?.flush();

  Future<void> leeren() async {
    final s = _sink, f = datei, alt = dateiAlt;
    _sink = null;
    zeilen.clear();
    _luft.clear();
    zeilenGesamt = 0;
    _groesse = 0;
    try {
      await s?.close();
      if (f != null && await f.exists()) await f.delete();
      if (alt != null && await alt.exists()) await alt.delete();
    } catch (_) {}
    if (f != null) _sink = f.openWrite(mode: FileMode.append);
    notifyListeners();
  }

  /// Pakete und Nutzlast über LoRa in den letzten [dauer] (höchstens eine Stunde)
  ({int aus, int ausBytes, int ein, int einBytes}) luft(Duration dauer) {
    final ab = _uhr().subtract(dauer);
    var a = 0, ab2 = 0, e = 0, eb = 0;
    for (final p in _luft) {
      if (p.t.isBefore(ab)) continue;
      if (p.aus) {
        a++;
        ab2 += p.nutzlast;
      } else {
        e++;
        eb += p.nutzlast;
      }
    }
    return (aus: a, ausBytes: ab2, ein: e, einBytes: eb);
  }
}
