# TESTING

Kategorien: automatisiert (laeuft per `swift test` oder xcodebuild), Hardware (an echtem Pult), nur simuliert (gegen Mock-Pult oder Fake), nicht getestet.
Stand 2026-12-05. Keine Hardware und kein onPC bisher getestet. Package: 67 automatisierte Tests, alle gruen.

| Bereich | Status | Wie |
|---|---|---|
| OSC-Codec (Roundtrip, Bytefolge, abgeschnittene und kaputte Pakete) | automatisiert | `swift test`, reine Logik |
| Verbindungs-Zustandsautomat, Backoff | automatisiert | reine Logik |
| ConnectionManager (Wiederverbindung, Trennen stoppt Retries, Liveness none/silenceIsLoss/ping, Keep-alive, Handshake, Senden nur verbunden) | automatisiert | gegen Fake-Transport |
| UDP-Transport | automatisiert | Loopback 127.0.0.1 |
| TCP-Transport mit Framing (Laengenpraefix und SLIP, inkl. Teilpakete, Leerframes, Grenzen) | automatisiert | Loopback, Framing als reine Logik |
| grandMA3-Adapter (Adressen, Skalierung, Prefix, Objekt-Rueckmeldung sis/sif/sii, Bindings, kein erfundenes Echo) | automatisiert | reine Logik. Geprueft: der Adapter erzeugt, was die Doku beschreibt. Nicht geprueft: dass ein Pult es annimmt. |
| Eos-Adapter (cmd mit #, key, fader, Handshake, ping, Feedback) | automatisiert + nur simuliert | reine Logik plus Loopback-Test ueber TCP gegen Eos-Mock (beide Framings, Timeout -> lost) |
| Chimp-Adapter (dokumentierte Pfade, namedKey/namedFader/Encoder, Keep-alive /ping, Capabilities) | automatisiert + nur simuliert | reine Logik, Mock-Test. Datentyp und Faderbereich am echten Chimp unbekannt. |
| Layout-Modell (Platzierung, Kollisionen, Verschieben, Skalieren, Seiten, Validierung, JSON-Roundtrip, Versionspruefung, kaputte Datei, Verkleinern beim Hinzufuegen) | automatisiert | `LayoutTests` |
| Widget-Ziele und Rueckmeldung auf Widgets | automatisiert | reine Logik |
| Gesamtkette Session -> Transport -> Mock-Pult -> Rueckmeldung (MA3 UDP, Eos TCP, Chimp UDP) | nur simuliert | Loopback gegen `MockConsoleServer` |
| iPhone-App Live: Verbinden, Fader, Taste, Schalter, Rueckmeldung | nur simuliert | iPhone 17 Simulator, Demo-Modus, Screenshots |
| iPhone-App Edit: Widget waehlen, verschieben, skalieren, hinzufuegen, Inspektor, Layout bleibt nach Neustart | nur simuliert | iPhone 17 Simulator, per Touch-Pfad |
| Optik der Widgets (Fader, Taste, Encoder, Getrennt-Zustand) | nur simuliert | iPhone 17 und iPad Simulator, Screenshots, verbunden und getrennt. Mac nur gebaut. |
| iPad-App: Live-Ansicht, Edit-Raster, Inspektor als Seitenpanel | nur simuliert | iPad Pro 13-inch (M5) Simulator, Sichtpruefung. Verschieben und Skalieren dort nicht eigens bedient. |
| macOS-App: Verbinden (Demo), Taste, Fader, Rueckmeldung, Status | nur simuliert | App gestartet, per Accessibility bedient, Mock-Pult. Edit-Modus am Mac nicht bedient. |
| Lokales-Netzwerk-Berechtigung iOS (echtes Geraet) | nicht getestet | Simulator fragt nicht |
| grandMA3 echt oder onPC | nicht getestet | keine Hardware |
| Tasten-Adresse `/PageN/KeyNNN` und Objektbindungen MA3 | Annahme | aus Doku abgeleitet, nicht verifiziert |
| Eos Tastennamen (go_0, stop_back_0, blind) | Annahme | nicht verifiziert |
| Eos echt, Chimp echt | nicht getestet | keine Hardware |
| Textkanal (MA2 Telnet, Titan) | nicht implementiert | nur Vertrag im Kern |
| grandMA2 | nicht umgesetzt | |

## Was der Mock beweist und was nicht
Die Mock-Pulte sind eine SIMULATION. Sie zeigen, dass Codec, Transport, Zustandsautomat, Adapter und UI zusammenspielen. Sie zeigen nichts darueber, wie ein echtes Pult reagiert.

## Bekannte Schwaechen
- Starterlayouts sind Beispiele mit ungeprueften Belegungen.
- iPad: das Starterlayout belegt nur 8 von 12 Spalten, rechts bleibt Flaeche frei.
- Aktiver Tastenzustand (LED) nur im Code, im Simulator nicht gesehen, weil das Mock-Pult keine Tasten-Rueckmeldung sendet.
- Der Skalieren-Griff verdeckt bei sehr schmalen Widgets einen Teil des Wertes.

## Naechster echter Test
grandMA3 onPC oder Pult: in In & Out -> OSC eine Zeile mit UDP, Port und Receive Command = Yes anlegen. In der App Demo ausschalten, Pult-IP und Port eintragen. Mit `/cmd` und Fader pruefen, Rueckmeldung mitschneiden. Danach Eos und Chimp mit denselben Schritten.
