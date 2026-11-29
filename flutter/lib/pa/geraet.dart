// Das simulierte Atemschutzgerät: Druck, Veratmung, Restdruckwarnung und der Funk mit der Überwachung nach TZA2
// (docs/atemschutz-funk.md im MeshTak-Repo). Ohne Oberfläche und ohne Bluetooth, damit es sich testen lässt:
// Senden über [PaSender], Töne über [PaSignal], die Uhr ist austauschbar. [tick] läuft jede Sekunde.
//
// Ablauf: Sobald das Funkgerät gekoppelt bereit ist, stellt sich das Gerät mit „A“ vor (auch ohne Person). Die
// Überwachung antwortet „K“ mit Runde und Platz. Danach sendet das Gerät je Takt (aus der Bake, ab Werk 30 s) „D<druck>“,
// ohne Person nur jeden 4. Takt – das ist der Heartbeat. Die Überwachung sendet je Takt eine Sammelbake „H“ mit allen
// gehörten Plätzen. Steht der eigene Platz darin, sendet das Gerät „D“ (ich höre dich), sonst „d“.
// Nur Ereignisse (A, R, X, N) werden bestätigt und bis dahin wiederholt; R und N mit Vorrang und ohne Aufgeben.
import 'package:flutter/foundation.dart';

import 'atmung.dart';
import 'flasche.dart';
import 'format.dart';

/// Weg zur Überwachung (das Funkgerät auf Kanal 7)
abstract class PaSender {
  bool get bereit;

  /// [vorrang]: Notsignal/Rückzug – vorn in die Warteschlange, mit Empfangsbestätigung, darf weitergeleitet werden
  void senden(String zeile, {bool vorrang = false});
}

/// Töne und Vibration (auf dem Handy über die Android-Seite, in Tests ein Zähler)
abstract class PaSignal {
  void restdruck();
  void verbindungVerloren();
  void rueckzugBefohlen();
  void klick();
}

/// Abstände – wie in docs/atemschutz-funk.md (MeshTak), Format TZA2
const taktStandard = Duration(seconds: 30);
const ohnePersonJeder = 4; // ohne Träger nur jeden 4. Takt
const nachfrist = Duration(seconds: 15);
const wiederholenAlle = Duration(seconds: 10);
const wiederholenHoechstens = 6;
const vorrangDanachAlle = Duration(seconds: 30); // R und N geben nach 6 Versuchen nicht auf
const restdruckTonAlle = Duration(seconds: 4);
const verbindungTonAlle = Duration(seconds: 10);

/// Rückzug befohlen: Alarm fast ohne Pause, bis der Träger „Verstanden“ drückt
const rueckzugTonAlle = Duration(seconds: 3);

class _Offen {
  final EreignisZeile zeile;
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
  bool rueckzugBefohlen = false;
  bool verbindungVerloren = false;
  bool notsignal = false;

  // Funk (TZA2)
  Duration takt = taktStandard;
  String? runde;
  int? platz;
  int folge = 0; // Folgezeichen 0–9
  _Offen? _a; // offene Anmeldung
  int? _aFolge; // Folgezeichen der letzten Anmeldung (K kann nach dem Aufgeben noch kommen)
  final _offen = <int, _Offen>{}; // R, X, N nach Folgezeichen
  DateTime? _gesendet, _gehoert, _aAufgegeben, _angemeldetSeit, _letzterTick, _tonR, _tonV, _tonB;
  bool _bakeErwartet = false, _warBereit = false;
  int _fehlBaken = 0;
  int? _befehlN; // Zähler des zuletzt befolgten Rückzug-Befehls
  EreignisZeile? _rAntwort;
  // „Verbindung verloren“ nur, wenn seit der Anmeldung ein Funkgerät bereit war (Üben ohne Funkgerät bleibt still)
  bool _funkGenutzt = false;

  bool get angemeldet => person.isNotEmpty;
  int get bar => druck.round();
  bool get restdruckWarnung => bar < restdruck && bar > 0;
  bool get leer => bar <= 0;

  /// zuletzt etwas von der Überwachung für dieses Gerät gehört (Bake mit eigenem Platz, K, Q, B)
  DateTime? get letzteBestaetigung => _gehoert;
  /// Notsignal noch nicht von der Überwachung bestätigt
  bool get notsignalOffen => _offen.values.any((o) => o.zeile.ereignis == PaEreignis.notsignal);
  int get offeneMeldungen => _offen.length + (_a == null ? 0 : 1);

  /// Abstand der eigenen Takt-Meldungen: mit Träger jeder Takt, ohne nur jeder 4.
  Duration get sendeAbstand => angemeldet ? takt : takt * ohnePersonJeder;

  /// Ohne Antwort so lange → „Verbindung verloren“ (3 Takte + 15 s)
  Duration get verlorenNach => takt * 3 + nachfrist;

  /// „Ich höre die Bake“: eigener Platz in den letzten zwei Sende-Abständen + 15 s gehört
  bool get hoert => platz != null && _gehoert != null && uhr().difference(_gehoert!) <= sendeAbstand * 2 + nachfrist;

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

  /// Person anmelden (Personen-Chip mit Merkmal AGT) – neue Anmeldung „A“ mit Person
  void anmelden(String name, {String? chipId}) {
    if (angemeldet) abmelden();
    person = sauber(name);
    personId = chipId;
    rueckzugBefohlen = false;
    verbindungVerloren = false;
    notsignal = false;
    _funkGenutzt = sender.bereit;
    _angemeldetSeit = uhr();
    if (sender.bereit) _ereignis(PaEreignis.anmeldung);
    notifyListeners();
  }

  void abmelden() {
    if (!angemeldet) return;
    if (sender.bereit || platz != null) _ereignis(PaEreignis.abmeldung);
    person = '';
    personId = null;
    atmet = false;
    rueckzugBefohlen = false;
    verbindungVerloren = false;
    notsignal = false;
    _angemeldetSeit = null;
    notifyListeners();
  }

  void rueckzugQuittieren() {
    rueckzugBefohlen = false;
    notifyListeners();
  }

  /// Notsignal (wie ein Bewegungslosmelder): „N“ mit Vorrang, bis die Überwachung bestätigt
  void notsignalAusloesen() {
    if (!angemeldet || notsignal) return;
    notsignal = true;
    if (sender.bereit || platz != null) _ereignis(PaEreignis.notsignal);
    notifyListeners();
  }

  /// Notsignal am Gerät zurücksetzen (die Meldung an die Überwachung läuft weiter, bis sie bestätigt ist)
  void notsignalBeenden() {
    notsignal = false;
    notifyListeners();
  }

  /// Neue Kopplung (oder entkoppelt): Platz und Runde vergessen, beim nächsten Bereitsein neu anmelden
  void neuGekoppelt() {
    platz = null;
    runde = null;
    _a = null;
    _offen.clear();
    _warBereit = false;
    _aAufgegeben = null;
    _gehoert = null;
    _fehlBaken = 0;
    notifyListeners();
  }

  /// Paket von Kanal 7 (Port 256) – nur Zeilen der Überwachung für dieses Gerät zählen
  void empfangen(String zeile) {
    final z = UeZeile.parse(zeile);
    switch (z) {
      case Bake():
        _bake(z);
      case Angemeldet():
        final passt = z.nr == geraeteNr(geraet) && (z.s == _a?.zeile.s || (_a == null && platz == null && z.s == _aFolge));
        if (!passt) return;
        _a = null;
        runde = z.runde;
        platz = z.platz;
        _fehlBaken = 0;
        _gehoert_();
        _sendeTakt(); // beidseitige Erstprüfung: Gerät hört K, Überwachung hört D
      case Erhalten():
        if (!_meins(z.runde, z.platz)) return;
        _offen.remove(z.s);
        _gehoert_();
      case Befehl():
        if (!_meins(z.runde, z.platz)) return;
        _gehoert_();
        switch (z.befehl) {
          case PaBefehl.druckAbfragen:
            _sendeTakt();
          case PaBefehl.rueckzug:
            if (!angemeldet) break;
            if (z.n != _befehlN || _rAntwort == null) {
              _befehlN = z.n;
              rueckzugBefohlen = true;
              _tonB = uhr();
              signal?.rueckzugBefohlen();
              _rAntwort = _ereignis(PaEreignis.rueckzug);
            } else {
              // dieselbe Zeile noch einmal (Überwachung wiederholt): dasselbe R noch einmal, nicht neu alarmieren
              _senden(_rAntwort!.toLine(), vorrang: true);
            }
        }
      case null:
        return;
    }
    notifyListeners();
  }

  bool _meins(String r, int p) => platz != null && r == runde && p == platz;

  void _gehoert_() {
    _gehoert = uhr();
    if (verbindungVerloren) {
      verbindungVerloren = false;
      _tonV = null;
    }
  }

  void _bake(Bake b) {
    takt = b.dauer;
    // nur Baken bis Takt + 15 s nach dem eigenen Senden zählen (ohne Träger sendet das Gerät nur jeden 4. Takt)
    final erwartet = _bakeErwartet && _gesendet != null && uhr().difference(_gesendet!) <= takt + nachfrist;
    _bakeErwartet = false;
    if (platz == null) return; // noch nicht angemeldet – das macht die Anmeldung
    if (b.runde != runde) return _neuAnmelden(); // Überwachung neu gestartet / neue Runde
    if (b.plaetze.contains(platz)) {
      _fehlBaken = 0;
      _gehoert_();
    } else if (erwartet && ++_fehlBaken >= 2) {
      // zweimal direkt nach dem eigenen Senden nicht in der Bake: Überwachung kennt das Gerät nicht mehr
      _neuAnmelden();
    }
  }

  void _neuAnmelden() {
    platz = null;
    runde = null;
    _fehlBaken = 0;
    _ereignis(PaEreignis.anmeldung);
  }

  /// jede Sekunde: atmen, Warnungen, Takt, Wiederholungen, Verbindung prüfen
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
    if (sender.bereit) {
      if (angemeldet) _funkGenutzt = true;
      if (!_warBereit) {
        // gerade gekoppelt oder Funkgerät (wieder) da: vorstellen
        _warBereit = true;
        if (_a == null) _ereignis(PaEreignis.anmeldung);
      } else if (platz == null) {
        // ohne Antwort aufgegeben: alle 4 Takte noch einmal versuchen
        if (_a == null && (_aAufgegeben == null || jetzt.difference(_aAufgegeben!) >= takt * ohnePersonJeder)) _ereignis(PaEreignis.anmeldung);
      } else if (_gesendet == null || jetzt.difference(_gesendet!) >= sendeAbstand) {
        _sendeTakt();
      }
    } else {
      _warBereit = false;
    }
    if (angemeldet && _funkGenutzt) {
      // gezählt ab dem letzten Hören, frühestens ab der Anmeldung der Person
      final g = _gehoert, a = _angemeldetSeit;
      final ab = g == null || (a != null && a.isAfter(g)) ? a : g;
      if (ab != null && jetzt.difference(ab) >= verlorenNach) {
        if (!verbindungVerloren) geaendert = true;
        verbindungVerloren = true;
        if (_tonV == null || jetzt.difference(_tonV!) >= verbindungTonAlle) {
          _tonV = jetzt;
          signal?.verbindungVerloren();
        }
      }
    }
    if (_wiederholen(jetzt)) geaendert = true;
    if (geaendert) notifyListeners();
  }

  void _pruefeRestdruck(int alt) {
    if (alt >= restdruck && bar < restdruck) {
      signal?.restdruck();
      _tonR = uhr();
      if (angemeldet && (sender.bereit || platz != null)) _ereignis(PaEreignis.rueckzug);
    }
  }

  void _sendeTakt() => _senden(taktZeile(bar, hoert: hoert));

  EreignisZeile _ereignis(PaEreignis e) {
    folge = naechsteFolge(folge);
    final z = e == PaEreignis.anmeldung
        ? EreignisZeile(e, folge, bar, nr: geraet, pid: personId ?? '', name: person, flasche: angemeldet ? flasche.code : '')
        : EreignisZeile(e, folge, bar);
    if (e == PaEreignis.anmeldung) {
      _a = _Offen(z, uhr());
      _aFolge = folge;
      _aAufgegeben = null;
    } else {
      _offen[folge] = _Offen(z, uhr());
    }
    _senden(z.toLine(), vorrang: e.vorrang);
    return z;
  }

  void _senden(String zeile, {bool vorrang = false}) {
    if (!sender.bereit) return;
    sender.senden(zeile, vorrang: vorrang);
    _gesendet = uhr();
    _bakeErwartet = true;
  }

  bool _wiederholen(DateTime jetzt) {
    var geaendert = false;
    final a = _a;
    if (a != null && jetzt.difference(a.zuletzt) >= wiederholenAlle) {
      if (a.versuche >= wiederholenHoechstens) {
        _a = null;
        _aAufgegeben = jetzt;
        geaendert = true;
      } else {
        a.versuche++;
        a.zuletzt = jetzt;
        _senden(a.zeile.toLine());
      }
    }
    for (final o in _offen.values.toList()) {
      final vorrang = o.zeile.ereignis.vorrang;
      final abstand = vorrang && o.versuche >= wiederholenHoechstens ? vorrangDanachAlle : wiederholenAlle;
      if (jetzt.difference(o.zuletzt) < abstand) continue;
      if (!vorrang && o.versuche >= wiederholenHoechstens) {
        _offen.remove(o.zeile.s);
        geaendert = true;
        continue;
      }
      o.versuche++;
      o.zuletzt = jetzt;
      _senden(o.zeile.toLine(), vorrang: vorrang);
    }
    return geaendert;
  }
}
