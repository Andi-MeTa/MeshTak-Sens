// Scan eines Chips – gleich auf dem Hauptbildschirm und im Fenster „Anmelden“ (nfc/anwenden.dart).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/nfc/anwenden.dart';
import 'package:meshtak_sens/nfc/chip.dart';
import 'package:meshtak_sens/pa/flasche.dart';
import 'package:meshtak_sens/pa/geraet.dart';

class _Funk implements PaSender {
  @override
  bool get bereit => false;
  @override
  void senden(String zeile, {bool vorrang = false}) {}
}

void main() {
  late PaGeraet g;
  setUp(() => g = PaGeraet(sender: _Funk()));
  ({Chip? chip, String? fehler}) scan(String zeile) => (chip: Chip.parse(zeile), fehler: null);

  const max = 'MTC1|P|9c0d1e2f|FW|D:PER:Truppführer|Max Muster|FF Lauenburg|AGT';
  const erika = 'MTC1|P|11112222|FW|-|Erika Muster|FF Lauenburg|AGT';
  const ohneAgt = 'MTC1|P|33334444|FW|-|Otto Ohne|FF Lauenburg|-';
  const pa = 'MTC1|A|7e8f9a0b|PA-0815|Dräger PSS 7000|2x6/300|FW|FF Lauenburg';

  test('Geräte-Chip, dann Personen-Chip: Gerät übernommen, Person angemeldet', () {
    final a = chipAnwenden(scan(pa), g);
    expect(a.geraetGeaendert, isTrue);
    expect(g.geraet, 'PA-0815');
    expect(g.modell, 'Dräger PSS 7000');
    expect(g.flasche, const Flasche(2, 6, 300));
    final b = chipAnwenden(scan(max), g);
    expect(b.angemeldet, isTrue);
    expect(g.person, 'Max Muster');
    expect(g.personId, '9c0d1e2f');
  });

  test('Person ohne Merkmal AGT wird abgelehnt', () {
    final e = chipAnwenden(scan(ohneAgt), g);
    expect(e.fehler, isTrue);
    expect(g.angemeldet, isFalse);
  });

  test('Angemeldet: zweite Person und Gerätewechsel gehen erst nach dem Abmelden', () {
    chipAnwenden(scan(max), g);
    expect(chipAnwenden(scan(erika), g).fehler, isTrue);
    expect(g.person, 'Max Muster');
    expect(chipAnwenden(scan(pa), g).fehler, isTrue);
    expect(g.geraet, isNot('PA-0815'));
    // derselbe Chip noch einmal: kein Fehler, bleibt angemeldet
    final n = chipAnwenden(scan(max), g);
    expect(n.fehler, isFalse);
    expect(n.angemeldet, isFalse);
  });

  test('Andere Chips und Lesefehler', () {
    expect(chipAnwenden(scan('MTC1|S|3a4b5c6d|PG-07|Pegelsonde|THW|OV|Pegel|cm|250|300'), g).fehler, isTrue);
    expect(chipAnwenden((chip: null, fehler: 'Kein MeshTAK-Chip.'), g).text, 'Kein MeshTAK-Chip.');
  });

  test('Sens öffnet sich nie durch einen Chip (kein NFC-Eintrag im Android-Manifest)', () {
    final p = File('tool/patch_platforms.py').readAsStringSync();
    for (final a in ['NDEF_DISCOVERED', 'TECH_DISCOVERED', 'TAG_DISCOVERED']) {
      expect(p.contains(a), isFalse, reason: a);
    }
  });
}
