// Funk-Protokoll: was gesendet und empfangen wurde (zum Nachsehen bei Vorführungen und Fehlersuche).
// Oben: wie viel über LoRa ging (letzte 10 und 60 Minuten) und die Logdatei mit allen Paketen zum Teilen.
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../app.dart';
import '../protokoll.dart';
import 'hinweis.dart';
import 'theme.dart';

String kb(int b) => b < 1024 ? '$b Byte' : '${(b / 1024).toStringAsFixed(1).replaceAll('.', ',')} kB';

class ProtokollScreen extends StatelessWidget {
  const ProtokollScreen({super.key});

  Future<void> _teilen() async {
    final log = funk.log;
    await log.sichern();
    final dateien = [
      for (final f in [log.dateiAlt, log.datei])
        if (f != null && f.existsSync() && f.lengthSync() > 0) XFile(f.path, mimeType: 'application/x-ndjson'),
    ];
    if (dateien.isEmpty) {
      zeigeHinweis('Die Logdatei ist noch leer.');
      return;
    }
    await SharePlus.instance.share(ShareParams(files: dateien, subject: 'MeshTAK-Sens Funk-Logdatei'));
  }

  Future<void> _leeren(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Logdatei leeren?'),
        content: const Text('Alle aufgezeichneten Pakete werden gelöscht.'),
        actions: [
          AbbrechenKnopf(onPressed: () => Navigator.pop(c, false)),
          OkKnopf(onPressed: () => Navigator.pop(c, true), text: 'Leeren', gefahr: true),
        ],
      ),
    );
    if (ok == true) {
      await funk.log.leeren();
      zeigeHinweis('Logdatei geleert');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Funk-Protokoll')),
        body: Lesebreite(
          child: ListenableBuilder(
            listenable: Listenable.merge([protokollZeilen, funk, funk.log]),
            builder: (context, _) {
              final l = protokollZeilen.value;
              return ListView(padding: const EdgeInsets.all(12), children: [
                const _Luft(),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _teilen,
                      icon: const Icon(Icons.share),
                      label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Logdatei teilen', maxLines: 1)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _leeren(context),
                      icon: const Icon(Icons.delete_outline),
                      label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Leeren', maxLines: 1)),
                    ),
                  ),
                ]),
                const SectionLabel('Meldungen'),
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

/// Wie viel ging über LoRa? Nutzlast = die Nachricht selbst, ohne Kopf des Funkpakets
class _Luft extends StatelessWidget {
  const _Luft();
  @override
  Widget build(BuildContext context) {
    final log = funk.log;
    String zeile(String was, Duration d) {
      final x = log.luft(d);
      return '$was: gesendet ${x.aus} (${kb(x.ausBytes)}), empfangen ${x.ein} (${kb(x.einBytes)})';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: surfaceAlt, borderRadius: BorderRadius.circular(8), border: Border.all(color: line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.cell_tower, color: navy),
          SizedBox(width: 8),
          Text('Über Funk (LoRa)', style: TextStyle(fontWeight: FontWeight.w800, color: navy)),
        ]),
        const SizedBox(height: 6),
        Text(zeile('Letzte 10 min', const Duration(minutes: 10)), style: const TextStyle(color: ink)),
        Text(zeile('Letzte 60 min', const Duration(hours: 1)), style: const TextStyle(color: ink)),
        const SizedBox(height: 6),
        Text(
          log.an
              ? 'Logdatei: ${log.zeilenGesamt} Pakete seit dem Start, ${kb(log.groesse)}. Enthält auch, was nur per Bluetooth '
                  'zwischen Handy und Funkgerät läuft (Feld „funk“: false).'
              : 'Logdatei ist aus (Einstellungen). Die Zählung oben läuft trotzdem.',
          style: const TextStyle(color: muted, fontSize: 13),
        ),
      ]),
    );
  }
}
