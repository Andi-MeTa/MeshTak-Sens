// Anmelden mit dem NFC-Chip „Person“. Angenommen werden nur Personen mit dem Merkmal Atemschutzgeräteträger (AGT).
// Ein Chip „Atemschutzgerät“ stellt Gerätenummer, Modell und Flasche des Simulators ein.
// Ohne Chip: „Üben ohne Chip“ mit einem Namen von Hand.
// Chips werden auch ohne dieses Fenster gelesen (Hauptbildschirm); solange es offen ist, gehen Scans hierher.
import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../nfc/anwenden.dart';
import '../nfc/leser.dart';
import 'hinweis.dart';
import 'theme.dart';

/// true, solange das Fenster offen ist – dann wertet der Hauptbildschirm Scans nicht aus
bool anmeldenOffen = false;

Future<void> zeigeAnmelden(BuildContext context) async {
  anmeldenOffen = true;
  try {
    await showModalBottomSheet(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const AnmeldenSheet());
  } finally {
    anmeldenOffen = false;
  }
}

class AnmeldenSheet extends StatefulWidget {
  const AnmeldenSheet({super.key});
  @override
  State<AnmeldenSheet> createState() => _AnmeldenSheetState();
}

class _AnmeldenSheetState extends State<AnmeldenSheet> {
  bool? _nfc; // null = wird geprüft
  String? _meldung;
  bool _fehler = false;
  bool _ohneChip = false;
  final _name = TextEditingController();

  StreamSubscription<Scan>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = NfcDauer.instance.scans.listen(_gescannt);
    _starten();
  }

  Future<void> _starten() async {
    await NfcDauer.instance.starten();
    if (mounted) setState(() => _nfc = NfcDauer.instance.verfuegbar);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _gescannt(Scan s) {
    if (!mounted) return;
    final e = chipAnwenden(s, geraet);
    if (e.geraetGeaendert) einstellungenSpeichern();
    if (e.angemeldet) {
      zeigeHinweis(e.text);
      Navigator.pop(context);
      return;
    }
    setState(() {
      _meldung = e.text;
      _fehler = e.fehler;
    });
  }

  void _ohneChipAnmelden() {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    geraet.anmelden(n);
    zeigeHinweis('$n ist angemeldet (Übung ohne Chip).');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Am Gerät anmelden', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
          const SizedBox(height: 16),
          if (_nfc == null) const Center(child: CircularProgressIndicator()),
          if (_nfc == true) ...[
            const Icon(Icons.nfc, size: 72, color: orange),
            const SizedBox(height: 8),
            const Text('Personen-Chip an die Rückseite des Handys halten.', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: ink)),
            const SizedBox(height: 4),
            const Text('Ein Geräte-Chip stellt vorher Gerätenummer und Flasche ein.', textAlign: TextAlign.center, style: TextStyle(color: muted)),
          ],
          if (_nfc == false)
            const Text('NFC ist aus oder fehlt auf diesem Gerät. In den Android-Einstellungen NFC einschalten – oder ohne Chip üben.', style: TextStyle(color: ink)),
          if (_meldung != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _fehler ? red.withValues(alpha: 0.1) : surfaceAlt, borderRadius: BorderRadius.circular(8), border: Border.all(color: _fehler ? red : line)),
              child: Row(children: [
                Icon(_fehler ? Icons.block : Icons.check_circle, color: _fehler ? red : green),
                const SizedBox(width: 10),
                Expanded(child: Text(_meldung!, style: const TextStyle(color: ink))),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          if (!_ohneChip)
            TextButton.icon(onPressed: () => setState(() => _ohneChip = true), icon: const Icon(Icons.school_outlined), label: const Text('Üben ohne Chip'))
          else ...[
            TextField(controller: _name, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              AbbrechenKnopf(onPressed: () => setState(() => _ohneChip = false)),
              const SizedBox(width: 8),
              OkKnopf(onPressed: _ohneChipAnmelden, text: 'Anmelden'),
            ]),
          ],
        ]),
      );
}
