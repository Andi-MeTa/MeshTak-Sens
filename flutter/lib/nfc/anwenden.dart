// Was passiert, wenn ein Chip gescannt wird – egal ob auf dem Hauptbildschirm oder im Fenster „Anmelden“.
//   Person mit Merkmal AGT → anmelden (ist schon jemand angemeldet: erst abmelden)
//   Person ohne AGT        → abgelehnt
//   Atemschutzgerät        → Gerätenummer, Modell und Flasche übernehmen (nur ohne angemeldete Person)
//   Kopplung (K)           → nur Hinweis; übernommen wird sie nur im Fenster „Mit Atemschutzüberwachung koppeln“
// Ohne Oberfläche, damit es sich testen lässt.
import '../pa/geraet.dart';
import 'chip.dart';
import 'leser.dart';

typedef ChipErgebnis = ({String text, bool fehler, bool angemeldet, bool geraetGeaendert});

ChipErgebnis chipAnwenden(Scan s, PaGeraet g) {
  final c = s.chip;
  switch (c) {
    case PersonChip() when c.agt:
      final name = c.name.isEmpty ? 'ohne Namen' : c.name;
      if (g.angemeldet) {
        if (g.personId != null && g.personId == c.id) {
          return (text: '${g.person} ist schon angemeldet.', fehler: false, angemeldet: false, geraetGeaendert: false);
        }
        return (text: '${g.person} ist noch angemeldet. Erst abmelden (Gerät ablegen), dann $name anmelden.', fehler: true, angemeldet: false, geraetGeaendert: false);
      }
      g.anmelden(name, chipId: c.id);
      return (text: '${g.person} ist angemeldet – das Gerät sendet jetzt.', fehler: false, angemeldet: true, geraetGeaendert: false);
    case PersonChip():
      return (
        text: '${c.name.isEmpty ? 'Diese Person' : c.name} ist nicht als Atemschutzgeräteträger eingetragen. Anmelden geht nur mit dem Merkmal „Atemschutzgeräteträger“ auf dem Chip.',
        fehler: true,
        angemeldet: false,
        geraetGeaendert: false,
      );
    case GeraetChip():
      if (g.angemeldet) {
        return (text: 'Gerät wechseln geht erst nach dem Abmelden.', fehler: true, angemeldet: false, geraetGeaendert: false);
      }
      if (c.nr.isNotEmpty) g.geraet = c.nr;
      g.modell = c.modell;
      if (c.flasche != null) g.setzeFlasche(c.flasche!);
      return (
        text: 'Geräte-Chip übernommen: ${g.geraet}${c.modell.isEmpty ? '' : ', ${c.modell}'}, Flasche ${g.flasche.text}. Jetzt den Personen-Chip scannen.',
        fehler: false,
        angemeldet: false,
        geraetGeaendert: true,
      );
    case KopplungChip():
      // Kopplung nur bewusst über „Mit Atemschutzüberwachung koppeln“ (koppeln_sheet.dart)
      return (text: 'Das ist die Kopplung der Atemschutzüberwachung${c.src.isEmpty ? '' : ' ${c.src}'}. Zum Übernehmen in Sens „Mit Atemschutzüberwachung koppeln“ drücken und das Handy noch einmal an das Tablet halten.', fehler: true, angemeldet: false, geraetGeaendert: false);
    case UnbekannterChip():
      return (text: 'Das ist weder ein Personen- noch ein Geräte-Chip (Art „${c.art}“).', fehler: true, angemeldet: false, geraetGeaendert: false);
    case null:
      return (text: s.fehler ?? 'Chip nicht lesbar.', fehler: true, angemeldet: false, geraetGeaendert: false);
  }
}
