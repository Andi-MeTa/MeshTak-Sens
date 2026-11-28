// Symbole (Icons) kommen aus der mitgelieferten Material-Schrift. Fehlt „uses-material-design: true“ in pubspec.yaml,
// packt Flutter die Schrift nicht in die APK – Android zeigt dann statt Symbolen fremde (z. B. chinesische) Zeichen.
// So war es in der ersten Sens-APK (28.11.2026).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pubspec.yaml bringt die Symbol-Schrift mit', () {
    final p = File('pubspec.yaml').readAsLinesSync();
    final i = p.indexWhere((l) => l.trimRight() == 'flutter:');
    expect(i, greaterThanOrEqualTo(0), reason: 'Abschnitt „flutter:“ fehlt in pubspec.yaml');
    final abschnitt = p.skip(i + 1).takeWhile((l) => l.isEmpty || l.startsWith(' ')).map((l) => l.trim());
    expect(abschnitt, contains('uses-material-design: true'));
  });

  test('Nur Symbole aus der Material-Schrift (keine eigenen Codepunkte)', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final s = f.readAsStringSync();
      expect(RegExp(r'IconData\(').hasMatch(s), isFalse, reason: '${f.path}: eigene IconData – Schrift wird evtl. nicht mitgeliefert');
    }
  });
}
