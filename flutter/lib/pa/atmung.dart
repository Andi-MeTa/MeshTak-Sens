// Veratmung im Zeitraffer: Wie schnell sinkt der Druck?
// Luftverbrauch in Litern pro Minute (bei Normaldruck) geteilt durch den Wasserinhalt der Flasche(n) = bar pro Minute.
// Beispiel: 40 l/min, eine 6,8-l-Flasche → 5,9 bar/min → 300 bar reichen echt rund 51 Minuten,
// im Zeitraffer 6× rund 8,5 Minuten.
import 'flasche.dart';

/// Belastung des Trupps: Luftverbrauch in l/min (Richtwerte aus der Atemschutz-Ausbildung)
enum Belastung {
  ruhe(20, 'Ruhe'),
  mittel(40, 'Mittel'),
  schwer(60, 'Schwer');

  final int literProMin;
  final String text;
  const Belastung(this.literProMin, this.text);
}

/// Zeitraffer-Stufen (1 = Echtzeit). Standard 6×: eine volle Flasche hält bei mittlerer Belastung rund 8 Minuten.
const zeitrafferStufen = [1, 3, 6, 10];
const zeitrafferStandard = 6;

/// Restdruckwarnung des Pressluftatmers (Norm: 55 bar ± 5)
const restdruck = 55;

/// Druckabfall in bar pro Sekunde (schon mit Zeitraffer)
double barProSekunde(Flasche f, Belastung b, int zeitraffer) => b.literProMin / f.volumen / 60 * zeitraffer;

/// neuer Druck nach [sekunden] Atmen
double veratmen(double druck, double sekunden, Flasche f, Belastung b, int zeitraffer) {
  final d = druck - barProSekunde(f, b, zeitraffer) * sekunden;
  return d < 0 ? 0 : d;
}

/// Wie lange (echte Sekunden in der App) bis [bis] bar? null, wenn schon darunter.
double? sekundenBis(double druck, int bis, Flasche f, Belastung b, int zeitraffer) {
  if (druck <= bis) return null;
  return (druck - bis) / barProSekunde(f, b, zeitraffer);
}
