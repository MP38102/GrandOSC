# ARCHITECTURE

Entscheidung: Swift 6 + SwiftUI, nativ. Begruendung: CoreMIDI, Network.framework, geringe Latenz, ein Codebestand fuer drei Plattformen.

## Struktur
- `Packages/GrandOSCCore`: plattformfrei, testbar.
  - OSC: Codec (OSC 1.1, keine Bundles zu MA3).
  - Transport: UDP und TCP (Network.framework). TCP mit Framing: Laengenpraefix (4 Byte) oder SLIP, maximal 1 MiB pro Frame. Gemeinsames Protokoll `OSCTransport`.
  - Connection: Zustandsautomat (disconnected, connecting, connected, lost) mit Backoff, `ConnectionManager` als Actor mit Generationszaehler, Handshake nach Aufbau, Liveness und Keep-alive.
  - Adapter: Protokoll `ConsoleAdapter` (Capabilities, Standardtransport und Port, Liveness, Keep-alive, Handshake, Aktion -> OSC, OSC -> Rueckmeldung). Adapter fuer grandMA3, Eos, Chimp. Herstellerlogik nur hier. Der Textkanal (MA2 Telnet, Titan) ist bisher nur ein Vertrag.
  - Model: `ConsoleLayout` (Seiten, Widgets, Raster, Ziele), versioniert, JSON, `LayoutStore` pro Adapter und Formfaktor, kaputte Dateien werden zu `.broken` verschoben. Starterlayouts in `StarterLayouts.swift`.
  - Simulation: `MockConsoleServer` (UDP oder TCP) mit Antwortern fuer grandMA3, Eos, Chimp, ueberall als SIMULATION gekennzeichnet.
  - `ConsoleSession` verbindet ConnectionManager und Adapter (Aktion rein, Rueckmeldung raus).
- Apps: `Apps/Shared` (SwiftUI): `AppModel` (@Observable, Einstellungen, Layout, Edit/Live), `CanvasView` (Raster, Verschieben, Skalieren), `WidgetViews`, `InspectorView`, `ConsoleView`. Zwei Ziele in `project.yml` (xcodegen): GrandOSC-macOS und GrandOSC-iOS (eine universelle App fuer iPhone und iPad, Bundle-ID `app.grandosc.ios`). Einstellungen liegen in einem Sheet (Zahnrad in der Leiste), die Startanimation in `StartupView`. Auf iOS liegen Layouts und Sicherungen in `Documents/Layouts` (Dateien-App zeigt einen Ordner GrandOSC). Bundle-IDs `app.grandosc.*` sind Platzhalter, Team zum Signieren in Xcode setzen.

## grandMA3 mit Runtime-Plugin (2026-12-12)
- `GrandMA3RuntimeAdapter` neben dem bisherigen `GrandMA3Adapter`: Befehle wie bisher, dazu das eigene Protokoll unter `/gosc/` (docs/PROTOCOLS.md). `TransportSpec.udpRuntime` sendet an zwei Ports.
- Plugins (Lua) in `Plugins/MA3`: Setup, Runtime, Layout.
- `Model/ConsoleState`: herstellerneutraler Zustand (Executoren, Verlauf, Layout, Verbindungsfolge). `apply` meldet, was sich geaendert hat. `Model/WidgetIndex` ersetzt den Durchlauf ueber alle Widgets je Rueckmeldung.
- `Simulation/MockRuntime`: SIMULATION der Plugins fuer Tests.
- Noch nicht in der Oberflaeche waehlbar.

## Verbindung: Bedeutung von "connected"
`connected` heisst "Transport bereit", nicht "Pult antwortet". Der Adapter waehlt die Liveness: `none`, `lastReceived` (nur Anzeige, MA3), `silenceIsLoss` (Stille gilt als Verlust), `ping` (aktiver Ping mit Timeout, Eos). Zusaetzlich kann ein Adapter ein Keep-alive senden (Chimp `/ping`), das keine Antwort braucht. Der Chimp-Adapter nutzt `lastReceived` und sendet ueber `SharedPortUDPTransport` (ein Socket fuer Senden und Empfangen). Bei TCP meldet der Transport Abbrueche selbst.

## Capabilities
Jeder Adapter meldet, was er kann (Fader, Tasten, Encoder, Feedback). Widgets zeigen nur Verfuegbares; OSC-Verbindung heisst nie automatisch "alles geht".

## Sync (Plan)
Bonjour-Discovery, Mac als Host, Geraete als Clients, explizite Rollen, Layout-Aenderungen nur im Edit Mode, Live-Zustand wird nicht gegenseitig ueberschrieben. iOS-Hintergrund: Verbindung nur im Vordergrund garantiert.

## Pult-Fakten (aus Herstellerdoku)
grandMA3 (help.malighting.com, 2.2): OSC ueber Menue In & Out -> OSC, UDP oder TCP, Port pro Zeile, optionaler Prefix. OSC 1.1, keine Bundles. `/cmd` mit String sendet Kommandozeile (Receive Command = Yes). Typen i, f, s, T, F. Playback ueber `/PageN/FaderNNN,i,0..100`-Schema bzw. Objektadressen (`/13.13.1.6.X`, versionsabhaengig, per Lua ermittelbar). Rueckmeldung: Send = Yes, genaues Format dort nicht dokumentiert -> per Mitschnitt (EchoOutput) klaeren.
Infinity Chimp 300.G2: Handbuch ausgewertet, gesicherte und vermutete Fakten mit Markern in docs/PROTOCOLS.md. Adapter steht, nur simuliert getestet.
Eos, Titan, MagicQ, Onyx, grandMA2: Recherche in docs/PROTOCOLS.md. Eos-Adapter steht (TCP), die anderen noch nicht.

## Mehrgeraete-Pult und Mapping (2026-12-05)
- Kern (`Sync/PultSections.swift`, getestet): `PultSection` (links, Mitte, rechts) mit Ausschnitt (Seitenname und Spaltenbereich), `SharedPultState` mit Revision, `SyncMessage`, `PultSyncNode`. Der Host vergibt Revisionen und weist doppelte Sektionen ab.
- Transport (`Apps/Shared/PultLink.swift`, nur Apps): MultipeerConnectivity, verschluesselt, Dienst "grandosc-pult", Bonjour-Eintraege ueber xcodegen. Die gemeinsame Seite ist nur im Zustand synchronisiert und noch nicht an die Widget-Ziele gebunden.
- Gesamtoberflaeche: `ConsoleLayout.surface` baut fuer alle Profile in Regular-Breite dieselbe 132 x 88 Geometrie, Ziele je Adapter ueber `execFader`, `execKey`, `keyTarget`. Herstellerlogik bleibt in den Adaptern und Zielzuordnungen, nicht in der UI.
- Mapping: `MIDIManager` und `MIDIBinding` im Kern, Lernmodus und Tastenbelegung im `AppModel`, gespeichert in UserDefaults ("midiMap", "keyMap").
- Mac-Szenen in `GrandOSCApp.swift`: Hauptfenster, Panel-Fenster je Seite, Werkzeug-Fenster, Menue "Fenster oeffnen".

## Lichtengine (2026-12-06)
`Packages/GrandOSCCore/Sources/GrandOSCCore/Lighting`: `Patch` mit Profilen, `LightingEngine` (reine Logik, Zeit von aussen: Szenen, Chaser, Effekte, Super Scenes, Master, Blackout, Flash, Solo, Gruppen), `BeatClock`, `DMXPackets` (Art-Net, sACN), `NetworkDMXOutput`, `LightingRunner` (Takt 40 Hz). Apps: `LightingModel`, `LightingView` (Mac-Fenster Licht, iPad ueber Werkzeuge). Getrennt vom `ConsoleAdapter`: die Engine sendet nie OSC an das Pult. Details und Grenzen: docs/DASLIGHT.md.

## App-Oberflaeche (Apps/Shared/UI, ab 2026-12-13)
`Shell` mit fuenf Ansichten (`Screens.swift`), Bausteine in `Controls.swift`, Zustand in `AppModel`. Zur Wahl stehen `GrandMA3Adapter` und `ChimpAdapter`. Runtime- und Eos-Adapter, Layout- und Sync-Code liegen noch im Kern, die App nutzt sie nicht.

## LuTTOSC (2026-12-20)
- Zweite App `LuTTOSC-iOS` (Bundle-ID `app.grandosc.luttosc`) nur fuer den Infinity Chimp. Sie nutzt `Apps/Shared` mit dem Compiler-Schalter `LUTTOSC` (Pultwahl nur Chimp, Startansicht Magic Sheet, kuerzere Shaper-Zeiten bei gesetztem Schalter) und eigenen Code in `Apps/LuTT`.
- SwiftPM-Ziel `LuTTCore` (Produkt im selben Paket, eigene Tests): Patch-Daten der AG, Magic-Sheet-Anordnung, Patch-Abfrage `PatchProbe`, Befehlsfolge fuer Mehrfachauswahl. Es kennt Chimp-Tastenpfade (`keypad/fixture`, `clear/btn`). Das ist eine bewusste Ausnahme von "Herstellerlogik nur in Adaptern", weil LuTTOSC nur den Chimp bedient und der Kern von GrandOSC davon frei bleibt.
- Der Zustand der Ansichten liegt in `MagicSheetStore` (Singleton), damit die Abfrage den Tabwechsel uebersteht.
- Die Auswahl am Pult meldet der Chimp nicht zurueck; die Hervorhebung der Kacheln ist die zuletzt von der App gewaehlte Auswahl.
