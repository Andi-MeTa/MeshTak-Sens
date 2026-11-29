// Funkgerät (Meshtastic über Bluetooth) – nur Kanal 7 „MTAK-PA“.
// Nie offen funken (Andi 29.11., Regeln in funk_schutz.dart): Ungekoppelt sendet Sens nichts und richtet keinen Kanal
// ein. Nach „Mit Atemschutzüberwachung koppeln“ Platz 7 mit Name und Schlüssel der Überwachung, dazu – wenn die
// Kopplung ihn mitbringt – der private Einsatzkanal auf Platz 0 mit Smart Position.
// Beim Einrichten wird Platz 7 hart überschrieben; war er mit einem anderen Kanal belegt, gibt es nur einen Hinweis.
// Gesendet wird höchstens alle 2,5 Sekunden (Funk ist knapp), Format TZA2 als Datenpaket auf Port 256 (nicht als
// Textnachricht, damit Funkgeräte mit Bildschirm es nicht anzeigen). Notsignal und Rückzug gehen vorn in die
// Warteschlange, mit Empfangsbestätigung und Priorität ALERT; von einer Takt-Meldung zählt nur die neueste.
// Reißt die Bluetooth-Verbindung ab, piept Sens und verbindet sich von selbst wieder (wiederverbinden.dart).
// Jedes Paket zwischen Handy und Funkgerät landet in der Logdatei (funk_log.dart).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_ultra/flutter_blue_ultra.dart';

import '../nfc/chip.dart' show KopplungChip;
import '../pa/format.dart' as pa;
import '../pa/geraet.dart';
import '../protokoll.dart';
import 'ble_link.dart';
import 'funk_log.dart';
import 'funk_schutz.dart';
import 'meshtastic.dart';
import 'pb.dart';
import 'wiederverbinden.dart';

export 'funk_schutz.dart' show kanalPlatz, standardKanal;

const sendeAbstand = Duration(milliseconds: 2500);

class Funk extends ChangeNotifier implements PaSender {
  BleLink? _link;
  int? _myNode;
  String geraetName = '';
  bool _config = false, kanalBereit = false;

  /// Platz 0 ist offen (Kopplung ohne Einsatzkanal) – Standort und Akku des Funkgeräts gehen offen raus
  bool platz0Offen = false;
  List<int>? _positionRoh;
  final channels = <MeshChannel>[];
  final _nodes = <String, MeshNode>{};
  final _queue = <({String zeile, bool vorrang})>[];
  bool _pumping = false, _draining = false, _again = false;
  Timer? _poll, _hb;
  int gesendet = 0, empfangen = 0;
  DateTime? _limitHinweis;

  /// Hop-Limit aus der LoRa-Einstellung des Funkgeräts (Config.lora Feld 8) – für Notsignal und Rückzug
  int? hopLimit;

  /// Callback: Kopplung geändert – das Gerät meldet sich neu an (setzt app.dart)
  void Function()? kopplungGeaendert;

  /// Logdatei aller Pakete zwischen Handy und Funkgerät
  final log = FunkLog();

  /// Warnton „Funkgerät getrennt“ (setzt app.dart)
  void Function()? alarm;

  /// merkt sich das Funkgerät für den nächsten Start (null = vergessen; setzt app.dart)
  void Function(String? id)? merken;

  BluetoothDevice? _letztes;

  /// Kopplung mit der Atemschutzüberwachung (null = nicht gekoppelt, dann wird nicht gefunkt)
  KopplungChip? kopplung;

  /// merkt sich die Kopplung für den nächsten Start (null = entkoppelt; setzt app.dart)
  void Function(KopplungChip? k)? kopplungMerken;

  String get kanalName => kopplung?.kanal ?? standardKanal;
  bool get gekoppelt => kopplung != null && !schluesselOffen(kopplung!.psk);
  late final wieder = Wiederverbinden(versuch: _nochmal, alarm: () => alarm?.call());

  /// TZA2-Zeilen von Kanal 7 (Port 256)
  final _zeilen = StreamController<String>.broadcast();
  Stream<String> get zeilen => _zeilen.stream;

  /// kurze Hinweise für die Oberfläche
  final _hinweise = StreamController<String>.broadcast();
  Stream<String> get hinweise => _hinweise.stream;

  bool get verbunden => _link != null;

  /// Funkgerät unerwartet weg, Sens verbindet neu
  bool get getrennt => wieder.aktiv;
  @override
  bool get bereit => verbunden && kanalBereit && gekoppelt;

  String get zustand => !verbunden
      ? (getrennt ? 'Getrennt – verbinde neu …' : 'Kein Funkgerät')
      : !_config
          ? 'Verbinde …'
          : !gekoppelt
              ? 'Nicht gekoppelt'
              : kanalBereit
                  ? 'Kanal 7 verschlüsselt'
                  : 'Richte Kanal 7 ein …';

  /// von Hand verbinden (Fenster „Funkgerät“)
  Future<void> verbinden(BluetoothDevice dev) async {
    wieder.beenden();
    await _verbinden(dev);
  }

  /// beim Start: zuletzt benutztes Funkgerät, still (kein Alarm, wenn es aus ist)
  Future<void> zuletztVerbinden(String id) async {
    if (verbunden || id.isEmpty) return;
    try {
      await _verbinden(BluetoothDevice.fromId(id));
    } catch (_) {
      protokoll('Zuletzt benutztes Funkgerät nicht erreichbar');
    }
  }

  Future<bool> _nochmal() async {
    final d = _letztes;
    if (d == null) return false;
    protokoll('Verbinde neu (Versuch ${wieder.versuche})');
    try {
      await _verbinden(d);
      _hinweise.add('Funkgerät wieder verbunden');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _verbinden(BluetoothDevice dev) async {
    final alt = _link;
    _aufraeumen();
    await alt?.close();
    geraetName = dev.platformName.isNotEmpty ? dev.platformName : geraetName;
    notifyListeners();
    try {
      _link = await BleLink.connect(dev, onData: _drain, onGone: () {
        if (_link != null) {
          protokoll('Bluetooth getrennt');
          _aufraeumen();
          _hinweise.add('Funkgerät getrennt – Sens verbindet neu');
          wieder.getrennt();
          notifyListeners();
        }
      });
      _letztes = dev;
      merken?.call(dev.remoteId.str);
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _drain());
      _hb = Timer.periodic(const Duration(minutes: 5), (_) => _schreiben(toRadioHeartbeat()));
      await _schreiben(toRadioWantConfig());
      await _drain();
    } catch (e) {
      protokoll('Verbindung fehlgeschlagen: $e');
      _aufraeumen();
      try {
        await dev.disconnect();
      } catch (_) {}
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  /// von Hand trennen: nicht wieder verbinden, beim nächsten Start nicht verbinden
  Future<void> trennen() async {
    wieder.beenden();
    _letztes = null;
    merken?.call(null);
    final l = _link;
    _aufraeumen();
    await l?.close();
  }

  void _aufraeumen() {
    _poll?.cancel();
    _hb?.cancel();
    _link = null;
    _myNode = null;
    _config = false;
    kanalBereit = false;
    platz0Offen = false;
    _positionRoh = null;
    channels.clear();
    notifyListeners();
  }

  Future<void> _schreiben(List<int> b) async {
    final l = _link;
    if (l == null) return;
    log.ausgehend(b, myNode: _myNode);
    await l.write(b);
    Timer(const Duration(milliseconds: 300), _drain);
  }

  Future<void> _drain() async {
    if (_draining) {
      _again = true;
      return;
    }
    _draining = true;
    try {
      do {
        _again = false;
        for (var k = 0; k < 200; k++) {
          final l = _link;
          if (l == null) break;
          final v = await l.read();
          if (v.isEmpty) break;
          _verarbeiten(v);
        }
      } while (_again);
    } catch (e) {
      protokoll('Lesefehler Bluetooth: $e');
    }
    _draining = false;
  }

  void _verarbeiten(List<int> bytes) {
    log.eingehend(bytes, myNode: _myNode);
    RadioEvent ev;
    try {
      ev = parseFromRadio(bytes, _nodes);
    } catch (e) {
      protokoll('Paket vom Funkgerät nicht lesbar: $e');
      return;
    }
    if (ev.myNode != null) _myNode = ev.myNode;
    final ch = ev.channel;
    if (ch != null) {
      channels.removeWhere((c) => c.idx == ch.idx);
      channels.add(ch);
    }
    if (ev.position != null) _positionRoh = ev.position;
    final lora = ev.lora;
    if (lora != null) {
      try {
        hopLimit = PB.parse(lora).i(8);
      } catch (_) {}
    }
    if (ev.configComplete && !_config) {
      _config = true;
      protokoll('Funkgerät bereit ${_myNode == null ? '' : hexId(_myNode!)}');
      _kanalEinrichten();
    }
    final a = ev.ack;
    if (a != null && a.err == 9) {
      // DUTY_CYCLE_LIMIT: das Funkgerät hat das Paket verworfen – deutlich zeigen, nicht still weitermachen
      protokoll('Funkgerät im Sendezeit-Limit – Paket verworfen');
      final j = DateTime.now();
      if (_limitHinweis == null || j.difference(_limitHinweis!) > const Duration(minutes: 1)) {
        _limitHinweis = j;
        _hinweise.add('Funkgerät sendet nicht mehr – Sendezeit-Limit erreicht');
      }
    }
    final t = ev.daten;
    // nur Platz 7 zählt; Port 256 von anderen Plätzen wird verworfen
    if (t != null && t.channel == kanalPlatz && t.port == pa.tza2Port && t.text.trim().isNotEmpty) {
      empfangen++;
      protokoll('← ${t.text.trim()}');
      _zeilen.add(t.text.trim());
      notifyListeners();
    }
  }

  /// Kanäle nach den Regeln in funk_schutz.dart einrichten: ungekoppelt nichts (offenen MTAK-PA von früher
  /// leeren), gekoppelt Platz 7 und – wenn mitgegeben – den Einsatzkanal auf Platz 0 mit Smart Position.
  Future<void> _kanalEinrichten() async {
    final node = _myNode;
    if (node == null) return;
    final e = einrichtung(channels, kopplung, _positionRoh);
    for (final h in e.hinweise) {
      _hinweise.add(h);
      protokoll(h);
    }
    for (final k in e.kanaele) {
      await _schreiben(toRadioSetChannelRoh(node, k.idx, k.settings, role: k.role));
      channels.removeWhere((c) => c.idx == k.idx);
      if (k.role != 0) channels.add((idx: k.idx, name: k.name, role: k.role, psk: k.idx == 0 ? kopplung!.psk0! : kopplung!.psk));
      protokoll(k.role == 0 ? 'Platz ${k.idx} geleert' : 'Platz ${k.idx} „${k.name}“ eingerichtet');
    }
    // zuletzt: Standort-Einstellung (manche Funkgeräte starten danach neu – Sens verbindet von selbst wieder)
    final pos = e.position;
    if (pos != null) {
      await _schreiben(toRadioSetConfig(node, 2, pos));
      _positionRoh = pos;
      protokoll('Smart Position eingestellt (spätestens alle 3 Minuten oder ab 100 m)');
    }
    platz0Offen = e.platz0Offen;
    kanalBereit = e.senden;
    if (e.senden && e.kanaele.isEmpty) protokoll('Kanal 7 „$kanalName“ ist schon eingerichtet');
    notifyListeners();
    if (e.senden) _pump();
  }

  /// Kopplung übernehmen (oder mit null entkoppeln: Platz 7 leeren) und das Funkgerät sofort neu einrichten.
  /// Platz 0 bleibt nach dem Entkoppeln, wie er ist (privat) – Sens stellt nie einen offenen Kanal her.
  Future<void> koppeln(KopplungChip? k) async {
    kopplung = k;
    kopplungMerken?.call(k);
    kopplungGeaendert?.call();
    // nie den Schlüssel ins Protokoll – nur seine Kennung
    protokoll(k == null ? 'Entkoppelt – Kanal 7 wird geleert, Sens funkt nicht mehr' : 'Gekoppelt mit ${k.src.isEmpty ? 'Überwachung' : k.src} (Schlüssel ${k.id})');
    if (_config) {
      kanalBereit = false;
      _queue.clear();
      notifyListeners();
      if (k == null) {
        // Platz 7 leeren, auch wenn dort noch der Kanal der Überwachung steht
        final node = _myNode;
        final c7 = channels.where((c) => c.idx == kanalPlatz && c.role != 0).firstOrNull;
        if (node != null && c7 != null && c7.name == standardKanal) {
          await _schreiben(toRadioSetChannelRoh(node, kanalPlatz, const [], role: 0));
          channels.removeWhere((c) => c.idx == kanalPlatz);
          protokoll('Platz 7 geleert');
        }
      }
      await _kanalEinrichten();
    } else {
      notifyListeners();
    }
  }

  @override
  void senden(String zeile, {bool vorrang = false}) {
    if (!bereit) return; // bereit heißt auch: gekoppelt, Platz 7 mit eigenem Schlüssel
    // gleiche Meldung nicht doppelt; von Takt-Meldungen (D/d) zählt nur die neueste
    final takt = zeile.startsWith('D') || zeile.startsWith('d');
    _queue.removeWhere((q) => q.zeile == zeile || (takt && (q.zeile.startsWith('D') || q.zeile.startsWith('d'))));
    final e = (zeile: zeile, vorrang: vorrang);
    if (vorrang) {
      // vorn einreihen, hinter schon wartende Vorrang-Meldungen
      _queue.insert(_queue.where((q) => q.vorrang).length, e);
    } else {
      _queue.add(e);
    }
    _pump();
  }

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    while (_queue.isNotEmpty && bereit && !schluesselOffen(kopplung!.psk)) {
      final q = _queue.removeAt(0);
      try {
        await _schreiben(toRadioDaten(utf8.encode(q.zeile), port: pa.tza2Port, channel: kanalPlatz, vorrang: q.vorrang, hopLimit: hopLimit));
        gesendet++;
        protokoll('→ ${q.zeile}${q.vorrang ? ' (Vorrang)' : ''}');
        notifyListeners();
      } catch (e) {
        protokoll('Senden fehlgeschlagen: $e');
      }
      await Future.delayed(sendeAbstand);
    }
    _pumping = false;
  }
}
