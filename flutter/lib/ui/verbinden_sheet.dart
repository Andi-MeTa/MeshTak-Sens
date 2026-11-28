// Funkgerät per Bluetooth suchen und verbinden (wie in MeshTAK).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../app.dart';
import '../mesh/ble_link.dart';
import 'hinweis.dart';
import 'theme.dart';

Future<void> zeigeVerbinden(BuildContext context) =>
    showModalBottomSheet(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const VerbindenSheet());

class VerbindenSheet extends StatefulWidget {
  const VerbindenSheet({super.key});
  @override
  State<VerbindenSheet> createState() => _VerbindenSheetState();
}

class _VerbindenSheetState extends State<VerbindenSheet> {
  List<FoundRadio> _gefunden = [];
  StreamSubscription? _sub;
  bool _sucht = false;
  String? _verbindet, _fehler;

  @override
  void initState() {
    super.initState();
    if (!funk.verbunden) _suchen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    BleLink.stopScan();
    super.dispose();
  }

  Future<void> _suchen() async {
    final r = await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.locationWhenInUse].request();
    if (r[Permission.bluetoothScan]?.isGranted == false || r[Permission.bluetoothConnect]?.isGranted == false) {
      setState(() => _fehler = 'Ohne Bluetooth-Recht kann die App kein Funkgerät finden.');
      return;
    }
    setState(() {
      _sucht = true;
      _fehler = null;
    });
    await _sub?.cancel();
    try {
      _sub = BleLink.scan().listen((l) => setState(() => _gefunden = l));
    } catch (e) {
      setState(() => _fehler = 'Suche geht nicht: $e');
    }
    Future.delayed(const Duration(seconds: 12), () {
      if (mounted) setState(() => _sucht = false);
    });
  }

  Future<void> _verbinden(FoundRadio r) async {
    await BleLink.stopScan();
    setState(() => _verbindet = r.id);
    try {
      await funk.verbinden(r.device);
      if (mounted) Navigator.pop(context);
      zeigeHinweis('Verbunden mit ${r.name} – Kanal 7 wird eingerichtet.');
    } catch (e) {
      if (mounted) {
        setState(() {
          _verbindet = null;
          _fehler = 'Verbinden fehlgeschlagen. Funkgerät an? Bluetooth-PIN in der Meshtastic-App schon einmal eingegeben?';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Funkgerät', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
          const SizedBox(height: 4),
          const Text('Sens funkt nur auf Kanal 7 „MTAK-PA“. Ist Platz 7 im Funkgerät anders belegt, wird er überschrieben.', style: TextStyle(color: muted)),
          const SizedBox(height: 12),
          if (funk.verbunden) ...[
            ListTile(leading: const Icon(Icons.cell_tower, color: green), title: Text(funk.geraetName), subtitle: Text(funk.zustand)),
            OkKnopf(
              gefahr: true,
              icon: Icons.bluetooth_disabled,
              text: 'Trennen',
              onPressed: () async {
                await funk.trennen();
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ] else ...[
            if (_fehler != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_fehler!, style: const TextStyle(color: red))),
            if (_gefunden.isEmpty && _sucht) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            if (_gefunden.isEmpty && !_sucht) const Text('Kein Funkgerät gefunden. Ist es eingeschaltet und in der Nähe?', style: TextStyle(color: ink)),
            for (final r in _gefunden)
              ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(r.name.isEmpty ? r.id : r.name),
                subtitle: Text('Signal ${r.rssi} dBm'),
                trailing: _verbindet == r.id ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                onTap: _verbindet == null ? () => _verbinden(r) : null,
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: _sucht ? null : _suchen, icon: const Icon(Icons.search), label: const Text('Neu suchen')),
          ],
        ]),
      );
}
