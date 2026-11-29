// NFC-Chips lesen (Format MTC1, maßgeblich: docs/nfc-format.md im MeshTak-Repo).
// Sens braucht nur zwei Arten:
//   Person:          MTC1|P|id|org|funktion|name|heim|merkmale     (merkmale mit Komma, AGT = Atemschutzgeräteträger)
//   Atemschutzgerät: MTC1|A|id|nr|modell|flasche|org|heim          (flasche z. B. 1x6.8/300)
//   Kopplung:        MTC1|K|id|kanal|schlüssel|src|zeitS[|kanal0|schlüssel0]
//                    (kein Aufkleber: das Tablet der Überwachung spielt ihn per NFC vor oder zeigt ihn als QR-Code;
//                    Schlüssel 32 oder 16 Byte Base64; kanal0/schlüssel0 = privater Einsatzkanal für Platz 0, optional)
// Auf dem Chip steht die Zeile in einem NDEF-MIME-Eintrag „application/vnd.meshtak“; den Android-Eintrag (AAR)
// daneben übergehen wir.
import 'dart:convert';

import '../pa/flasche.dart';
import '../pa/format.dart' show parseZeit, tzTimeS;

const chipMime = 'application/vnd.meshtak';

sealed class Chip {
  final String id;
  const Chip(this.id);

  /// Zeile → Chip; null, wenn es keine MTC1-Zeile einer bekannten Art ist
  static Chip? parse(String zeile) {
    final f = zeile.trim().split('|');
    if (f.length < 3 || f[0] != 'MTC1') return null;
    String feld(int i) => f.length > i && f[i] != '-' ? f[i].trim() : '';
    switch (f[1]) {
      case 'P':
        final merkmale = feld(7).split(',').map((s) => s.trim().toUpperCase()).where((s) => s.isNotEmpty).toList();
        return PersonChip(id: f[2], org: feld(3), funktion: feld(4), name: feld(5), heim: feld(6), merkmale: merkmale);
      case 'A':
        return GeraetChip(id: f[2], nr: feld(3), modell: feld(4), flasche: Flasche.parse(feld(5)), org: feld(6), heim: feld(7));
      case 'K':
        return KopplungChip.parse(f) ?? UnbekannterChip(f[2], 'K (ungültig)');
    }
    return UnbekannterChip(f[2], f[1]);
  }

  /// Einträge einer NDEF-Nachricht (MIME-Typ und Inhalt) → Chip. Nimmt den ersten MeshTAK-Eintrag.
  static Chip? ausNdef(Iterable<({String typ, List<int> inhalt})> eintraege) {
    for (final e in eintraege) {
      if (e.typ.toLowerCase() != chipMime) continue;
      final c = parse(utf8.decode(e.inhalt, allowMalformed: true));
      if (c != null) return c;
    }
    return null;
  }
}

class PersonChip extends Chip {
  final String org, funktion, name, heim;
  final List<String> merkmale;
  const PersonChip({required String id, this.org = '', this.funktion = '', required this.name, this.heim = '', this.merkmale = const []}) : super(id);

  /// Atemschutzgeräteträger – nur diese Personen lassen sich am Gerät anmelden
  bool get agt => merkmale.contains('AGT');
}

class GeraetChip extends Chip {
  final String nr, modell, org, heim;
  final Flasche? flasche;
  const GeraetChip({required String id, required this.nr, this.modell = '', this.flasche, this.org = '', this.heim = ''}) : super(id);
}

/// MeshTAK-Chip anderer Art (Organisation, Einheit, Sensor …) – für Sens ohne Bedeutung
class UnbekannterChip extends Chip {
  final String art;
  const UnbekannterChip(super.id, this.art);
}

/// Kopplung mit der Atemschutzüberwachung: Name und Schlüssel für Kanal 7 (docs/nfc-format.md „Kopplung“)
class KopplungChip extends Chip {
  /// Kanalname im Funkgerät, höchstens 11 Zeichen
  final String kanal;

  /// Kanalschlüssel (PSK), 32 Byte (AES-256) oder 16 Byte (AES-128)
  final List<int> psk;

  /// Name der Überwachung, nur zur Anzeige
  final String src;

  /// wann der Schlüssel erzeugt wurde
  final DateTime? zeit;

  /// Einsatzkanal für Platz 0 (Primärkanal) – null, wenn die Überwachung keinen privaten mitgibt (ältere MeshTAK)
  final String? kanal0;
  final List<int>? psk0;

  const KopplungChip({required String id, required this.kanal, required this.psk, this.src = '', this.zeit, this.kanal0, this.psk0}) : super(id);

  /// bringt die Kopplung den Einsatzkanal für Platz 0 mit?
  bool get mitEinsatzkanal => kanal0 != null && psk0 != null;

  static KopplungChip? parse(List<String> f) {
    if (f.length < 5 || !RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(f[2])) return null;
    final kanal = f[3].trim();
    if (kanal.isEmpty || kanal == '-' || kanal.length > 11) return null;
    List<int> psk;
    try {
      psk = base64.decode(f[4].trim());
    } catch (_) {
      return null;
    }
    if (_offen(psk)) return null;
    String g(int i) => i < f.length && f[i] != '-' ? f[i].trim() : '';
    // Platz 0: nur übernehmen, wenn Name und privater Schlüssel stimmen – sonst ohne Einsatzkanal (Warnung in Sens)
    String? kanal0;
    List<int>? psk0;
    final n0 = g(7);
    if (n0.isNotEmpty && utf8.encode(n0).length <= 11) {
      try {
        final p = base64.decode(g(8));
        if (!_offen(p)) (kanal0, psk0) = (n0, p);
      } catch (_) {}
    }
    return KopplungChip(id: f[2].toLowerCase(), kanal: kanal, psk: psk, src: g(5), zeit: parseZeit(g(6)), kanal0: kanal0, psk0: psk0);
  }

  // gleiche Prüfung wie schluesselOffen in mesh/funk_schutz.dart (hier ohne Abhängigkeit zum Funk)
  static bool _offen(List<int> p) =>
      (p.length != 16 && p.length != 32) || p.every((b) => b == 0) || (p.length == 16 && _std.every((i) => p[i] == _stdBytes[i]));
  static const _stdBytes = [0xd4, 0xf1, 0xbb, 0x3a, 0x20, 0x29, 0x07, 0x59, 0xf0, 0xbc, 0xff, 0xab, 0xcf, 0x4e, 0x69];
  static final _std = List.generate(15, (i) => i);

  /// Zeile wie gelesen (zum Speichern auf dem Handy)
  String get zeile => [
        'MTC1', 'K', id, kanal, base64.encode(psk), src.isEmpty ? '-' : src, zeit == null ? '-' : tzTimeS(zeit!),
        if (mitEinsatzkanal) ...[kanal0!, base64.encode(psk0!)],
      ].join('|');
}
