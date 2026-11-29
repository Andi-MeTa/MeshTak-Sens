// Das simulierte Gerät mit Funk nach TZA2: Anmelden A → K, Takt D/d als Heartbeat, Sammelbake H, Ereignisse
// R/X/N bis Q, Vorrang, Befehle B, Selbstheilung und „Verbindung verloren“ nach 3 Takten + 15 s.
import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/pa/atmung.dart';
import 'package:meshtak_sens/pa/flasche.dart';
import 'package:meshtak_sens/pa/format.dart';
import 'package:meshtak_sens/pa/geraet.dart';

class FakeFunk implements PaSender {
  @override
  bool bereit = true;
  final zeilen = <String>[];
  final vorrang = <String>[];
  @override
  void senden(String zeile, {bool vorrang = false}) {
    zeilen.add(zeile);
    if (vorrang) this.vorrang.add(zeile);
  }

  List<String> art(String a) => zeilen.where((z) => z.startsWith(a)).toList();
  List<String> get takte => zeilen.where((z) => z.startsWith('D') || z.startsWith('d')).toList();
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

  /// [s] Sekunden in 1-s-Schritten weiterlaufen lassen; [bake]: Überwachung sendet je 30 s „H3kB“ (Platz 0 gehört)
  void laufen(int s, {bool bake = false}) {
    for (var i = 0; i < s; i++) {
      jetzt = jetzt.add(const Duration(seconds: 1));
      g.tick();
      if (bake && jetzt.second % 30 == 15) g.empfangen('H3kB');
    }
  }

  /// Gerät koppeln: erster Takt sendet A, Überwachung antwortet K mit Platz 0 in Runde k
  void koppeln() {
    laufen(1);
    final a = EreignisZeile.parse(funk.art('A').last)!;
    g.empfangen('KkA${a.s}|PA-0815');
  }

  test('Veratmung: 6,8 l, mittlere Belastung, Zeitraffer 6× → volle Flasche in rund 8,5 Minuten', () {
    final bps = barProSekunde(Flasche.standard, Belastung.mittel, 6);
    expect(300 / bps / 60, closeTo(8.5, 0.1));
    expect(barProSekunde(Flasche.standard, Belastung.mittel, 1) * 60, closeTo(5.88, 0.01));
    expect(veratmen(1, 10, Flasche.standard, Belastung.schwer, 10), 0);
    expect(sekundenBis(50, 55, Flasche.standard, Belastung.mittel, 6), isNull);
  });

  test('Gleich nach dem Koppeln: A ohne Person, K gibt Platz und Runde, sofort D (beidseitige Erstprüfung)', () {
    laufen(1);
    expect(funk.zeilen.single, 'A1300|PA-0815|-|-|-');
    g.empfangen('KkA1|PA-0815');
    expect([g.runde, g.platz], ['k', 0]);
    expect(funk.zeilen.last, 'D300');
    expect(g.offeneMeldungen, 0);
  });

  test('K für ein anderes Gerät oder eine alte Anmeldung zählt nicht', () {
    laufen(1);
    g.empfangen('KkA1|PA-9999');
    g.empfangen('KkA5|PA-0815');
    expect(g.platz, isNull);
    expect(g.offeneMeldungen, 1);
  });

  test('Ohne Antwort: A alle 10 s, höchstens 6-mal, danach alle 4 Takte wieder', () {
    laufen(1);
    laufen(60);
    expect(funk.art('A').length, 6);
    laufen(119);
    expect(funk.art('A').length, 6);
    laufen(1);
    expect(funk.art('A').length, 7);
  });

  test('Mit Träger: Takt D jede 30 s, kein Paket bei Druckänderung (Zeitraffer erzeugt keine Mehrlast)', () {
    koppeln();
    g.anmelden('Max Muster', chipId: '9c0d1e2f');
    final a = EreignisZeile.parse(funk.zeilen.last)!;
    expect(funk.zeilen.last, 'A2300|PA-0815|9c0d1e2f|Max Muster|1x6.8/300');
    g.empfangen('KkA${a.s}|PA-0815');
    funk.zeilen.clear();
    g.atmen(true);
    laufen(120, bake: true);
    expect(funk.zeilen.length, 4); // nur die Takte
    expect(funk.takte.every((z) => z.startsWith('D')), isTrue);
    expect(int.parse(funk.takte.last.substring(1)), lessThan(300));
  });

  test('Ohne Träger: nur jeden 4. Takt', () {
    koppeln();
    funk.zeilen.clear();
    laufen(240, bake: true);
    expect(funk.takte.length, 2);
  });

  test('Bake ohne eigenen Platz: erst d, zweimal direkt nach dem Senden nicht drin → neu anmelden', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    funk.zeilen.clear();
    // Überwachung hört Platz 0 nicht mehr (nur Platz 1)
    for (var i = 0; i < 2; i++) {
      laufen(30);
      g.empfangen('H3kC');
    }
    expect(funk.takte.first, 'D300'); // gerade noch innerhalb von 2 Takten + 15 s
    expect(funk.art('A'), isNotEmpty); // zweite Bake ohne Platz → neue Anmeldung
    expect(g.platz, isNull);
  });

  test('Takt d, wenn die Bake länger als 2 Takte + 15 s nicht kam', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    funk.zeilen.clear();
    laufen(90);
    expect(funk.takte.last, startsWith('d'));
    expect(g.hoert, isFalse);
  });

  test('Bake mit anderer Runde: Überwachung neu gestartet → neu anmelden', () {
    koppeln();
    funk.zeilen.clear();
    g.empfangen('H3zB');
    expect(funk.art('A').single, 'A2300|PA-0815|-|-|-');
    g.empfangen('KzC2|PA-0815');
    expect([g.runde, g.platz], ['z', 2]);
  });

  test('Takt kommt aus der Bake: H6 → 60 s', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    g.empfangen('H6kB');
    funk.zeilen.clear();
    laufen(59);
    expect(funk.takte, isEmpty);
    laufen(1);
    expect(funk.takte.length, 1);
  });

  test('Restdruck: unter 55 bar R mit Vorrang, alle 10 s bis Q, nach 6 Versuchen alle 30 s weiter', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    g.setzeDruck(56);
    funk.zeilen.clear();
    g.setzeDruck(54);
    expect(g.restdruckWarnung, isTrue);
    expect(sig.r, 1);
    final r = EreignisZeile.parse(funk.zeilen.single)!;
    expect([r.ereignis, r.druck], [PaEreignis.rueckzug, 54]);
    expect(funk.vorrang, [funk.zeilen.single]);
    laufen(50, bake: true);
    expect(funk.art('R').length, 6);
    expect(funk.art('R').toSet().length, 1); // Wiederholung behält das Folgezeichen
    laufen(30, bake: true);
    expect(funk.art('R').length, 7); // gibt nicht auf
    g.empfangen('QkA${r.s}');
    laufen(120, bake: true);
    expect(funk.art('R').length, 7);
  });

  test('Notsignal: N mit Vorrang bis Q, Q für einen anderen Platz zählt nicht', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    funk.zeilen.clear();
    g.notsignalAusloesen();
    final n = EreignisZeile.parse(funk.zeilen.single)!;
    expect(n.ereignis, PaEreignis.notsignal);
    expect(funk.vorrang.single, funk.zeilen.single);
    expect(g.notsignalOffen, isTrue);
    g.empfangen('QkB${n.s}');
    expect(g.notsignalOffen, isTrue);
    g.empfangen('QkA${n.s}');
    expect(g.notsignalOffen, isFalse);
    expect(g.notsignal, isTrue); // am Gerät bleibt es sichtbar, bis „Beenden“
  });

  test('Ereignisse zählen als Lebenszeichen: nach R kommt der nächste Takt erst 30 s später', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    laufen(20, bake: true);
    funk.zeilen.clear();
    g.setzeDruck(54);
    g.empfangen('QkA${EreignisZeile.parse(funk.zeilen.single)!.s}');
    laufen(29, bake: true);
    expect(funk.takte, isEmpty);
    laufen(1, bake: true);
    expect(funk.takte.length, 1);
  });

  test('Abmelden: X bis Q, höchstens 6-mal; danach nur noch jeden 4. Takt', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    g.setzeDruck(180);
    funk.zeilen.clear();
    g.abmelden();
    expect(funk.zeilen.single, matches(RegExp(r'^X\d180$')));
    expect(g.angemeldet, isFalse);
    laufen(70, bake: true);
    expect(funk.art('X').length, 6);
  });

  test('Befehle: Rückzug befohlen (Alarm + R mit Vorrang), Wiederholung gleiches n ohne neuen Alarm, Druck abfragen', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    funk.zeilen.clear();
    g.empfangen('BkAR1');
    expect(g.rueckzugBefohlen, isTrue);
    expect(sig.b, 1);
    final r = funk.zeilen.single;
    expect(r, startsWith('R'));
    expect(funk.vorrang, [r]);
    laufen(9);
    expect(sig.b, 4); // Alarm alle 3 s
    g.rueckzugQuittieren();
    funk.zeilen.clear();
    g.empfangen('BkAR1'); // dieselbe Zeile noch einmal
    expect(g.rueckzugBefohlen, isFalse);
    expect(funk.zeilen.single, r);
    g.empfangen('BkBR2'); // anderer Platz
    expect(g.rueckzugBefohlen, isFalse);
    g.empfangen('BkAR2'); // neuer Befehl
    expect(g.rueckzugBefohlen, isTrue);
    funk.zeilen.clear();
    g.empfangen('BkAD3');
    expect(funk.zeilen.single, 'D300');
  });

  test('Verbindung verloren nach 3 Takten + 15 s ohne Bake, Ton alle 10 s, Bake beendet es', () {
    koppeln();
    g.anmelden('Max');
    g.empfangen('KkA${EreignisZeile.parse(funk.zeilen.last)!.s}|PA-0815');
    laufen(104);
    expect(g.verbindungVerloren, isFalse);
    laufen(1);
    expect(g.verbindungVerloren, isTrue);
    expect(sig.v, 1);
    laufen(20);
    expect(sig.v, 3);
    g.empfangen('H3kB');
    expect(g.verbindungVerloren, isFalse);
  });

  test('Ohne Träger kein Piepen, Üben ohne Funkgerät: nichts gesendet, keine Warnung', () {
    koppeln();
    laufen(400);
    expect(sig.v, 0);
    final f2 = FakeFunk()..bereit = false;
    final g2 = PaGeraet(sender: f2, signal: sig, uhr: () => jetzt)..anmelden('Max');
    for (var i = 0; i < 300; i++) {
      jetzt = jetzt.add(const Duration(seconds: 1));
      g2.tick();
    }
    g2.setzeDruck(50);
    expect(f2.zeilen, isEmpty);
    expect(g2.verbindungVerloren, isFalse);
    expect(sig.v, 0);
  });

  test('Neue Kopplung vergisst Platz und Runde und stellt sich neu vor', () {
    koppeln();
    funk.zeilen.clear();
    g.neuGekoppelt();
    expect(g.platz, isNull);
    laufen(1);
    expect(funk.art('A').length, 1);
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
