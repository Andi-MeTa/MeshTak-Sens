// Funkformat TZA1 (docs/funkformat.md): bauen → lesen → gleich, Beispiele aus docs/atemschutz-funk.md (MeshTak).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/pa/format.dart';

void main() {
  final t = DateTime.utc(2026, 11, 28, 12, 30, 0);

  test('Zeit wie in MeshTAK (JJMMTTThhmmssZ), auch ohne Sekunden und Unix-Sekunden lesbar', () {
    expect(tzTimeS(t), '261128T123000Z');
    expect(parseZeit('261128T123015Z'), DateTime.utc(2026, 11, 28, 12, 30, 15));
    expect(parseZeit('261128T1230Z'), DateTime.utc(2026, 11, 28, 12, 30));
    expect(parseZeit('${t.millisecondsSinceEpoch ~/ 1000}'), t);
    expect(parseZeit('261328T123000Z'), isNull);
    expect(parseZeit('quatsch'), isNull);
  });

  test('P: Anmeldung mit Personen-Chip und Flasche (Beispiel aus der Doku)', () {
    final z = PaZeile(geraet: 'PA-0815', seq: 1, druck: 300, ereignis: PaEreignis.anmeldung, person: 'Max Muster', zeit: t, pid: '9c0d1e2f', flasche: '1x6.8/300');
    expect(z.toLine(), 'TZA1|P|PA-0815|1|300|A|Max Muster|261128T123000Z|9c0d1e2f|1x6.8/300');
    final r = PaZeile.parse(z.toLine())!;
    expect([r.geraet, r.seq, r.druck, r.ereignis, r.person, r.zeit, r.pid, r.flasche], ['PA-0815', 1, 300, PaEreignis.anmeldung, 'Max Muster', t, '9c0d1e2f', '1x6.8/300']);
  });

  test('P: Lebenszeichen und Rückzug ohne Zusatzfelder', () {
    expect(PaZeile(geraet: 'PA-0815', seq: 2, druck: 296, ereignis: PaEreignis.lebenszeichen, person: 'Max Muster', zeit: DateTime.utc(2026, 11, 28, 12, 31)).toLine(),
        'TZA1|P|PA-0815|2|296|L|Max Muster|261128T123100Z');
    final r = PaZeile.parse('TZA1|P|PA-0815|17|55|R|Max Muster|261128T125300Z')!;
    expect(r.ereignis, PaEreignis.rueckzug);
    expect(r.druck, 55);
    expect(r.pid, isNull);
    // pid/flasche gehören nur zur Anmeldung
    expect(PaZeile(geraet: 'X', seq: 3, druck: 100, ereignis: PaEreignis.druck, person: 'A', zeit: t, pid: 'abcdabcd').toLine(), 'TZA1|P|X|3|100|D|A|261128T123000Z');
  });

  test('P: niemand angemeldet = „-“, Trennzeichen im Namen werden ersetzt, Name höchstens 24 Zeichen', () {
    expect(PaZeile(geraet: 'PA-1', seq: 4, druck: 200, ereignis: PaEreignis.abmeldung, person: '', zeit: t).toLine(), 'TZA1|P|PA-1|4|200|X|-|261128T123000Z');
    expect(PaZeile.parse('TZA1|P|PA-1|4|200|X|-|261128T123000Z')!.person, '');
    final l = PaZeile(geraet: 'PA 1|x', seq: 5, druck: 200, ereignis: PaEreignis.druck, person: 'Anna|Lena Müller-Lüdenscheidt-Großkopf', zeit: t).toLine();
    final f = l.split('|');
    expect(f.length, 8);
    expect(f[2], 'PA1x'); // Gerätenummer nur A–Z a–z 0–9 - _ .
    expect(f[6].length, lessThanOrEqualTo(24));
    expect(f[6].startsWith('Anna/Lena'), isTrue);
    expect(utf8.encode(l).length, lessThanOrEqualTo(maxBytes));
  });

  test('Q und B: bauen → lesen → gleich', () {
    final q = QZeile(geraet: 'PA-0815', seq: 1, zeit: DateTime.utc(2026, 11, 28, 12, 30, 2), src: 'ASÜ LF 42');
    expect(q.toLine(), 'TZA1|Q|PA-0815|1|261128T123002Z|ASÜ LF 42');
    final rq = QZeile.parse(q.toLine())!;
    expect([rq.geraet, rq.seq, rq.zeit, rq.src], [q.geraet, q.seq, q.zeit, q.src]);
    final b = BZeile.parse('TZA1|B|PA-0815|D|261128T125310Z|ASÜ LF 42')!;
    expect(b.befehl, PaBefehl.druckAbfragen);
    expect(BZeile(geraet: 'PA-0815', befehl: PaBefehl.rueckzug, zeit: t, src: 'ASÜ').toLine(), 'TZA1|B|PA-0815|R|261128T123000Z|ASÜ');
  });

  test('Fremde und kaputte Zeilen werden nicht gelesen', () {
    expect(PaZeile.parse('TZX1|P|PA-1|1|300|A|Max|261128T123000Z'), isNull); // Lage-Vorsatz
    expect(PaZeile.parse('TZA1|P|PA-1|x|300|A|Max|261128T123000Z'), isNull);
    expect(PaZeile.parse('TZA1|P|PA-1|1|300|?|Max|261128T123000Z'), isNull);
    expect(QZeile.parse('TZA1|Q|PA-1|1'), isNull);
    expect(BZeile.parse('TZA1|B|PA-1|Z|261128T123000Z|x'), isNull);
  });

  test('seq läuft bis 9999 und beginnt dann bei 0', () {
    expect(naechsteSeq(1), 2);
    expect(naechsteSeq(9999), 0);
  });
}
