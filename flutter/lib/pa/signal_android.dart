// Töne und Vibration über die Android-Seite (Kanal „sens/signal“, siehe tool/patch_platforms.py).
// Fehlt die Android-Seite (Tests, Linux), passiert einfach nichts.
import 'package:flutter/services.dart';

import 'geraet.dart';

class AndroidSignal implements PaSignal {
  static const _ch = MethodChannel('sens/signal');
  bool ton = true;

  Future<void> _los(String art) async {
    if (!ton && art != 'klick') return;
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
  @override
  void klick() => HapticFeedback.selectionClick();
}
