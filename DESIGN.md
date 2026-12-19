# DESIGN (Aufwand: Mittel, vom Nutzer gewaehlt)

Grundlage: Apple HIG. Dunkles Theme zuerst (Buehne), grosse Touchziele (min. 44 pt, Fader-Kappen 56+ pt).

## Aufbau der App (ab 2026-12-13, ersetzt alle frueheren Oberflaechen)
Eine Oberflaeche fuer grandMA3 und Infinity Chimp. Kein Plugin noetig.
- Immer sichtbar: Verbindung (Tipp oeffnet Einrichtung), Seite, Befehlszeile mit Verlauf.
- Fuenf Ansichten, je ein Tipp (breit links, schmal unten): Playback (nur grandMA3), Fader, Eingabe, Pools, Encoder. Chimp hat statt Playback die Ansicht Pult (Kommandozeile, Programmer-LEDs, Fader mit Namen und Pegel, Master, Executoren, Encoder-Texte).
- Eingabetasten tragen Symbol und Namen. Bei geringer Hoehe (iPhone quer, Umgebungswert `padCompact`, unter 430 pt) nur das Symbol, Fader-Reihen und Tasten niedriger.
- Chimp: Zurueck (halten wiederholt) ist auch in der Kommandozeile oben. Die Fader-Seite zaehlt die App mit (das Pult nennt keine Nummer), Seitenname kommt vom Pult. Der Chimp hat keinen Grand Master.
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

## Pultansicht und Unterwegs (2026-12-19)
- Ansicht "Pult" (Chimp und grandMA3): die feste Pultflaeche aus `ConsoleLayout.surface` in den App-Farben, alles auf einmal bedienbar. Elemente ohne OSC-Ziel sind gedaempft. Auf dem iPhone sind die Tasten klein, dort sind Fader, Eingabe und Encoder die Arbeitsansichten.
- Eingabe: Tasten in der Reihenfolge der Pultbloecke (Chimp wie am Pult: Funktionsblock neben dem Ziffernblock, darunter die Reihe Shift bis Pause, rechts Blind/Hlt/Fan/Off/Clear/Home; MA3: Funktionen, Objekte, Ziffernblock). Dazu Auswahlwerkzeuge. Encoder sind Jog-Raeder (im Kreis ziehen, Antippen = Encodertaste); das Pan/Tilt-Feld erscheint nur auf der Merkmalseite Position. Makros, Chimp-Executor-Ansicht und "Wort weg" gibt es nicht mehr (Entscheidung Maxi 2026-12-19).
- Unterwegs: Display bleibt an (abschaltbar), Neuverbinden bei Netzwechsel und nach Standby, gehaltene Tasten werden beim Verlassen der App, bei Verbindungsverlust und beim Trennen losgelassen, Warn-Haptik beim Verlust.


## Look "Instrument" (2026-12-19, ersetzt den orangen Pult-Look)
Richtung: Messgeraet statt Spielzeug. Kuehles Schwarzgruen (Hintergrund 080B0A, Flaeche 0F1412, Taste 172019), Haarlinien statt Rahmenfarben, flache matte Flaechen ohne Verlauf, kleinerer Radius (7 pt), eine einzige Leitfarbe (Signal-Limette C4F04D) plus Cyan (Bearbeiten) und Koralle als Fadergruppenfarben. Schrift: System, mittelstark, keine runde Schrift mehr. Tasten tragen oben einen LED-Strich, Fader haben Schlitz, Skala und Kappe wie am Pult. Alle Werte sind zentral in `DeskPalette`, `Theme` und `Metric`; Ansichten lesen nur diese Tokens. Funktionen und das Chimp-Layout bleiben unveraendert. Dunkel ist die einzige Darstellung (Pult im Dunkeln), Kontrast Legende zu Taste liegt ueber 12:1, Akzent auf Schwarz ueber 14:1.
