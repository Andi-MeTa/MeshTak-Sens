// Töne und Vibration über die Android-Seite (Kanal „sens/signal“, siehe tool/patch_platforms.py).
// Fehlt die Android-Seite (Tests, Linux), passiert einfach nichts.
import 'package:flutter/services.dart';

import 'geraet.dart';

class AndroidSignal implements PaSignal {
  static const _ch = MethodChannel('sens/signal');
  bool ton = true;

  Future<void> _los(String art) async {
    // ein befohlener Rückzug piept immer, auch wenn die Warntöne für Vorführungen aus sind
    if (!ton && art != 'klick' && art != 'rueckzug') return;
    try {
      await _ch.invokeMethod('signal', {'art': art});
    } catch (_) {}
  }

  @override
  void restdruck() => _los('restdruck');
  @override
  void verbindungVerloren() => _los('verbindung');
  @override
  void rueckzugBefohlen() => _los('rueckzug');
  /// Funkgerät (Bluetooth) getrennt – kein PaSignal, kommt von Funk
  void funkGetrennt() => _los('funk');
  @override
  void klick() => HapticFeedback.selectionClick();
}
