// Farben und Stil nach dem Designsystem „Vorsorge beginnt zu Hause“ (wie MeshTAK, flutter/lib/ui/theme.dart)
import 'package:flutter/material.dart';

const navy = Color(0xFF14213D), navyRaised = Color(0xFF1E2D4F);
const orange = Color(0xFFE8742A), orangeSoft = Color(0xFFF2954F), rust = Color(0xFFA3471A);
const surface = Color(0xFFF6F3EC), surfaceAlt = Color(0xFFE9E3D5), card = Color(0xFFFBFAF6), line = Color(0xFFDDD6C8);
const ink = Color(0xFF3E4A5E), muted = Color(0xFF5B6577), onDark = Color(0xFFC9D2E0);
const red = Color(0xFFB3261E), green = Color(0xFF2F5D50);

ThemeData buildTheme() {
  final cs = ColorScheme.fromSeed(seedColor: navy, primary: navy, secondary: orange, surface: surface, error: red);
  return ThemeData(
    colorScheme: cs,
    scaffoldBackgroundColor: surface,
    useMaterial3: true,
    appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white, elevation: 0),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: navy, textStyle: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w700, fontSize: 16), minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: navy, side: const BorderSide(color: navy, width: 1.5), minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), filled: true, fillColor: card),
    snackBarTheme: const SnackBarThemeData(backgroundColor: navy, actionTextColor: orange, behavior: SnackBarBehavior.floating),
  );
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(text.toUpperCase(), style: const TextStyle(color: rust, fontWeight: FontWeight.w700, letterSpacing: 1.2, fontSize: 12.5)),
      );
}

/// Tablets: Listen und Formulare mittig und höchstens [max] breit, statt über die ganze Breite gezogen.
/// Auf dem Handy (schmaler als [max]) ändert sich nichts.
class Lesebreite extends StatelessWidget {
  final Widget child;
  final double max;
  const Lesebreite({super.key, required this.child, this.max = 760});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final pad = c.maxWidth > max ? (c.maxWidth - max) / 2 : 0.0;
        return Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: child);
      });
}

/// Einheitliche Bildsprache für Ja/Nein in der ganzen App:
/// Abbrechen = Kreis mit X (`Icons.cancel_outlined`), Bestätigen = Haken (`Icons.check`).
/// Bestätigen behält seinen Text (er sagt, was passiert). Texte brechen nie um – zu lange Wörter werden kleiner.
const abbrechenIcon = Icons.cancel_outlined, okIcon = Icons.check;

Widget _einzeilig(String text, {Color? farbe}) => FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false, style: farbe == null ? null : TextStyle(color: farbe)));

/// „Abbrechen“: überall nur der Kreis mit X, gleich groß wie die anderen Knöpfe (48 hoch). So passen Abbrechen
/// und Bestätigen auch auf schmalen Handys nebeneinander. Das Wort steht im Tooltip (lange drücken) und für
/// Vorlese-Programme. `mitText: true` nur, wenn Abbrechen allein steht (z. B. während eines Downloads).
class AbbrechenKnopf extends StatelessWidget {
  final VoidCallback? onPressed;
  final String text;
  final bool mitText;
  const AbbrechenKnopf({super.key, required this.onPressed, this.text = 'Abbrechen', this.mitText = false});
  @override
  Widget build(BuildContext context) {
    if (mitText) return OutlinedButton.icon(onPressed: onPressed, icon: const Icon(abbrechenIcon), label: _einzeilig(text));
    return Tooltip(
      message: text,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(minimumSize: const Size(56, 48), padding: const EdgeInsets.symmetric(horizontal: 12)),
        child: Icon(abbrechenIcon, size: 26, semanticLabel: text),
      ),
    );
  }
}

/// Bestätigen (Übernehmen, Speichern, Senden …): Haken und Text auf Orange.
/// `gefahr: true` für Löschen/Zurücknehmen: rot mit weißer Schrift, Haken bleibt.
class OkKnopf extends StatelessWidget {
  final VoidCallback? onPressed;
  final String text;
  final IconData icon;
  final bool gefahr;
  const OkKnopf({super.key, required this.onPressed, required this.text, this.icon = okIcon, this.gefahr = false});
  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: onPressed,
        style: gefahr ? FilledButton.styleFrom(backgroundColor: red, foregroundColor: Colors.white) : null,
        // Farbe ausdrücklich: das Thema setzt sonst Navy auch auf Rot durch
        icon: Icon(icon, color: gefahr ? Colors.white : null),
        label: _einzeilig(text, farbe: gefahr ? Colors.white : null),
      );
}
