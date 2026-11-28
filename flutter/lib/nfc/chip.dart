// NFC-Chips lesen (Format MTC1, maßgeblich: docs/nfc-format.md im MeshTak-Repo).
// Sens braucht nur zwei Arten:
//   Person:          MTC1|P|id|org|funktion|name|heim|merkmale     (merkmale mit Komma, AGT = Atemschutzgeräteträger)
//   Atemschutzgerät: MTC1|A|id|nr|modell|flasche|org|heim          (flasche z. B. 1x6.8/300)
// Auf dem Chip steht die Zeile in einem NDEF-MIME-Eintrag „application/vnd.meshtak“; den Android-Eintrag (AAR)
// daneben übergehen wir.
import 'dart:convert';

import '../pa/flasche.dart';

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
