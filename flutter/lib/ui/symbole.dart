import 'package:flutter/widgets.dart';

/// Eigene Symbole – gleiche Schrift wie in MeshTAK (selbst gezeichnet, CC0): assets/fonts/meshtak_symbole.ttf.
/// Die Formen stehen im MeshTak-Repo in flutter/tool/symbole.py; dort ändern und die Schrift hierher kopieren.
abstract final class Symbole {
  /// Schwerer Atemschutz: Pressluftflasche mit Ventil, davor Vollmaske mit Lungenautomat.
  static const atemschutz = IconData(0xE000, fontFamily: 'MeshTakSymbole');
}
