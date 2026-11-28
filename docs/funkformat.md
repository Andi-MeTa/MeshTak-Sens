# Funkformat Atemschutz (TZA1) – Kurzfassung für Sens

**Maßgeblich ist `docs/atemschutz-funk.md` im MeshTak-Repo** (gemeinsam mit der Atemschutzüberwachung).
Ändert sich dort etwas, wird `flutter/lib/pa/format.dart` hier angepasst – nie umgekehrt.
Der Code richtet sich nach dem Stand vom 28.11.2026.

## Kanal

- Platz **7** im Funkgerät (der letzte von 0–7; in Apps, die ab 1 zählen, „Kanal 8“), Name **`MTAK-PA`**,
  Standardschlüssel `AQ==`, Rolle sekundär. Sens überschreibt Platz 7 beim Verbinden hart; war er anders belegt,
  kommt nur ein Hinweis (`flutter/lib/mesh/funk.dart`).
- **Gekoppelt** (Knopf „Mit Atemschutzüberwachung koppeln“): Name und Schlüssel kommen von der Überwachung als Zeile
  `MTC1|K|id|kanal|schlüssel|src|zeitS` – per NFC (das Tablet spielt einen NFC-Chip „Typ 4“, NDEF-MIME
  `application/vnd.meshtak`) oder als QR-Code mit demselben Text. Schlüssel 32 Byte (16 geht auch), Base64, nie `AQ==`.
  Sens richtet Platz 7 damit ein, merkt sich die Zeile und richtet sie nach jedem Neu-Verbinden wieder so ein.
  „Entkoppeln“ = wieder `MTAK-PA` mit `AQ==`. Maßgeblich: `docs/atemschutz-funk.md` „Koppeln“ und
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
