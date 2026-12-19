# DESIGN (Aufwand: Mittel, vom Nutzer gewaehlt)

Grundlage: Apple HIG. Dunkles Theme zuerst (Buehne), grosse Touchziele (min. 44 pt, Fader-Kappen 56+ pt).

## Aufbau der App (ab 2026-12-13, ersetzt alle frueheren Oberflaechen)
Eine Oberflaeche fuer grandMA3 und Infinity Chimp. Kein Plugin noetig.
- Immer sichtbar: Verbindung (Tipp oeffnet Einrichtung), Seite, Befehlszeile mit Verlauf.
- Fuenf Ansichten, je ein Tipp (breit links, schmal unten): Playback, Fader, Eingabe, Pools, Encoder. Chimp hat zusaetzlich die Uebersicht (Kommandozeile, Programmer-LEDs, Fader mit Namen und Pegel, Master, Executoren, Encoder-Texte).
- Eingabetasten tragen Symbol und Namen. Bei geringer Hoehe (iPhone quer, Umgebungswert `padCompact`, unter 430 pt) nur das Symbol, Fader-Reihen und Tasten niedriger.
- Chimp: Zurueck (halten wiederholt) und Wort loeschen sind auch in der Kommandozeile oben. Die Fader-Seite zaehlt die App mit (das Pult nennt keine Nummer), Seitenname kommt vom Pult. Der Chimp hat keinen Grand Master.
- Kein seitliches Scrollen: passen nicht alle Fader, gibt es Bank-Tasten.
- Namen vergibst Du selbst (Klebestreifen lang druecken, in Pools Taste "Name"). Das Pult liefert ueber reines OSC keine Namen.

## Designsystem
- Farbschemata in `ThemeStore` (GrandOSC, Neon, Buehne). Flaeche dunkel, je Fuenfergruppe eine Farbe.
- Signatur: Klebestreifen wie am Pult als Beschriftung jedes Faders.
- Masse: Abstand 8, Radius 10, Trefferflaeche mindestens 44 pt. SF Rounded ueber Textstile (Dynamic Type bis Stufe accessibility1), Ziffern monospaced.
- Farbe traegt Folge: Befehlswoerter mit Rahmen in Akzent, Loeschendes rot (Rahmen und Schrift), Ziffern neutral. Symbole aus SF Symbols.
- Ohne Verbindung ist die Ansicht gedaempft und gesperrt, in der Mitte steht der naechste Schritt.
- Bausteine: `PadKey`, `LevelFader`, `Knob`, `TapeLabel`. Gefuellt heisst aktiv oder Hauptaktion.

## Fader-Uebernahme (Sicherheit)
Die App kennt ueber reines OSC den Pultstand meist nicht. Deshalb gilt:
- Unbekannt (nach Verbinden, Seitenwechsel, Reconnect): gestrichelt, "?", Ziehen sendet nichts. Ruhiges Halten (0,6 s) setzt den Wert an der Fingerstelle.
- Bekannt: Pickup (Standard) oder Relativ, einstellbar.
- Master: Halten fragt nach, bei bekanntem Stand als Rampe. MIDI-Regler greifen nur am bekannten Wert.
- Grenze: Aendert jemand den Fader am Pult ohne Rueckmeldung, ist der bekannte Wert der zuletzt von der App gesendete und kann veraltet sein.
