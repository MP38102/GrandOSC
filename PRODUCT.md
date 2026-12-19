# PRODUCT

GrandOSC ist eine anpassbare Bedienoberflaeche fuer Lichtpulte (macOS, iPadOS, iOS). Prinzip: maximale Funktion, einfache Bedienung.

## Referenz FaderBay (nur Produktseite und App-Store-Seite gelesen, App nicht getestet)
Belegt durch faderbay.com und App-Store-Seite (iPad):
- Mac (macOS 14+, Apple Silicon) und iPad (iPadOS 17+), getrennt verkauft, iPad 59,99 EUR.
- 30 Playback-Fader plus 2 Master, 5 Dual-Ring-Encoder, Drehregler, Master-Raeder, Jog-Wheel, Befehlstastatur, Lichtstreifen.
- 3 Workspace-Panels (Playback 15, zweite Bank 15, Programmer), Ansichten "Console", "Console + Playback", "All three"; Panels auf mehrere Bildschirme verteilbar.
- MIDI und OSC; Feedback (Fader, Tasten, Farben) nur mit mitgelieferten Setup- und Runtime-Plugins fuer die Konsolensoftware.
- Demo-Modus offline, Plugin-Export, Befehlsverlauf. Keine eigene Lichtausgabe.
- Nicht verifiziert: Instagram-Inhalt, Layout-Editor-Tiefe, iPhone-Version (nicht gefunden).
Luecke, die GrandOSC fuellt: freie Layouts (Drag and Drop), iPhone-Oberflaeche, herstelleruebergreifende Adapter.

## MVP
1. Verbindungsverwaltung OSC/UDP mit Status und Wiederverbindung.
2. Adapter grandMA3 (Fader, Tasten, /cmd) mit Rueckmeldung.
3. Widgets: Fader, Button, Toggle, Encoder, Label/Status.
4. Layout-Editor (Raster, Drag and Drop, Seiten), Edit Mode und Live Mode.
5. Profile, JSON-Export/Import, Demo-Modus (klar als Simulation markiert).

## Wichtige Erweiterungen
MIDI (CoreMIDI) und MIDI Learn, grandMA2-Adapter, Chimp-Adapter, universeller OSC-Editor, Herstellerprofile als Daten, iPhone-Layouts, lokale Sync (Bonjour, Mac als Host), Verbindungsdiagnose, Auto-Backups.

## Spaeter
Community-Bibliothek, Jog-Wheel, weitere Hersteller, iCloud-Sync.

## Offene Produktfrage
Zielsystem fuer den ersten echten Test (Hardware oder onPC verfuegbar?).

## Stand der Oberflaeche (2026-12-05)
- Feste Pult-Oberflaeche je Pult, nicht editierbar (Layout-Editor ist hinter dem Feature-Flag `layoutEditor` ausgeblendet). Bauteile (Fader mit Pillen-Schlitz, eckige Tasten, Encoder mit Leuchtring, Level-Wheel) folgen dem Aufbau der FaderBay-Bilder, ohne deren Grafiken zu kopieren.
- Gesamtpult: Auf iPad quer und am Mac gilt fuer alle Profile (grandMA3, Eos, Chimp) dieselbe Oberflaeche mit zwei Seiten, Executors und Programmer. Am Mac zeigt ein Fenster beide Seiten nebeneinander, "Ansicht: Getrennt" (Menue Fenster oeffnen) trennt sie wieder. iPhone und iPad hoch: kompakte Seiten Playback, Programmer, Befehle.
- Ein Pult ueber drei Geraete: Sektion links, Mitte, rechts je Geraet, Kopplung per MultipeerConnectivity (Host oder Beitritt). Nur Pult-Seite und Belegung werden geteilt, nicht die Bedienung.
- Mac: Mapping-Modus (Taste oder MIDI auf ein Element legen, MIDI Learn, Belegung wird gespeichert), Werkzeuge (Tap-Tempo, Pan/Tilt-Feld, Merkmal-Tasten, Farbwahl), zusaetzliche Fenster fuer Executors, Programmer und Werkzeuge. Eigene DMX-Engine "Licht" seit 2026-12-06 (docs/DASLIGHT.md).
- Ehrlichkeit: Werkzeuge senden nur, wo der Adapter einen dokumentierten Pfad hat (derzeit Chimp). Tempo und Farbe senden nirgends. Elemente ohne Pultziel sind gedaempft und nicht bedienbar.

## Stand der Oberflaeche (2026-12-13)
Eine Oberflaeche fuer grandMA3 (reines OSC, ohne Plugin) und Infinity Chimp, siehe DESIGN.md. ETC Eos ist nicht mehr waehlbar. Aus der Oberflaeche entfernt: alter Layout-Editor, Mehrgeraete-Kopplung, Sicherungen, Werkzeuge (Tap-Tempo, XY, Farbe). Abschnitte weiter oben, die das beschreiben, sind ueberholt.

## Classic-Variante (2026-12-13)
Zweite App "GrandOSC Classic" (eigene Bundle-ID) mit der Chimp- und der grandMA3-Ansicht vom Stand vor der einheitlichen Oberflaeche, ohne ETC Eos und ohne Plugins. UI eingefroren unter `Apps/Classic/`, Kern (`GrandOSCCore`) gemeinsam. Die grandMA3-Ansicht ist fuer Querformat gedacht.

## FaderBay-Abgleich (2026-12-19, nur grandMA3 und Chimp, ohne Plugin-Zwang, eigenes Layout)
Schon da: Playback-Bank, Fader, Eingabe, Pools, Encoder, Befehlsverlauf, Verbindungsdialog mit Diagnose, drei Farbschemata, MIDI Learn, Mac-Fenster, Demo, Fader-Uebernahme.
Neu in dieser Runde: Paketzaehler im Kurzformat (RX 1.3K, TX 18) im Verbindungsdialog, eigene Beschriftungs- und Akzentfarbe, Sicherung exportieren und einlesen (Pult, Adresse, Ports, MIDI-Belegung).
Runde 2 (2026-12-19): Encoder mit Doppelring (aussen Zuordnung, innen Stellung) und Jog-Rad (Taste "Jog" auf der Encoder-Ansicht, dreht den gewaehlten Encoder). Eigener Look: Farbwechsel der Ansichtsleiste (aus, langsam, mittel), die Startanimation mit den fuenf Fadern war schon eigen. Executors und Layout als optionale Ansichten: nur sichtbar mit grandMA3 und dem Schalter "Runtime-Plugin nutzen" im Verbindungsdialog (standardmaessig aus). Ohne antwortendes Plugin bleiben sie leer mit Hinweis, alle anderen Ansichten arbeiten unveraendert.
Offen:
1. Layout: Rubberband-Auswahl, Dimmerbalken, Mehrfachauswahl (heute: Zelle antippen waehlt ein Fixture).
2. Plugin-Export und Einrichtungsablauf aus der App.
3. Jog-Bewegung zeigt sich nicht im Ring des gedrehten Encoders (Ring zaehlt nur eigene Drehungen).
4. Echte Plugins an onPC/Pult nicht getestet.

Runde 3 (2026-12-19): Layout mit Gummiband und Mehrfachauswahl ("Hinzufuegen" ergaenzt statt ersetzt), Jog-Rad dreht den Ring des gewaehlten Encoders mit, Executors nach Reihen gruppiert, Plugin-Export aus dem Verbindungsdialog (optional, nur grandMA3).
