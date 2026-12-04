# BOSTAK-Sens – Hinweise für die Weiterentwicklung (zuerst lesen)

Privates Open-Source-Projekt (unkommerziell), Schwester-App von BOSTAK (Repo `Andi-MeTa/MeshTak`).
Früher hießen die Apps MeshTAK und MeshTAK-Sens (umbenannt 04.12.2026). Im Code bleiben interne Namen wie
`meshtak_sens` (Paket, App-Kennung `de.tzx.meshtak_sens`), `MeshTakSymbole`, Kanal „MTAK-PA“ und `application/vnd.meshtak` –
sie gehören zum Format bzw. zur Installation und ändern sich nur mit MeshTak/BOSTAK gemeinsam.
Sens simuliert einen **Pressluftatmer** (Atemschutzgerät): Druck am Manometer, Veratmung im Zeitraffer,
Restdruckwarnung bei 55 bar. Es meldet Druck (als Heartbeat je Takt), Rückzug und Notsignal über **Meshtastic (Kanal 7)** an die
Atemschutzüberwachung in BOSTAK. Anmelden mit dem NFC-Chip „Person“ (nur Atemschutzgeräteträger).
Der Nutzer baut nicht selbst: Jede Änderung wird über GitHub Actions gebaut, er lädt die APK aus dem Release.

## Wo was liegt

```
flutter/                 die App (Flutter, nur Android)
  lib/main.dart          Start
  lib/app.dart           globale Objekte (funk, geraet, signal), Einstellungen speichern, Takt jede Sekunde
  lib/protokoll.dart     kleines Funk-Protokoll zum Nachsehen
  lib/pa/                KERN – das simulierte Gerät, ohne Oberfläche (testbar):
                         format (Funkformat TZA2, Port 256: Gerät D/d, A, R, X, N; Überwachung H, K, Q, B), atmung (Veratmung, Belastung, Zeitraffer,
                         Restdruck 55 bar), flasche (Flaschen 1x6.8/300 …), geraet (Zustand, Meldungen,
                         Anmelden A → K mit Platz, Takt D/d aus der Sammelbake, Ereignisse bis Q, Notsignal/Rückzug mit Vorrang,
                         Selbstheilung, „Verbindung verloren“ nach 3 Takten + 15 s, Befehle),
                         signal_android (Töne/Vibration über Kanal „sens/signal“)
  lib/mesh/              Meshtastic über Bluetooth: pb, meshtastic, ble_link (übernommen aus BOSTAK),
                         funk (Kanal 7 „MTAK-PA“ hart einrichten, nur gekoppelt mit Schlüssel der Überwachung, Senden auf Port 256 mit 2,5 s Abstand,
                         Vorrang vorn in der Warteschlange, Sendezeit-Limit melden, Empfang),
                         funk_schutz (nie offen funken: offene Schlüssel erkennen, ungekoppelt nichts, Einsatzkanal auf
                         Platz 0 + Smart Position aus der Kopplung – reine Rechnung `einrichtung()`),
                         funk_log (Logdatei funk_log.jsonl: jedes Paket Handy ↔ Funkgerät als JSON-Zeile, Zählung
                         „über Funk“), wiederverbinden (Funkgerät weg: Warnton, von selbst neu verbinden)
  lib/nfc/               chip (Format MTC1: Person mit Merkmal AGT, Atemschutzgerät, Kopplung K mit Einsatzkanal Platz 0), leser (nfc_manager, Android;
                         NfcDauer liest, solange Sens im Vordergrund ist, meldet den Lesemodus nach Rückkehr/Fokus neu an,
                         Rückfallnetz über Kanal „sens/nfc“), anwenden (was ein Scan bewirkt)
  lib/ui/                theme (Design wie BOSTAK), symbole (eigene Symbole wie in BOSTAK: `Symbole.atemschutz` = Flasche + Vollmaske), start_screen (Hauptbildschirm), manometer (zum Drehen),
                         status_kopf (Warnungen + Kacheln: oben groß Träger und Atemschutzgerät mit Kennung/Modell/Flasche, darunter Funk/Überwachung), anmelden_sheet (NFC-Chip,
                         „Üben ohne Chip“), verbinden_sheet (Funkgerät), einstellungen_screen, protokoll_screen,
                         hinweis (Hinweis-Streifen unter der Titelleiste),
                         rueckzug_alarm (Rückzug befohlen: Vollbild rot blinkend über allem, bis „Verstanden“),
                         koppeln_sheet („Mit Atemschutzüberwachung koppeln“: Schlüssel für Kanal 7 per NFC oder QR)
  assets/fonts/          meshtak_symbole.ttf – Symbol-Schrift aus MeshTak (dort erzeugt mit tool/symbole.py, CC0), nur kopieren
  assets/icon/           App-Symbol (Vorschlag B „Funkwellen“), Vorlage docs/logo/sens-logo.svg
  test/                  format_test (Funkformat TZA2, Paket Port 256/Vorrang), chip_test (NFC-Chips, Flaschen), geraet_test (Veratmung,
                         Restdruck, Takt/Bake, Anmelden A/K, Vorrang, Wiederholen, Verbindung verloren, Befehle),
                         bedienung_test (Manometer drehen, Hauptbildschirm mit Warnung, Atemschutzgerät groß neben dem Träger),
                         chip_anwenden_test (Person/Gerät scannen, kein Selbst-Öffnen),
                         symbole_test (Symbol-Schrift wird mitgeliefert: uses-material-design + MeshTakSymbole in pubspec.yaml, nirgends Icons.masks),
                         funk_log_test (Logdatei, über Funk oder nur Bluetooth), wiederverbinden_test,
                         kopplung_test (MTC1|K lesen, ungültige ablehnen, nur im Fenster koppeln),
                         nfc_leser_test (Rückfallnetz, Fokus zurück, Android-Teil),
                         funk_schutz_test (nie offen funken, Kopplung mit Platz 0, Smart Position),
                         sicherheit_test (keine Android-Sicherung, Bau ohne liegenden GitHub-Schlüssel, Flutter fest, kein Kanal-Link)
  tool/patch_platforms.py  ergänzt den von `flutter create` erzeugten Android-Ordner (Rechte, Töne, Signatur,
                         NFC-Rückfallnetz: Vordergrund-Zustellung, solange Sens vorne ist – kein Eintrag im Manifest,
                         keine Android-Sicherung der App-Daten: Kopplung mit Schlüsseln bleibt auf dem Handy)
docs/                    funkformat.md (Kurzfassung), entscheidungen.md, sicherheit-<datum>.md (Sicherheitsprüfungen: Befunde, offene Punkte), logo/sens-logo.svg
keystore/                feste Test-Signatur (Updates ohne Neuinstallation)
```

## Regeln

- **Sprache:** Oberfläche, Kommentare, Commits und Antworten auf Deutsch. Kurze, klare Sätze. Andi ist Anfänger.
- **Formate gehören MeshTak:** Funkformat = `docs/atemschutz-funk.md`, Chip-Format = `docs/nfc-format.md` im
  MeshTak-Repo. Sens richtet sich danach und ändert sie nie allein. Änderung nötig → im MeshTak-Repo abstimmen,
  dann `lib/pa/format.dart` bzw. `lib/nfc/chip.dart` und `docs/funkformat.md` hier anpassen, Test in `test/`.
- **Funk ist knapp:** nur Kanal 7, eine Zeile ≤ 200 Byte, 2,5 s Abstand. Kein Matrix, keine Lagedaten.
- **Nie offen funken:** ohne Kopplung kein Senden, nie selbst einen offenen Kanal einrichten (`mesh/funk_schutz.dart`).
- **Design:** „Vorsorge beginnt zu Hause“ – Farben/Bausteine nur aus `lib/ui/theme.dart`. Kein Text auf Orange
  außer Navy, Bedeutung nie nur über Farbe (Warnungen immer mit Symbol und Text). Abbrechen/Bestätigen mit
  `AbbrechenKnopf`/`OkKnopf`. Hinweise mit `zeigeHinweis()` (Streifen oben), nie SnackBar.
- **Knopf-Farben:** Bei `FilledButton` mit eigener Farbe die Schrift-/Symbolfarbe ausdrücklich setzen – das Thema
  setzt sonst Navy durch (gesehen mit Flutter 3.50).
- **Gerät-Logik ohne Oberfläche:** Alles Zeitabhängige in `lib/pa/geraet.dart` mit austauschbarer Uhr, damit Tests
  Minuten in Sekunden durchspielen.
- **NFC:** Sens liest Chips, solange es offen ist (auch auf dem Hauptbildschirm), und öffnet sich nie selbst durch
  einen Chip – kein NFC-Eintrag im Manifest (`chip_anwenden_test` prüft das).
- **Symbole:** `pubspec.yaml` braucht `flutter: uses-material-design: true`, sonst fehlen in der APK alle Icons
  (Android zeigt fremde Schriftzeichen). Nie entfernen – `symbole_test` prüft das.
- **Atemschutz-Symbol:** immer `Symbole.atemschutz` (`ui/symbole.dart`), nie `Icons.masks` (FFP-Maske). Eigene
  `IconData` nur in `ui/symbole.dart`; neue Symbole im MeshTak-Repo zeichnen und die Schrift hierher kopieren.
- **Dateigröße:** unter ca. 400 Zeilen halten.

## Bauen und prüfen

- Push mit Änderung unter `flutter/` → GitHub Actions (`.github/workflows/flutter.yml`): **nur prüfen**
  (`flutter analyze`, `flutter test`) – auch auf **main**. Ein Merge baut keine APK.
- **APK nur gesammelt:** „Run workflow“ (Häkchen APK) auf main → Release **sens-aktuell** mit `BOSTAK-Sens.apk`. Das löst der
  Koordinator für eine neue Beta aus, nicht ein Thread. „[apk]“ in der Commit-Nachricht nur, wenn Andi es
  ausdrücklich will (Zweig → Release **sens-<zweig>**, eigene App-Kennung „Sens <Zweig>“).
  Gelöschter Zweig → `release-cleanup.yml` löscht das Release.
- Nach dem Build: Analyse (nur „info“ erlaubt), Testanzahl, und dass das Release den neuen Stand nennt.

## Sparsam bauen (Pflicht – Andi zahlt die Actions-Minuten selbst)

- Erst lokal prüfen, dann pushen (Flutter lässt sich in der Entwicklungsumgebung nach `/tmp/flutter` klonen).
- Wenige Pushes, Arbeit sammeln. Reine Doku-Änderungen bauen nichts.
- Lieber selten eine große Beta als viele kleine APKs. Kein `upload-artifact`, keine macOS-/Windows-Läufe.
- Scheitern Läufe nach 1–3 Sekunden ohne einen Schritt, sind meist die Minuten aufgebraucht: nicht neu starten,
  Andi Bescheid geben.

## Arbeitsweise

- Ein Chat = ein Zweig = ein Thema. Fertig → Pull Request nach `main`, Prüfung grün.
- Entscheidungen mit einem Satz in `docs/entscheidungen.md` festhalten (neueste oben).

## Abschluss – vor jedem Push prüfen

1. Stimmt „Wo was liegt“ oben noch?
2. Funk- oder Chip-Format berührt → mit MeshTak abgestimmt, `docs/funkformat.md` und Test angepasst?
3. Grundsätzliche Entscheidung → ein Satz in `docs/entscheidungen.md`.
4. Im Commit bzw. Pull Request sagen, welche Doku angepasst wurde.
