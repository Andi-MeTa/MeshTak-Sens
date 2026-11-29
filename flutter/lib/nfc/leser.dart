// NFC-Chips lesen (nur Android). Die Sitzung läuft, solange Sens im Vordergrund ist (NfcDauer): Dann gehen alle
// Scans an Sens – auch MeshTAK-Chips, die sonst MeshTAK öffnen würden. Sens selbst öffnet sich nie durch einen Chip
// (kein Eintrag dafür im Android-Manifest).
//
// Gehärtet (Feldtest 29.11., wie MeshTAK PR #115/#119): Android verliert den Lesemodus manchmal unterwegs, dann
// zeigt es „Neues Tag erkannt“ und erst ein Neustart half. Darum:
//  - zurück im Vordergrund oder nach einem Fenster von Android („fokus“) wird die Sitzung immer neu angemeldet,
//  - alle Schritte laufen nacheinander (kein Start, der nach dem Verlassen der App zu spät ankommt),
//  - Rückfallnetz in MainActivity (Kanal „sens/nfc“): Vordergrund-Zustellung fängt den Chip ab, falls der
//    Lesemodus fehlt, und schickt den Inhalt hierher („scan“).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:nfc_manager/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

import '../protokoll.dart';
import 'chip.dart';

/// Ergebnis eines Scans: Chip oder Fehlertext
typedef Scan = ({Chip? chip, String? fehler});

/// Einträge (Medientyp + Inhalt) eines Chips → Scan
Scan scanAus(Iterable<({String typ, List<int> inhalt})> eintraege) {
  final c = Chip.ausNdef(eintraege);
  return c == null ? (chip: null, fehler: 'Kein MeshTAK-Chip.') : (chip: c, fehler: null);
}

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
          onScan(scanAus((msg?.records ?? const <NdefRecord>[])
              .where((r) => r.typeNameFormat == TypeNameFormat.media)
              .map((r) => (typ: ascii.decode(r.type, allowInvalid: true), inhalt: r.payload.toList()))));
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

  static const _ch = MethodChannel('sens/nfc');

  final _scans = StreamController<Scan>.broadcast();
  Stream<Scan> get scans => _scans.stream;
  bool _laeuft = false, _bereit = false, _vorne = true;
  Future<void> _kette = Future.value();

  /// NFC vorhanden und eingeschaltet (erst nach [starten] bekannt)
  bool? verfuegbar;

  /// Uhr (für Tests austauschbar)
  @visibleForTesting
  DateTime Function() jetzt = DateTime.now;

  // Nach einem Chip über das Rückfallnetz meldet der neue Lesemodus denselben Chip oft gleich noch einmal,
  // weil er noch dranliegt – dieser zweite Scan wird 3 s lang übergangen.
  String? _rueckfallChip;
  DateTime _rueckfallZeit = DateTime(2000);

  static String? _schluessel(Scan s) => s.chip == null ? null : '${s.chip.runtimeType}:${s.chip!.id}';

  void _melden(Scan s, {bool rueckfall = false}) {
    final k = _schluessel(s);
    if (rueckfall) {
      _rueckfallChip = k;
      _rueckfallZeit = jetzt();
    } else if (k != null && k == _rueckfallChip && jetzt().difference(_rueckfallZeit) < const Duration(seconds: 3)) {
      return;
    }
    _scans.add(s);
  }

  /// Schritte nacheinander ausführen – sonst kommt ein Start nach dem Verlassen der App zu spät an
  Future<void> _reihe(Future<void> Function() f) => _kette = _kette.then((_) => f()).catchError((Object e) {
        protokoll('NFC: $e');
      });

  void _einrichten() {
    if (_bereit) return;
    _bereit = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      _ch.setMethodCallHandler(vonAndroid);
    } catch (_) {}
  }

  Future<void> starten() {
    _einrichten();
    return _reihe(_start);
  }

  /// Sitzung neu anmelden, auch wenn sie angeblich läuft (Android hat sie vielleicht verloren)
  Future<void> neuStarten() {
    _einrichten();
    return _reihe(() async {
      if (_laeuft) {
        _laeuft = false;
        await NfcLeser.stop();
      }
      await _start();
    });
  }

  Future<void> anhalten() => _reihe(() async {
        if (!_laeuft) return;
        _laeuft = false;
        await NfcLeser.stop();
      });

  Future<void> _start() async {
    if (_laeuft || !_vorne) return;
    verfuegbar = await NfcLeser.verfuegbar();
    if (verfuegbar != true || !_vorne) return;
    _laeuft = true;
    try {
      await NfcLeser.start(_melden);
    } catch (e) {
      _laeuft = false;
      protokoll('NFC-Start: $e');
    }
  }

  /// Nachrichten aus MainActivity: „scan“ = Chip über das Rückfallnetz, „fokus“ = wieder im Vordergrund
  @visibleForTesting
  Future<Object?> vonAndroid(MethodCall call) async {
    switch (call.method) {
      case 'scan':
        final a = call.arguments;
        if (a is! Map || a['fehler'] != null) {
          _melden((chip: null, fehler: 'Chip nicht lesbar – bitte noch einmal ruhig dranhalten.'), rueckfall: true);
          if (a is Map) protokoll('NFC (Rückfall): ${a['fehler']}');
        } else {
          final eintraege = [
            for (final r in (a['eintraege'] as List? ?? const []))
              if (r is Map) (typ: '${r['typ'] ?? ''}', inhalt: List<int>.from(r['inhalt'] as List? ?? const <int>[])),
          ];
          protokoll('NFC: Chip über Rückfallweg gelesen – Lesemodus wird neu angemeldet');
          _melden(eintraege.isEmpty ? (chip: null, fehler: 'Dieser Chip ist leer oder nicht lesbar.') : scanAus(eintraege), rueckfall: true);
        }
        // Der Lesemodus fehlte offenbar – gleich wieder anmelden
        unawaited(neuStarten());
      case 'fokus':
        if (_vorne) unawaited(neuStarten());
    }
    return null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _vorne = true;
      neuStarten();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      _vorne = false;
      anhalten();
    }
  }
}
