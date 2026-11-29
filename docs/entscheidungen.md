# Entscheidungen (neueste oben)

- 29.11.2026: Nie im offenen Kanal funken (Andi): ungekoppelt sendet Sens nichts und richtet keinen Kanal ein; gekoppelt kommt der private Einsatzkanal aus der Kopplung (`kanal0`, MeshTak PR #123) auf Platz 0 mit Smart Position 3 Min./100 m; Entkoppeln leert Platz 7 und lässt Platz 0 stehen.
- 29.11.2026: NFC gehärtet wie in MeshTAK: Sens meldet den Lesemodus nach jeder Rückkehr neu an und fängt Chips zusätzlich über die Vordergrund-Zustellung ab, solange es vorne ist – statt Androids „Neues Tag erkannt“; weiterhin kein NFC-Eintrag im Manifest.
- 28.11.2026: Kopplung mit der Überwachung (MTC1|K) nur bewusst über „Mit Atemschutzüberwachung koppeln“; auf dem Hauptbildschirm gescannt gibt es nur einen Hinweis. Die Zeile liegt im privaten App-Speicher des Handys, ins Protokoll kommt nur die Schlüssel-Kennung, nie der Schlüssel.
- 28.11.2026: Rückzug befohlen: Vollbild rot blinkend über jedem Bildschirm, Alarmton und Vibration alle 3 s, bis „Verstanden“; piept auch bei ausgeschalteten Warntönen. Dieselbe B-Zeile doppelt wird nur mit R beantwortet, nicht neu alarmiert.
- 28.11.2026: Funkgerät getrennt: rote Warnung, Ton sofort und alle 2 Minuten, Sens verbindet von selbst neu (nach 3, 5, 10, 20 s, dann alle 30 s); nur „Trennen“ von Hand beendet das. Beim Start verbindet Sens still mit dem zuletzt benutzten Funkgerät.
- 28.11.2026: Funk-Logdatei als JSON-Zeilen (funk_log.jsonl, 2 MB, eine alte Datei) mit allen Paketen Handy ↔ Funkgerät; Feld „funk“ trennt LoRa von reinem Bluetooth-Verkehr. Ab Werk an, teilen im Funk-Protokoll.
- 28.11.2026: App-Symbol: Vorschlag B „Funkwellen“ (Mesh-Knoten mit Funkwellen, Rahmen wie MeshTAK).
- 28.11.2026: NFC: Sens liest Personen- und Geräte-Chips immer, solange es offen ist (nicht nur im Fenster „Anmelden“) – so fängt nicht MeshTAK den Scan ab. Sens öffnet sich nie selbst durch einen Chip.
- 28.11.2026: Manometer: Zahlen außen um die Striche, Zeiger endet innen – so überdeckt der Zeiger nie eine Zahl.
- 28.11.2026: Budget: Auch main baut nach einem Merge keine APK mehr; die APK entsteht nur gesammelt per „Run workflow“ (Koordinator) oder „[apk]“ auf Andis Wunsch.
- 28.11.2026: Funk- und Chip-Format gehören dem MeshTak-Repo (`docs/atemschutz-funk.md`, `docs/nfc-format.md`); Sens richtet sich danach und hält nur eine Kurzfassung.
- 28.11.2026: Vorsatz `TZA1|` statt `TZX1|`, damit Atemschutz-Zeilen nicht mit Lage-Zeilen (z. B. `Q` der Sensoren) zusammenstoßen.
- 28.11.2026: Kanal 7 „MTAK-PA“ mit Standardschlüssel – jede Überwachung hört ohne Schlüsseltausch mit; Inhalt sind nur Druck und Name.
- 28.11.2026: Restdruckwarnung bei 55 bar (Norm), nicht 50 bar.
- 28.11.2026: Zeitraffer 6× als Standard (volle 6,8-l-Flasche bei 40 l/min ≈ 8,5 Minuten), wählbar 1×/3×/6×/10×.
- 28.11.2026: Manometer: 6 Grad Drehung = 1 bar, damit es nicht zu empfindlich ist; dazu Knöpfe −10/−1/+1/+10.
- 28.11.2026: „Verbindung verloren“ erst nach 2,5 Minuten ohne Bestätigung (zwei verpasste Lebenszeichen plus Luft), nicht nach einem einzelnen verlorenen Paket.
- 28.11.2026: „Üben ohne Chip“ (Name von Hand) bleibt erlaubt, damit sich Sens auch ohne beschriebene Chips vorführen lässt.
