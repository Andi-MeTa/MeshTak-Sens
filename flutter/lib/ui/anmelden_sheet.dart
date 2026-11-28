// Anmelden mit dem NFC-Chip „Person“. Angenommen werden nur Personen mit dem Merkmal Atemschutzgeräteträger (AGT).
// Ein Chip „Atemschutzgerät“ stellt Gerätenummer, Modell und Flasche des Simulators ein.
// Ohne Chip: „Üben ohne Chip“ mit einem Namen von Hand.
import 'package:flutter/material.dart';

import '../app.dart';
import '../nfc/chip.dart';
import '../nfc/leser.dart';
import 'hinweis.dart';
import 'theme.dart';

Future<void> zeigeAnmelden(BuildContext context) =>
    showModalBottomSheet(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const AnmeldenSheet());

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

  @override
  void initState() {
    super.initState();
    _starten();
  }

  Future<void> _starten() async {
    final ok = await NfcLeser.verfuegbar();
    if (!mounted) return;
    setState(() => _nfc = ok);
    if (ok) await NfcLeser.start((s) => WidgetsBinding.instance.addPostFrameCallback((_) => _gescannt(s)));
  }

  @override
  void dispose() {
    NfcLeser.stop();
    _name.dispose();
    super.dispose();
  }

  void _zeige(String t, {bool fehler = false}) => setState(() {
        _meldung = t;
        _fehler = fehler;
      });

  void _gescannt(Scan s) {
    if (!mounted) return;
    final c = s.chip;
    switch (c) {
      case PersonChip() when c.agt:
        geraet.anmelden(c.name.isEmpty ? 'ohne Namen' : c.name, chipId: c.id);
        zeigeHinweis('${geraet.person} ist angemeldet – das Gerät sendet jetzt.');
        Navigator.pop(context);
      case PersonChip():
        _zeige('${c.name.isEmpty ? 'Diese Person' : c.name} ist nicht als Atemschutzgeräteträger eingetragen. Anmelden geht nur mit dem Merkmal „Atemschutzgeräteträger“ auf dem Chip.', fehler: true);
      case GeraetChip():
        if (geraet.angemeldet) {
          _zeige('Gerät wechseln geht erst nach dem Abmelden.', fehler: true);
          return;
        }
        if (c.nr.isNotEmpty) geraet.geraet = c.nr;
        geraet.modell = c.modell;
        if (c.flasche != null) geraet.setzeFlasche(c.flasche!);
        einstellungenSpeichern();
        _zeige('Geräte-Chip übernommen: ${geraet.geraet}${c.modell.isEmpty ? '' : ', ${c.modell}'}, Flasche ${geraet.flasche.text}. Jetzt den Personen-Chip scannen.');
      case UnbekannterChip():
        _zeige('Das ist kein Personen-Chip (Art „${c.art}“).', fehler: true);
      case null:
        _zeige(s.fehler ?? 'Chip nicht lesbar.', fehler: true);
    }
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
