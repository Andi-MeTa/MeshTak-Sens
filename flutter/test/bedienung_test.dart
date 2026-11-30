// Bedienung: Manometer drehen (6 Grad = 1 bar, im Uhrzeigersinn mehr), Hauptbildschirm zeigt Zustände und Warnungen.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/app.dart';
import 'package:meshtak_sens/ui/manometer.dart';
import 'package:meshtak_sens/ui/rueckzug_alarm.dart';
import 'package:meshtak_sens/ui/start_screen.dart';
import 'package:meshtak_sens/ui/theme.dart';

void main() {
  testWidgets('Manometer: eine Vierteldrehung im Uhrzeigersinn = 15 bar mehr, zurück = weniger', (t) async {
    var bar = 200;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            height: 300,
            child: StatefulBuilder(builder: (c, set) => Manometer(bar: bar, onDruck: (b) => set(() => bar = b))),
          ),
        ),
      ),
    ));
    final m = t.getCenter(find.byType(Manometer));
    Offset auf(double grad) => m + Offset(cos(grad * pi / 180), sin(grad * pi / 180)) * 130;
    final g = await t.startGesture(auf(0));
    for (var w = 3.0; w <= 90; w += 3) {
      await g.moveTo(auf(w));
      await t.pump();
    }
    expect(bar, 215);
    for (var w = 87.0; w >= -30; w -= 3) {
      await g.moveTo(auf(w));
      await t.pump();
    }
    await g.up();
    expect(bar, 195);
  });

  testWidgets('Hauptbildschirm: Anmelden, Funk, Restdruck-Warnung mit Text', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: const StartScreen()));
    expect(find.text('Anmelden'), findsOneWidget);
    expect(find.text('Verbinden'), findsOneWidget);
    expect(find.text('RESTDRUCK – RÜCKZUG'), findsNothing);
    geraet.setzeDruck(50);
    await t.pump();
    expect(find.text('RESTDRUCK – RÜCKZUG'), findsOneWidget);
    geraet.fuellen();
    await t.pump();
    expect(find.text('RESTDRUCK – RÜCKZUG'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Hauptbildschirm: Atemschutzgerät mit Kennung, Modell und Flasche groß neben dem Träger', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    geraet.geraet = 'PA1';
    geraet.modell = 'PSS 7000';
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: const StartScreen()));
    expect(find.text('ATEMSCHUTZGERÄT'), findsOneWidget);
    expect(find.text('PA1'), findsOneWidget);
    expect(find.textContaining('PSS 7000'), findsOneWidget);
    // gleich groß wie die Träger-Kachel, in derselben Zeile
    final traeger = t.getRect(find.ancestor(of: find.text('TRÄGER'), matching: find.byType(Material)).first);
    final pa = t.getRect(find.ancestor(of: find.text('ATEMSCHUTZGERÄT'), matching: find.byType(Material)).first);
    expect(pa.top, traeger.top);
    expect(pa.height, traeger.height);
    expect((pa.width - traeger.width).abs() < 1, isTrue);
    expect(t.takeException(), isNull);
    geraet.modell = '';
  });

  testWidgets('Rückzug befohlen: Vollbild über jedem Bildschirm, weg erst mit „Verstanden“', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), builder: (c, child) => RueckzugAlarm(child: child!), home: const StartScreen()));
    expect(find.byType(RueckzugVollbild), findsNothing);
    geraet.anmelden('Max');
    // Platz 0 in Runde k (sonst kam das per K), dann Rückzug-Befehl an Platz 0
    geraet
      ..runde = 'k'
      ..platz = 0;
    geraet.empfangen('BkAR1');
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(RueckzugVollbild), findsOneWidget);
    expect(find.text('RÜCKZUG'), findsOneWidget);
    await t.tap(find.text('Verstanden').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(RueckzugVollbild), findsNothing);
    geraet.abmelden();
    expect(t.takeException(), isNull);
  });
}
