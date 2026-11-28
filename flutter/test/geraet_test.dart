// Das simulierte Gerät: Veratmung, Restdruckwarnung mit Ereignis R, Lebenszeichen, Wiederholen bis Q,
// „Verbindung verloren“ nach 2,5 Minuten ohne Bestätigung, Befehle der Überwachung.
import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/pa/atmung.dart';
import 'package:meshtak_sens/pa/flasche.dart';
import 'package:meshtak_sens/pa/format.dart';
import 'package:meshtak_sens/pa/geraet.dart';

class FakeFunk implements PaSender {
  @override
  bool bereit = true;
  final zeilen = <String>[];
  @override
  void senden(String zeile) => zeilen.add(zeile);
  List<PaZeile> get p => zeilen.map(PaZeile.parse).whereType<PaZeile>().toList();
}

class FakeSignal implements PaSignal {
  int r = 0, v = 0, b = 0, k = 0;
  @override
  void restdruck() => r++;
  @override
  void verbindungVerloren() => v++;
  @override
  void rueckzugBefohlen() => b++;
  @override
  void klick() => k++;
}

void main() {
  late DateTime jetzt;
  late FakeFunk funk;
  late FakeSignal sig;
  late PaGeraet g;

  setUp(() {
    jetzt = DateTime.utc(2026, 11, 28, 12, 0, 0);
    funk = FakeFunk();
    sig = FakeSignal();
    g = PaGeraet(sender: funk, signal: sig, uhr: () => jetzt)..geraet = 'PA-0815';
  });

  /// [s] Sekunden in 1-s-Schritten weiterlaufen lassen
  void laufen(int s) {
    for (var i = 0; i < s; i++) {
      jetzt = jetzt.add(const Duration(seconds: 1));
      g.tick();
    }
  }

  void bestaetigeAlles() {
    for (final p in funk.p) {
      g.empfangen(QZeile(geraet: p.geraet, seq: p.seq, zeit: jetzt, src: 'ASÜ').toLine());
    }
  }

  test('Veratmung: 6,8 l, mittlere Belastung, Zeitraffer 6× → volle Flasche in rund 8,5 Minuten', () {
    final bps = barProSekunde(Flasche.standard, Belastung.mittel, 6);
    expect(300 / bps / 60, closeTo(8.5, 0.1));
    expect(barProSekunde(Flasche.standard, Belastung.mittel, 1) * 60, closeTo(5.88, 0.01)); // echt ≈ 5,9 bar/min
    expect(veratmen(1, 10, Flasche.standard, Belastung.schwer, 10), 0);
    expect(sekundenBis(50, 55, Flasche.standard, Belastung.mittel, 6), isNull);
  });

  test('Anmelden sendet A mit Person, pid und Flasche; danach jede Minute ein Lebenszeichen', () {
    g.anmelden('Max Muster', chipId: '9c0d1e2f');
    expect(funk.zeilen.single, startsWith('TZA1|P|PA-0815|1|300|A|Max Muster|'));
    expect(funk.zeilen.single, endsWith('|9c0d1e2f|1x6.8/300'));
    bestaetigeAlles();
    laufen(59);
    expect(funk.p.where((p) => p.ereignis == PaEreignis.lebenszeichen), isEmpty);
    laufen(1);
    expect(funk.p.last.ereignis, PaEreignis.lebenszeichen);
    expect(funk.p.last.seq, 2);
  });

  test('Ohne Anmeldung sendet das Gerät nichts', () {
    g.atmen(true);
    laufen(120);
    expect(funk.zeilen, isEmpty);
    expect(g.bar, lessThan(300));
  });

  test('Druck-Meldung bei 10 bar Änderung, höchstens alle 15 Sekunden', () {
    g.anmelden('Max');
    bestaetigeAlles();
    funk.zeilen.clear();
    g.setzeDruck(295);
    laufen(1);
    expect(funk.zeilen, isEmpty);
    g.setzeDruck(290);
    laufen(1);
    expect(funk.p.single.ereignis, PaEreignis.druck);
    expect(funk.p.single.druck, 290);
    g.setzeDruck(270);
    laufen(5);
    expect(funk.p.length, 1); // noch keine 15 s seit der letzten Druck-Meldung
    laufen(10);
    expect(funk.p.length, 2);
    expect(funk.p.last.druck, 270);
  });

  test('Restdruck: unter 55 bar Ton und Ereignis R, wiederholt alle 10 s bis Q, höchstens 6-mal', () {
    g.anmelden('Max');
    bestaetigeAlles();
    funk.zeilen.clear();
    g.setzeDruck(56);
    laufen(1);
    funk.zeilen.clear();
    expect(sig.r, 0);
    g.setzeDruck(55);
    expect(g.restdruckWarnung, isFalse);
    g.setzeDruck(54);
    expect(g.restdruckWarnung, isTrue);
    expect(sig.r, 1);
    expect(funk.p.single.ereignis, PaEreignis.rueckzug);
    expect(funk.p.single.druck, 54);
    laufen(45);
    expect(sig.r, greaterThan(5)); // Ton wiederholt sich
    final r = funk.p.where((p) => p.ereignis == PaEreignis.rueckzug).toList();
    expect(r.length, 5); // 0 s, 10 s, 20 s, 30 s, 40 s
    expect(r.map((p) => p.seq).toSet().length, 1); // Wiederholung behält die seq
    laufen(60);
    expect(funk.p.where((p) => p.ereignis == PaEreignis.rueckzug).length, 6);
  });

  test('Q beendet die Wiederholung', () {
    g.anmelden('Max');
    laufen(10);
    expect(funk.p.where((p) => p.ereignis == PaEreignis.anmeldung).length, 2);
    g.empfangen('TZA1|Q|PA-0815|1|261128T120011Z|ASÜ');
    laufen(30);
    expect(funk.p.where((p) => p.ereignis == PaEreignis.anmeldung).length, 2);
    expect(g.letzteBestaetigung, isNotNull);
    // Bestätigung für ein anderes Gerät zählt nicht
    g.empfangen('TZA1|Q|PA-9999|2|261128T120011Z|ASÜ');
    expect(g.offeneMeldungen, 0);
  });

  test('Atmen im Zeitraffer bis unter 55 bar löst die Warnung von selbst aus', () {
    g.anmelden('Max');
    g.setzeDruck(60);
    g.atmen(true);
    laufen(1);
    bestaetigeAlles();
    laufen(10); // 6× mittel ≈ 0,59 bar/s → nach rund 9 s unter 55
    expect(g.restdruckWarnung, isTrue);
    expect(funk.p.any((p) => p.ereignis == PaEreignis.rueckzug), isTrue);
    laufen(120);
    expect(g.leer, isTrue);
    expect(g.atmet, isFalse);
    expect(g.restdruckWarnung, isFalse); // leer: kein Warnton mehr
  });

  test('Verbindung verloren nach 2,5 Minuten ohne Q, Ton alle 10 s, Q beendet es', () {
    g.anmelden('Max');
    bestaetigeAlles();
    laufen(149);
    expect(g.verbindungVerloren, isFalse);
    laufen(1);
    expect(g.verbindungVerloren, isTrue);
    expect(sig.v, 1);
    laufen(20);
    expect(sig.v, 3);
    final l = funk.p.last;
    g.empfangen(QZeile(geraet: 'PA-0815', seq: l.seq, zeit: jetzt).toLine());
    expect(g.verbindungVerloren, isFalse);
    laufen(30);
    expect(sig.v, 3);
  });

  test('Üben ohne Funkgerät: keine Warnung „Verbindung verloren“', () {
    funk.bereit = false;
    g.anmelden('Max');
    laufen(300);
    expect(g.verbindungVerloren, isFalse);
    expect(sig.v, 0);
  });

  test('Befehle der Überwachung: Rückzug befohlen (Ton + R) und Druck abfragen (D)', () {
    g.anmelden('Max');
    bestaetigeAlles();
    funk.zeilen.clear();
    g.empfangen('TZA1|B|PA-0815|R|261128T120010Z|ASÜ');
    expect(g.rueckzugBefohlen, isTrue);
    expect(sig.b, 1);
    expect(funk.p.single.ereignis, PaEreignis.rueckzug);
    g.rueckzugQuittieren();
    expect(g.rueckzugBefohlen, isFalse);
    g.empfangen('TZA1|B|PA-0815|D|261128T120020Z|ASÜ');
    expect(funk.p.last.ereignis, PaEreignis.druck);
    g.empfangen('TZA1|B|PA-0001|R|261128T120020Z|ASÜ'); // anderes Gerät
    expect(g.rueckzugBefohlen, isFalse);
  });

  test('Rückzug befohlen: Alarm alle 3 s bis „Verstanden“, Restdruckton schweigt solange, doppelte Zeile alarmiert nicht neu', () {
    g.anmelden('Max');
    bestaetigeAlles();
    g.setzeDruck(50); // Restdruck
    sig.r = 0;
    g.empfangen('TZA1|B|PA-0815|R|261128T120010Z|ASÜ');
    expect(sig.b, 1);
    laufen(9);
    expect(sig.b, 4); // nach 3, 6, 9 s wieder
    expect(sig.r, 0);
    // Funk wiederholt dieselbe Zeile: wieder mit R antworten, aber nicht neu alarmieren
    funk.zeilen.clear();
    g.rueckzugQuittieren();
    g.empfangen('TZA1|B|PA-0815|R|261128T120010Z|ASÜ');
    expect(g.rueckzugBefohlen, isFalse);
    expect(funk.p.single.ereignis, PaEreignis.rueckzug);
    laufen(6);
    expect(sig.b, 4);
    expect(sig.r, greaterThan(0)); // jetzt wieder der Restdruckton
    // neuer Befehl (andere Zeit) alarmiert wieder
    g.empfangen('TZA1|B|PA-0815|R|261128T120100Z|ASÜ');
    expect(g.rueckzugBefohlen, isTrue);
  });

  test('Abmelden sendet X und wiederholt bis Q, auch wenn niemand mehr angemeldet ist', () {
    g.anmelden('Max');
    bestaetigeAlles();
    funk.zeilen.clear();
    g.setzeDruck(180);
    g.abmelden();
    expect(funk.p.single.ereignis, PaEreignis.abmeldung);
    expect(funk.p.single.druck, 180);
    expect(funk.p.single.person, 'Max');
    expect(g.angemeldet, isFalse);
    laufen(10);
    expect(funk.p.length, 2);
    g.empfangen(QZeile(geraet: 'PA-0815', seq: funk.p.last.seq, zeit: jetzt).toLine());
    laufen(30);
    expect(funk.p.length, 2);
  });

  test('Druck von Hand: 1-bar-Schritte mit Klick, Grenzen 0 bis Fülldruck + 30', () {
    g.setzeDruck(299);
    expect(g.bar, 299);
    expect(sig.k, 1);
    g.setzeDruck(-5);
    expect(g.bar, 0);
    g.setzeDruck(999);
    expect(g.bar, 330);
  });
}
