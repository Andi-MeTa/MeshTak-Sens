// Globale Objekte der App und Einstellungen (gespeichert auf dem Gerät).
import 'dart:async';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mesh/funk.dart';
import 'nfc/chip.dart';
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
  funk.kopplungGeaendert = geraet.neuGekoppelt;
  funk.hinweise.listen(zeigeHinweis);
  funk.alarm = signal.funkGetrennt;
  funk.merken = (id) => id == null ? sp.remove('funkgeraet') : sp.setString('funkgeraet', id);
  funk.log.an = sp.getBool('funklog') ?? true;
  // Kopplung mit der Überwachung (Name + Schlüssel für Kanal 7) – nur auf diesem Handy, im privaten App-Speicher
  final k = Chip.parse(sp.getString('kopplung') ?? '');
  if (k is KopplungChip) funk.kopplung = k;
  funk.kopplungMerken = (k) => k == null ? sp.remove('kopplung') : sp.setString('kopplung', k.zeile);
  try {
    await funk.log.oeffnen(await getApplicationDocumentsDirectory());
  } catch (_) {}
  // zuletzt benutztes Funkgerät still wieder verbinden (im Hintergrund, blockiert den Start nicht)
  final fg = sp.getString('funkgeraet');
  if (fg != null) unawaited(funk.zuletztVerbinden(fg));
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
  await sp.setBool('funklog', funk.log.an);
}

void appBeenden() => _takt?.cancel();
