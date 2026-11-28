// NFC-Chips im Format MTC1 (docs/nfc-format.md in MeshTak): Person mit AGT, Atemschutzgerät mit Flasche.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/nfc/chip.dart';
import 'package:meshtak_sens/pa/flasche.dart';

void main() {
  test('Person mit Merkmal AGT (Beispiel aus der Doku)', () {
    final c = Chip.parse('MTC1|P|9c0d1e2f|FW|D:PER:Truppführer|Max Muster|FF Lauenburg|AGT') as PersonChip;
    expect(c.id, '9c0d1e2f');
    expect(c.name, 'Max Muster');
    expect(c.heim, 'FF Lauenburg');
    expect(c.agt, isTrue);
  });

  test('Person ohne AGT wird erkannt, aber nicht als Atemschutzgeräteträger', () {
    final c = Chip.parse('MTC1|P|11112222|FW|-|Erika Muster|FF Lauenburg|-') as PersonChip;
    expect(c.agt, isFalse);
    expect((Chip.parse('MTC1|P|11112222|FW|-|Erika|-|MA,agt') as PersonChip).agt, isTrue);
    // ältere Chips ohne Merkmal-Feld
    expect((Chip.parse('MTC1|P|11112222|FW|-|Erika') as PersonChip).agt, isFalse);
  });

  test('Atemschutzgerät mit Gerätenummer, Modell und Flasche', () {
    final c = Chip.parse('MTC1|A|7e8f9a0b|PA-0815|Dräger PSS 7000|1x6.8/300|FW|FF Lauenburg') as GeraetChip;
    expect(c.nr, 'PA-0815');
    expect(c.modell, 'Dräger PSS 7000');
    expect(c.flasche, const Flasche(1, 6.8, 300));
    expect(c.flasche!.luft, closeTo(2040, 0.01));
    expect((Chip.parse('MTC1|A|7e8f9a0b|PA-1|-|-|FW|-') as GeraetChip).flasche, isNull);
  });

  test('Andere Arten und fremde Inhalte', () {
    expect(Chip.parse('MTC1|S|3a4b5c6d|PG-07|Pegelsonde|THW|OV|Pegel|cm|250|300'), isA<UnbekannterChip>());
    expect(Chip.parse('hallo'), isNull);
  });

  test('NDEF: nur der MIME-Eintrag application/vnd.meshtak zählt, AAR wird übergangen', () {
    final c = Chip.ausNdef([
      (typ: 'android.com:pkg', inhalt: utf8.encode('de.tzx.meshtak')),
      (typ: 'application/vnd.meshtak', inhalt: utf8.encode('MTC1|P|9c0d1e2f|FW|-|Jürgen Groß|-|AGT')),
    ]);
    expect((c as PersonChip).name, 'Jürgen Groß');
    expect(Chip.ausNdef([(typ: 'text/plain', inhalt: utf8.encode('MTC1|P|1|FW|-|X|-|AGT'))]), isNull);
  });

  test('Flaschen: Schreibweise wie auf dem Chip', () {
    expect(Flasche.parse('2x6/300')!.volumen, 12);
    expect(const Flasche(1, 6.8, 300).code, '1x6.8/300');
    expect(const Flasche(2, 6, 300).code, '2x6/300');
    expect(const Flasche(1, 6.8, 300).text, '1 × 6,8 l, 300 bar');
    expect(Flasche.parse('1x6,8/300'), isNull);
    expect(Flasche.parse('9x6/300'), isNull);
  });
}
