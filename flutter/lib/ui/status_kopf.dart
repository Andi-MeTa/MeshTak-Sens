// Oben auf dem Hauptbildschirm: Warnungen (Funkgerät getrennt, Rückzug, Verbindung verloren) und drei Zustände
// (Person, Funkgerät, Überwachung). Bedeutung immer mit Symbol und Text, nie nur über Farbe.
import 'package:flutter/material.dart';

import '../app.dart';
import '../pa/atmung.dart';
import 'theme.dart';

class Warnungen extends StatelessWidget {
  const Warnungen({super.key});
  // eigener Listener: als const-Widget baut es sonst nicht mit dem Bildschirm neu
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([geraet, funk, funk.wieder]), builder: (context, _) => _warnungen());

  Widget _warnungen() {
    final g = geraet;
    return Column(children: [
      if (funk.getrennt)
        _Warnung(
          icon: Icons.bluetooth_disabled,
          titel: 'FUNKGERÄT GETRENNT',
          text: 'Sens verbindet neu${funk.wieder.versuche > 0 ? ' (Versuch ${funk.wieder.versuche})' : ''}. Funkgerät an und in der Nähe? Bis dahin geht keine Meldung raus.',
          knopf: 'Aufhören',
          onKnopf: funk.trennen,
        ),
      if (g.rueckzugBefohlen)
        _Warnung(
          icon: Icons.campaign,
          titel: 'RÜCKZUG BEFOHLEN',
          text: 'Die Atemschutzüberwachung ruft den Trupp zurück.',
          knopf: 'Verstanden',
          onKnopf: g.rueckzugQuittieren,
        ),
      if (g.restdruckWarnung)
        const _Warnung(icon: Icons.warning_amber, titel: 'RESTDRUCK – RÜCKZUG', text: 'Unter $restdruck bar. Sofort den Rückweg antreten.'),
      if (g.leer) const _Warnung(icon: Icons.block, titel: 'FLASCHE LEER', text: 'Kein Druck mehr. Flasche füllen oder Druck am Manometer einstellen.'),
      if (g.notsignal)
        _Warnung(
          icon: Icons.sos,
          titel: 'NOTSIGNAL GESENDET',
          text: g.notsignalOffen ? 'Geht mit Vorrang an die Überwachung, bis sie es bestätigt.' : 'Die Überwachung hat das Notsignal erhalten.',
          knopf: 'Beenden',
          onKnopf: g.notsignalBeenden,
        ),
      if (g.verbindungVerloren)
        _Warnung(icon: Icons.portable_wifi_off, titel: 'VERBINDUNG VERLOREN', text: 'Seit ${g.verlorenNach.inSeconds} Sekunden hört Sens die Atemschutzüberwachung nicht. Rückzug nur über Sprechfunk.'),
    ]);
  }
}

class _Warnung extends StatelessWidget {
  final IconData icon;
  final String titel, text;
  final String? knopf;
  final VoidCallback? onKnopf;
  const _Warnung({required this.icon, required this.titel, required this.text, this.knopf, this.onKnopf});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: red, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Icon(icon, color: Colors.white, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titel, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
              Text(text, style: const TextStyle(color: Colors.white, fontSize: 14)),
            ]),
          ),
          if (knopf != null)
            FilledButton(
              onPressed: onKnopf,
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: red),
              child: Text(knopf!, style: const TextStyle(color: red)),
            ),
        ]),
      );
}

/// Drei Zustände in einer Zeile: Wer trägt das Gerät, Funkgerät, Bestätigung der Überwachung
class Zustaende extends StatelessWidget {
  final VoidCallback onPerson, onFunk;
  const Zustaende({super.key, required this.onPerson, required this.onFunk});

  @override
  Widget build(BuildContext context) {
    final g = geraet, f = funk;
    final q = g.letzteBestaetigung;
    final String ueText;
    final IconData ueIcon;
    final Color ueFarbe;
    if (!g.angemeldet) {
      ueText = g.platz != null && g.hoert ? 'Verbunden, ohne Träger' : 'Erst anmelden';
      ueIcon = g.platz != null && g.hoert ? Icons.link : Icons.hourglass_empty;
      ueFarbe = g.platz != null && g.hoert ? green : muted;
    } else if (g.verbindungVerloren) {
      ueText = 'Verloren';
      ueIcon = Icons.link_off;
      ueFarbe = red;
    } else if (q == null) {
      ueText = f.bereit ? 'Warte auf Antwort' : 'Ohne Funk (Übung)';
      ueIcon = f.bereit ? Icons.hourglass_top : Icons.school_outlined;
      ueFarbe = muted;
    } else {
      final s = DateTime.now().difference(q).inSeconds;
      ueText = 'Gehört vor ${s < 60 ? '$s s' : '${s ~/ 60} min'}';
      ueIcon = Icons.verified;
      ueFarbe = green;
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: _Kachel(
          icon: g.angemeldet ? Icons.person : Icons.nfc,
          titel: 'Träger',
          text: g.angemeldet ? g.person : 'Anmelden',
          farbe: g.angemeldet ? green : orange,
          onTap: onPerson,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: _Kachel(
          icon: f.bereit ? Icons.cell_tower : Icons.bluetooth_disabled,
          titel: 'Funk',
          text: f.verbunden || f.getrennt ? f.zustand : 'Verbinden',
          farbe: f.bereit ? green : f.getrennt ? red : f.verbunden && f.gekoppelt ? muted : orange,
          onTap: onFunk,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(child: _Kachel(icon: ueIcon, titel: 'Überwachung', text: ueText, farbe: ueFarbe)),
    ]);
  }
}

class _Kachel extends StatelessWidget {
  final IconData icon;
  final String titel, text;
  final Color farbe;
  final VoidCallback? onTap;
  const _Kachel({required this.icon, required this.titel, required this.text, required this.farbe, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: farbe == orange ? orange : line, width: farbe == orange ? 2 : 1)),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, size: 20, color: farbe == orange ? rust : farbe),
                const SizedBox(width: 6),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(titel.toUpperCase(), maxLines: 1, style: const TextStyle(fontSize: 11, color: rust, fontWeight: FontWeight.w700, letterSpacing: 0.8)))),
              ]),
              const SizedBox(height: 4),
              Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: ink, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}
