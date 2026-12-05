# TESTING

Kategorien: automatisiert (laeuft per `swift test` oder xcodebuild), Hardware (an echtem Pult), nur simuliert (gegen Mock-Pult oder Fake), nicht getestet.
Stand 2026-12-05. Keine Hardware und kein onPC bisher getestet.

| Bereich | Status | Wie |
|---|---|---|
| OSC-Codec (Roundtrip, Bytefolge, abgeschnittene und kaputte Pakete) | automatisiert | `swift test` im Package, 7 Tests |
| Verbindungs-Zustandsautomat und Backoff | automatisiert | reine Logik, 6 Tests |
| ConnectionManager (Wiederverbindung, Trennen stoppt Retries, Liveness, Senden nur verbunden) | automatisiert | gegen Fake-Transport, 4 Tests |
| UDP-Transport (Senden, Empfangen auf Listen-Port) | automatisiert | Loopback 127.0.0.1, 1 Test |
| grandMA3-Adapter (Adressen, Skalierung, Prefix, Rueckmeldung parsen, Capabilities) | automatisiert | reine Logik, 6 Tests. Gepruefte Aussage: der Adapter erzeugt das, was die Doku beschreibt. Nicht geprueft: dass ein Pult es so annimmt. |
| Gesamtkette Session -> UDP -> Mock-Pult -> Rueckmeldung | nur simuliert | Loopback-Test gegen `MockConsoleServer` |
| iPhone-App (Verbinden, Fader, Taste, Rueckmeldung) | nur simuliert | iOS-Simulator (iPhone 17), Demo-Modus mit Mock-Pult, Sichtpruefung per Screenshot. Drag-Gesten per Simulator-Swipe. |
| macOS-App | nur gestartet | Build ok, App startet und oeffnet ein Fenster. Verbinden, Fader und Taste nicht bedient. |
| iPad-App | nur simuliert | iPad Pro 13-inch (M5) Simulator, Demo-Modus: verbunden, Fader 71, Rueckmeldung 71, Taste frei. Layout danach korrigiert (oben verankert). |
| grandMA3 echt oder onPC | nicht getestet | keine Hardware, kein onPC |
| Rueckmeldeformat des grandMA3 | unbekannt | Doku beschreibt es nicht. Der Adapter nimmt das Sendeschema an. Muss per Mitschnitt geklaert werden. |
| Tasten-Adresse `/PageN/KeyNNN` | Annahme | aus der Doku abgeleitet, nicht verifiziert |
| Lokales-Netzwerk-Berechtigung iOS (echtes Geraet) | nicht getestet | Simulator fragt nicht |
| Chimp 300.G2 | nicht getestet, Doku nicht gelesen | |
| grandMA2 | nicht recherchiert | |

## Was der Mock beweist und was nicht
Der `MockConsoleServer` ist eine SIMULATION. Er zeigt, dass Codec, Transport, Zustandsautomat, Adapter und UI zusammenspielen. Er zeigt nichts darueber, wie ein echtes grandMA3 oder anderes Pult reagiert.

## Naechster echter Test
grandMA3 onPC oder Pult: in Menue In & Out -> OSC eine Zeile mit UDP, Port und Receive Command = Yes anlegen. In der App Demo ausschalten, Pult-IP und Port eintragen. Mit `/cmd` und Fader pruefen, dann Rueckmeldung mitschneiden.
