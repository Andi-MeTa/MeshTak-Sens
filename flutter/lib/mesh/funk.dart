// Funkgerät (Meshtastic über Bluetooth) – nur Kanal 7 „MTAK-PA“.
// Ungekoppelt mit Standardschlüssel AQ==, nach „Mit Atemschutzüberwachung koppeln“ mit Name und Schlüssel der Überwachung.
// Beim Einrichten wird Platz 7 hart überschrieben; war er mit einem anderen Kanal belegt, gibt es nur einen Hinweis.
// Gesendet wird höchstens alle 2,5 Sekunden (Funk ist knapp).
// Reißt die Bluetooth-Verbindung ab, piept Sens und verbindet sich von selbst wieder (wiederverbinden.dart).
// Jedes Paket zwischen Handy und Funkgerät landet in der Logdatei (funk_log.dart).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_ultra/flutter_blue_ultra.dart';

import '../nfc/chip.dart' show KopplungChip;
import '../pa/format.dart' as pa;
import '../pa/geraet.dart';
import '../protokoll.dart';
import 'ble_link.dart';
import 'funk_log.dart';
import 'meshtastic.dart';
import 'wiederverbinden.dart';

const kanalPlatz = 7;
const standardKanal = 'MTAK-PA';
const standardSchluessel = [1]; // Meshtastic-Standardschlüssel „AQ==“ (ungekoppelt, jeder hört mit)
const sendeAbstand = Duration(milliseconds: 2500);

class Funk extends ChangeNotifier implements PaSender {
  BleLink? _link;
  int? _myNode;
  String geraetName = '';
  bool _config = false, kanalBereit = false;
  final channels = <MeshChannel>[];
  final _nodes = <String, MeshNode>{};
  final _queue = <String>[];
  bool _pumping = false, _draining = false, _again = false;
  Timer? _poll, _hb;
  int gesendet = 0, empfangen = 0;

  /// Logdatei aller Pakete zwischen Handy und Funkgerät
  final log = FunkLog();

  /// Warnton „Funkgerät getrennt“ (setzt app.dart)
  void Function()? alarm;

  /// merkt sich das Funkgerät für den nächsten Start (null = vergessen; setzt app.dart)
  void Function(String? id)? merken;

  BluetoothDevice? _letztes;

  /// Kopplung mit der Atemschutzüberwachung (null = Standardschlüssel)
  KopplungChip? kopplung;

  /// merkt sich die Kopplung für den nächsten Start (null = entkoppelt; setzt app.dart)
  void Function(KopplungChip? k)? kopplungMerken;

  String get kanalName => kopplung?.kanal ?? standardKanal;
  List<int> get kanalSchluessel => kopplung?.psk ?? standardSchluessel;
  bool get gekoppelt => kopplung != null;
  late final wieder = Wiederverbinden(versuch: _nochmal, alarm: () => alarm?.call());

  /// TZA1-Zeilen von Kanal 7
  final _zeilen = StreamController<String>.broadcast();
  Stream<String> get zeilen => _zeilen.stream;

  /// kurze Hinweise für die Oberfläche
  final _hinweise = StreamController<String>.broadcast();
  Stream<String> get hinweise => _hinweise.stream;

  bool get verbunden => _link != null;

  /// Funkgerät unerwartet weg, Sens verbindet neu
  bool get getrennt => wieder.aktiv;
  @override
  bool get bereit => verbunden && kanalBereit;

  String get zustand => !verbunden
      ? (getrennt ? 'Getrennt – verbinde neu …' : 'Kein Funkgerät')
      : !_config
          ? 'Verbinde …'
          : kanalBereit
              ? (gekoppelt ? 'Kanal 7 verschlüsselt' : 'Kanal 7 offen')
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
    if (ev.configComplete && !_config) {
      _config = true;
      protokoll('Funkgerät bereit ${_myNode == null ? '' : hexId(_myNode!)}');
      _kanalEinrichten();
    }
    final t = ev.text;
    if (t != null && t.channel == kanalPlatz && t.text.trim().startsWith('${pa.vorsatz}|')) {
      empfangen++;
      protokoll('← ${t.text.trim()}');
      _zeilen.add(t.text.trim());
      notifyListeners();
    }
  }

  static bool _gleich(List<int> a, List<int> b) => listEquals(a, b);

  /// Platz 7 auf „MTAK-PA“ mit Standardschlüssel setzen – andere Belegung wird überschrieben (nur Hinweis)
  Future<void> _kanalEinrichten() async {
    final node = _myNode;
    if (node == null) return;
    final c7 = channels.where((c) => c.idx == kanalPlatz).firstOrNull;
    if (c7 != null && c7.role != 0 && c7.name == kanalName && _gleich(c7.psk, kanalSchluessel)) {
      kanalBereit = true;
      protokoll('Kanal 7 „$kanalName“ ist schon eingerichtet');
      notifyListeners();
      _pump();
      return;
    }
    // MTAK-PA mit altem Schlüssel (früherer Einsatz, andere Kopplung) wird ohne Hinweis erneuert
    if (c7 != null && c7.role != 0 && c7.name != kanalName) {
      final alt = c7.name.isEmpty ? 'ohne Namen' : c7.name;
      _hinweise.add('Kanal 7 war belegt ($alt) – überschrieben mit $kanalName');
      protokoll('Kanal 7 war belegt ($alt) – wird überschrieben');
    }
    await _schreiben(toRadioSetChannel(node, kanalPlatz, kanalName, kanalSchluessel));
    channels.removeWhere((c) => c.idx == kanalPlatz);
    channels.add((idx: kanalPlatz, name: kanalName, role: 2, psk: kanalSchluessel));
    kanalBereit = true;
    protokoll('Kanal 7 „$kanalName“ eingerichtet');
    notifyListeners();
    _pump();
  }

  /// Kopplung übernehmen (oder mit null entkoppeln) und Kanal 7 am Funkgerät sofort neu einrichten
  Future<void> koppeln(KopplungChip? k) async {
    kopplung = k;
    kopplungMerken?.call(k);
    // nie den Schlüssel ins Protokoll – nur seine Kennung
    protokoll(k == null ? 'Entkoppelt – Kanal 7 wieder mit Standardschlüssel' : 'Gekoppelt mit ${k.src.isEmpty ? 'Überwachung' : k.src} (Schlüssel ${k.id})');
    if (_config) {
      kanalBereit = false;
      notifyListeners();
      await _kanalEinrichten();
    } else {
      notifyListeners();
    }
  }

  @override
  void senden(String zeile) {
    if (!bereit) return;
    // gleiche Meldung nicht doppelt in der Warteschlange
    if (!_queue.contains(zeile)) _queue.add(zeile);
    _pump();
  }

  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    while (_queue.isNotEmpty && bereit) {
      final z = _queue.removeAt(0);
      try {
        await _schreiben(toRadioText(z, channel: kanalPlatz));
        gesendet++;
        protokoll('→ $z');
        notifyListeners();
      } catch (e) {
        protokoll('Senden fehlgeschlagen: $e');
      }
      await Future.delayed(sendeAbstand);
    }
    _pumping = false;
  }
}
