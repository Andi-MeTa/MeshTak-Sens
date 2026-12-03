// Symbole (Icons) kommen aus der mitgelieferten Material-Schrift. Fehlt „uses-material-design: true“ in pubspec.yaml,
// packt Flutter die Schrift nicht in die APK – Android zeigt dann statt Symbolen fremde (z. B. chinesische) Zeichen.
// So war es in der ersten Sens-APK (28.11.2026).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/ui/symbole.dart';

void main() {
  test('pubspec.yaml bringt die Symbol-Schrift mit', () {
    final p = File('pubspec.yaml').readAsLinesSync();
    final i = p.indexWhere((l) => l.trimRight() == 'flutter:');
    expect(i, greaterThanOrEqualTo(0), reason: 'Abschnitt „flutter:“ fehlt in pubspec.yaml');
    final abschnitt = p.skip(i + 1).takeWhile((l) => l.isEmpty || l.startsWith(' ')).map((l) => l.trim());
    expect(abschnitt, contains('uses-material-design: true'));
  });

  test('Eigene IconData nur in ui/symbole.dart – deren Schrift liegt bei', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      if (f.path.replaceAll('\\', '/').endsWith('ui/symbole.dart')) continue;
      final s = f.readAsStringSync();
      expect(RegExp(r'IconData\(').hasMatch(s), isFalse, reason: '${f.path}: eigene IconData – bitte in ui/symbole.dart');
    }
    final pub = File('pubspec.yaml').readAsStringSync();
    expect(pub, contains('family: MeshTakSymbole'));
    expect(pub, contains('asset: assets/fonts/meshtak_symbole.ttf'));
    final ttf = File('assets/fonts/meshtak_symbole.ttf');
    expect(ttf.existsSync(), isTrue);
    expect(ttf.lengthSync(), greaterThan(200));
  });

  // Andi 03.12.: Atemschutz zeigt schweren Atemschutz (Flasche + Vollmaske) wie in MeshTAK, nicht die FFP-Maske.
  test('Atemschutz-Symbol aus der eigenen Schrift, nirgends Icons.masks', () {
    expect(Symbole.atemschutz.fontFamily, 'MeshTakSymbole');
    expect(Symbole.atemschutz.codePoint, 0xE000);
    final treffer = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (f.path.endsWith('.dart') && f.readAsStringSync().contains('Icons.masks')) treffer.add(f.path);
    }
    expect(treffer, isEmpty, reason: 'Statt Icons.masks bitte Symbole.atemschutz nehmen');
  });

  testWidgets('Atemschutz-Symbol lässt sich zeichnen', (t) async {
    await t.pumpWidget(const MaterialApp(home: Center(child: Icon(Symbole.atemschutz, color: Color(0xFF14213D)))));
    expect(find.byIcon(Symbole.atemschutz), findsOneWidget);
  });
}
