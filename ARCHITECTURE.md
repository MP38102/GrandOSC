# ARCHITECTURE

Entscheidung: Swift 6 + SwiftUI, nativ. Begruendung: CoreMIDI, Network.framework, geringe Latenz, ein Codebestand fuer drei Plattformen.

## Struktur
- `Packages/GrandOSCCore`: plattformfrei, testbar.
  - OSC: Codec (OSC 1.1, kein Bundle noetig fuer MA3), UDP-Transport (Network.framework).
  - Model: Profile, Layout, Page, Widget (Codable, versioniert, JSON).
  - Adapter: Protokoll `ConsoleAdapter` (Capabilities, send(Action), Feedback-Stream). Herstellerdaten in Profilen.
  - Connection: Zustandsautomat (disconnected, connecting, connected, lost) mit Backoff.
- Apps (spaeter): GrandOSC-macOS, GrandOSC-iPad, GrandOSC-iPhone, geteilte SwiftUI-Widgets, plattformeigene Layouts.

## Capabilities
Jeder Adapter meldet, was er kann (Fader, Tasten, Encoder, Feedback). Widgets zeigen nur Verfuegbares; OSC-Verbindung heisst nie automatisch "alles geht".

## Sync (Plan)
Bonjour-Discovery, Mac als Host, Geraete als Clients, explizite Rollen, Layout-Aenderungen nur im Edit Mode, Live-Zustand wird nicht gegenseitig ueberschrieben. iOS-Hintergrund: Verbindung nur im Vordergrund garantiert.

## Pult-Fakten (aus Herstellerdoku)
grandMA3 (help.malighting.com, 2.2): OSC ueber Menue In & Out -> OSC, UDP oder TCP, Port pro Zeile, optionaler Prefix. OSC 1.1, keine Bundles. `/cmd` mit String sendet Kommandozeile (Receive Command = Yes). Typen i, f, s, T, F. Playback ueber `/PageN/FaderNNN,i,0..100`-Schema bzw. Objektadressen (`/13.13.1.6.X`, versionsabhaengig, per Lua ermittelbar). Rueckmeldung: Send = Yes, genaues Format dort nicht dokumentiert -> per Mitschnitt (EchoOutput) klaeren.
Infinity Chimp 300.G2: Handbuch listet MIDI Input (S. 80) und OSC (S. 85, "OSC Commands" S. 86); Inhalt noch nicht gelesen. Status: unbekannt.
grandMA2: noch nicht recherchiert.
