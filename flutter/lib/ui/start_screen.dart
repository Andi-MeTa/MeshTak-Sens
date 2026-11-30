// Hauptbildschirm: Zustände, Warnungen, Manometer zum Drehen, Atmen an/aus, Belastung.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app.dart';
import '../nfc/anwenden.dart';
import '../nfc/leser.dart';
import '../pa/atmung.dart';
import 'anmelden_sheet.dart';
import 'einstellungen_screen.dart';
import 'hinweis.dart';
import 'koppeln_sheet.dart';
import 'manometer.dart';
import 'protokoll_screen.dart';
import 'status_kopf.dart';
import 'theme.dart';
import 'verbinden_sheet.dart';

class StartScreen extends StatefulWidget {
  const StartScreen({super.key});
  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  StreamSubscription<Scan>? _nfc;

  @override
  void initState() {
    super.initState();
    geraet.addListener(_wach);
    // Chips immer lesen, solange Sens offen ist – nicht erst im Fenster „Anmelden“
    _nfc = NfcDauer.instance.scans.listen(_chip);
    NfcDauer.instance.starten();
  }

  @override
  void dispose() {
    geraet.removeListener(_wach);
    _nfc?.cancel();
    super.dispose();
  }

  void _chip(Scan s) {
    if (anmeldenOffen || koppelnOffen || !mounted) return;
    final e = chipAnwenden(s, geraet);
    if (e.geraetGeaendert) einstellungenSpeichern();
    zeigeHinweis(e.text, dauer: Duration(seconds: e.fehler ? 8 : 5));
  }

  // Bildschirm bleibt an, solange jemand angemeldet ist (wie ein Gerät im Einsatz)
  bool? _an;
  void _wach() {
    final an = geraet.angemeldet;
    if (an == _an) return;
    _an = an;
    WakelockPlus.toggle(enable: an).catchError((_) {});
  }

  void _person() {
    if (geraet.angemeldet) {
      _abmelden();
    } else {
      zeigeAnmelden(context);
    }
  }

  /// Notsignal wie ein Bewegungslosmelder: geht mit Vorrang an die Überwachung, bis sie bestätigt
  Future<void> _notsignal() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Notsignal senden?'),
        content: const Text('Die Überwachung bekommt sofort ein Notsignal mit dem aktuellen Druck. Sens wiederholt es, bis sie es bestätigt.'),
        actions: [
          AbbrechenKnopf(onPressed: () => Navigator.pop(c, false)),
          OkKnopf(onPressed: () => Navigator.pop(c, true), text: 'Senden', gefahr: true),
        ],
      ),
    );
    if (ok == true) geraet.notsignalAusloesen();
  }

  Future<void> _abmelden() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Gerät ablegen?'),
        content: Text('${geraet.person} wird abgemeldet. Die Überwachung bekommt die Abmeldung mit dem Enddruck ${geraet.bar} bar.'),
        actions: [
          AbbrechenKnopf(onPressed: () => Navigator.pop(c, false)),
          OkKnopf(onPressed: () => Navigator.pop(c, true), text: 'Abmelden'),
        ],
      ),
    );
    if (ok == true) {
      geraet.abmelden();
      zeigeHinweis('Abgemeldet');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('MeshTAK-Sens'),
          actions: [
            IconButton(tooltip: 'Funk-Protokoll', icon: const Icon(Icons.receipt_long), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtokollScreen()))),
            IconButton(tooltip: 'Einstellungen', icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EinstellungenScreen()))),
          ],
        ),
        body: Column(children: [
          const HinweisStreifen(),
          Expanded(
            child: Lesebreite(
              child: ListenableBuilder(
                listenable: Listenable.merge([geraet, funk]),
                builder: (context, _) => ListView(padding: const EdgeInsets.all(12), children: [
                  Zustaende(
                    onPerson: _person,
                    onFunk: () => zeigeVerbinden(context),
                    onGeraet: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EinstellungenScreen())),
                  ),
                  const SizedBox(height: 8),
                  _Kopplung(),
                  const SizedBox(height: 10),
                  const Warnungen(),
                  SizedBox(height: 330, child: Manometer(bar: geraet.bar, onDruck: geraet.setzeDruck)),
                  const SizedBox(height: 4),
                  _Feinstellen(),
                  const SizedBox(height: 12),
                  _Atmen(),
                  const SectionLabel('Belastung'),
                  SegmentedButton<Belastung>(
                    segments: [for (final b in Belastung.values) ButtonSegment(value: b, label: Text(b.text))],
                    selected: {geraet.belastung},
                    onSelectionChanged: (s) {
                      geraet.belastung = s.first;
                      geraet.atmen(geraet.atmet); // Zeitpunkt neu setzen
                      einstellungenSpeichern();
                    },
                  ),
                  const SizedBox(height: 8),
                  _Restzeit(),
                  if (geraet.angemeldet && !geraet.notsignal) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _notsignal,
                      style: OutlinedButton.styleFrom(foregroundColor: red, side: const BorderSide(color: red, width: 2), minimumSize: const Size(48, 48)),
                      icon: const Icon(Icons.sos, color: red),
                      label: const Text('Notsignal senden', style: TextStyle(color: red)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ]),
      );
}

/// Kopplung mit der Atemschutzüberwachung: Knopf, solange nicht gekoppelt (dann funkt Sens nicht); danach eine Zeile mit Schloss
class _Kopplung extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final k = funk.kopplung;
    if (k == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          onPressed: () => zeigeKoppeln(context),
          icon: const Icon(Icons.link),
          label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Mit Atemschutzüberwachung koppeln', maxLines: 1)),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('Nicht gekoppelt: Sens funkt nicht. Erst koppeln.', textAlign: TextAlign.center, style: TextStyle(color: muted)),
        ),
      ]);
    }
    return InkWell(
      onTap: () => zeigeKoppeln(context),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(children: [
          Icon(funk.platz0Offen ? Icons.warning_amber : Icons.lock, color: funk.platz0Offen ? orange : green, size: 20),
          const SizedBox(width: 8),
          Expanded(
              child: Text(
                  'Gekoppelt mit ${k.src.isEmpty ? 'Überwachung' : k.src} – Kanal 7 verschlüsselt'
                  '${funk.platz0Offen ? '. Achtung: Platz 0 offen, Standort geht offen raus' : ''}',
                  style: const TextStyle(color: ink))),
          const Icon(Icons.chevron_right, color: muted),
        ]),
      ),
    );
  }
}

class _Feinstellen extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Row(children: [
        _Schritt(text: '−10', hilfe: '10 bar weniger', onTap: () => geraet.setzeDruck(geraet.bar - 10)),
        _Schritt(text: '−1', hilfe: '1 bar weniger', onTap: () => geraet.setzeDruck(geraet.bar - 1)),
        const SizedBox(width: 12),
        _Schritt(text: '+1', hilfe: '1 bar mehr', onTap: () => geraet.setzeDruck(geraet.bar + 1)),
        _Schritt(text: '+10', hilfe: '10 bar mehr', onTap: () => geraet.setzeDruck(geraet.bar + 10)),
      ]);
}

class _Schritt extends StatelessWidget {
  final String text, hilfe;
  final VoidCallback onTap;
  const _Schritt({required this.text, required this.hilfe, required this.onTap});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Tooltip(
            message: hilfe,
            child: OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
              child: Text(text, maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      );
}

class _Atmen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final g = geraet;
    return Row(children: [
      Expanded(
        flex: 3,
        child: FilledButton.icon(
          onPressed: g.leer ? null : () => g.atmen(!g.atmet),
          style: g.atmet ? const ButtonStyle(backgroundColor: WidgetStatePropertyAll(navy), foregroundColor: WidgetStatePropertyAll(Colors.white), iconColor: WidgetStatePropertyAll(Colors.white)) : null,
          icon: Icon(g.atmet ? Icons.pause : Icons.air, color: g.atmet ? Colors.white : navy),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(g.atmet ? 'Atmen anhalten' : 'Atmen starten', maxLines: 1, style: TextStyle(color: g.atmet ? Colors.white : navy))),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 2,
        child: OutlinedButton.icon(
          onPressed: g.bar >= g.flasche.bar ? null : g.fuellen,
          icon: const Icon(Icons.battery_charging_full),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text('Voll (${g.flasche.bar})', maxLines: 1)),
        ),
      ),
    ]);
  }
}

class _Restzeit extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final g = geraet;
    final s = sekundenBis(g.druck, restdruck, g.flasche, g.belastung, g.zeitraffer);
    String dauer(double sek) => sek < 90 ? '${sek.round()} s' : '${(sek / 60).round()} min';
    final text = s == null
        ? 'Restdruck erreicht.'
        : 'Bis $restdruck bar: ${dauer(s)} in der App${g.zeitraffer > 1 ? ', echt ${dauer(s * g.zeitraffer)}' : ''}.';
    return Text(
      '$text Zeitraffer ${g.zeitraffer}×, ${g.belastung.literProMin} l/min, Flasche ${g.flasche.text}, Gerät ${g.geraet}.',
      style: const TextStyle(color: muted, fontSize: 13),
    );
  }
}
