// Sicherheitsprüfung 30.11. (docs/sicherheit-2026-11-30.md): Festlegungen, die nicht still verloren gehen dürfen.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Keine Android-Sicherung der App-Daten (Kopplung mit Schlüsseln bleibt auf dem Handy)', () {
    final p = File('tool/patch_platforms.py').readAsStringSync();
    for (final s in ['android:allowBackup="false"', 'android:fullBackupContent="false"', '@xml/sens_keine_sicherung', '<cloud-backup>', '<device-transfer>', '<exclude domain="sharedpref" />']) {
      expect(p, contains(s), reason: s);
    }
  });

  test('Bau: GitHub-Schlüssel bleibt nicht im Ordner, Flutter-Version fest', () {
    final w = File('../.github/workflows/flutter.yml').readAsStringSync();
    expect(w, contains('persist-credentials: false'));
    expect(w, contains('flutter-version: 3.50.1'));
  });

  test('Kein Kanal-Link mit Schlüssel im Code (meshtastic.org/e/…)', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      expect(f.readAsStringSync().contains('meshtastic.org/e/'), isFalse, reason: f.path);
    }
  });
}
