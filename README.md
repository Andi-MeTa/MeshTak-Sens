# BOSTAK-Sens

Früher „MeshTAK-Sens“. Die Hauptapp heißt jetzt **BOSTAK** (BOS Team Awareness Kit).

Ein **Atemschutzgerät-Simulator** für das Handy. Sens tut so, als wäre es ein Pressluftatmer, und meldet sich per
Meshtastic-Funk bei der **Atemschutzüberwachung** in [BOSTAK](https://github.com/Andi-MeTa/MeshTak).
Gedacht zum Üben und Vorführen – kein Ersatz für echte Geräte oder die vorgeschriebene Überwachung.

## Was Sens kann

- **Anmelden mit NFC-Chip „Person“** – nur, wenn auf dem Chip „Atemschutzgeräteträger“ steht. Der Name geht mit
  jeder Meldung mit. Ein Chip „Atemschutzgerät“ stellt Gerätenummer und Flasche ein. Ohne Chips: „Üben ohne Chip“.
- **Manometer zum Drehen:** mit dem Finger am Ring im Kreis wischen – im Uhrzeigersinn mehr Druck, dagegen weniger,
  6 Grad = 1 bar. Dazu Knöpfe −10, −1, +1, +10.
- **Veratmung im Zeitraffer:** „Atmen starten“, Belastung Ruhe/Mittel/Schwer (20/40/60 l/min). Standard 6×:
  eine volle 6,8-l-Flasche reicht dann rund 8 Minuten statt 50.
- **Restdruckwarnung bei 55 bar:** Warnton, rote Anzeige und die Meldung „Rückzug“ an die Überwachung.
- **Lebenszeichen jede Minute.** Die Überwachung bestätigt jede Meldung. Fehlt die Bestätigung 2,5 Minuten lang,
  piept Sens „Verbindung verloren“.
- **Befehle der Überwachung:** „Rückzug“ (Alarmton am Gerät) und „Druck abfragen“.

## So geht's

1. `BOSTAK-Sens.apk` aus dem Release **sens-aktuell** laden und installieren (wird gesammelt für neue Betas gebaut).
2. Meshtastic-Funkgerät einschalten, in Sens auf „Funk“ tippen und verbinden. Sens richtet **Kanal 7** („MTAK-PA“)
   selbst ein – war der Platz belegt, wird er überschrieben.
3. Auf „Träger“ tippen und den Personen-Chip an die Rückseite halten.
4. „Atmen starten“ – oder den Druck am Manometer drehen.

Die Atemschutzüberwachung braucht ein Funkgerät mit denselben LoRa-Einstellungen (Region, Funkprofil) und ebenfalls
Kanal 7 „MTAK-PA“.

## Technik

Flutter-App für Android im Ordner `flutter/`. Hinweise für die Weiterentwicklung: [CLAUDE.md](CLAUDE.md).
Funkformat: [docs/funkformat.md](docs/funkformat.md).
