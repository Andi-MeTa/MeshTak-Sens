# Sicherheitsprüfung MeshTAK-Sens – 30.11.2026

Andi bat am 30.11. darum, Sens vor dem nächsten Bau ausdrücklich auf Sicherheitslücken und Schadenspotenzial zu
prüfen. Geprüft wurde der Stand von `main` (Commit `b26bd04`, nach PR #11). Gelesen wurden der ganze Code unter
`flutter/lib/`, `tool/patch_platforms.py`, die Bau-Abläufe unter `.github/workflows/` und die Abhängigkeiten in `pubspec.yaml`.

## Kurzfazit

- **Kein hoher Befund.** Aus Sicht von Sens spricht nichts gegen den nächsten Bau.
- **3 mittlere Befunde.** Einer ist behoben (Android-Sicherung). Zwei brauchen eine Entscheidung, weil sie MeshTAK mit
  betreffen: der Signaturschlüssel im Repository und fälschbare Funkpakete.
- **Externe Quellen:** Zur Laufzeit lädt Sens **nichts** aus dem Internet. Im Code steht keine einzige Internetadresse.
  Beim Bau kommen die Werkzeuge aus den USA (Google, GitHub) und die Pakete teils aus der EU. Nichts kommt aus Russland
  oder China.

**Einordnung des Schadens:** Sens ist ein **Übungsgerät**. Es simuliert einen Pressluftatmer und misst keinen echten Druck.
Auf dem Handy liegen nur die Kopplung (zwei Funkschlüssel) und der Name der angemeldeten Person. Der Sprechfunk nach
FwDV 7 bleibt führend. Die Atemschutzüberwachung in MeshTAK ist eine Hilfe, kein Ersatz. Der schlimmste denkbare Fall ist
deshalb: In einer Übung gibt es einen falschen Alarm, oder ein simuliertes Notsignal verstummt zu früh.

## Schweregrade

| Grad | Bedeutung |
|---|---|
| **Hoch** | Leicht auszunutzen, echter Schaden möglich – vor dem Bau beheben |
| **Mittel** | Möglich, aber mit Aufwand oder nur für Eingeweihte – bald beheben oder bewusst entscheiden |
| **Niedrig** | Kaum auszunutzen oder kleiner Schaden – bei Gelegenheit |
| **Info** | Kein Risiko, nur Hinweis oder schon gut gelöst |

## Übersicht

| Nr. | Befund | Grad | Stand |
|---|---|---|---|
| S1 | Signaturschlüssel der APK liegt mit Passwort im Repository | Mittel | offen – Entscheidung (auch MeshTAK) |
| S2 | Funkpakete auf Kanal 7 lassen sich fälschen | Mittel | offen – Abstimmung mit MeshTAK |
| S3 | Kopplung mit Schlüsseln wäre in die Android-Sicherung gegangen | Mittel | **behoben** |
| S4 | Kopplung liegt unverschlüsselt im App-Speicher | Niedrig | offen – Vorschlag |
| S5 | Kopplung läuft nie ab | Niedrig | offen – Vorschlag |
| S6 | QR-Code der Kopplung zeigt den Schlüssel offen | Niedrig | offen – MeshTAK-Seite |
| S7 | Bau-Ablauf: Zugangsschlüssel lag offen im Ordner, Flutter-Version nicht fest | Niedrig | **teils behoben** |
| S8 | Sens hat (wahrscheinlich) das Recht, ins Internet zu gehen, braucht es aber nicht | Niedrig | offen – Entscheidung |
| S9 | Logdatei enthält Namen der Träger | Info | Hinweis |
| S10 | Falscher Hinweis beim Entkoppeln, ungenutzter Code mit Schlüssel | Info | **behoben** |
| S11 | Gut gelöst: nie offen funken, strenge Eingabeprüfung, NFC, Rechte | Info | – |

## Befunde im Einzelnen

### S1 – Signaturschlüssel liegt im Repository (Mittel, offen)

**Was:** Jede APK wird mit einer Signatur unterschrieben. Android installiert ein Update nur, wenn die Signatur gleich ist.
Der Schlüssel dafür liegt in `keystore/sens-debug.keystore`, das Passwort `android` steht in `tool/patch_platforms.py`.

**Schadenspotenzial:** Wer an das Repository kommt, kann eine **gefälschte Sens-APK** bauen. Android würde sie ohne
Warnung als Update über die echte Sens installieren. Die gefälschte App sähe dann alle Daten der echten, auch die
Kopplung mit den Funkschlüsseln. Heute ist das Repository privat, nur Andi hat Zugang. Darum „Mittel“. Wird das
Repository einmal öffentlich, wird daraus „Hoch“.

**Empfehlung:** Einen eigenen Schlüssel für Releases erzeugen und nur als **GitHub-Secret** ablegen (nie im Repository).
Nachteil: Jedes Handy muss Sens einmal deinstallieren und neu installieren. MeshTAK macht es genauso
(`keystore/` dort) – darum **gemeinsam für beide Apps entscheiden**, am besten zusammen mit einer festen Version (RC).
Spätestens vor einer Veröffentlichung nötig.

### S2 – Funkpakete lassen sich fälschen (Mittel, offen)

**Was:** Meshtastic verschlüsselt Kanal 7 mit dem Schlüssel aus der Kopplung. Die Verschlüsselung versteckt den Inhalt,
**prüft aber nicht, ob ein Paket echt ist** (nach meinem Kenntnisstand hat Meshtastic bei Kanälen keine Prüfsumme gegen
Fälschung). Sens nimmt jede passende Zeile von Kanal 7 an, egal von welchem Funkgerät.

**Wie man es ausnutzen könnte:**
1. **Mit dem Schlüssel** – also jedes gekoppelte Sens-Handy oder Tablet: Es kann Zeilen der Überwachung fälschen.
   Beispiele: ein falsches `Q` (Ereignis erhalten), dann hört ein Sens auf, sein Notsignal `N` zu wiederholen. Oder ein
   falsches `B…R`, dann kommt ein Rückzugsalarm, den niemand befohlen hat. Umgekehrt kann es auch Druck, Rückzug oder
   Notsignal eines anderen Geräts vortäuschen (das prüft die Überwachung in MeshTAK).
2. **Ohne Schlüssel**, nur theoretisch: Ein Angreifer mit Funk-Fachwissen und eigenem Empfänger zeichnet ein Paket auf
   und sendet es später noch einmal, oder er kippt gezielt einzelne Bits (aus `D296` kann so z. B. ein Notsignal werden).
   Das ist aufwendig und in der Feuerwehr-Praxis unwahrscheinlich.

**Schadenspotenzial:** Falscher Alarm oder ein Notsignal, das zu früh verstummt. In der Übung ärgerlich. Im echten
Einsatz bliebe der Sprechfunk führend, aber Vertrauen in die Anzeige ginge verloren.

**Empfehlung:**
- Kurzfristig: Kanal-7-Schlüssel **je Einsatz neu** erzeugen (MeshTAK kann das schon) und verlorene Handys entkoppeln.
- Dauerhaft: An jede TZA2-Zeile eine **kurze Prüfsumme** hängen (z. B. 4 Byte, gerechnet aus dem Kanalschlüssel, der
  Zeile und einem Zähler). Das schützt gegen Wiederholen und Bitkippen. Gegen ein gekoppeltes Gerät mit Schlüssel hilft
  es nur, wenn die Überwachung einen eigenen Schlüssel bekommt. Das ist eine **Formatänderung**. Sie gehört nach
  `docs/atemschutz-funk.md` im MeshTak-Repo und wird dort abgestimmt (Thread „Sicherheitsprüfung der App vor nächstem
  Bau“). Passt gut ins Paket „Verlässlich senden“ (Beta 3).
- Klein, ohne Formatänderung: Sens merkt sich, welches Funkgerät `K` geschickt hat, und nimmt `H`, `Q` und `B` nur
  noch von dort. Das verhindert Verwechslungen mit einer zweiten Überwachung, schützt aber nicht vor einem Angreifer.

### S3 – Kopplung wäre in die Android-Sicherung gegangen (Mittel, **behoben**)

**Was:** Android sichert App-Daten ab Werk in die Google-Cloud und nimmt sie beim Umzug auf ein neues Handy mit. Sens
speichert die Kopplung, also die Schlüssel für Kanal 7 und den Einsatzkanal auf Platz 0. Die wären mitgegangen.

**Schadenspotenzial:** Die Funkschlüssel lägen in einem Google-Konto (USA) und auf jedem neuen Handy des Nutzers.

**Behoben:** `tool/patch_platforms.py` schaltet die Sicherung jetzt aus (`allowBackup="false"` und Regeln
`sens_keine_sicherung.xml` für Cloud und Umzug), genauso wie MeshTAK. Test: `test/sicherheit_test.dart`.

### S4 – Kopplung unverschlüsselt im App-Speicher (Niedrig, offen)

**Was:** Die Kopplung steht als Text in den App-Einstellungen (`shared_preferences`). Andere Apps kommen da nicht ran.
Nur wer das Handy „rootet“ oder forensisch ausliest, kann sie lesen. MeshTAK legt Schlüssel dagegen in den sicheren
Speicher des Geräts (`Secrets`).

**Empfehlung:** Kopplung in den sicheren Speicher (Paket `flutter_secure_storage`, Herausgeber steenbakker.dev,
Niederlande). Das ist eine **neue Abhängigkeit** – nur mit Andis Ja.

### S5 – Kopplung läuft nie ab (Niedrig, offen)

**Was:** Eine Kopplung gilt, bis jemand „Entkoppeln“ drückt. Ein verlorenes oder ausgeliehenes Sens-Handy trägt die
Schlüssel weiter mit sich.

**Empfehlung:** Die Kopplung enthält schon ihre Erzeugungszeit. Sens könnte nach z. B. 24 Stunden warnen:
„Kopplung ist alt – mit der Überwachung neu koppeln.“ Kleine Änderung, bei Gelegenheit.

### S6 – QR-Code zeigt den Schlüssel (Niedrig, offen – MeshTAK-Seite)

**Was:** Die Kopplung geht per NFC (wenige Zentimeter Reichweite, gut) oder per QR-Code. Der QR-Code auf dem Tablet
enthält die Schlüssel. Jemand könnte ihn aus einigen Metern abfotografieren.

**Gut gelöst in Sens:** Eine Kopplung übernimmt Sens nur, wenn man selbst das Fenster „Mit Atemschutzüberwachung
koppeln“ öffnet. Ein fremder Chip oder QR-Code kann sie nicht nebenbei unterschieben.

**Empfehlung (MeshTAK):** QR-Code nur auf Knopfdruck zeigen und nach kurzer Zeit wieder ausblenden.

### S7 – Bau-Ablauf (Niedrig, **teils behoben**)

**Behoben:**
- `actions/checkout` ließ den GitHub-Zugangsschlüssel des Laufs im Ordner liegen. Jedes fremde Paket, das in den Tests
  läuft, hätte ihn lesen und damit Releases verändern können. Jetzt `persist-credentials: false`.
- Flutter kam immer in der neuesten Version. Jetzt fest **3.50.1**, wie bei MeshTAK.

**Offen (Vorschläge):**
- `pubspec.lock` ist nicht im Repository. Darum holt jeder Bau eventuell neuere Paketversionen, die niemand geprüft hat.
  Empfehlung: `pubspec.lock` einchecken und nur bewusst erneuern.
- Die Bausteine `actions/checkout@v4`, `subosito/flutter-action@v2` usw. sind nur über ihren Namen festgelegt, nicht über
  eine feste Commit-Kennung. Würde einer davon gekapert, liefe fremder Code im Bau. Risiko klein (große, bekannte
  Projekte), Abhilfe: feste Commit-Kennung eintragen.
- Jeder Prüflauf hat Schreibrecht auf das Repository (`contents: write`), obwohl nur der APK-Bau es braucht. Abhilfe:
  Prüfen und Release in zwei Schritte mit eigenen Rechten trennen.

### S8 – Internet-Recht, das Sens nicht braucht (Niedrig, offen – Entscheidung)

**Was:** Sens selbst geht nie ins Internet. Die Bibliothek für den QR-Scan (`mobile_scanner`) nutzt aber Google ML Kit.
Darüber kommt sehr wahrscheinlich das Android-Recht „Internet“ in die fertige APK, und ML Kit kann anonyme
Nutzungsdaten an Google (USA) melden.

**Empfehlung:** Das Internet-Recht im Manifest ausdrücklich entfernen. Dann kann Sens gar nicht ins Netz – weder selbst
noch über eine Bibliothek. Der QR-Scan läuft trotzdem (ML Kit arbeitet auf dem Gerät). Das muss mit einem APK-Bau
geprüft werden. Darum erst mit Andis Ja und zusammen mit der nächsten Beta.

### S9 – Logdatei enthält Namen (Info)

Die Logdatei (`funk_log.jsonl`) und das Funk-Protokoll enthalten die Anmeldezeile `A…` mit Name und Personen-Kennung der
angemeldeten Person. **Schlüssel stehen nicht drin** – geprüft: Das Einrichten der Kanäle erscheint nur als „admin“, die
Kopplung nur mit ihrer Kennung (8 Zeichen). Beim Teilen der Logdatei mit Fremden daran denken.

### S10 – Kleinigkeiten (Info, **behoben**)

- Nach „Entkoppeln“ stand „Kanal 7 wieder offen (Standardschlüssel)“. Das stimmte nicht und verunsichert: Sens leert
  Platz 7 und funkt nicht mehr. Der Hinweis sagt das jetzt.
- Aus MeshTAK übernommener, ungenutzter Code baute einen Meshtastic-Kanal-Link mit Schlüssel. Entfernt, damit ihn
  niemand später aus Versehen nutzt. Test prüft, dass so ein Link nicht wieder auftaucht.

### S11 – Gut gelöst (Info)

- **Nie offen funken:** Ohne Kopplung sendet Sens nichts. Offene Schlüssel (`AQ==`, die bekannten Kurz-Schlüssel, leer,
  nur Nullen) werden erkannt und abgelehnt, auch in der Kopplung selbst. Pakete auf Port 256 von anderen Plätzen als 7
  werden verworfen.
- **Strenge Eingabeprüfung:** Alles, was über Funk oder Chip kommt, muss in ein festes Muster passen (Länge ≤ 200 Byte,
  feste Zeichen). Kaputte Pakete werden verworfen, ohne dass die App abstürzt.
- **NFC:** Sens öffnet sich nie durch einen Chip (kein Eintrag im Manifest, Test vorhanden). Gelesen wird nur, solange
  Sens vorne ist. Nur Chips mit Medientyp `application/vnd.meshtak` zählen.
- **Rechte:** Bluetooth (Funkgerät), Standort (nur für die Bluetooth-Suche auf altem Android), NFC, Kamera (QR-Code),
  Vibration, Bildschirm wach halten. Nichts darüber hinaus.
- **Bluetooth zum Funkgerät:** Sens verbindet nur das Gerät, das man selbst gewählt hat. Die PIN-Kopplung macht Android.

## Externe Quellen (Andis Regel vom 30.11.: keine aus Russland, EU bevorzugt, USA zweite Wahl)

**Zur Laufzeit (auf dem Handy): keine.** Sens lädt nichts herunter – keine Karten, keine Objekte, keine Updates. Ein
Einschleusen von Schadsoftware über einen Download ist damit in Sens nicht möglich. (Der Download von Karten- und
OpenStreetMap-Daten betrifft nur MeshTAK; den prüft der MeshTAK-Thread.)

**Beim Bau (GitHub Actions):**

| Quelle | Betreiber | Land | Bewertung |
|---|---|---|---|
| GitHub Actions (Bau-Rechner, Releases) | Microsoft | USA | ohne Alternative im heutigen Ablauf |
| Flutter-SDK, Paketquelle pub.dev | Google | USA | Grundwerkzeug, ohne Alternative |
| Java (Temurin) | Eclipse Foundation | Belgien (EU) | gut |
| Android-Bausteine (Google Maven, Maven Central) | Google / Sonatype | USA | Grundwerkzeug |

**Pakete in der App:**

| Paket | Wofür | Herausgeber | Land |
|---|---|---|---|
| `flutter_blue_ultra` | Bluetooth zum Funkgerät | Intent (dotintent) | Polen (EU) |
| `mobile_scanner` | QR-Code der Kopplung | Julian Steenbakker, darin Google ML Kit | Niederlande (EU), ML Kit USA |
| `nfc_manager` | NFC-Chips | okadan (Einzelentwickler) | Japan |
| `permission_handler` | Rechte abfragen | Baseflow | Niederlande (EU) |
| `share_plus`, `wakelock_plus` | Logdatei teilen, Bildschirm wach | Flutter Community | offenes Projekt |
| `shared_preferences`, `path_provider` | Einstellungen, Speicherort | Google (flutter.dev) | USA |

Keine Quelle und kein Paket kommt aus Russland oder China. US-Anteile sind die Grundwerkzeuge (Flutter, GitHub) und
ML Kit im QR-Scan (siehe S8). Neue Pakete oder Quellen nur nach Rückfrage bei Andi.

## Was Andi entscheiden sollte

1. **S1 Signaturschlüssel:** Eigener Release-Schlüssel für Sens und MeshTAK (einmal neu installieren)? Empfehlung: ja,
   zur nächsten festen Version.
2. **S2 Prüfsumme im Funkformat:** Im MeshTAK-Paket „Verlässlich senden“ mit einplanen? Empfehlung: ja.
3. **S8 Internet-Recht entfernen:** Empfehlung: ja, mit der nächsten Beta.
4. **S4/S5:** Kopplung in den sicheren Speicher (neues Paket) und Warnung bei alter Kopplung? Empfehlung: ja, klein.

## Behoben in diesem Zweig

- `flutter/tool/patch_platforms.py`: keine Android-Sicherung der App-Daten (S3)
- `.github/workflows/flutter.yml`: `persist-credentials: false`, Flutter 3.50.1 fest (S7)
- `flutter/lib/ui/koppeln_sheet.dart`: richtiger Hinweis nach dem Entkoppeln (S10)
- `flutter/lib/mesh/meshtastic.dart`: ungenutzter Kanal-Link mit Schlüssel entfernt (S10)
- `flutter/test/sicherheit_test.dart`: prüft, dass diese Festlegungen bleiben
