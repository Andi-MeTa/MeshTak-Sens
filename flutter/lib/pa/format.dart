// Funkformat Atemschutzgerät ↔ Atemschutzüberwachung (TZA1).
// Maßgeblich ist docs/atemschutz-funk.md im MeshTak-Repo; Kurzfassung in docs/funkformat.md hier.
//   Gerät:       TZA1|P|gerät|seq|druck|ereignis|person|zeitS[|pid][|flasche]
//   Überwachung: TZA1|Q|gerät|seq|zeitS|src         Meldung seq erhalten
//                TZA1|B|gerät|befehl|zeitS|src      Befehl: R Rückzug befohlen, D Druck abfragen
import 'dart:convert';

const vorsatz = 'TZA1';
const maxBytes = 200;

/// Ereignisse der Gerätezeile P
enum PaEreignis {
  anmeldung('A', 'Anmeldung'),
  lebenszeichen('L', 'Lebenszeichen'),
  druck('D', 'Druck'),
  rueckzug('R', 'Rückzug'),
  abmeldung('X', 'Abmeldung'),
  notsignal('N', 'Notsignal');

  final String code, text;
  const PaEreignis(this.code, this.text);
  static PaEreignis? vonCode(String c) => values.where((e) => e.code == c).firstOrNull;

  /// wird wiederholt, bis die Überwachung bestätigt (Lebenszeichen und Druck nicht)
  bool get bisQ => this == anmeldung || this == rueckzug || this == abmeldung || this == notsignal;
}

/// Zeit mit Sekunden wie in MeshTAK (tzTimeS): JJMMTTThhmmssZ in UTC, z. B. 261128T123015Z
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

/// seq läuft von 0 bis 9999 und beginnt dann wieder bei 0
int naechsteSeq(int seq) => (seq + 1) % 10000;

/// Meldung des Atemschutzgeräts
class PaZeile {
  final String geraet;
  final int seq;
  final int druck; // bar
  final PaEreignis ereignis;
  final String person; // leer = niemand angemeldet
  final DateTime zeit;
  final String? pid, flasche; // nur bei Anmeldung
  const PaZeile({required this.geraet, required this.seq, required this.druck, required this.ereignis, required this.person, required this.zeit, this.pid, this.flasche});

  String toLine() {
    var p = sauber(person);
    if (p.isEmpty) p = '-';
    final anm = ereignis == PaEreignis.anmeldung;
    final rest = [
      if (anm && (pid != null || flasche != null)) pid ?? '-',
      if (anm && flasche != null) flasche!,
    ];
    String z() => [vorsatz, 'P', geraeteNr(geraet), seq, druck.clamp(0, 999), ereignis.code, p, tzTimeS(zeit), ...rest].join('|');
    // Name notfalls kürzen, damit die Zeile auf Funk passt (Umlaute zählen doppelt)
    while (utf8.encode(z()).length > maxBytes && p.length > 1) {
      p = p.substring(0, p.length - 1);
    }
    return z();
  }

  static PaZeile? parse(String line) {
    final f = line.trim().split('|');
    if (f.length < 8 || f[0] != vorsatz || f[1] != 'P') return null;
    final seq = int.tryParse(f[3]), druck = int.tryParse(f[4]), e = PaEreignis.vonCode(f[5]), t = parseZeit(f[7]);
    if (f[2].isEmpty || seq == null || druck == null || e == null || t == null) return null;
    String? opt(int i) => f.length > i && f[i] != '-' && f[i].isNotEmpty ? f[i] : null;
    return PaZeile(geraet: f[2], seq: seq, druck: druck, ereignis: e, person: f[6] == '-' ? '' : f[6], zeit: t, pid: opt(8), flasche: opt(9));
  }
}

/// Bestätigung der Atemschutzüberwachung
class QZeile {
  final String geraet;
  final int seq;
  final DateTime zeit;
  final String src;
  const QZeile({required this.geraet, required this.seq, required this.zeit, this.src = '-'});

  String toLine() => [vorsatz, 'Q', geraeteNr(geraet), seq, tzTimeS(zeit), src.isEmpty ? '-' : sauber(src)].join('|');

  static QZeile? parse(String line) {
    final f = line.trim().split('|');
    if (f.length < 5 || f[0] != vorsatz || f[1] != 'Q') return null;
    final seq = int.tryParse(f[3]), t = parseZeit(f[4]);
    if (f[2].isEmpty || seq == null || t == null) return null;
    return QZeile(geraet: f[2], seq: seq, zeit: t, src: f.length > 5 ? f[5] : '-');
  }
}

/// Befehl der Atemschutzüberwachung an ein Gerät
enum PaBefehl {
  rueckzug('R'),
  druckAbfragen('D');

  final String code;
  const PaBefehl(this.code);
}

class BZeile {
  final String geraet;
  final PaBefehl befehl;
  final DateTime zeit;
  final String src;
  const BZeile({required this.geraet, required this.befehl, required this.zeit, this.src = '-'});

  String toLine() => [vorsatz, 'B', geraeteNr(geraet), befehl.code, tzTimeS(zeit), src.isEmpty ? '-' : sauber(src)].join('|');

  static BZeile? parse(String line) {
    final f = line.trim().split('|');
    if (f.length < 5 || f[0] != vorsatz || f[1] != 'B') return null;
    final b = PaBefehl.values.where((b) => b.code == f[3]).firstOrNull, t = parseZeit(f[4]);
    if (f[2].isEmpty || b == null || t == null) return null;
    return BZeile(geraet: f[2], befehl: b, zeit: t, src: f.length > 5 ? f[5] : '-');
  }
}
