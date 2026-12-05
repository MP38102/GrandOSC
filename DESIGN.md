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
