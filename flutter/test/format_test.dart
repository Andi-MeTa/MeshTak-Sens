// Funkformat TZA2 (Kanal 7, Port 256): bauen → lesen → gleich, Beispiele aus docs/atemschutz-funk.md (MeshTak).
import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/mesh/meshtastic.dart';
import 'package:meshtak_sens/mesh/pb.dart';
import 'package:meshtak_sens/pa/format.dart';

void main() {
  test('Zeit für NFC-Chips: tzTimeS mit Sekunden, liest auch Kurzform und Unix-Sekunden', () {
    final t = DateTime.utc(2026, 11, 28, 12, 30);
    expect(tzTimeS(t), '261128T123000Z');
    expect(parseZeit('261128T123015Z'), DateTime.utc(2026, 11, 28, 12, 30, 15));
    expect(parseZeit('261128T1230Z'), DateTime.utc(2026, 11, 28, 12, 30));
    expect(parseZeit('${t.millisecondsSinceEpoch ~/ 1000}'), t);
    expect(parseZeit('261328T123000Z'), isNull);
  });

  test('Takt: D = höre die Bake, d = nicht, Druck 0–999 ohne führende Nullen', () {
    expect(taktZeile(300, hoert: true), 'D300');
    expect(taktZeile(281, hoert: false), 'd281');
    expect(taktZeile(55, hoert: true), 'D55');
    expect(taktZeile(-3, hoert: true), 'D0');
    expect(taktZeile(1200, hoert: true), 'D999');
  });

  test('Anmelden A: Beispiel aus der MeshTak-Doku, bauen und lesen', () {
    const z = EreignisZeile(PaEreignis.anmeldung, 3, 300, nr: 'PA-0815', pid: '9c0d1e2f', name: 'Max Muster', flasche: '1x6.8/300');
    expect(z.toLine(), 'A3300|PA-0815|9c0d1e2f|Max Muster|1x6.8/300');
    final r = EreignisZeile.parse(z.toLine())!;
    expect([r.ereignis, r.s, r.druck, r.nr, r.pid, r.name, r.flasche], [PaEreignis.anmeldung, 3, 300, 'PA-0815', '9c0d1e2f', 'Max Muster', '1x6.8/300']);
  });

  test('A ohne Person: pid, name und Flasche „-“; Name mit | wird sauber, lange Namen passen auf Funk', () {
    expect(const EreignisZeile(PaEreignis.anmeldung, 1, 300, nr: 'SIM-0001').toLine(), 'A1300|SIM-0001|-|-|-');
    final l = const EreignisZeile(PaEreignis.anmeldung, 2, 300, nr: 'PA 1|x', name: 'Anna|Lena Müller-Lüdenscheidt-Großkopf').toLine();
    expect(l.split('|').length, 5);
    expect(l, startsWith('A2300|PA1x|-|Anna/Lena'));
  });

  test('Ereignisse R, X, N: nur Folgezeichen und Druck', () {
    expect(const EreignisZeile(PaEreignis.rueckzug, 4, 55).toLine(), 'R455');
    expect(const EreignisZeile(PaEreignis.abmeldung, 0, 180).toLine(), 'X0180');
    expect(const EreignisZeile(PaEreignis.notsignal, 9, 120).toLine(), 'N9120');
    expect(EreignisZeile.parse('R455')!.s, 4);
    expect(PaEreignis.rueckzug.vorrang && PaEreignis.notsignal.vorrang, isTrue);
    expect(PaEreignis.anmeldung.vorrang || PaEreignis.abmeldung.vorrang, isFalse);
    expect(naechsteFolge(9), 0);
  });

  test('Maske der Sammelbake: Plätze 0–2 = H, Plätze 0 und 6 = BB, hinten weggelassen = niemand', () {
    expect(maskeAus({0, 1, 2}), 'H');
    expect(maskeAus({0, 6}), 'BB');
    expect(maskeAus({}), '');
    expect(maskePlaetze('H'), {0, 1, 2});
    expect(maskePlaetze('BB'), {0, 6});
    expect(maskePlaetze('AB'), {6});
    expect(maskePlaetze(maskeAus({63, 5, 17})), {63, 5, 17});
    expect(maskePlaetze('A!'), isNull);
  });

  test('Überwachung → Gerät: Beispiele H, K, Q, B aus der MeshTak-Doku', () {
    final h = UeZeile.parse('H3kH') as Bake;
    expect([h.takt, h.runde, h.plaetze, h.dauer], [3, 'k', {0, 1, 2}, const Duration(seconds: 30)]);
    expect((UeZeile.parse('H6k') as Bake).plaetze, isEmpty);
    final k = UeZeile.parse('KkA3|PA-0815') as Angemeldet;
    expect([k.runde, k.platz, k.s, k.nr], ['k', 0, 3, 'PA-0815']);
    final q = UeZeile.parse('QkA4') as Erhalten;
    expect([q.runde, q.platz, q.s], ['k', 0, 4]);
    final b = UeZeile.parse('BkAR1') as Befehl;
    expect([b.runde, b.platz, b.befehl, b.n], ['k', 0, PaBefehl.rueckzug, 1]);
    expect((UeZeile.parse('Bk_D0') as Befehl).platz, 63);
    for (final z in [h, k, q, b]) {
      expect(UeZeile.parse(z.toLine())!.toLine(), z.toLine());
    }
  });

  test('Kaputte oder fremde Zeilen werden nicht gelesen', () {
    for (final s in ['', 'D300', 'A3300|PA-1', 'H0kH', 'HxkH', 'H3', 'KkA3', 'KkA3|', 'QkA', 'BkAZ1', 'TZA1|Q|PA-1|1|261128T123000Z|x', 'TZX1|P|…']) {
      expect(UeZeile.parse(s), isNull, reason: s);
    }
    expect(EreignisZeile.parse('D300'), isNull);
    expect(EreignisZeile.parse('A3300'), isNull); // A braucht die Gerätenummer
    expect(EreignisZeile.parse('R45555'), isNull);
  });

  test('Paket: Port 256 an alle auf Kanal 7, ohne Hop-Limit; Vorrang mit Hop-Limit, want_ack und Priorität ALERT', () {
    MeshPacketTeile teile(List<int> b) {
      final mp = PB.parse(PB.parse(b).b(1)!);
      final d = PB.parse(mp.b(4)!);
      return (port: d.i(1)!, kanal: mp.i(3), hop: mp.i(9), ack: mp.i(10), prio: mp.i(11), to: mp.i(2)!);
    }

    final normal = teile(toRadioDaten('D296'.codeUnits, port: tza2Port, channel: 7));
    expect(normal, (port: 256, kanal: 7, hop: null, ack: null, prio: null, to: broadcast));
    final not = teile(toRadioDaten('N1120'.codeUnits, port: tza2Port, channel: 7, vorrang: true));
    expect(not, (port: 256, kanal: 7, hop: 3, ack: 1, prio: 110, to: broadcast)); // ohne LoRa-Einstellung: 3
    expect(teile(toRadioDaten([1], port: tza2Port, channel: 7, vorrang: true, hopLimit: 5)).hop, 5);
    expect(teile(toRadioDaten([1], port: tza2Port, channel: 7, vorrang: true, hopLimit: 9)).hop, 7);
    expect(teile(toRadioDaten([1], port: tza2Port, channel: 7, hopLimit: 5)).hop, isNull); // Takt: nie weiterleiten
  });

  test('Empfang: Port 256 wird als Datenpaket gelesen, nicht als Text', () {
    final pkt = [...PB.fFix32(1, 0x1234), ...PB.fFix32(2, broadcast), ...PB.fVar(3, 7), ...PB.fBytes(4, [...PB.fVar(1, 256), ...PB.fBytes(2, 'H3kH'.codeUnits)])];
    final ev = parseFromRadio(PB.fBytes(2, pkt), {});
    expect(ev.text, isNull);
    expect(ev.daten, (from: 0x1234, channel: 7, port: 256, text: 'H3kH'));
  });
}

typedef MeshPacketTeile = ({int port, int? kanal, int? hop, int? ack, int? prio, int to});
