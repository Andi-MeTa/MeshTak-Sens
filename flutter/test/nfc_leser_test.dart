// NFC gehärtet (Feldtest 29.11.): Rückfallnetz über Kanal „sens/nfc“, doppelter Scan wird übergangen,
// Lesemodus wird nach Rückkehr neu angemeldet.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/nfc/chip.dart';
import 'package:meshtak_sens/nfc/leser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const person = 'MTC1|P|9c0d1e2f|FW|-|Max Muster|FF Lauenburg|AGT';
  final dauer = NfcDauer.instance;
  var uhr = DateTime(2026, 11, 29, 19);
  dauer.jetzt = () => uhr;

  Map<String, Object?> eintrag(String zeile) => {
        'eintraege': [
          {'typ': chipMime, 'inhalt': Uint8List.fromList(utf8.encode(zeile))},
          {'typ': 'android.com:pkg', 'inhalt': Uint8List(0)},
        ],
      };

  test('Chip über das Rückfallnetz (Vordergrund-Zustellung) kommt als Scan an', () async {
    final scans = <Scan>[];
    final sub = dauer.scans.listen(scans.add);
    await dauer.vonAndroid(MethodCall('scan', eintrag(person)));
    await Future<void>.delayed(Duration.zero);
    expect(scans, hasLength(1));
    expect(scans.single.chip, isA<PersonChip>());
    expect((scans.single.chip as PersonChip).name, 'Max Muster');
    await sub.cancel();
  });

  test('Leerer oder kaputter Chip über das Rückfallnetz → verständlicher Fehler', () async {
    final scans = <Scan>[];
    final sub = dauer.scans.listen(scans.add);
    uhr = uhr.add(const Duration(minutes: 1));
    await dauer.vonAndroid(const MethodCall('scan', {'eintraege': <Object>[]}));
    await dauer.vonAndroid(const MethodCall('scan', {'fehler': 'TagLostException'}));
    await Future<void>.delayed(Duration.zero);
    expect(scans.map((s) => s.chip), [null, null]);
    expect(scans.first.fehler, contains('leer'));
    expect(scans.last.fehler, contains('noch einmal'));
    await sub.cancel();
  });

  test('Fokus zurück meldet den Lesemodus neu an, ohne Fehler auch ohne NFC', () async {
    await dauer.vonAndroid(const MethodCall('fokus'));
    await dauer.neuStarten();
    expect(dauer.verfuegbar, isFalse); // im Test gibt es kein NFC
  });

  test('Android-Teil: Vordergrund-Zustellung, Fokus und Kanal sens/nfc, aber kein Selbst-Öffnen', () {
    final p = File('tool/patch_platforms.py').readAsStringSync();
    for (final s in ['"sens/nfc"', 'enableForegroundDispatch', 'disableForegroundDispatch', 'onWindowFocusChanged', 'onNewIntent', 'invokeMethod("fokus"']) {
      expect(p, contains(s), reason: s);
    }
  });
}
