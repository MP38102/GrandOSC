# DESIGN (Aufwand: Mittel, vom Nutzer gewaehlt)

Grundlage: Apple HIG. Dunkles Theme zuerst (Buehne), grosse Touchziele (min. 44 pt, Fader-Kappen 56+ pt).

## Farben (Entwurf)
- Hintergrund #0E1013, Flaeche #171A1F, Flaeche hoch #20242B, Linie #2B3038
- Text #E8EAED, Text gedaempft #8B929C
- Akzent #FF9F1C (Live), Edit-Modus #3DA5FF, OK #34C759, Warnung #FFD60A, Fehler #FF453A
Kontrast wird beim Bau geprueft.

## Typografie
SF Pro, Ziffern monospaced (`monospacedDigit`) fuer Werte, Labels 11-13 pt, Werte 15-17 pt.

## Prinzipien
- Live Mode: Layout gesperrt, Edit Mode klar erkennbar (blauer Rahmen), Wechsel per einem Schalter, keine Bestaetigungsdialoge.
- Umsetzung Edit/Live: Chip LIVE/EDIT oben rechts. Im Edit Mode blauer Rahmen und Raster, Widgets lassen sich ziehen, ein Griff skaliert das gewaehlte Widget, Inspektor als Seitenpanel (iPad, Mac) oder Sheet (iPhone, zweiter Tipp auf das gewaehlte Widget oder Button in der Leiste). Platzierung nur auf freien Rasterzellen, Vorschau rot bei Kollision.
- Statusleiste: Verbindung, Pult, Latenz.
- Mac: Panels/Fenster, Inspector rechts. iPad: Seiten-Tabs, Bedienelemente gross. iPhone: eigene kompakte Seiten, Schnellzugriff.

## Bedienelemente (Umsetzung)
Leitidee: Die Elemente erinnern an Pulthardware, damit sie im dunklen Saal auf einen Blick lesbar sind. Bernstein heisst "hier liegt Pegel an".
- Fader: geschlitzter Kanal mit Skala (0, 25, 50, 75, 100), Kappe mit drei Griffrillen. Kappe grau im Nullstand, bernstein sobald Pegel anliegt, Kanal zeigt den Pegel als Fuellung. Gruene Marke und "Pult NN" zeigen den vom Pult bestaetigten Wert. Wert gross, monospaced Ziffern.
- Taste: traegt ihren Namen selbst (kein Zusatzwort). LED oben, drei Zustaende: Ruhe, Finger drauf (heller, leicht eingedrueckt), vom Pult aktiv (bernsteinfarbene LED und Rahmen).
- Encoder: Bogen ueber 270 Grad. Absolut: Fuellung bis zum Wert. Relativ: Rastpunkte, nur die Marke.
- Getrennt: alle Elemente sichtbar gedaempft und entsaettigt, damit nie der Eindruck entsteht, sie wirkten.
- Raster: Zellen duerfen hoeher als breit sein (bis 1,7 mal), damit die Flaeche genutzt wird.

## Aktualisierung 2026-12-05
- Palette: Chassis 1C1D20, Kappen 303135 bis 222326, Executor-Farben 3B5BFF, 2FD3B5, 9C8CFF, Gruen und Orange. Aktive LED violett, Go gruen. SF-Schrift mit leichtem Tracking, keine Monospace-Schrift ausser Zahlen.
- Tasten: Radius 4, Fase (helle Oberkante, dunkle Unterkante), drei Stufen (Go, Haupttaste, normal). Kleine Tasten verkleinern die Beschriftung statt sie abzuschneiden.
- Fader: Pillen-Schlitz 12 pt, Leuchtlinie unter der Kappe, Kappe 30 x 46. Level-Wheel als geriffelte Walze. Encoder: Leuchtring (8 pt bei grossen), Silberring am fuenften, Ring an belegten kleinen Knoepfen.
- Bewegung: 150 bis 300 ms, Federn bei Tasten und Fadern, gleitender Panelwechsel, Statuspuls, Haptik auf iOS. Reduce Motion wird beachtet.
- Mapping-Modus: gedaempfte Flaeche, violetter Rahmen beim Lernziel, Belegung als Badge, lange druecken loescht.
- iPhone: Statusleiste zeigt nur Punkt und "SIM", Panelnamen einzeilig. Quer und hoch geprueft im Simulator.

## Chimp-Oberflaeche (Stand 2026-12-06)
- Eine Seite "Pult", Raster 132 x 84. Oben das Info-Display (rund 40 Prozent der Hoehe, Verbindungsstatus, Executor-Streifen), darunter von links nach rechts: 10 Executor-Spalten (Go, kurzer Fader, Flash-Taste), vier grosse Encoder ueber dem Funktionsblock 3 x 5 und dem Ziffernblock 4 x 5, rechts Blind/Hlt/Fan, Off/Clear/Home und vier Master mit Tasten 11 bis 14.
- Eine durchgehende untere Tastenreihe (Shift bis Pg +) liegt auf dem Spaltenraster des Mittelblocks (Schritt 5). Flash-Reihen liegen auf derselben Linie. Darunter eine dunkle Handauflage.
- Go-Taste: kurzer Druck Go, langer Druck (450 ms) Pause (`altTarget`). Fader-Skala nur am ersten Fader der Gruppe, damit Skalen nicht kollidieren.
- Sonderwidgets ueber den Titel: "Display" (Info-Display), "Power" (POWER und USB), "Handrest" (dunkle Leiste).
- MA3 folgt dem Gesamtbild der FaderBay (3 x 5 Spalten, je zwei Reihen Knopf und Taste, Fader, zwei Tastenreihen); dort wurde in dieser Runde nichts geaendert.
- Screenshots: docs/screenshots/20261206-0830-chimp-review2/ (vor Review 2) und 20261206-0900-chimp-review2-nachher/.
