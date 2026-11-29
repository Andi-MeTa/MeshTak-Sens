// Nie im offenen Kanal funken (Andi 29.11., docs/atemschutz-funk.md „Offen in Sens“ im MeshTak-Repo):
// ungekoppelt nichts senden und nichts Offenes einrichten, gekoppelt Platz 7 und Einsatzkanal auf Platz 0.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/mesh/funk_schutz.dart';
import 'package:meshtak_sens/mesh/meshtastic.dart';
import 'package:meshtak_sens/mesh/pb.dart';
import 'package:meshtak_sens/nfc/chip.dart';

final k7 = List.generate(32, (i) => i + 1), k0 = List.generate(32, (i) => 200 - i);
final alt = 'MTC1|K|4f2a9c1e|MTAK-PA|${base64.encode(k7)}|ASÜ LF 42|261128T153000Z';
final neu = '$alt|Einsatz42|${base64.encode(k0)}';
const longFast = (idx: 0, name: '', role: 1, psk: [1]);

void main() {
  test('Offene Schlüssel: leer, AQ==, Kurz-Schlüssel, ausgeschrieben, Nullen – eigener 32-Byte-Schlüssel nicht', () {
    expect(schluesselOffen(const []), isTrue);
    expect(schluesselOffen(const [1]), isTrue);
    expect(schluesselOffen(standardSchluessel), isTrue);
    expect(schluesselOffen([...standardSchluessel.take(15), 5]), isTrue);
    expect(schluesselOffen(List.filled(32, 0)), isTrue);
    expect(schluesselOffen(k7), isFalse);
  });

  test('Kopplung mit Einsatzkanal lesen, Rundlauf; alte Zeile ohne Platz 0 geht weiter', () {
    final k = Chip.parse(neu) as KopplungChip;
    expect(k.mitEinsatzkanal, isTrue);
    expect(k.kanal0, 'Einsatz42');
    expect(k.psk0, k0);
    expect(k.zeile, neu);
    final a = Chip.parse(alt) as KopplungChip;
    expect(a.mitEinsatzkanal, isFalse);
    expect(a.zeile, alt);
  });

  test('Offener oder kaputter Platz 0 wird verworfen, Kanal 7 mit offenem Schlüssel gar nicht angenommen', () {
    expect((Chip.parse('$alt|LongFast|AQ==') as KopplungChip).mitEinsatzkanal, isFalse);
    expect((Chip.parse('$alt|LongFast|${base64.encode(standardSchluessel)}') as KopplungChip).mitEinsatzkanal, isFalse);
    expect((Chip.parse('$alt|-|-') as KopplungChip).mitEinsatzkanal, isFalse);
    expect((Chip.parse('$alt|ZWOELFZEICHEN|${base64.encode(k0)}') as KopplungChip).mitEinsatzkanal, isFalse);
    expect(Chip.parse('MTC1|K|4f2a9c1e|MTAK-PA|${base64.encode(standardSchluessel)}|-|-'), isNot(isA<KopplungChip>()));
  });

  test('Ungekoppelt: nicht senden, nichts einrichten – nur offenen MTAK-PA von früher leeren', () {
    var e = einrichtung([longFast], null, null);
    expect(e.senden, isFalse);
    expect(e.kanaele, isEmpty);
    expect(e.hinweise.single, contains('Nicht gekoppelt'));
    e = einrichtung([longFast, (idx: 7, name: 'MTAK-PA', role: 2, psk: const [1])], null, null);
    expect(e.kanaele.single, (idx: 7, settings: const <int>[], role: 0, name: ''));
    // fremder Kanal auf Platz 7 bleibt
    e = einrichtung([(idx: 7, name: 'Wald', role: 2, psk: k0)], null, null);
    expect(e.kanaele, isEmpty);
  });

  test('Gekoppelt mit Einsatzkanal: Platz 7, Platz 0 primär mit genauem Standort, Smart Position', () {
    final pos = [...PB.fVar(1, 900), ...PB.fVar(6, 7), ...PB.fVar(13, 1)]; // gps_mode (13) muss bleiben
    final e = einrichtung([longFast], Chip.parse(neu) as KopplungChip, pos);
    expect(e.senden, isTrue);
    expect(e.platz0Offen, isFalse);
    expect(e.kanaele.map((k) => (k.idx, k.role)), [(7, 2), (0, 1)]);
    final s0 = PB.parse(e.kanaele[1].settings);
    expect(s0.b(2), k0);
    expect(utf8.decode(s0.b(3)!), 'Einsatz42');
    expect(PB.parse(s0.b(7)!).i(1), positionGenau);
    final p = PB.parse(e.position!);
    expect([p.i(1), p.i(2), p.i(10), p.i(11)], [180, 1, 100, 30]);
    expect([p.i(6), p.i(13)], [7, 1]);
    expect(positionIstSmart(e.position), isTrue);
  });

  test('Schon eingerichtet: nichts schreiben; ohne Standort-Einstellung vom Gerät keine halbe Einstellung', () {
    final k = Chip.parse(neu) as KopplungChip;
    final ch = [(idx: 0, name: 'Einsatz42', role: 1, psk: k0), (idx: 7, name: 'MTAK-PA', role: 2, psk: k7)];
    final smart = positionSmart(const []);
    var e = einrichtung(ch, k, smart);
    expect(e.kanaele, isEmpty);
    expect(e.position, isNull);
    e = einrichtung(ch, k, null);
    expect(e.position, isNull);
    expect(e.senden, isTrue);
  });

  test('Gekoppelt ohne Einsatzkanal (ältere MeshTAK): senden auf 7, aber Warnung „Platz 0 offen“', () {
    final e = einrichtung([longFast], Chip.parse(alt) as KopplungChip, const []);
    expect(e.senden, isTrue);
    expect(e.platz0Offen, isTrue);
    expect(e.kanaele.single.idx, 7);
    expect(e.position, isNull);
    expect(e.hinweise.last, contains('Platz 0 ist offen'));
  });

  test('set_channel und set_config landen als AdminMessage beim eigenen Gerät', () {
    final b = toRadioSetChannelRoh(0x1234, 0, kanalEinstellungen('E', k0, standort: true), role: 1);
    final pkt = PB.parse(PB.parse(b).b(1)!);
    final data = PB.parse(pkt.b(4)!);
    expect(data.i(1), 6);
    final ch = PB.parse(PB.parse(data.b(2)!).b(33)!);
    expect([ch.i(1), ch.i(3)], [0, 1]);
    final c = PB.parse(PB.parse(PB.parse(PB.parse(toRadioSetConfig(1, 2, positionSmart(const []))).b(1)!).b(4)!).b(2)!);
    expect(PB.parse(c.b(34)!).has(2), isTrue);
  });
}
