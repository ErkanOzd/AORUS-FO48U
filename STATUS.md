---
zustand: geparkt
typ: Privat / Lernen
nutzen: ★☆☆
aufwand: ●○○
---
# Status – AORUS FO48U

**Stand:** 2026-12-03 · **Version:** 0.3.0 (Beta, Pre-release)

Aufbau fest: ein nächster Schritt, höchstens 3 aktive Punkte, Parkplatz, gültige Entscheidungen. Kein Verlauf; der steht in Git.

## Nächster Schritt
Review-Blocker 1 und 2 (Schreibweg nur über `Monitor.set`, Dashboard-Rückweg) sind im Code behoben, `--selftest` und `--writetest` grün, Dashboard-Rückstellung bei Quit und nach `kill -9` am Monitor bestätigt (2026-12-03); am Gerät ungeprüft: Taste/Regler mit Ablehnung, Ist-Wert nicht lesbar. Danach: Offene Prüfpunkte am Gerät abarbeiten (`docs/FUNKTIONEN.md`, Abschnitt „Nicht im Menü“ und Prüfstand): Erkennung eines abgesteckten Monitors, Lesen nach Tab-Wechsel in den Einstellungen, Autostart nach Neuanmeldung, Klickbedienung der Tabs Gaming/Mac/Allgemein; Gamma/Farbtemperatur am OSD gegenlesen.

## Aktiv (höchstens 3)
1. Prüfpunkte aus „Nächster Schritt“ (Beta 0.3.0 am Gerät).
2. Eingangswechsel mit Vorsicht testen: Wechsel weg von USB-C trennt das Bild des Macs.
3. Prüfen, ob Timer, KVM oder PIP/PBP nur über das USB-HID-Gerät laufen.

## Parkplatz (nicht ungefragt vorlesen)
- Brutal-Review 2026-12-02, offen: Bus-Abstand nach Lesen, Echo-Antworten, schwacher Selbsttest, EDID-Bindung, Feeder-Last/Fehlermeldung, Ein-Fehler-gleich-getrennt, Sleep/Wake, Hardened Runtime, `install.sh` ohne Rollback, keine Tests.
- Menü hängt nach dem Abstecken des Monitors tiefer (0.3.0: Erkennung ok, Menü danach versetzt); nur gemerkt, nicht behoben.
- Handbuch-Hinweise (Level 9 = Grün?, fehlende Funktionen) zurückgestellt.
- 4K nur mit 60 und 24 Hz in macOS, 120 Hz nur bis 2560 × 1440; Ursache offen (Kabel, Port oder EDID, nicht getrennt getestet).
- Zusammenführung mit dem privaten Fork prüfen: dort liegt ein eigener HID-Transport, der hier fehlt; der Fork bleibt bis dahin eigenes, geparktes Projekt (entschieden 04.12.2026).

## Gültige Entscheidungen
- Releases geprüft 15.12.2026: v0.2.0–v0.2.4 ohne Assets; DMG von v0.1.1 enthielt den Build-Pfad mit Benutzernamen und wurde gelöscht (Nutzer 15.12.2026); v0.3.0 ohne privaten Pfad.
- Monitor-Fakten [gemessen 2026-10-30, `ioreg`/`system_profiler`/CoreGraphics]: AORUS FO48U, Hersteller-ID `GBT`, Baujahr 2022 (Woche 7); USB-C mit DP 1.4 (DP-Alt-Mode); 3840 × 2160, 70 × 39 cm, Refresh laut EDID 24–120 Hz, EDID `MaxTotalPixelRate` 594 MHz; USB-HID Realtek VID `0x0BDA` / PID `0x1100` (für die Steuerung nicht nötig). Protokoll: `docs/PROTOKOLL.md`.
- Notarisierung entfällt wegen privater API. Lokale Builds signiert `build-app.sh` mit „Apple Development“, falls vorhanden (die Freigabe „Bedienungshilfen“ überstand einen Neubau [gemessen 2026-11-09]); Release-Image bleibt ad-hoc, damit kein persönliches Zertifikat im Download steckt. Das Zurücksetzen von TCC-Freigaben sperrt der globale Hook `ops-guard.sh`; `install.sh` öffnet stattdessen die Seite „Bedienungshilfen“.
- `IOAVService` ist eine private Apple-API: nicht App-Store-tauglich, kann mit macOS-Updates brechen.
- Safari-Vollbild, in dem Klicks nicht gehen (2026-11-15): nicht durch MonitorDeck verursacht; blieb auch bei beendeten eigenen Apps, Safari-Neustart behob es. Der Event-Tap (`MediaKeys.swift`) hört nur auf Tasten, nicht auf die Maus.
