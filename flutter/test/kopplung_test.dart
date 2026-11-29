// Kopplung mit der Atemschutzüberwachung (MTC1|K, docs/nfc-format.md „Kopplung“ im MeshTak-Repo):
// lesen wie MeshTAK sie schreibt, ungültige Zeilen ablehnen, Scan auf dem Hauptbildschirm koppelt nicht von selbst.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/nfc/anwenden.dart';
import 'package:meshtak_sens/nfc/chip.dart';
import 'package:meshtak_sens/pa/geraet.dart';
import 'package:meshtak_sens/ui/koppeln_sheet.dart';

class _Funk implements PaSender {
  @override
  bool get bereit => false;
  @override
  void senden(String zeile, {bool vorrang = false}) {}
}

// Beispiel aus docs/nfc-format.md (MeshTak)
const beispiel = 'MTC1|K|4f2a9c1e|MTAK-PA|q83vEjRWeJCrze8SNFZ4kKvN7xI0VniQq83vEjRWeJA=|ASÜ LF 42|261128T153000Z';

void main() {
  test('Beispielzeile aus dem MeshTak-Repo: Name, 32-Byte-Schlüssel, Überwachung, Zeit', () {
    final k = Chip.parse(beispiel) as KopplungChip;
    expect(k.id, '4f2a9c1e');
    expect(k.kanal, 'MTAK-PA');
    expect(k.psk, hasLength(32));
    expect(k.src, 'ASÜ LF 42');
    expect(k.zeit, DateTime.utc(2026, 11, 28, 15, 30));
    expect(k.zeile, beispiel); // so wird sie auf dem Handy gemerkt
    expect((Chip.parse(k.zeile) as KopplungChip).psk, k.psk);
  });

  test('16-Byte-Schlüssel geht, AQ==, kaputtes Base64, zu langer Name und falsche id nicht', () {
    final k16 = base64.encode(List.filled(16, 7));
    expect(Chip.parse('MTC1|K|4f2a9c1e|MTAK-PA|$k16|-|-'), isA<KopplungChip>());
    expect(Chip.parse('MTC1|K|4f2a9c1e|MTAK-PA|AQ==|ASÜ|261128T153000Z'), isNot(isA<KopplungChip>()));
    expect(Chip.parse('MTC1|K|4f2a9c1e|MTAK-PA|%%%|ASÜ|261128T153000Z'), isNot(isA<KopplungChip>()));
    expect(Chip.parse('MTC1|K|4f2a9c1e|ZWOELFZEICHEN|$k16|ASÜ|-'), isNot(isA<KopplungChip>()));
    expect(Chip.parse('MTC1|K|xyz|MTAK-PA|$k16|ASÜ|-'), isNot(isA<KopplungChip>()));
  });

  test('NDEF vom Tablet (MIME application/vnd.meshtak) wird als Kopplung erkannt', () {
    final c = Chip.ausNdef([(typ: 'application/vnd.meshtak', inhalt: utf8.encode(beispiel))]);
    expect(c, isA<KopplungChip>());
  });

  test('Auf dem Hauptbildschirm nur Hinweis, keine Änderung – gekoppelt wird nur im Fenster', () {
    final g = PaGeraet(sender: _Funk())..geraet = 'PA-0815';
    final e = chipAnwenden((chip: Chip.parse(beispiel), fehler: null), g);
    expect(e.text, contains('Mit Atemschutzüberwachung koppeln'));
    expect(e.geraetGeaendert, isFalse);
    expect(g.geraet, 'PA-0815');
  });

  test('Fenster „Koppeln“: Kopplung übernehmen, andere Chips und Unlesbares mit Erklärung ablehnen', () {
    expect(kopplungLesen(Chip.parse(beispiel)).k?.id, '4f2a9c1e');
    final geraet = kopplungLesen(Chip.parse('MTC1|A|9c0d1e2f|PA-0815|Dräger|1x6.8/300|-|-'));
    expect(geraet.k, isNull);
    expect(geraet.fehler, contains('Geräte koppeln'));
    expect(kopplungLesen(null, fehler: 'Kein MeshTAK-Chip.').fehler, 'Kein MeshTAK-Chip.');
  });
}
