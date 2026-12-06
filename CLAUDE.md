# GrandOSC: Projektregeln

Sprache in Chat und Doku: Deutsch, Du-Form, keine Emojis, keine Gedankenstriche, "->" statt Pfeilzeichen.

## Arbeitsweise
- Native Apple-Architektur: Swift 6, SwiftUI, Network.framework, CoreMIDI. Ein Swift Package (`Packages/GrandOSCCore`) als gemeinsamer Kern, zwei App-Ziele (macOS, universelles iOS/iPadOS) darauf.
- Herstellerlogik nur in Adaptern, nie in UI oder Kern.
- Kein Audio, kein Mixer. Eigene DMX-Engine ist seit 2026-12-06 erlaubt (Entscheidung Maxi, siehe docs/DASLIGHT.md), liegt im Kern unter `Lighting/` und bleibt vom Pult-Adapter getrennt.
- Teststatus ehrlich fuehren (TESTING.md): automatisiert, Hardware, nur simuliert, nicht getestet.
- Modelle: Sonnet 5.5 Standard, Opus 5.5 gezielt, nie Fable.
- Doku nur in PRODUCT, ARCHITECTURE, DESIGN, ROADMAP, TESTING. Keine Duplikate.
- Entwicklung lokal auf dem Mac (Xcode), dann nach GitHub pushen.

## Bauen
- Package testen: `cd Packages/GrandOSCCore && swift test`
- Xcode-Projekt erzeugen: `xcodegen generate` im Repo-Root (Quelle der Wahrheit ist `project.yml`)
