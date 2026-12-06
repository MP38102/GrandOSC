# ROADMAP

- [x] M0 Projektdokumente, FaderBay-Analyse (Webquellen), Pult-Recherche (docs/PROTOCOLS.md)
- [x] M1 Kern: OSC-Codec, UDP- und TCP-Transport mit Framing, Verbindungsautomat mit Liveness und Keep-alive, ConsoleAdapter, Adapter fuer grandMA3, Eos und Chimp, Mock-Pulte (Simulation), 67 Tests gruen
- [x] M2 Xcode-Projekt (3 Ziele), Fader, Taste, Rueckmeldung. In Simulatoren und am Mac mit Mock-Pult gezeigt
- [x] M3 Widgets (Fader, Taste, Schalter, Encoder, Label), Layout-Editor mit Edit/Live, Seiten, JSON-Speicherung pro Adapter und Formfaktor. Simulatorstand, Mac-Editor offen
- [ ] M4 Profile, Export/Import, Demo-Modus
- [ ] M5 MIDI, MIDI Learn. Chimp-Adapter steht (nur simuliert). Offen: Textkanal fuer MA2 und Titan, MA2-Adapter
- [ ] M6 Sync, iPhone-Layouts, Review und Audit

Offen vor allem: erster Test an echter Hardware (grandMA3, Eos, Chimp), Belegungen der Starterlayouts pruefen, iPad-Raster an die Hoehe anpassen.
Stand 2026-12-05: Bauen und Testen laeuft auf Maxis Mac (Xcode 27.2, Swift 6.4). Xcode-Projekt wird aus `project.yml` mit `xcodegen generate` erzeugt.

Stand 2026-12-05 (Nachtrag): feste Oberflaechen, FaderBay-nahe Bauteile, Gesamtpult am Mac fuer alle Profile, Mehrgeraete-Pult (Kern und Transport), Mapping mit MIDI Learn, Werkzeuge. Noch offen: echter Test der Kopplung mit mehreren Geraeten, gemeinsame Seite an Widget-Ziele binden, Verbindungsdiagnose, Backup-Wiederherstellung in der UI, Erststart-Anleitung je Pult, Test an Hardware.

Stand 2026-12-06: Daslight-Matrix in docs/DASLIGHT.md. Lichtengine Runde 1 im Kern (Patch, Art-Net/sACN, Szenen, Chaser, Effekte, Super Scenes, Tempo) mit Licht-Fenster. Runde 2: Engine als Ziel der Widgets und MIDI-Zuordnung, 2D-Ansicht, Profil-Editor, Art-Net-Eingang. Runde 3: 3D-Visualizer, Audio-Beat, GDTF/OFL-Import.
