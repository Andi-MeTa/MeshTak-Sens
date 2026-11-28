// Funkgerät (Meshtastic über Bluetooth) – nur Kanal 7 „MTAK-PA“.
// Beim Einrichten wird Platz 7 hart überschrieben; war er mit einem anderen Kanal belegt, gibt es nur einen Hinweis.
// Gesendet wird höchstens alle 2,5 Sekunden (Funk ist knapp).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_ultra/flutter_blue_ultra.dart';

import '../pa/format.dart' as pa;
import '../pa/geraet.dart';
import '../protokoll.dart';
import 'ble_link.dart';
import 'meshtastic.dart';

const kanalPlatz = 7;
const kanalName = 'MTAK-PA';
const kanalSchluessel = [1]; // Meshtastic-Standardschlüssel „AQ==“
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

  /// TZA1-Zeilen von Kanal 7
  final _zeilen = StreamController<String>.broadcast();
  Stream<String> get zeilen => _zeilen.stream;

  /// kurze Hinweise für die Oberfläche
  final _hinweise = StreamController<String>.broadcast();
  Stream<String> get hinweise => _hinweise.stream;

  bool get verbunden => _link != null;
  @override
  bool get bereit => verbunden && kanalBereit;

  String get zustand => !verbunden
      ? 'Kein Funkgerät'
      : !_config
          ? 'Verbinde …'
          : kanalBereit
              ? 'Kanal 7 bereit'
              : 'Richte Kanal 7 ein …';

  Future<void> verbinden(BluetoothDevice dev) async {
    await trennen();
    geraetName = dev.platformName;
    notifyListeners();
    try {
      _link = await BleLink.connect(dev, onData: _drain, onGone: () {
        if (_link != null) {
          protokoll('Bluetooth getrennt');
          _aufraeumen();
          _hinweise.add('Funkgerät getrennt');
        }
      });
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _drain());
      _hb = Timer.periodic(const Duration(minutes: 5), (_) => _schreiben(toRadioHeartbeat()));
      await _schreiben(toRadioWantConfig());
      await _drain();
    } catch (e) {
      protokoll('Verbindung fehlgeschlagen: $e');
      _aufraeumen();
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> trennen() async {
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
    if (c7 != null && c7.role != 0) {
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
