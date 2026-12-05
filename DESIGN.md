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
