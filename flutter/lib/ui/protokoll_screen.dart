// Funk-Protokoll: was gesendet und empfangen wurde (zum Nachsehen bei Vorführungen und Fehlersuche).
import 'package:flutter/material.dart';

import '../app.dart';
import '../protokoll.dart';
import 'theme.dart';

class ProtokollScreen extends StatelessWidget {
  const ProtokollScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Funk-Protokoll')),
        body: Lesebreite(
          child: ListenableBuilder(
            listenable: Listenable.merge([protokollZeilen, funk]),
            builder: (context, _) {
              final l = protokollZeilen.value;
              return ListView(padding: const EdgeInsets.all(12), children: [
                Text('Gesendet ${funk.gesendet} · empfangen ${funk.empfangen} · offen ${geraet.offeneMeldungen}', style: const TextStyle(color: muted)),
                const SizedBox(height: 8),
                if (l.isEmpty) const Text('Noch nichts.', style: TextStyle(color: ink)),
                for (final z in l)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: SelectableText(z, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: ink)),
                  ),
              ]);
            },
          ),
        ),
      );
}
