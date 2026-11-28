// NFC-Chips lesen (nur Android). Die Sitzung läuft, solange Sens im Vordergrund ist (NfcDauer): Dann gehen alle
// Scans an Sens – auch MeshTAK-Chips, die sonst MeshTAK öffnen würden. Sens selbst öffnet sich nie durch einen Chip
// (kein Eintrag dafür im Android-Manifest).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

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

/// Liest Chips, solange die App im Vordergrund ist, und meldet jeden Scan über [scans].
class NfcDauer with WidgetsBindingObserver {
  static final instance = NfcDauer._();
  NfcDauer._();

  final _scans = StreamController<Scan>.broadcast();
  Stream<Scan> get scans => _scans.stream;
  bool _laeuft = false, _bereit = false;

  /// NFC vorhanden und eingeschaltet (erst nach [starten] bekannt)
  bool? verfuegbar;

  Future<void> starten() async {
    if (!_bereit) {
      _bereit = true;
      WidgetsBinding.instance.addObserver(this);
    }
    if (_laeuft) return;
    verfuegbar = await NfcLeser.verfuegbar();
    if (verfuegbar != true) return;
    _laeuft = true;
    try {
      await NfcLeser.start((s) => _scans.add(s));
    } catch (e) {
      _laeuft = false;
      protokoll('NFC-Start: $e');
    }
  }

  Future<void> anhalten() async {
    if (!_laeuft) return;
    _laeuft = false;
    await NfcLeser.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      starten();
    } else if (state == AppLifecycleState.paused) {
      anhalten();
    }
  }
}
