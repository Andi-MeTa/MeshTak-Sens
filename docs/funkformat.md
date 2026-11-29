# Funkformat Atemschutz (TZA1) – Kurzfassung für Sens

**Maßgeblich ist `docs/atemschutz-funk.md` im MeshTak-Repo** (gemeinsam mit der Atemschutzüberwachung).
Ändert sich dort etwas, wird `flutter/lib/pa/format.dart` hier angepasst – nie umgekehrt.
Der Code richtet sich nach dem Stand vom 29.11.2026 (MeshTak PR #123).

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
- Meshtastic-Textnachrichten an alle auf Kanal 7, eine Zeile ≤ 200 Byte, mindestens 2,5 s Abstand.

## Zeilen

| Typ | Aufbau | Richtung |
|---|---|---|
| `P` | `TZA1\|P\|gerät\|seq\|druck\|ereignis\|person\|zeitS[\|pid][\|flasche]` | Gerät → alle |
| `Q` | `TZA1\|Q\|gerät\|seq\|zeitS\|src` | Überwachung → Gerät: Meldung `seq` erhalten |
| `B` | `TZA1\|B\|gerät\|befehl\|zeitS\|src` | Überwachung → Gerät: `R` Rückzug befohlen, `D` Druck abfragen |

- `zeitS` = `JJMMTTThhmmssZ` in UTC (wie `tzTimeS` in MeshTAK). Sens liest zur Sicherheit auch Unix-Sekunden.
- `gerät` = Gerätenummer vom Geräte-Chip (höchstens 16 Zeichen `A–Z a–z 0–9 - _ .`), ohne Chip `SIM-xxxx`.
- `person` = Name vom Personen-Chip, höchstens 24 Zeichen, `-` = niemand. `pid` und `flasche` nur bei `A`.
- `seq` zählt je Meldung hoch (0–9999, dann 0). Wiederholungen behalten ihre `seq`.

Ereignisse: `A` Anmeldung, `L` Lebenszeichen (jede Minute), `D` Druck (Änderung ≥ 10 bar, höchstens alle 15 s; Antwort
auf `B|D`), `R` Rückzug (Unterschreiten von 55 bar; Antwort auf `B|R`), `X` Abmeldung mit Enddruck,
`N` Notsignal (reserviert, Sens sendet es noch nicht).

## Verhalten in Sens

- Gesendet wird nur, solange eine Person angemeldet ist (Personen-Chip mit Merkmal `AGT` oder „Üben ohne Chip“).
- `A`, `R`, `X` (und künftig `N`) werden alle 10 s wiederholt, bis `Q` kommt – höchstens 6-mal.
- Kommt 2,5 Minuten lang kein `Q`, zeigt Sens „Verbindung verloren“ und piept alle 10 s, bis wieder ein `Q` kommt.
  Ohne Funkgerät (Übung) gibt es diese Warnung nicht.

Tests: `flutter/test/format_test.dart` (bauen → lesen → gleich, Beispiele aus der MeshTak-Doku),
`flutter/test/geraet_test.dart` (Zeitpunkte, Wiederholungen, Verbindung verloren).
