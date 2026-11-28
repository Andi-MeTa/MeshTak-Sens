// NFC-Chips lesen (nur Android). Solange die Sitzung läuft, gehen Scans an diese App – auch MeshTAK-Chips,
// die sonst MeshTAK öffnen würden.
import 'dart:convert';

import 'package:nfc_manager/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

import '../protokoll.dart';
import 'chip.dart';

/// Ergebnis eines Scans: Chip oder Fehlertext
typedef Scan = ({Chip? chip, String? fehler});

class NfcLeser {
  static Future<bool> verfuegbar() async {
    try {
      return await NfcManager.instance.checkAvailability() == NfcAvailability.enabled;
    } catch (_) {
      return false;
    }
  }

  static Future<void> start(void Function(Scan scan) onScan) async {
    await NfcManager.instance.startSession(
      pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693},
      onDiscovered: (tag) async {
        try {
          final n = NdefAndroid.from(tag);
          if (n == null) {
            onScan((chip: null, fehler: 'Dieser Chip ist leer oder nicht lesbar.'));
            return;
          }
          final msg = n.cachedNdefMessage ?? await n.getNdefMessage();
          final eintraege = (msg?.records ?? const <NdefRecord>[])
              .where((r) => r.typeNameFormat == TypeNameFormat.media)
              .map((r) => (typ: ascii.decode(r.type, allowInvalid: true), inhalt: r.payload.toList()));
          final c = Chip.ausNdef(eintraege);
          onScan(c == null ? (chip: null, fehler: 'Kein MeshTAK-Chip.') : (chip: c, fehler: null));
        } catch (e) {
          protokoll('NFC: $e');
          onScan((chip: null, fehler: 'Chip nicht lesbar – bitte noch einmal ruhig dranhalten.'));
        }
      },
    );
  }

  static Future<void> stop() async {
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
  }
}
