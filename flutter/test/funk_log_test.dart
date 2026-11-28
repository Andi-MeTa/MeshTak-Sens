// Funk-Logdatei: jedes Paket zwischen Handy und Funkgerät als JSON-Zeile, mit Größe und ob es über LoRa ging.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/mesh/funk_log.dart';
import 'package:meshtak_sens/mesh/meshtastic.dart';
import 'package:meshtak_sens/mesh/pb.dart';

const ich = 0x11223344, fremd = 0xA1B2C3D4;

void main() {
  test('Text auf Kanal 7 geht über Funk, mit Nutzlast und Text', () {
    const z = 'TZA1|P|PA-0815|1|300|A|Max|261128T120000Z';
    final e = beschreibeAus(toRadioText(z, channel: 7), myNode: ich);
    expect(e['r'], 'aus');
    expect(e['art'], 'text');
    expect(e['funk'], true);
    expect(e['kanal'], 7);
    expect(e['nutzlast'], z.length);
    expect(e['text'], z);
    expect(e['bytes'], greaterThan(z.length));
  });

  test('Kanal einrichten, Einstellungen anfragen und Bluetooth-Lebenszeichen gehen nicht über Funk', () {
    expect(beschreibeAus(toRadioSetChannel(ich, 7, 'MTAK-PA', [1]), myNode: ich), containsPair('funk', false));
    expect(beschreibeAus(toRadioSetChannel(ich, 7, 'MTAK-PA', [1]), myNode: ich)['art'], 'admin');
    expect(beschreibeAus(toRadioWantConfig()), {'r': 'aus', 'bytes': isA<int>(), 'art': 'einstellungen_anfragen', 'funk': false});
    expect(beschreibeAus(toRadioHeartbeat())['art'], 'bluetooth_lebenszeichen');
  });

  test('Empfangen: Paket eines anderen Knotens kam über Funk, Auskunft des eigenen Geräts nicht', () {
    final data = [...PB.fVar(1, 1), ...PB.fBytes(2, utf8.encode('TZA1|Q|PA-0815|1|261128T120001Z|ASÜ'))];
    final pkt = [...PB.fFix32(1, fremd), ...PB.fFix32(2, broadcast), ...PB.fVar(3, 7), ...PB.fBytes(4, data), ...PB.fVar(9, 2), ...PB.fVar(15, 3)];
    final e = beschreibeEin([...PB.fVar(1, 5), ...PB.fBytes(2, pkt)], myNode: ich);
    expect(e['art'], 'text');
    expect(e['funk'], true);
    expect(e['von'], hexId(fremd));
    expect(e['sprung'], 1);
    final knoten = beschreibeEin([...PB.fVar(1, 6), ...PB.fBytes(4, PB.fVar(1, fremd))], myNode: ich);
    expect(knoten['art'], 'knoten');
    expect(knoten['funk'], false);
    final verschl = beschreibeEin([...PB.fBytes(2, [...PB.fFix32(1, fremd), ...PB.fVar(3, 2), ...PB.fBytes(5, List.filled(20, 7))])], myNode: ich);
    expect(verschl['art'], 'verschluesselt');
    expect(verschl['nutzlast'], 20);
    expect(beschreibeEin([0xFF, 0xFF])['art'], 'nicht_lesbar');
  });

  test('Datei: JSON-Zeilen, Zusammenfassung über Funk, aus = keine Zeilen, leeren', () async {
    var jetzt = DateTime.utc(2026, 11, 28, 12);
    final log = FunkLog(uhr: () => jetzt);
    final dir = await Directory.systemTemp.createTemp('funklog');
    addTearDown(() => dir.delete(recursive: true));
    await log.oeffnen(dir);
    log.ausgehend(toRadioText('TZA1|P|A|1|300|L|M|261128T120000Z', channel: 7), myNode: ich);
    log.ausgehend(toRadioHeartbeat(), myNode: ich);
    jetzt = jetzt.add(const Duration(minutes: 20));
    log.ausgehend(toRadioText('hallo', channel: 7), myNode: ich);
    await log.sichern();
    final zeilen = await log.datei!.readAsLines();
    expect(zeilen, hasLength(3));
    final erste = jsonDecode(zeilen.first) as Map<String, dynamic>;
    expect(erste['t'], '2026-11-28T12:00:00.000Z');
    expect(erste['art'], 'text');
    expect(log.luft(const Duration(minutes: 10)).aus, 1);
    expect(log.luft(const Duration(minutes: 10)).ausBytes, 5);
    expect(log.luft(const Duration(hours: 1)).aus, 2);
    log.an = false;
    log.ausgehend(toRadioText('still', channel: 7), myNode: ich);
    await log.sichern();
    expect(await log.datei!.readAsLines(), hasLength(3));
    expect(log.luft(const Duration(minutes: 10)).aus, 2); // Zählung läuft weiter
    await log.leeren();
    expect(log.luft(const Duration(hours: 1)).aus, 0);
    expect(await log.datei!.length(), 0);
  });
}
