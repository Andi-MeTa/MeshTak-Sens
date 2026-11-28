// Atemluftflasche(n) eines Pressluftatmers, Schreibweise wie auf dem Geräte-Chip: <anzahl>x<liter>/<bar>
// z. B. 1x6.8/300 → eine 6,8-Liter-Flasche mit 300 bar → 2040 Liter Luft.

class Flasche {
  final int anzahl;
  final double liter; // je Flasche (Wasserinhalt)
  final int bar; // Fülldruck
  const Flasche(this.anzahl, this.liter, this.bar);

  static const standard = Flasche(1, 6.8, 300);

  /// Auswahl im Simulator (gleiche Liste wie die Vorschläge in docs/nfc-format.md)
  static const liste = [
    Flasche(1, 6, 300),
    Flasche(1, 6.8, 300),
    Flasche(1, 6.9, 300),
    Flasche(1, 9, 300),
    Flasche(2, 4, 300),
    Flasche(2, 6, 300),
    Flasche(2, 6.8, 300),
    Flasche(1, 4, 200),
    Flasche(1, 6, 200),
  ];

  /// Wasserinhalt aller Flaschen zusammen (bar × Liter = Liter Luft)
  double get volumen => anzahl * liter;
  double get luft => volumen * bar;

  static Flasche? parse(String s) {
    final m = RegExp(r'^(\d+)x(\d+(?:\.\d+)?)/(\d+)$').firstMatch(s.trim());
    if (m == null) return null;
    final a = int.parse(m.group(1)!), l = double.parse(m.group(2)!), b = int.parse(m.group(3)!);
    if (a < 1 || a > 4 || l <= 0 || l > 20 || b < 100 || b > 400) return null;
    return Flasche(a, l, b);
  }

  String get code => '${anzahl}x${_zahl(liter, '.')}/$bar';

  /// zum Anzeigen: „1 × 6,8 l, 300 bar“
  String get text => '$anzahl × ${_zahl(liter, ',')} l, $bar bar';

  static String _zahl(double v, String komma) => v == v.roundToDouble() ? v.round().toString() : v.toString().replaceAll('.', komma);

  @override
  bool operator ==(Object other) => other is Flasche && other.anzahl == anzahl && other.liter == liter && other.bar == bar;
  @override
  int get hashCode => Object.hash(anzahl, liter, bar);
}
