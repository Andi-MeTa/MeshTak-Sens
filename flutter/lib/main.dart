// MeshTAK-Sens – simuliert einen Pressluftatmer und meldet Druck und Rückzug über Meshtastic (Kanal 7)
// an die Atemschutzüberwachung in MeshTAK.
import 'package:flutter/material.dart';

import 'app.dart';
import 'ui/rueckzug_alarm.dart';
import 'ui/start_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appStarten();
  runApp(const SensApp());
}

class SensApp extends StatelessWidget {
  const SensApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'MeshTAK-Sens',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // Systemleiste des Handys verdeckt nichts
        // Rückzug-Alarm liegt über jedem Bildschirm
        builder: (context, child) => SafeArea(top: false, child: RueckzugAlarm(child: child ?? const SizedBox())),
        home: const StartScreen(),
      );
}
