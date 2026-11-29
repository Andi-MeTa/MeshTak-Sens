// Funkformat Atemschutzgerät ↔ Atemschutzüberwachung (TZA2, „aufs Minimum komprimiert“, Andi 29.11.).
// Maßgeblich ist docs/atemschutz-funk.md im MeshTak-Repo („Format TZA2“); Kurzfassung in docs/funkformat.md hier.
// Pakete auf Port PRIVATE_APP (256), nur Platz 7, kurze ASCII-Zeichenkette ohne Zeilenumbruch.
//   Gerät:       D<d> / d<d>                  Takt mit Druck (D = höre die Bake, d = nicht)
//                A<s><d>|nr|pid|name|flasche  Anmelden (auch ohne Person: pid und name „-“)
//                R<s><d>  X<s><d>  N<s><d>    Rückzug, Abmeldung, Notsignal
//   Überwachung: H<t><e><m>   Sammelbake      K<e><p><s>|nr   Anmeldung erhalten, Platz p
//                Q<e><p><s>   Ereignis erhalten   B<e><p><b><n>   Befehl (R Rückzug, D Druck abfragen)
// d = Druck in bar (0–999), s = Folgezeichen 0–9, p = Platz, e = Runde (je ein Base64url-Zeichen),
// t = Takt in Zehnersekunden (1–9), m = Maske der gehörten Plätze (Base64url, 6 Plätze je Zeichen).
import 'dart:convert';

const maxBytes = 200;

/// Meshtastic-Port für TZA2 (PRIVATE_APP)
const tza2Port = 256;

/// Base64url-Zeichen: Wert 0–63 für Platz, Runde und Maske
const b64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
int? b64Wert(String c) {
  final i = c.length == 1 ? b64.indexOf(c) : -1;
  return i < 0 ? null : i;
}

/// Plätze aus der Maske der Sammelbake (Zeichen k = Plätze 6k … 6k+5, Bit j = Platz 6k+j)
Set<int>? maskePlaetze(String m) {
  final out = <int>{};
  for (var k = 0; k < m.length; k++) {
    final v = b64Wert(m[k]);
    if (v == null) return null;
    for (var j = 0; j < 6; j++) {
      if (v & (1 << j) != 0) out.add(6 * k + j);
    }
  }
  return out;
}

/// Maske bauen (hinten weggelassene Zeichen = niemand)
String maskeAus(Iterable<int> plaetze) {
  final werte = <int>[];
  for (final p in plaetze) {
    if (p < 0 || p > 63) continue;
    while (werte.length <= p ~/ 6) {
      werte.add(0);
    }
    werte[p ~/ 6] |= 1 << (p % 6);
  }
  while (werte.isNotEmpty && werte.last == 0) {
    werte.removeLast();
  }
  return werte.map((v) => b64[v]).join();
}

/// Zeit mit Sekunden wie in MeshTAK (tzTimeS): JJMMTTThhmmssZ in UTC – nur noch für NFC-Chips (MTC1)
String tzTimeS(DateTime d) {
  final u = d.toUtc();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(u.year % 100)}${p(u.month)}${p(u.day)}T${p(u.hour)}${p(u.minute)}${p(u.second)}Z';
}

/// Liest tzTimeS, die Kurzform ohne Sekunden und zur Sicherheit auch Unix-Sekunden.
DateTime? parseZeit(String s) {
  final m = RegExp(r'^(\d{2})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})?Z$').firstMatch(s);
  if (m != null) {
    int g(int i) => int.parse(m.group(i) ?? '0');
    if (g(2) < 1 || g(2) > 12 || g(3) < 1 || g(3) > 31 || g(4) > 23 || g(5) > 59 || g(6) > 59) return null;
    return DateTime.utc(2000 + g(1), g(2), g(3), g(4), g(5), g(6));
  }
  final unix = int.tryParse(s);
  if (unix != null && unix > 1000000000) return DateTime.fromMillisecondsSinceEpoch(unix * 1000, isUtc: true);
  return null;
}

/// Freitext ohne Trennzeichen und Zeilenumbruch, höchstens [max] Zeichen
String sauber(String s, [int max = 24]) {
  final t = s.replaceAll(RegExp(r'[|\r\n]'), '/').trim();
  return t.length > max ? t.substring(0, max).trim() : t;
}

/// Gerätenummer: höchstens 16 Zeichen aus A–Z a–z 0–9 - _ .
String geraeteNr(String s) {
  final t = s.replaceAll(RegExp(r'[^A-Za-z0-9\-_.]'), '');
  return t.length > 16 ? t.substring(0, 16) : t;
}

/// Folgezeichen 0–9, nach 9 wieder 0
int naechsteFolge(int s) => (s + 1) % 10;

int _druck(int d) => d.clamp(0, 999);

/// Takt des Geräts: `D296` (höre die Bake) oder `d296` (höre sie nicht)
String taktZeile(int druck, {required bool hoert}) => '${hoert ? 'D' : 'd'}${_druck(druck)}';

/// Ereignisse des Geräts (werden bis zur Antwort wiederholt)
enum PaEreignis {
  anmeldung('A', 'Anmeldung'),
  rueckzug('R', 'Rückzug'),
  abmeldung('X', 'Abmeldung'),
  notsignal('N', 'Notsignal');

  final String code, text;
  const PaEreignis(this.code, this.text);
  static PaEreignis? vonCode(String c) => values.where((e) => e.code == c).firstOrNull;

  /// Rückzug und Notsignal gehen mit Vorrang (want_ack, Priorität ALERT, dürfen weitergeleitet werden)
  bool get vorrang => this == rueckzug || this == notsignal;
}

/// Meldung eines Ereignisses: `A3300|PA-0815|9c0d1e2f|Max Muster|1x6.8/300`, `R455`, `X1180`, `N7120`
class EreignisZeile {
  final PaEreignis ereignis;
  final int s, druck;
  final String nr, pid, name, flasche; // nur bei A, leer = „-“
  const EreignisZeile(this.ereignis, this.s, this.druck, {this.nr = '', this.pid = '', this.name = '', this.flasche = ''});

  String toLine() {
    final kopf = '${ereignis.code}${s % 10}${_druck(druck)}';
    if (ereignis != PaEreignis.anmeldung) return kopf;
    String f(String v) => v.isEmpty ? '-' : v;
    var n = sauber(name);
    String z() => [kopf, f(geraeteNr(nr)), f(pid), f(n), f(sauber(flasche, 16))].join('|');
    // Name notfalls kürzen, damit die Zeile auf Funk passt (Umlaute zählen doppelt)
    while (utf8.encode(z()).length > maxBytes && n.length > 1) {
      n = n.substring(0, n.length - 1);
    }
    return z();
  }

  static EreignisZeile? parse(String line) {
    final f = line.trim().split('|');
    final m = RegExp(r'^([ARXN])(\d)(\d{1,3})$').firstMatch(f[0]);
    if (m == null) return null;
    final e = PaEreignis.vonCode(m.group(1)!)!;
    String g(int i) => f.length > i && f[i] != '-' ? f[i] : '';
    if (e == PaEreignis.anmeldung && (f.length < 5 || g(1).isEmpty)) return null;
    return EreignisZeile(e, int.parse(m.group(2)!), int.parse(m.group(3)!), nr: g(1), pid: g(2), name: g(3), flasche: g(4));
  }
}

/// Befehl der Atemschutzüberwachung an ein Gerät
enum PaBefehl {
  rueckzug('R'),
  druckAbfragen('D');

  final String code;
  const PaBefehl(this.code);
}

/// Was die Überwachung sendet: Sammelbake H, Anmeldung erhalten K, Ereignis erhalten Q, Befehl B
sealed class UeZeile {
  const UeZeile();

  static UeZeile? parse(String line) {
    final t = line.trim();
    if (t.isEmpty) return null;
    switch (t[0]) {
      case 'H':
        final takt = t.length > 1 ? int.tryParse(t[1]) : null;
        if (takt == null || takt < 1 || t.length < 3 || b64Wert(t[2]) == null) return null;
        final m = maskePlaetze(t.substring(3));
        return m == null ? null : Bake(takt, t[2], m);
      case 'K':
        final f = t.split('|');
        final m = RegExp(r'^K([A-Za-z0-9_-])([A-Za-z0-9_-])(\d)$').firstMatch(f[0]);
        if (m == null || f.length < 2 || f[1].isEmpty) return null;
        return Angemeldet(m.group(1)!, b64Wert(m.group(2)!)!, int.parse(m.group(3)!), f[1]);
      case 'Q':
        final m = RegExp(r'^Q([A-Za-z0-9_-])([A-Za-z0-9_-])(\d)$').firstMatch(t);
        return m == null ? null : Erhalten(m.group(1)!, b64Wert(m.group(2)!)!, int.parse(m.group(3)!));
      case 'B':
        final m = RegExp(r'^B([A-Za-z0-9_-])([A-Za-z0-9_-])([RD])(\d)$').firstMatch(t);
        if (m == null) return null;
        final b = PaBefehl.values.firstWhere((b) => b.code == m.group(3));
        return Befehl(m.group(1)!, b64Wert(m.group(2)!)!, b, int.parse(m.group(4)!));
    }
    return null;
  }

  String toLine();
}

/// `H<t><e><m>` – Takt (Zehnersekunden), Runde, gehörte Plätze
class Bake extends UeZeile {
  final int takt;
  final String runde;
  final Set<int> plaetze;
  const Bake(this.takt, this.runde, this.plaetze);
  Duration get dauer => Duration(seconds: 10 * takt);
  @override
  String toLine() => 'H$takt$runde${maskeAus(plaetze)}';
}

/// `K<e><p><s>|nr` – Anmeldung s von Gerät nr erhalten, Platz p
class Angemeldet extends UeZeile {
  final String runde, nr;
  final int platz, s;
  const Angemeldet(this.runde, this.platz, this.s, this.nr);
  @override
  String toLine() => 'K$runde${b64[platz]}$s|$nr';
}

/// `Q<e><p><s>` – Ereignis s von Platz p erhalten
class Erhalten extends UeZeile {
  final String runde;
  final int platz, s;
  const Erhalten(this.runde, this.platz, this.s);
  @override
  String toLine() => 'Q$runde${b64[platz]}$s';
}

/// `B<e><p><b><n>` – Befehl b an Platz p, n = Befehlszähler
class Befehl extends UeZeile {
  final String runde;
  final int platz, n;
  final PaBefehl befehl;
  const Befehl(this.runde, this.platz, this.befehl, this.n);
  @override
  String toLine() => 'B$runde${b64[platz]}${befehl.code}$n';
}
