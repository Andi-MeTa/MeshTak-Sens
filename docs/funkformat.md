# Funkformat Atemschutz (TZA2) – Kurzfassung für Sens

**Maßgeblich ist `docs/atemschutz-funk.md` im MeshTak-Repo** (gemeinsam mit der Atemschutzüberwachung).
Ändert sich dort etwas, wird `flutter/lib/pa/format.dart` hier angepasst – nie umgekehrt.

## Kanal

- **Nie offen funken (Andi 29.11.):** Ohne Kopplung sendet Sens **nichts** und richtet keinen Kanal ein (Anzeige
  „Nicht gekoppelt“). Einen offenen `MTAK-PA` (`AQ==`) von früher leert Sens; einen fremden Kanal auf Platz 7 lässt es
  dann stehen. Sens richtet nie selbst einen offenen Kanal ein. Regeln und Rechnung: `flutter/lib/mesh/funk_schutz.dart`.
- Platz **7** im Funkgerät (der letzte von 0–7; in Apps, die ab 1 zählen, „Kanal 8“), Name **`MTAK-PA`**,
  Rolle sekundär, nur mit dem Schlüssel aus der Kopplung. Sens überschreibt Platz 7 dann hart; war er anders belegt,
  kommt nur ein Hinweis (`flutter/lib/mesh/funk.dart`).
- **Gekoppelt** (Knopf „Mit Atemschutzüberwachung koppeln“): Name und Schlüssel kommen von der Überwachung als Zeile
  `MTC1|K|id|kanal|schlüssel|src|zeitS[|kanal0|schlüssel0]` – per NFC (das Tablet spielt einen NFC-Chip „Typ 4“, NDEF-MIME
  `application/vnd.meshtak`) oder als QR-Code mit demselben Text. Schlüssel 32 Byte (16 geht auch), Base64, nie `AQ==`.
  Sens richtet Platz 7 damit ein, merkt sich die Zeile und richtet sie nach jedem Neu-Verbinden wieder so ein.
  „Entkoppeln“ = Platz 7 leeren, Sens funkt nicht mehr (Platz 0 bleibt, wie er ist).
- **Platz 0 (Einsatzkanal):** Bringt die Kopplung `kanal0`/`schlüssel0` mit (seit MeshTAK PR #123), setzt Sens ihn als
  Primärkanal mit Standort in voller Genauigkeit (`position_precision` 32) und stellt „Smart Position“ ein
  (spätestens 180 s, ab 100 m, frühestens 30 s; die übrige Standort-Einstellung bleibt Byte für Byte). Darüber sendet
  das Funkgerät seinen eigenen Standort, Akku und Namen – jetzt nur noch verschlüsselt. Fehlt `kanal0` (ältere
  MeshTAK) und ist Platz 0 offen, warnt Sens „Platz 0 offen“. Offene oder kaputte `kanal0`-Angaben verwirft Sens.
  Test: `flutter/test/funk_schutz_test.dart`. Maßgeblich: `docs/atemschutz-funk.md` „Koppeln“ und
  `docs/nfc-format.md` „Kopplung (MTC1|K)“ im MeshTak-Repo. Test: `flutter/test/kopplung_test.dart`.
- **Datenpaket auf Port `PRIVATE_APP` (256)** an alle auf Kanal 7 – keine Textnachricht mehr, damit Funkgeräte mit
  Bildschirm die Telemetrie nicht anzeigen. Inhalt kurz, UTF-8, ohne Zeilenumbruch, ≤ 200 Byte, mindestens 2,5 s Abstand.
  Pakete auf Port 256 von anderen Plätzen verwirft Sens.
- **Kein Weiterleiten** (Hop-Limit 0, Feld nicht gesetzt) – außer **Notsignal `N` und Rückzug `R`**: `want_ack` = 1,
  Priorität `ALERT` (110) und Hop-Limit ausdrücklich gesetzt (aus der LoRa-Einstellung des Funkgeräts, sonst 3, höchstens 7;
  ältere Firmware vor 2.7.19 setzt es sonst nicht selbst ein). Die gehen in Sens und im Funkgerät vorn in die Warteschlange und dürfen weitergeleitet werden.
- Meldet das Funkgerät „Sendezeit-Limit“ (Routing-Fehler 9), zeigt Sens „Funkgerät sendet nicht mehr – Sendezeit-Limit erreicht“.

## Format TZA2 (seit 29.11.2026, Andi: „aufs Minimum komprimiert“)

Der Code richtet sich nach `docs/atemschutz-funk.md` im MeshTak-Repo, Abschnitt „Format TZA2“ (abgestimmt mit dem
MeshTak-Thread am 29.11.). Wer sendet, steht im Meshtastic-Kopf (Knotennummer) – darum kein Name und keine Nummer im Takt.

Zeichen: `d` Druck in bar (0–999), `s` Folgezeichen `0`–`9` (zählt je neuem Ereignis A/R/X/N), `p` Platz und `e` Runde
(je ein Zeichen `A–Z a–z 0–9 - _` = 0–63), `t` Takt in Zehnersekunden, `m` Maske der gehörten Plätze
(Base64url, Zeichen k = Plätze 6k … 6k+5).

| Gerät → Überwachung | Bedeutung |
|---|---|
| `D<d>` / `d<d>` | Takt mit Druck = Heartbeat. `D` = ich höre die Bake, `d` = ich höre sie nicht |
| `A<s><d>\|nr\|pid\|name\|flasche` | Anmelden (gleich nach dem Koppeln auch ohne Person: `-`) |
| `R<s><d>` | Rückzug (Restdruck 55 bar oder Antwort auf `B…R`) – mit Vorrang |
| `X<s><d>` | Abmeldung mit Enddruck |
| `N<s><d>` | Notsignal (Knopf „Notsignal senden“) – mit Vorrang |

| Überwachung → Gerät | Bedeutung |
|---|---|
| `H<t><e><m>` | Sammelbake je Takt für alle Geräte |
| `K<e><p><s>\|nr` | Anmeldung `s` von Gerät `nr` erhalten, Platz `p` |
| `Q<e><p><s>` | Ereignis `s` von Platz `p` erhalten |
| `B<e><p><b><n>` | Befehl an Platz `p`: `R` Rückzug, `D` Druck abfragen; `n` Befehlszähler |

Beispiel: `A3300|PA-0815|9c0d1e2f|Max Muster|1x6.8/300` → `KkA3|PA-0815` → `D300` … `H3kH` … `R455` → `QkA4`.

## Verhalten in Sens

- **Erstprüfung:** Sobald das Funkgerät gekoppelt bereit ist, sendet Sens `A` (auch ohne Person). Kommt `K` (nur wenn
  `nr` passt und `s` zum offenen `A` gehört), sendet Sens sofort `D` – damit wissen beide Seiten, dass sie sich hören.
- **Takt:** ab Werk 30 s, Sens übernimmt ihn aus der Bake (`H6…` = 60 s). Mit Träger jeden Takt `D`/`d`, ohne Träger
  nur jeden 4. Takt. Druckänderungen erzeugen **keine** Zusatzmeldung (auch nicht im Zeitraffer). Jedes Ereignis zählt
  als Lebenszeichen und schiebt den nächsten Takt nach hinten. `B…D` beantwortet Sens sofort mit `D`/`d`.
- **`D` oder `d`:** `D`, wenn der eigene Platz in den letzten zwei Sende-Abständen + 15 s in einer Bake stand
  (oder `K`, `Q`, `B` kam).
- **Wiederholen:** `A` und `X` alle 10 s bis `K` bzw. `Q`, höchstens 6-mal; kommt auf `A` gar nichts, alle 4 Takte
  wieder. `R` und `N` alle 10 s (6-mal), danach alle 30 s, bis `Q` kommt – sie geben nicht auf.
- **Rückzug befohlen** (`B…R`): Alarm und `R`. Dieselbe Zeile noch einmal (gleiches `n`): dasselbe `R`, kein neuer Alarm.
- **Selbstheilung:** Bake mit anderer Runde, oder zweimal eine Bake ohne eigenen Platz direkt nach dem eigenen Senden
  (bis Takt + 15 s) → Sens meldet sich mit `A` neu an. Neue Kopplung → Platz und Runde vergessen, neu anmelden.
- **Verbindung verloren:** Mit Träger 3 Takte + 15 s (bei 30 s: 105 s) nichts von der Überwachung → Warnung und Ton
  alle 10 s, bis wieder eine Bake mit dem eigenen Platz kommt. Ohne Träger und ohne Funkgerät (Übung) piept nichts.

Tests: `flutter/test/format_test.dart` (bauen → lesen → gleich, Beispiele aus der MeshTak-Doku, Paket Port 256 und
Vorrang), `flutter/test/geraet_test.dart` (Takt, Bake, Anmelden, Wiederholen, Vorrang, Befehle, Verbindung verloren).

Das alte Format TZA1 (Textnachrichten `TZA1|P|…`, jede Meldung einzeln quittiert) sendet Sens nicht mehr.
