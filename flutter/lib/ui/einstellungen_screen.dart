// Einstellungen: Gerätenummer, Flasche, Zeitraffer, Warntöne.
import 'package:flutter/material.dart';

import '../app.dart';
import '../pa/atmung.dart';
import '../pa/flasche.dart';
import '../pa/format.dart';
import 'theme.dart';

class EinstellungenScreen extends StatefulWidget {
  const EinstellungenScreen({super.key});
  @override
  State<EinstellungenScreen> createState() => _EinstellungenScreenState();
}

class _EinstellungenScreenState extends State<EinstellungenScreen> {
  late final _nr = TextEditingController(text: geraet.geraet);

  @override
  void dispose() {
    _nr.dispose();
    super.dispose();
  }

  void _aendern(VoidCallback f) {
    setState(f);
    einstellungenSpeichern();
  }

  @override
  Widget build(BuildContext context) {
    final g = geraet;
    final flaschen = {...Flasche.liste, g.flasche}.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: Lesebreite(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const SectionLabel('Gerät'),
          TextField(
            controller: _nr,
            enabled: !g.angemeldet,
            decoration: InputDecoration(
              labelText: 'Gerätenummer',
              helperText: g.angemeldet ? 'Ändern geht erst nach dem Abmelden.' : 'Wie auf dem Geräte-Chip, z. B. PA-0815. Am einfachsten: Geräte-Chip scannen.',
            ),
            onChanged: (v) {
              final n = geraeteNr(v);
              if (n.isNotEmpty) _aendern(() => g.geraet = n);
            },
          ),
          if (g.modell.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Modell: ${g.modell}', style: const TextStyle(color: ink))),
          const SectionLabel('Flasche'),
          DropdownButtonFormField<Flasche>(
            initialValue: g.flasche,
            items: [for (final f in flaschen) DropdownMenuItem(value: f, child: Text('${f.text} (${f.luft.round()} l Luft)'))],
            onChanged: g.angemeldet ? null : (f) => _aendern(() => g.setzeFlasche(f!)),
          ),
          const SectionLabel('Zeitraffer'),
          SegmentedButton<int>(
            segments: [for (final z in zeitrafferStufen) ButtonSegment(value: z, label: Text(z == 1 ? 'Echt' : '$z×'))],
            selected: {g.zeitraffer},
            onSelectionChanged: (s) => _aendern(() => g.zeitraffer = s.first),
          ),
          const SizedBox(height: 6),
          Text(
            'Mit ${g.zeitraffer == 1 ? 'Echtzeit' : '${g.zeitraffer}× Zeitraffer'} hält eine volle Flasche bei mittlerer Belastung '
            'rund ${((sekundenBis(g.flasche.bar.toDouble(), restdruck, g.flasche, Belastung.mittel, g.zeitraffer) ?? 0) / 60).round()} Minuten bis zur Restdruckwarnung.',
            style: const TextStyle(color: muted),
          ),
          const SectionLabel('Töne'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Warntöne'),
            subtitle: const Text('Restdruck, Verbindung verloren, Funkgerät getrennt. Für leise Vorführungen ausschalten. Ein befohlener Rückzug piept immer.'),
            value: signal.ton,
            onChanged: (v) => _aendern(() => signal.ton = v),
          ),
          const SectionLabel('Funk'),
          Text(
              funk.gekoppelt
                  ? 'Kanal 7 „${funk.kanalName}“, verschlüsselt mit dem Schlüssel ${funk.kopplung!.id} der Überwachung ${funk.kopplung!.src}. '
                      '${funk.kopplung!.mitEinsatzkanal ? 'Platz 0: Einsatzkanal „${funk.kopplung!.kanal0}“, Standort genau, spätestens alle 3 Minuten oder ab 100 m. ' : 'Platz 0 bleibt, wie er ist. '}'
                  : 'Nicht gekoppelt: Sens funkt nicht. Nie über einen offenen Kanal – erst mit der Atemschutzüberwachung koppeln. ',
              style: const TextStyle(color: ink)),
          const SizedBox(height: 6),
          Text('Format TZA2, so kurz wie möglich: Je Takt (jetzt ${geraet.takt.inSeconds} s, gibt die Überwachung vor) geht nur der Druck raus, z. B. „D296“ – '
              'ohne Träger nur jeden 4. Takt. Die Überwachung antwortet allen Geräten mit einer gemeinsamen Bake. '
              'Bestätigt werden nur Anmeldung, Abmeldung, Rückzug (55 bar) und Notsignal; Rückzug und Notsignal gehen mit Vorrang. '
              'Hört Sens die Überwachung ${geraet.verlorenNach.inSeconds} Sekunden nicht, piept es „Verbindung verloren“.',
              style: const TextStyle(color: ink)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Funk-Logdatei schreiben'),
            subtitle: const Text('Jedes Paket zwischen Handy und Funkgerät mit Zeit und Größe. Teilen im Funk-Protokoll.'),
            value: funk.log.an,
            onChanged: (v) => _aendern(() => funk.log.an = v),
          ),
        ]),
      ),
    );
  }
}
