# GrandOSC

**A fast, native remote for your lighting console. Runs on iPad, iPhone and Mac.**

GrandOSC puts a real console surface on a touchscreen: faders, executor buttons, encoders and a command keypad, wired to your desk over OSC. It speaks to grandMA3 (hardware and onPC) and Infinity Chimp, and it is built in Swift and SwiftUI, so it feels like it belongs on your device.

<p align="center">
  <img src="docs/readme/ipad-ma3-programmer.png" alt="GrandOSC on iPad showing a grandMA3 programmer surface" width="49%">
  <img src="docs/readme/ipad-chimp.png" alt="GrandOSC on iPad showing an Infinity Chimp surface" width="49%">
</p>

## Why you might want it

- **One app, several desks.** Pick grandMA3 or Infinity Chimp. Same surface, and every desk keeps its own names and ports.
- **A surface that looks like a desk.** Short faders with level strips, square keys, encoders with light rings, a numeric keypad. No generic widget soup.
- **Three iPads, one console.** Split a grandMA3 full-size across up to three devices on the same Wi-Fi. They share the active page and stay in sync.
- **Feedback where the desk offers it.** Fader positions, executor names and key states come back and show on the surface.
- **Mac extras.** Map keyboard keys and MIDI controllers to any element with MIDI Learn, open executors, programmer and tools in their own windows, tap tempo, pan/tilt pad.
- **Made for iPad landscape.** The Chimp surface follows the desk: faders and Go keys on the left, encoders and keypad in the middle, Special Faders on the right. Executors, pools and encoders have their own pages.
- **Safe on stage.** Lock the surface (hold two seconds to unlock), confirm Delete and Move before they reach the desk, keep the screen awake while connected, and get a red banner plus haptic warning when the connection drops.
- **Macros for the Chimp.** Save your own key sequences like `group 1 at full enter` and fire them with one tap.
- **grandMA3 extras (optional plugin).** Select fixtures by tap or rubber band on a layout view, trigger executors, use the jog wheel. Export the plugin files from the connection sheet.
- **Your colors, your backup.** Custom accent and legend colors, and a backup file for connection and MIDI mapping.
- **Built-in demo mode.** Try the whole app without a console. Demo is always marked as a simulation, never as a real connection.
- **Private by design.** No account, no analytics, no servers. Everything stays on your network.
- **English and German.**

## Supported consoles

| Console | Protocol | Status |
|---|---|---|
| grandMA3 (hardware, onPC) | OSC over UDP | Commands, faders, keys, playback feedback |
| Infinity Chimp (300.G2 manual) | OSC over UDP | Keys, faders, encoders, keep-alive |

## Honest status

GrandOSC is an early release. The OSC code, the connection logic and the adapters are covered by automated tests, and the whole app runs end to end against built-in mock consoles. **It has not yet been verified against a real console.** Addresses are taken from the manufacturers' documentation. If you try it on real hardware, please open an issue and tell us what worked and what did not. The full test status lives in [TESTING.md](TESTING.md).

## Quick start

1. Open GrandOSC and try the demo, or switch it off to connect to a console.
2. Enter the IP address of your console (or of the computer running grandMA3 onPC) and the port.
3. On the console, enable OSC input with the same port. For grandMA3: In & Out > OSC, Enable Input on, Receive Command on.
4. On iOS, allow Local Network access when asked, otherwise nothing leaves the device.
5. Tap connect. The status shows whether the desk answers.

Details for each desk are in [docs/PROTOCOLS.md](docs/PROTOCOLS.md).

## Build it yourself

Requirements: Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate            # creates GrandOSC.xcodeproj from project.yml
cd Packages/GrandOSCCore && swift test
```

Then open `GrandOSC.xcodeproj`, choose the `GrandOSC-iOS` (iPad and iPhone) or `GrandOSC-macOS` scheme and set your own signing team.

The shared core is a Swift package (`Packages/GrandOSCCore`): OSC codec, UDP and TCP transport, connection state machine, console adapters and mock consoles. All manufacturer logic lives in the adapters, never in the UI. More in [ARCHITECTURE.md](ARCHITECTURE.md).

## Project documents

[PRODUCT](PRODUCT.md) | [ARCHITECTURE](ARCHITECTURE.md) | [DESIGN](DESIGN.md) | [ROADMAP](ROADMAP.md) | [TESTING](TESTING.md) | [PRIVACY](PRIVACY.md)

## Not affiliated

GrandOSC is an independent project. grandMA3 is a trademark of MA Lighting, Chimp of Avolites. It does not contain any code or artwork from them.
