// Das simulierte Atemschutzgerät: Druck, Veratmung, Restdruckwarnung, Meldungen an die Überwachung,
// Lebenszeichen und „Verbindung verloren“. Ohne Oberfläche und ohne Bluetooth, damit es sich testen lässt:
// Senden über [PaSender], Töne über [PaSignal], die Uhr ist austauschbar. [tick] läuft jede Sekunde.
import 'package:flutter/foundation.dart';

import 'atmung.dart';
import 'flasche.dart';
import 'format.dart';

/// Weg zur Überwachung (das Funkgerät auf Kanal 7)
abstract class PaSender {
  bool get bereit;
  void senden(String zeile);
}

/// Töne und Vibration (auf dem Handy über die Android-Seite, in Tests ein Zähler)
abstract class PaSignal {
  void restdruck();
  void verbindungVerloren();
  void rueckzugBefohlen();
  void klick();
}

/// Abstände – wie in docs/atemschutz-funk.md (MeshTak)
const lebenszeichenAlle = Duration(minutes: 1);
const wiederholenAlle = Duration(seconds: 10);
const wiederholenHoechstens = 6;
const druckSprung = 10; // bar
const druckMeldungFruehestens = Duration(seconds: 15);
const verbindungVerlorenNach = Duration(seconds: 150);
const restdruckTonAlle = Duration(seconds: 4);
const verbindungTonAlle = Duration(seconds: 10);
/// Rückzug befohlen: Alarm fast ohne Pause, bis der Träger „Verstanden“ drückt
const rueckzugTonAlle = Duration(seconds: 3);

class _Offen {
  final PaZeile zeile;
  int versuche = 1;
  DateTime zuletzt;
  _Offen(this.zeile, this.zuletzt);
}

class PaGeraet extends ChangeNotifier {
  final PaSender sender;
  final PaSignal? signal;
  final DateTime Function() uhr;
  PaGeraet({required this.sender, this.signal, DateTime Function()? uhr}) : uhr = uhr ?? DateTime.now;

  // Einstellungen
  String geraet = 'SIM-0001';
  String modell = ''; // vom Geräte-Chip, nur zur Anzeige
  Flasche flasche = Flasche.standard;
  Belastung belastung = Belastung.mittel;
  int zeitraffer = zeitrafferStandard;

  // Zustand
  double druck = 300;
  bool atmet = false;
  String person = '';
  String? personId;
  int seq = 0;
  final _offen = <int, _Offen>{};
  DateTime? _letzterTick, _letztesL, _letzteD, _letzteQ, _angemeldetSeit, _tonR, _tonV, _tonB;
  DateTime? _letzterBefehl; // Zeit des zuletzt befolgten Rückzug-Befehls (gleiche Zeile doppelt = nur bestätigen)
  int _gemeldet = 0; // zuletzt gemeldeter Druck
  bool rueckzugBefohlen = false;
  bool verbindungVerloren = false;
  // „Verbindung verloren“ nur, wenn seit der Anmeldung ein Funkgerät bereit war (Üben ohne Funkgerät bleibt still)
  bool _funkGenutzt = false;

  bool get angemeldet => person.isNotEmpty;
  int get bar => druck.round();
  bool get restdruckWarnung => bar < restdruck && bar > 0;
  bool get leer => bar <= 0;
  DateTime? get letzteBestaetigung => _letzteQ;
  int get offeneMeldungen => _offen.length;

  /// Druck von Hand einstellen (Manometer drehen, +/−)
  void setzeDruck(int neu) {
    final alt = bar;
    neu = neu.clamp(0, flasche.bar + 30);
    if (neu == alt) return;
    druck = neu.toDouble();
    if (atmet && leer) atmet = false;
    signal?.klick();
    _pruefeRestdruck(alt);
    notifyListeners();
  }

  void fuellen() {
    druck = flasche.bar.toDouble();
    notifyListeners();
  }

  void atmen(bool an) {
    if (an && leer) return;
    atmet = an;
    _letzterTick = uhr();
    notifyListeners();
  }

  void setzeFlasche(Flasche f) {
    final voll = bar >= flasche.bar - 5;
    flasche = f;
    if (voll || bar > f.bar + 30) druck = f.bar.toDouble();
    notifyListeners();
  }

  /// Person anmelden (Personen-Chip mit Merkmal AGT) – ab jetzt sendet das Gerät
  void anmelden(String name, {String? chipId}) {
    if (angemeldet) abmelden();
    person = sauber(name);
    personId = chipId;
    rueckzugBefohlen = false;
    verbindungVerloren = false;
    _letzteQ = null;
    _funkGenutzt = sender.bereit;
    _angemeldetSeit = uhr();
    _melden(PaEreignis.anmeldung, pid: chipId, flasche: flasche.code);
    _letztesL = uhr();
    notifyListeners();
  }

  void abmelden() {
    if (!angemeldet) return;
    _melden(PaEreignis.abmeldung);
    person = '';
    personId = null;
    atmet = false;
    rueckzugBefohlen = false;
    verbindungVerloren = false;
    _angemeldetSeit = null;
    notifyListeners();
  }

  void rueckzugQuittieren() {
    rueckzugBefohlen = false;
    notifyListeners();
  }

  /// Zeile vom Funk (Kanal 7) – nur Bestätigungen und Befehle für dieses Gerät zählen
  void empfangen(String zeile) {
    final q = QZeile.parse(zeile);
    if (q != null && q.geraet == geraet) {
      _offen.remove(q.seq);
      if (!angemeldet) return;
      _letzteQ = uhr();
      if (verbindungVerloren) {
        verbindungVerloren = false;
        _tonV = null;
      }
      notifyListeners();
      return;
    }
    final b = BZeile.parse(zeile);
    if (b != null && b.geraet == geraet && angemeldet) {
      switch (b.befehl) {
        case PaBefehl.rueckzug:
          // dieselbe Zeile noch einmal (Funk wiederholt): nur wieder mit R antworten, nicht neu alarmieren
          if (b.zeit != _letzterBefehl) {
            _letzterBefehl = b.zeit;
            rueckzugBefohlen = true;
            _tonB = uhr();
            signal?.rueckzugBefohlen();
          }
          _melden(PaEreignis.rueckzug);
        case PaBefehl.druckAbfragen:
          _melden(PaEreignis.druck);
      }
      notifyListeners();
    }
  }

  /// jede Sekunde: atmen, Warnungen, Lebenszeichen, Wiederholungen, Verbindung prüfen
  void tick() {
    final jetzt = uhr();
    final dt = _letzterTick == null ? 0.0 : jetzt.difference(_letzterTick!).inMilliseconds / 1000;
    _letzterTick = jetzt;
    var geaendert = false;
    if (atmet && dt > 0) {
      final alt = bar;
      druck = veratmen(druck, dt, flasche, belastung, zeitraffer);
      if (leer) atmet = false;
      _pruefeRestdruck(alt);
      geaendert = true;
    }
    // während des Rückzug-Alarms nicht zusätzlich der Restdruckton – sonst überlagern sich die Töne
    if (rueckzugBefohlen) {
      if (_tonB == null || jetzt.difference(_tonB!) >= rueckzugTonAlle) {
        _tonB = jetzt;
        signal?.rueckzugBefohlen();
      }
    } else if (restdruckWarnung && (_tonR == null || jetzt.difference(_tonR!) >= restdruckTonAlle)) {
      _tonR = jetzt;
      signal?.restdruck();
    }
    if (angemeldet) {
      if (_letztesL == null || jetzt.difference(_letztesL!) >= lebenszeichenAlle) {
        _letztesL = jetzt;
        _melden(PaEreignis.lebenszeichen);
        geaendert = true;
      } else if ((bar - _gemeldet).abs() >= druckSprung && (_letzteD == null || jetzt.difference(_letzteD!) >= druckMeldungFruehestens)) {
        _letzteD = jetzt;
        _melden(PaEreignis.druck);
        geaendert = true;
      }
      if (sender.bereit) _funkGenutzt = true;
      final seit = _letzteQ ?? _angemeldetSeit;
      if (_funkGenutzt && seit != null && jetzt.difference(seit) >= verbindungVerlorenNach) {
        if (!verbindungVerloren) geaendert = true;
        verbindungVerloren = true;
        if (_tonV == null || jetzt.difference(_tonV!) >= verbindungTonAlle) {
          _tonV = jetzt;
          signal?.verbindungVerloren();
        }
      }
    }
    _wiederholen(jetzt);
    if (geaendert) notifyListeners();
  }

  void _pruefeRestdruck(int alt) {
    if (alt >= restdruck && bar < restdruck) {
      signal?.restdruck();
      _tonR = uhr();
      if (angemeldet) _melden(PaEreignis.rueckzug);
    }
  }

  void _melden(PaEreignis e, {String? pid, String? flasche}) {
    seq = naechsteSeq(seq);
    final z = PaZeile(geraet: geraet, seq: seq, druck: bar, ereignis: e, person: person, zeit: uhr(), pid: pid, flasche: flasche);
    _gemeldet = bar;
    if (e == PaEreignis.druck || e == PaEreignis.lebenszeichen) _letzteD = uhr();
    if (e.bisQ) _offen[seq] = _Offen(z, uhr());
    if (sender.bereit) sender.senden(z.toLine());
  }

  void _wiederholen(DateTime jetzt) {
    for (final o in _offen.values.toList()) {
      if (jetzt.difference(o.zuletzt) < wiederholenAlle) continue;
      if (o.versuche >= wiederholenHoechstens) {
        _offen.remove(o.zeile.seq);
        continue;
      }
      o.versuche++;
      o.zuletzt = jetzt;
      if (sender.bereit) sender.senden(o.zeile.toLine());
    }
  }
}
