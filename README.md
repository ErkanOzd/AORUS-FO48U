# MonitorDeck

*English version: [`README.en.md`](README.en.md)*

Menüleisten-App für macOS (Apple Silicon), die den **Gigabyte AORUS FO48U** per DDC/CI steuert, als Ersatz für den Windows-only „OSD Sidekick“.

> **Beta (0.3):** Funktionsumfang weitgehend vollständig, aber nur mit einem Monitor und einem Mac getestet.
>
> Inoffizielles Projekt, nicht mit GIGABYTE verbunden. „GIGABYTE“ und „AORUS“ sind Marken ihrer Inhaber. Nutzung auf eigene Gefahr (siehe Hinweise).

## Funktionen

Helligkeit, Kontrast, Lautstärke, Schärfe, Black eQualizer, Bildmodus, Eingang, OverDrive, Gamma, Farbtemperatur, Fadenkreuz, FreeSync, Aim Stabilizer, Refresh-Anzeige, Systemwerte im Dashboard des Monitors, Helligkeitstasten (bei Mauszeiger auf dem Monitor) sowie Lautstärke- und Stummtasten, wenn der Ton über den Monitor läuft, jeweils mit eigenem OSD (braucht die Berechtigung „Bedienungshilfen“), Autostart beim Anmelden. Menü und Einstellungen (⌘,) mit den Tabs Bild, Gaming, Mac und Allgemein; jede Einstellung lässt sich per Pin zusätzlich ins Menü holen. Vor jedem Schreiben liest die App den Ist-Wert; ohne Antwort sendet sie nichts. Jeder Schreibvorgang wird zurückgelesen und bis zu dreimal wiederholt; lehnt der Monitor ab, stellt die App den Ist-Wert wieder her, zeigt den gemeldeten Wert und weist darauf hin. Unbestätigte Werte erscheinen nie als bestätigt (Dashboard-Pakete sind nicht rücklesbar). Nach einem Eingangswechsel sucht die App den DDC-Dienst am selben Anschluss neu. Werte aktualisieren sich von selbst: Menü und Einstellungen lesen beim Öffnen sofort und danach laufend, aber nur, solange sie sichtbar sind; Tastendrücke erscheinen sofort im Menü. Wird der Monitor getrennt, zeigt das Menü das und sucht ihn an allen Anschlüssen neu. Schieberegler schreiben erst beim Loslassen; der DDC-Zugriff läuft nicht auf dem Main-Thread. Bei mehreren externen Monitoren wählt die App den, der Helligkeit, Eingang und Bildmodus beantwortet (Heuristik).

Die Oberfläche ist zweisprachig: Deutsch bei deutscher Systemsprache, sonst Englisch (*the UI is German on a German system, English otherwise*). Die README gibt es auf Deutsch und Englisch ([`README.en.md`](README.en.md)); die Dokumente unter `docs/` sind Deutsch.

## Voraussetzungen

- Apple-Silicon-Mac, macOS 14 oder neuer
- FO48U per USB-C (DisplayPort-Alt-Mode) angeschlossen
- Xcode-Kommandozeilenwerkzeuge (Swift 5.9)

## Installation

**Fertiges Image:** `MonitorDeck-<Version>.dmg` von der Releases-Seite laden, öffnen und die App nach „Programme“ ziehen. Die App ist nicht notarisiert: beim ersten Start unter Systemeinstellungen → Datenschutz & Sicherheit → „Trotzdem öffnen“ wählen (ab macOS 15 ersetzt das den Rechtsklick-Weg; ungeprüft, ob in Ihrer Version zusätzlich `xattr -d com.apple.quarantine` nötig ist).

**Selbst bauen:**

```sh
git clone https://github.com/ErkanOzd/AORUS-FO48U.git && cd AORUS-FO48U
scripts/install.sh                         # baut, ersetzt /Applications/MonitorDeck.app und startet sie
scripts/build-app.sh                       # nur bauen: dist/MonitorDeck.app
scripts/make-dmg.sh                        # optional: baut dist/MonitorDeck-<Version>.dmg (immer ad-hoc signiert)
```

Wer eine ältere Version nach `~/Applications` kopiert hat, löscht diese Kopie (sonst gibt es zwei Apps mit derselben Bundle-ID, und Autostart oder `open` können die alte starten).

Signatur: Liegt im Schlüsselbund ein Zertifikat „Apple Development“, signiert `build-app.sh` damit; die Freigabe „Bedienungshilfen“ bleibt dann über Neubauten erhalten. Ohne Zertifikat (oder mit `SIGN_IDENTITY=-`) wird ad-hoc signiert, und die Freigabe muss nach jedem Neubau neu erteilt werden. Ändert sich die Signatur, öffnet `install.sh` die Seite „Bedienungshilfen“: MonitorDeck dort aus- und wieder einschalten.

Die App ist nicht notarisiert; beim ersten Start siehe oben. Beim ersten Start fragt die App einmalig, ob sie beim Anmelden starten soll. Autostart: Schalter „Beim Anmelden starten“ in den Einstellungen (⌘,), Tab „Allgemein“ oder `MonitorDeck.app/Contents/MacOS/MonitorDeck --autostart on|off` (muss aus dem App-Bundle laufen). Nach einem Neubau oder Verschieben der App kann der Eintrag neu gesetzt werden müssen (ungeprüft).

Ohne App-Bundle: `swift build && .build/debug/MonitorDeck`.

## Befehle

| Befehl | Wirkung |
|---|---|
| `MonitorDeck --selftest` | liest alle Werte (nur lesend) |
| `MonitorDeck --writetest` | schreibt Helligkeit ±10 mit Rücklesen und stellt sie zurück |
| `MonitorDeck --inputtest` | schaltet kurz auf DisplayPort und zurück auf USB-C (Bild fällt kurz aus) |
| `MonitorDeck --autostart [on\|off]` | Anmeldeobjekt setzen oder Status zeigen |

## Hinweise

- Die App nutzt die **private Apple-API `IOAVService`**. Sie ist nicht App-Store-tauglich und kann mit einem macOS-Update brechen.
- Der Eingangswechsel auf HDMI/DisplayPort nimmt dem Mac das Bild, bis wieder USB-C gewählt ist; die App fragt vorher nach. Zurückschalten über das Menü der App funktionierte im Test (ein Monitor, ein Mac).
- Es werden nur die hier dokumentierten Befehle gesendet. Firmware-Flash-Funktionen des Herstellers sind bewusst nicht umgesetzt.
- Getestet nur mit **einem AORUS FO48U** (Firmware vermutlich F06, Deutung) per USB-C an einem Apple-Silicon-Mac. Andere Monitore und Mac-Modelle sind ungeprüft; Details in [`docs/FUNKTIONEN.md`](docs/FUNKTIONEN.md).
- Eagle Eye und Night Vision fehlen im Menü: Der Monitor beantwortet diese Abfragen nicht (siehe `docs/FUNKTIONEN.md`).

## Testen mit anderen AORUS-Monitoren

Andere AORUS-Modelle (z. B. FO32U2, FI32U, FI27Q) nutzen vermutlich dasselbe DDC/CI-Protokoll, belegt ist das nicht. Wer einen testen möchte, ist willkommen:

1. App bauen, dann `MonitorDeck --selftest` ausführen (nur lesend).
2. Ein Issue eröffnen mit: Monitormodell, Firmware, Anschluss (USB-C, HDMI, DisplayPort), Mac-Modell, macOS-Version und der Ausgabe von `--selftest`. Keine Seriennummern posten.
3. Optional `--writetest` (Helligkeit ±10, stellt zurück) und melden, welche Menüelemente wirken.

Schreibende Befehle gehen auf eigene Gefahr; Firmware-Funktionen werden nie gesendet.

## Dokumentation

- [`docs/FUNKTIONEN.md`](docs/FUNKTIONEN.md): was funktioniert, was nicht, was belegt ist
- [`docs/PROTOKOLL.md`](docs/PROTOKOLL.md): DDC/CI-Protokoll, Sub-IDs, Messwerte, Belegstufen (`[Dekompilat]`, `[gemessen]`, `[ungeprüft]`)
- [`STATUS.md`](STATUS.md): Stand, Entscheidungen, nächste Schritte
- [`CLAUDE.md`](CLAUDE.md): Projektregeln für die Arbeit mit Claude Code (andere Werkzeuge: `ln -s CLAUDE.md AGENTS.md`)

## Herkunft des Protokolls

Das DDC/CI-Protokoll des FO48U wurde aus dem öffentlich erhältlichen Gigabyte-Installer (OSD Sidekick) analysiert, um ein unabhängiges, interoperables Programm für macOS zu schreiben, und anschließend am eigenen Gerät nachgemessen. Der Code in diesem Repository ist eigenständig in Swift geschrieben; Quellcode, Binaries, Dekompilate, Konfigurationsdateien oder Texte von Gigabyte sind **nicht** enthalten und liegen, soweit lokal vorhanden, außerhalb von Git. Dokumentiert sind nur Befehlsbytes, Wertebereiche und Messwerte (`docs/PROTOKOLL.md`).

## Entstehung

Dieses Projekt wurde mit Unterstützung der KI Claude (Anthropic) über Claude Code entwickelt: Analyse, Code und Dokumentation entstanden im Dialog, die Messungen und Tests liefen am echten Monitor. Die Commits tragen entsprechende `Co-Authored-By`-Zeilen.

## Lizenz

[MIT](LICENSE)
