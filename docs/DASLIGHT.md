# Daslight-5-Funktionen in GrandOSC: Matrix und Umsetzung

Stand 2026-12-06. Quelle fuer Daslight 5: Produktseite https://www.daslight.com/de/daslight5, https://www.daslight.com/de/hardware.htm und https://www.daslight.com/de/download.htm. Das Handbuch (PDF) wurde NICHT gelesen. Alles, was nur auf Namen oder Ueblichem beruht, ist als **[Annahme]** markiert.

## Entscheidung und Rahmen

Maxi will alle Daslight-5-Funktionen in der App, kompatibel mit dem Chimp. Das kippt die fruehere Regel "keine eigene DMX-Engine". PRODUCT.md und CLAUDE.md sind entsprechend angepasst: die eigene Lichtengine ist erlaubt, bleibt aber vom Pult-Adapter getrennt (eigenes Modul `Lighting` im Kern, Herstellerlogik weiter nur in Adaptern).

"Kompatibel mit dem Chimp" bedeutet hier zwei getrennte Wege:

- **Weg A, Chimp fernsteuern (OSC, gesichert laut Handbuch):** Executor, Fader, Masters, Keypad, Seitenwechsel. Es gibt keinen OSC-Befehl fuer eine Kommandozeile, keine Szenenerstellung, keine Fixture-Bibliothek, keine Effekte per OSC. Was der Chimp selbst abspielt (Cuelisten, Effekte, Palettes), wird ueber Executor-Tasten gestartet.
- **Weg B, eigene Engine der App:** Die App rechnet DMX selbst (Fixture-Bibliothek, Szenen, Chaser, Effekte, Super Scenes) und gibt es per Art-Net oder sACN an Nodes oder an einen Chimp-Eingang aus. Der Chimp wird dabei nicht gesteuert, sondern laeuft daneben (eigene Universen) oder mischt die Daten ein, falls sein Art-Net-/sACN-Eingang das kann. Ob der Chimp 300.G2 Art-Net oder sACN **empfaengt**, ist **[offen]**, das Handbuch wurde dazu nicht ausgewertet. Bis dahin gilt: Weg B arbeitet auf eigenen Universen, die ein Art-Net-Node ausgibt.
- **Weg C, MIDI (gesichert, Handbuch Seite 80):** Der Chimp hat MIDI-Eingang: Note On/Off 0 bis 59 Executoren (6 Seiten a 10), 60 bis 91 Virtual Executors, 100 bis 105 Tapsync. Die App kann MIDI an den Chimp senden, falls ein Geraet am DIN-Eingang haengt. Wird vom Kern (`MIDIManager`) bereits gelesen, Senden an den Chimp ist **[offen]**.

Ein echter Hardwaretest steht fuer nichts davon aus. Siehe TESTING.md.

## Matrix

Spalten: **Funktion** (Daslight 5), **Chimp ueber OSC (Weg A)**, **Eigene Engine (Weg B)**, **Machbar**, **Stand im Code**. Priorisiert: P1 zuerst, P3 zuletzt.

| # | Funktion Daslight 5 | Chimp per OSC/MIDI | Eigene Engine | Machbar | Prio | Stand |
|---|---|---|---|---|---|---|
| 1 | Fixture-Bibliothek (rund 20.000 bis 25.000 Profile, Cloud) | nein | eigene Bibliothek im JSON-Format, Import fremder Formate (GDTF, OFL) spaeter | Teilweise: Mini-Bibliothek ja, 25.000 Profile und Cloud nein (Rechte und Aufwand) | P1 | Modell und Mini-Bibliothek gebaut |
| 2 | Online-Profilersteller | nein | Profil-Editor in der App | ja, spaeter | P3 | offen |
| 3 | LED-Matrix und LED-Streifen als eigene Fixtures | nein | Pixel-Fixture mit n Zellen | ja | P2 | Modell gebaut (Zellen als Kanalgruppen) |
| 4 | DMX-Patch (Matrix und Liste), bis 100 Universen | nein | `Patch` mit Universum, Adresse, Kollisionspruefung | ja | P1 | gebaut, getestet |
| 5 | Gruppen (unbegrenzt) | nein | `FixtureGroup` | ja | P1 | gebaut |
| 6 | Pan/Tilt-Grenzen, Dimmer-Limits, Invertieren, Tauschen | nein | Pro Fixture `Limits` | ja | P2 | gebaut |
| 7 | Szenen (Steps, Fades, manuell, Farbpaletten) | Chimp-Executor starten | `Scene` mit Steps und Fade | ja | P1 | gebaut |
| 8 | Bis zu 1000 Baenke | Executor-Seiten (6 mal 10) | Szenenbanken | ja | P1 | gebaut (Banken im Modell) |
| 9 | Szenen blind bearbeiten | Chimp: Blind-Taste (`/chimp/programmer/blind`) | Editieren ohne Ausgabe | ja | P2 | Modell erlaubt es, UI offen |
| 10 | Prioritaeten, Wiederholungen, "Springe zu", Segmente, Richtung vor/rueck/Ping-Pong | nein | `ScenePlayback` | ja | P1 | gebaut (Richtung, Wiederholung, Sprung) |
| 11 | Szenen-Steuerung: Pause, Stop, Weiter, Zurueck, Geschwindigkeit | Chimp `/chimp/fader/N/go,pause` | im Engine-Transport | ja | P1 | gebaut |
| 12 | FX-Engines: Color, Chaser, Move, Value, Curve, Mappings, Color Mappings | Chimp-Effekte nur per Executor | `Effect` mit Wellenformen, Phasing, Groesse, Geschwindigkeit | Teilweise: Sinus, Rampe, Rechteck, Dreieck, Zufall, Farbzyklus ja. "Mappings" (Overlay-Mapping in 2D) nur spaeter | P1 | Wellen-Effekte gebaut, Mappings offen |
| 13 | Absolute und relative FX-Attribute | nein | `Effect.mode` | ja | P2 | gebaut |
| 14 | Super Scenes (Timeline, mehrere Szenen, Beats statt Zeit, Automation) | nein | `SuperScene` mit Spuren und Clips | Teilweise: Timeline mit Clips und Dimmer-Automation ja, Audio-Import nur Wiedergabe-Zeitbezug | P2 | Timeline-Kern gebaut, Audio offen |
| 15 | Live-Regler je Szene (Dimmer, Speed, Phasing, Groesse) | Chimp `/chimp/fader/N/value` | `LiveControls` | ja | P1 | gebaut |
| 16 | Live-Mixer (Dimmer, HUE/Sat, Flash, Strobe, Blackout, Solo je Gruppe) | Chimp Master `/chimp/master/N` | `LiveMixer` | ja | P1 | gebaut (Master, Blackout, Flash, Solo) |
| 17 | Blackout, Master | Chimp-Master | `masterLevel`, `blackout` | ja | P1 | gebaut |
| 18 | BPM-Sync: Tap, manuell | Chimp-Tapsync per MIDI (100 bis 105) | `BeatClock` | ja | P1 | gebaut |
| 19 | BPM-Sync: Audio-Erkennung, Mikrofon, Line-In | nein | AVAudioEngine | Teilweise: Beat-Erkennung moeglich, Qualitaet **[Annahme]** unsicher | P3 | offen |
| 20 | BPM-Sync: MIDI-Clock | nein | CoreMIDI-Clock-Zaehler | ja | P2 | Kern `BeatClock.midiClockTick` gebaut |
| 21 | BPM-Sync: Ableton Link | nein | Link-SDK (Lizenz, C++) | unsicher, Fremd-SDK | P3 | nicht begonnen |
| 22 | Touch-Fenster mit eigenen Oberflaechen (Tasten, Fader, Drehregler, Farbrad, XY, Encoder) | Chimp-Oberflaeche ist schon da | Widgets existieren, Ziele auf die Engine ausdehnen | ja | P1 | Widget-Bindung an Engine in dieser Runde: Szenenstart |
| 23 | Zuordnung per MIDI, OSC, Tastatur, DMX-Eingang | MIDI-Mapping existiert | Engine als Ziel der Zuordnungen | Teilweise: MIDI und Tastatur ja, OSC-Eingang ja, DMX-Eingang nur mit Art-Net-Eingang | P2 | MIDI-Binding existiert, Engine-Ziele offen |
| 24 | Mapping-Modus (jede Funktion belegen) | MIDI-Learn existiert | Engine-Aktionen als Ziele | ja | P2 | offen |
| 25 | Softwaresperre mit Passwort | nein | Sperre im AppModel | ja | P3 | offen |
| 26 | Live-Beobachter ausgehender DMX-Werte | nein | `DMXMonitor` | ja | P1 | Kern liefert Universum-Puffer, Monitor-Ansicht gebaut |
| 27 | 2D-Geraeteansicht mit Farb- und Gobo-Steuerung, Pan/Tilt-Flaeche | nein | SwiftUI-Ansicht | ja | P2 | offen |
| 28 | 3D-Visualizer | nein | SceneKit oder RealityKit | ja, aber gross | P3 | offen (Maxi hat 3D bewusst gewollt) |
| 29 | DMX-Ausgabe ueber Daslight-Interfaces (USB, XLR) | nein | Kein Treiber fuer Daslight-USB. Ausgabe nur per Art-Net/sACN an Nodes, USB-DMX spaeter | Art-Net/sACN ja. Daslight-Hardware nein (geschlossen) | P1 | Art-Net- und sACN-Paketbau gebaut, Sender per UDP |
| 30 | Art-Net (bis 100 Universen) | Chimp-Empfang **[offen]** | `ArtNetSender` | ja | P1 | gebaut, Paketformat getestet, Netz nicht |
| 31 | sACN (nicht bei Daslight genannt) | Chimp-Empfang **[offen]** | `SACNSender` | ja | P2 | Paketbau gebaut |
| 32 | Standalone auf Interface (Szenen auf Hardware schreiben) | nicht uebertragbar | nein | nein: proprietaeres Format der Interfaces | - | verworfen |
| 33 | Remote-App (iOS/Android), mehrere Remotes | iPad-Kopplung im Parallel-Thread | App selbst ist Remote | Teilweise (Kopplung anderer Thread) | - | nicht Teil dieses Threads |
| 34 | Abtrennbare Fenster (Multiscreen) | - | Mac-Fenster existieren | ja | P3 | Mac-Fenster vorhanden |
| 35 | Update-Pruefung, Hardware-Manager, Firmware | nein | nein | nein: Hersteller-spezifisch | - | verworfen |
| 36 | Pixel-Mapping (Video auf LED) | nicht genannt bei Daslight | nein | nicht Teil von Daslight 5 laut Seite **[Annahme: nicht vorhanden]** | - | nicht geplant |
| 37 | Passwort/Teilsperre, Lizenzstufen Express/Full | nein | nein | nicht noetig (kein Lizenzmodell in der App) | - | verworfen |

## Wege je Ziel auf dem Chimp, wo OSC nicht reicht

| Was die App will | OSC allein | Ersatzweg | Kommentar |
|---|---|---|---|
| Kommandozeile als Text senden | nein (Handbuch) | Keypad-Tasten einzeln senden (`/chimp/programmer/keypad/...`), so wie in der Chimp-Oberflaeche schon angelegt | Tippen langsam, aber gesichert |
| Cue/Szene auf dem Chimp erstellen | nein | Keypad-Folge (Record, Cue, Enter) senden | Ablauf **[Annahme]**, Pult-Bedienlogik, am Pult pruefen |
| Fixture waehlen und Farbe setzen | Teilweise: Encoder-Inkremente, Pan/Tilt-XY | Eigene Engine auf eigenem Universum | Fixture-Auswahl per Keypad moeglich, Werte per Encoder `inc` |
| Beliebigen DMX-Wert aufs Pult | nein | Art-Net/sACN-Eingang des Chimp **[offen]** | Erst am Pult klaeren |
| Effekt starten | nein (nur per Executor) | Effekt als Cue in Executor legen, App startet Executor | gesichert fuer Executor-Start |

## Reihenfolge der Umsetzung

Runde 1 (diese Runde, Kern mit Tests): Fixture-Profil, Patch, Gruppen, Universum-Puffer, Art-Net- und sACN-Paketbau und Sender, Szenen mit Fade, Chaser, Wellen-Effekte, Master und Blackout, BeatClock mit Tap, Engine mit Takt, Super-Scene-Timeline, Monitor. Dazu eine "Licht"-Oberflaeche in der App (Szenenraster, Master, Blackout, Tap, DMX-Monitor).

Runde 2: Engine als Ziel der Widgets und MIDI-Zuordnung, 2D-Ansicht, Profil-Editor, Art-Net-Eingang, MIDI-Clock-Anbindung.

Runde 3: 3D-Visualizer, Audio-Beat-Erkennung, GDTF/OFL-Import, Link.

## Stand nach Runde 2 und 3 (2026-12-06)

Gebaut: Trigger-Belegung (MIDI, Tastatur, Art-Net-Eingang als DMX-In, Lernen, gespeichert), Engine-Aktionen (Szene, Flash, Pegel, Tempo, Master, Gruppen, Blackout, Tap, Super Scene), 2D-Ansicht (Position ziehen, Flash), 3D-Visualizer (SceneKit, Kegel mit Farbe und Pegel, Mover mit Pan und Tilt), Patch-Editor, Profil-Editor, OFL-JSON-Import, Mikrofon-Beat-Erkennung, Softwaresperre mit Code.

Nicht gebaut, mit Grund:
- **GDTF-Import:** gebaut (eigener ZIP-Leser mit Deflate, description.xml mit Modi, Kanaelen, Offsets, Feinkanaelen). Nur gegen selbst gebaute Beispiele getestet, nicht gegen echte GDTF-Dateien. Geometrie, Wheels und Funktionsbereiche werden nicht gelesen.
- **Ableton Link:** Fremd-SDK mit Lizenz, nicht eingebunden.
- **Overlay-Mapping in 2D (FX per Flaeche):** nicht gebaut.
- **Szenen-Editor:** gebaut (Steps mit Farbe, Pegel, Fade, Halten, Richtung, Wiederholung, Beat-Sync, Springe-zu, Effekte) und Super-Scene-Editor (Clips, Automation). Nur gebaut, nicht bedient. Shows werden automatisch in Application Support gespeichert und beim Start geladen, dazu Speichern unter und Oeffnen (JSON, Version, .bak).
- **Blind-Bearbeitung, Farbpaletten, Segmente innerhalb einer Szene:** Modell vorbereitet, keine Oberflaeche.
- **Widgets der Pult-Oberflaeche als Ziel der Engine:** die Belegung laeuft ueber die eigene Trigger-Liste im Licht-Fenster, nicht ueber die Chimp-Widgets.
- Alle Teile nur gebaut, nicht bedient. Screenshots fehlen (keine Bildschirmaufnahme-Berechtigung in der Sitzung).

## Ehrlich zu den Grenzen

- Die "knapp 25.000 Profile" lassen sich nicht uebernehmen. Eine eigene Mini-Bibliothek ist moeglich, Import von GDTF und Open Fixture Library ist der realistische Weg.
- Standalone-Ausgabe auf Daslight-Hardware und deren Firmware sind proprietaer und bleiben draussen.
- Nichts davon ist an echter Hardware getestet. Der Art-Net- und sACN-Paketbau wird gegen die Bytefolgen der Spezifikation getestet (aus dem Gedaechtnis geschrieben, **[Annahme]** bis ein Node es annimmt).
