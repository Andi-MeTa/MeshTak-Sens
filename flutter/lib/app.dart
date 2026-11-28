// Globale Objekte der App und Einstellungen (gespeichert auf dem Gerät).
import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'mesh/funk.dart';
import 'pa/atmung.dart';
import 'pa/flasche.dart';
import 'pa/geraet.dart';
import 'pa/signal_android.dart';
import 'ui/hinweis.dart';

final funk = Funk();
final signal = AndroidSignal();
final geraet = PaGeraet(sender: funk, signal: signal);
Timer? _takt;

Future<void> appStarten() async {
  final sp = await SharedPreferences.getInstance();
  geraet.geraet = sp.getString('geraet') ?? 'SIM-${DateTime.now().millisecondsSinceEpoch.remainder(10000).toString().padLeft(4, '0')}';
  geraet.flasche = Flasche.parse(sp.getString('flasche') ?? '') ?? Flasche.standard;
  geraet.druck = geraet.flasche.bar.toDouble();
  geraet.zeitraffer = sp.getInt('zeitraffer') ?? zeitrafferStandard;
  geraet.belastung = Belastung.values.where((b) => b.name == sp.getString('belastung')).firstOrNull ?? Belastung.mittel;
  geraet.modell = sp.getString('modell') ?? '';
  signal.ton = sp.getBool('ton') ?? true;
  await sp.setString('geraet', geraet.geraet);
  funk.zeilen.listen(geraet.empfangen);
  funk.hinweise.listen(zeigeHinweis);
  _takt = Timer.periodic(const Duration(seconds: 1), (_) => geraet.tick());
}

Future<void> einstellungenSpeichern() async {
  final sp = await SharedPreferences.getInstance();
  await sp.setString('geraet', geraet.geraet);
  await sp.setString('flasche', geraet.flasche.code);
  await sp.setInt('zeitraffer', geraet.zeitraffer);
  await sp.setString('belastung', geraet.belastung.name);
  await sp.setString('modell', geraet.modell);
  await sp.setBool('ton', signal.ton);
}

void appBeenden() => _takt?.cancel();
