// „Mit Atemschutzüberwachung koppeln“: Name und Schlüssel für Kanal 7 von der Überwachung holen.
// Das Tablet spielt im Fenster „Geräte koppeln“ einen NFC-Chip (MTC1|K) – Handy dranhalten. Ohne NFC am Tablet:
// QR-Code scannen (gleicher Text). Danach richtet Sens Kanal 7 am Funkgerät damit ein (Funk.koppeln).
// Format: docs/atemschutz-funk.md „Koppeln“ und docs/nfc-format.md „Kopplung (MTC1|K)“ im MeshTak-Repo.
import 'dart:async';

import 'package:flutter/material.dart' hide Chip;
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app.dart';
import '../nfc/chip.dart';
import '../nfc/leser.dart';
import 'hinweis.dart';
import 'theme.dart';

/// true, solange das Fenster offen ist – dann wertet der Hauptbildschirm Scans nicht aus
bool koppelnOffen = false;

Future<void> zeigeKoppeln(BuildContext context) async {
  koppelnOffen = true;
  try {
    await showModalBottomSheet(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const KoppelnSheet());
  } finally {
    koppelnOffen = false;
  }
}

/// Text aus NFC oder QR → Kopplung oder Fehlertext
({KopplungChip? k, String? fehler}) kopplungLesen(Chip? c, {String? fehler}) {
  if (c is KopplungChip) return (k: c, fehler: null);
  if (c == null) return (k: null, fehler: fehler ?? 'Nicht lesbar – bitte noch einmal ruhig an das Tablet halten.');
  return (k: null, fehler: 'Das ist ein Chip, keine Kopplung. Im Tablet das Fenster „Geräte koppeln“ öffnen und das Handy daran halten.');
}

class KoppelnSheet extends StatefulWidget {
  const KoppelnSheet({super.key});
  @override
  State<KoppelnSheet> createState() => _KoppelnSheetState();
}

class _KoppelnSheetState extends State<KoppelnSheet> {
  StreamSubscription<Scan>? _sub;
  String? _fehler;

  @override
  void initState() {
    super.initState();
    _sub = NfcDauer.instance.scans.listen((s) => _uebernehmen(kopplungLesen(s.chip, fehler: s.fehler)));
    NfcDauer.instance.starten().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _uebernehmen(({KopplungChip? k, String? fehler}) r) async {
    if (!mounted) return;
    final k = r.k;
    if (k == null) {
      setState(() => _fehler = r.fehler);
      return;
    }
    Navigator.pop(context);
    await funk.koppeln(k);
    zeigeHinweis('Gekoppelt mit ${k.src.isEmpty ? 'der Atemschutzüberwachung' : k.src}. '
        '${funk.verbunden ? 'Kanal 7 wird neu eingerichtet.' : 'Kanal 7 wird beim Verbinden mit dem Funkgerät eingerichtet.'}');
  }

  Future<void> _qr() async {
    final text = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const _QrScan()));
    if (text == null) return;
    await _uebernehmen(kopplungLesen(Chip.parse(text), fehler: 'Dieser QR-Code ist keine Kopplung der Atemschutzüberwachung.'));
  }

  Future<void> _entkoppeln() async {
    Navigator.pop(context);
    await funk.koppeln(null);
    zeigeHinweis('Entkoppelt – Kanal 7 wieder offen (Standardschlüssel).');
  }

  @override
  Widget build(BuildContext context) {
    final k = funk.kopplung, nfc = NfcDauer.instance.verfuegbar;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Mit Atemschutzüberwachung koppeln', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
        const SizedBox(height: 4),
        const Text('Ohne Kopplung funkt Sens nicht. Danach funken Gerät und Überwachung verschlüsselt auf Kanal 7, '
            'und das Funkgerät bekommt den privaten Einsatzkanal auf Platz 0. Nur gekoppelte Geräte lesen mit.',
            style: TextStyle(color: muted)),
        const SizedBox(height: 16),
        if (nfc != false) ...[
          const Icon(Icons.nfc, size: 64, color: orange),
          const SizedBox(height: 8),
          const Text('Handy an das Tablet der Überwachung halten.', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: ink)),
          const SizedBox(height: 4),
          const Text('Im Tablet vorher: Atemschutz → Einstellungen → Telemetrie → „Koppeln“.', textAlign: TextAlign.center, style: TextStyle(color: muted)),
        ] else
          const Text('NFC ist aus oder fehlt. Den QR-Code im Fenster „Geräte koppeln“ der Überwachung scannen.', style: TextStyle(color: ink)),
        if (_fehler != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: red)),
            child: Row(children: [
              const Icon(Icons.block, color: red),
              const SizedBox(width: 10),
              Expanded(child: Text(_fehler!, style: const TextStyle(color: ink))),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _qr, icon: const Icon(Icons.qr_code_scanner), label: const Text('QR-Code scannen')),
        if (k != null) ...[
          const SizedBox(height: 16),
          Row(children: [
            const Icon(Icons.lock, color: green),
            const SizedBox(width: 8),
            Expanded(child: Text('Jetzt gekoppelt mit ${k.src.isEmpty ? 'einer Überwachung' : k.src} (Schlüssel ${k.id}).', style: const TextStyle(color: ink))),
          ]),
          const SizedBox(height: 6),
          Text(
              k.mitEinsatzkanal
                  ? 'Einsatzkanal „${k.kanal0}“ auf Platz 0: Standort und Akku des Funkgeräts gehen nur verschlüsselt raus.'
                  : 'Kein Einsatzkanal mitgegeben: Platz 0 bleibt, wie er ist. Ist er offen, geht der Standort des Funkgeräts offen raus. '
                      'Mit einer neueren MeshTAK-Version neu koppeln.',
              style: TextStyle(color: k.mitEinsatzkanal ? muted : ink)),
          const SizedBox(height: 8),
          OkKnopf(onPressed: _entkoppeln, text: 'Entkoppeln', icon: Icons.lock_open, gefahr: true),
        ],
      ]),
    );
  }
}

class _QrScan extends StatefulWidget {
  const _QrScan();
  @override
  State<_QrScan> createState() => _QrScanState();
}

class _QrScanState extends State<_QrScan> {
  bool _fertig = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('QR-Code der Überwachung')),
        body: Stack(children: [
          MobileScanner(
            onDetect: (capture) {
              final v = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
              if (_fertig || v == null || v.isEmpty) return;
              _fertig = true;
              Navigator.pop(context, v);
            },
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(8)),
              child: const Text('QR-Code aus dem Fenster „Geräte koppeln“ in den Bildausschnitt halten.', style: TextStyle(color: Colors.white, fontSize: 15)),
            ),
          ),
        ]),
      );
}
