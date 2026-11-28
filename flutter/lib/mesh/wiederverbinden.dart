// Funkgerät unerwartet getrennt: von selbst wieder verbinden und aktiv warnen.
// - Versuche nach 3, 5, 10, 20 s, danach alle 30 s – so lange, bis es klappt oder jemand „Trennen“ drückt.
// - Warnton sofort beim Trennen und alle 2 Minuten, solange das Funkgerät fehlt.
// Ohne Bluetooth und Oberfläche, damit es sich testen lässt: [versuch] verbindet, [alarm] piept.
import 'dart:async';

import 'package:flutter/foundation.dart';

const _pausen = [3, 5, 10, 20, 30];
const alarmAbstand = Duration(minutes: 2);

Duration pauseVorVersuch(int n) => Duration(seconds: _pausen[n.clamp(0, _pausen.length - 1)]);

class Wiederverbinden extends ChangeNotifier {
  /// true = verbunden; Fehler zählen als nicht geklappt
  final Future<bool> Function() versuch;
  final void Function() alarm;
  Wiederverbinden({required this.versuch, required this.alarm});

  bool _aktiv = false, _laeuft = false;
  int versuche = 0;
  DateTime? getrenntSeit;
  Timer? _naechster, _alarmTakt;

  /// Funkgerät fehlt und Sens versucht es wieder
  bool get aktiv => _aktiv;

  /// Verbindung ist unerwartet abgerissen
  void getrennt() {
    if (_aktiv) return;
    _aktiv = true;
    versuche = 0;
    getrenntSeit = DateTime.now();
    alarm();
    _alarmTakt = Timer.periodic(alarmAbstand, (_) => alarm());
    _planen();
    notifyListeners();
  }

  void _planen() {
    _naechster?.cancel();
    _naechster = Timer(pauseVorVersuch(versuche), _versuchen);
  }

  Future<void> _versuchen() async {
    if (!_aktiv || _laeuft) return;
    _laeuft = true;
    versuche++;
    notifyListeners();
    var ok = false;
    try {
      ok = await versuch();
    } catch (_) {}
    _laeuft = false;
    if (!_aktiv) return;
    if (ok) {
      beenden();
    } else {
      _planen();
    }
  }

  /// verbunden (von selbst oder von Hand) oder bewusst getrennt: nicht weiter versuchen, nicht mehr piepen
  void beenden() {
    _naechster?.cancel();
    _alarmTakt?.cancel();
    if (!_aktiv) return;
    _aktiv = false;
    getrenntSeit = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _naechster?.cancel();
    _alarmTakt?.cancel();
    super.dispose();
  }
}
