# Pult-Protokolle

Stand der Recherche: 05.12.2026. Zweck: Grundlage fuer die Hersteller-Adapter in GrandOSC. Herstellerlogik gehoert nur in Adapter (siehe ARCHITECTURE.md), nie in UI oder Kern.

Legende pro Aussage:
- **[gesichert]**: steht so in der verlinkten Herstellerdokumentation, die ich gelesen habe.
- **[vermutet]**: Schluss aus Beispielen, Community-Quellen oder Nachbarprodukten.
- **[offen]**: nicht gefunden oder Quelle nicht erreichbar. Muss an echter Hardware oder in der Original-PDF geprueft werden.

Alle Angaben ohne Hardware-Test. Der Teststatus gehoert nach TESTING.md.

## Uebersicht

| Pult | OSC nativ | Transport | Standardport | Feedback | Prioritaet fuer GrandOSC |
|---|---|---|---|---|---|
| grandMA3 | ja | UDP oder TCP | frei waehlbar, Beispiele 8000 | ja, nur Playback-Objekte | 1 (bereits im Kern) |
| ETC Eos | ja | TCP bevorzugt, UDP moeglich | TCP 3032, UDP 8000/8001 empfohlen | ja, umfangreich | 2 |
| ChamSys MagicQ | ja | UDP | offen | offen (bei QuickQ ja, schaltbar) | 3 |
| Obsidian Onyx | ja | UDP (vermutet) | offen | offen | 4 |
| Infinity Chimp 300.G2 | ja (Handbuch V2-05, Kapitel 14.8) | UDP | Konsole empfaengt auf 8000, sendet an Client auf 9000 (laut TouchOSC-Bild) | ja, nur Namen, LEDs, Kommandozeilentext (Richtung vermutet) | 2, Adapter gebaut |
| Avolites Titan | nein, eigene HTTP-API | HTTP | 4430 | nur Polling | 6, eigener Adapter-Typ |
| grandMA2 | nein | Telnet, MSC | Telnet 30000, MSC UDP 6004 | Telnet-Textausgabe | 7, kein OSC-Adapter |

Empfehlung: Der Adapter-Mechanismus muss neben OSC auch einen Textkanal (Telnet, HTTP) tragen koennen, sonst fallen MA2 und Titan raus.

## grandMA3

**Transport [gesichert]:** OSC ueber UDP oder TCP. Einstellung im Menue In & Out -> OSC. Eingang und Ausgang sind getrennte Schalter (Enable Input, Enable Output). Es gibt eine Konfigurationszeile pro Ziel, Port wird pro Zeile gesetzt. Fuer unterschiedliche Sende- und Empfangsports braucht man zwei Zeilen.

**OSC-Bundles [gesichert]:** nicht unterstuetzt, nur einzelne Messages. Der Codec darf an MA3 also nie Bundles schicken.

**Ports [gesichert/vermutet]:** Das Handbuch nennt keinen festen Standardport. Das Beispiel zu Open Stage Control nennt 8000, der Port muss mit der OSCData-Zeile uebereinstimmen. Das ist eine Beispielkonfiguration, kein Standard. Der Nutzer muss den Port in der App einstellen koennen.

**Adressschema Eingang [gesichert]:** Allgemein `(/Prefix)/Adresse,Typ,Wert`. Ein optionaler Prefix (ohne Schraegstriche) filtert eingehende Messages.
- Fader: `/Page1/Fader201` mit Int 0 bis 100 (Wertebereich ueber FaderRange einstellbar, z.B. 255 = 100 Prozent).
- Taste: `/Page1/Key229`, Wert 0 = losgelassen, groesser 0 = gedrueckt.
- Kommandozeile: `/cmd` mit String, nur wenn "Receive Command" auf der Zeile aktiv ist. Mit Prefix z.B. `/gma3/cmd`.
- Namen von Page, Fader, Key, ExecutorKnob sind in den OSCData-Zeilen konfigurierbar. Die Adressen sind also nur die Defaults.
- Spaltentypen: i, f, s, T, F, b, N, I, t.

**Sendefunktion der Konsole [gesichert]:** `SendOSC <ID> "/Adresse,Typ,Wert"`, z.B. `SendOSC 1 "/Page1/Fader201,i,50"` oder mit Fade `SendOSC 1 "/Page1/Fader201,ii,100,5"`. Nuetzlich zum Testen am Pult und fuer Pult-zu-Pult-Verbindungen.

**Playback-Objekte [gesichert, aber versionsabhaengig]:** Adressen wie `/13.13.1.6.X` (Sequenz X) und `/13.12.X.Y` (Master). Die Dokumentation warnt, dass sich diese Nummern zwischen Softwareversionen aendern koennen. Adapter muss das als Konfiguration oder Versionsprofil fuehren.

**Feedback [gesichert]:** Ja, wenn Enable Output aktiv ist und auf der Zeile "Send" gesetzt ist. Nur Playback-Daten (Sequenzen, Master, Gruppen, Presets, Sounds, Worlds, Plugin-Komponenten, Screen-Konfiguration, Timer). Mit "Send Command" zusaetzlich Kommandozeilentext. Formate laut Handbuch:
- `/13.13.1.6.X` Typen `sis`: Funktion, 0 oder 1, "Sequenzname Cue-Nummer Cue-Name". Beispiel `/13.13.1.6.1,sis,Flash,1,Strobe 1 Cue 1`.
- `/13.13.1.6.X` Typen `sif`: Funktion, Handle-Typ (1 = Bildschirm, 3 = physischer Fader), 0.0 bis 100.0. Beispiel `,sif,FaderMaster,3,63.5`.
- `/13.13.1.6.X` Typen `sii`: Funktion, Handle-Typ (0 = physischer Drehregler, 1 = Bildschirm), Delta -100 bis 100.
- `/13.12.X.Y` Typen `si`, `sif`, `sii` analog.
Im Handbuchbeispiel steht einmal `/13.13.12.3.1`, das passt nicht zum Muster und ist vermutlich ein Tippfehler.

**Gesichert nicht vorhanden:** keine Subscribe-Anfrage, kein Ping. Feedback kommt nur, was die Konsole selbst sendet. Verbindungsstatus in der App muss daher ueber eigene Heuristik laufen (z.B. "zuletzt etwas empfangen"), nicht ueber ein Protokoll-Ping.

**Offen:** genauer Tabellenaufbau der OSCData-Zeilen je Softwareversion, Verhalten bei UDP-Verlust, ob Feedback an dieselbe Zeile gebunden ist wie Eingang (laut Beschreibung ja, Port gilt fuer beide Richtungen).

Quellen:
- https://help.malighting.com/grandMA3/2.3/HTML/remote_inputs_osc.html
- https://help.malighting.com/grandMA3/2.1/HTML/keyword_sendosc.html
- https://help.malighting.com/grandMA3/2.2/HTML/osc_advanced_examples.html
- https://help.malighting.com/grandMA3/2.5/HTML/osc_open_stage_control.html

### An grandMA3 onPC 2.5.1.1 belegt (2026-12-13, Mac, UDP, Prefix leer)
Geprueft per Lua-Abfrage im Pult und Mitschnitt der Ausgabe.
| Senden | Wirkung |
|---|---|
| `/cmd` String (Port 8000 und 9000) | Wird ausgefuehrt. |
| `/Page1/Fader203` Int 70 | Executor-Fader auf 70. |
| `/Page1/Key203` 1 | Startet den Executor (seine Tastenfunktion). `Key101` ebenso fuer Executor 101, bleibt nach Loslassen aktiv: keine Flash-Taste. |
| `Go+ Page 1.203`, `Pause ...`, `Off ...` | Wie erwartet. |
| `FaderMaster Master 2.1 At 80` | Grand Master 80. |
| `Fixture 1 At 50`, `Attribute "Dimmer"/"Pan"/"Tilt" At + n` / `- n` | Programmer-Werte aendern sich. |
| `SelectFixtures ...`, `Group 1`, `Store Group 1`, `Clear` | Auswahl bzw. Gruppe wie erwartet. |

Zweiter Lauf am selben Tag mit der App im iPhone-Simulator gegen 127.0.0.1:
| Bedienung in der App | Wirkung am Pult |
|---|---|
| Tastenfeld `Fixture 1 Thru 4 At 50`, Please | 4 Fixtures, Dimmer 50. |
| Pools: Store auf Gruppe 1 bzw. Dimmer 1 | `Store Group 1`, `Store Preset 1.1` legen an. |
| Pools: Gruppe 1, Macro 1, Clear (dreimal) | Auswahl, Macro laeuft, Programmer leer. |
| Go, Go zurueck, Seite 2 + Go, Fader halten | Sequenz aktiv, Fader auf 50. |

`Preset 1.1` allein waehlt nur die Fixtures des Presets aus, angewendet wird es mit `At Preset 1.1`.
`Oops` macht den letzten Befehl rueckgaengig. `Highlight` und `Blind` nimmt das Pult an ("OK"), die Wirkung ist nicht belegt.
Nicht belegt: Encoder Zoom, Iris, Focus, Presets ausser Dimmer.

Rueckmeldung (Zeile mit Send und Send Command, an die Destination IP, Port der Zeile):
- `/14.14.1.7.{Sequenz}` `sis`: Funktion, 1, Text (z. B. `Go+`, `Off`).
- `/14.14.1.7.{Sequenz}` `sifs`: `FaderMaster`, 1, Prozent, Sequenzname. Nur bei Aenderung per Befehl am Pult gesehen, nicht nach `/Page1/Fader203`.
- `/14.13.2.1` `sif`: `FaderMaster`, 1, Prozent (Grand Master).
- Die Meldungen nennen Sequenzen, nicht Executor-Plaetze. Namen und Pegel je Executor gibt es so nicht.

## ETC Eos (Eos, Ion, Gio, ETCnomad)

**Transport [gesichert]:** TCP bevorzugt, UDP moeglich (kann Pakete verlieren oder vertauschen). TCP-Port am Pult 3032. UDP-Ports stellt man unter Setup -> System -> Show Control -> OSC ein, ETC empfiehlt 4703 bis 4727 oder 8000/8001. OSC RX und OSC TX muessen aktiv sein, in der ECU muss "UDP Strings & OSC" auf dem Interface aktiv sein. Bei UDP muss die TX-IP des Pults auf das Geraet zeigen.

**TCP-Framing [gesichert]:** OSC 1.0 mit Laengenpraefix (Standard), OSC 1.1 mit SLIP. Muss pro Verbindung gewaehlt werden, Standard ist Laengenpraefix. Der Kern braucht fuer TCP einen Framer.

**Adressschema [gesichert]:** Alles beginnt mit `/eos/`. Optional `/eos/user/<n>/...` fuer einen bestimmten OSC-Benutzer. Namen sind case-insensitive, abkuerzbar.
- `/eos/cmd` String: Kommandozeile. `#` am Ende schliesst ab. Platzhalter `%1`, `%2` werden aus den folgenden Argumenten gefuellt. Beispiel `/eos/cmd "Chan %1 At %2", 75, 50`.
- `/eos/key/<taste>` Float 1.0 = down, 0.0 = up.
- `/eos/chan/<n>` Float 0 bis 100 (Intensitaet), Parameter ueber `/eos/chan/<n>/param/<name>`.
- `/eos/fader/<bank>/<index>` Float 0.0 bis 1.0. Bank 0 ist Master. Faderbank vorher konfigurieren mit `/eos/fader/<bank>/config/<anzahl>`.
- `/eos/sub/<n>` Float 0 bis 1 oder Stichwort (full, out, home).
- `/eos/ping` mit beliebigen Argumenten, Antwort `/eos/out/ping`. Damit gibt es einen echten Verbindungstest.
- `/eos/subscribe/param/<name>` Int 1/0, danach kommen Parameteraenderungen.
- `/go/` und `/fire/` fuer Cue und Cueliste, `/eos/user=N` fuer OSC-Benutzer.
Bei Multi-Konsolen-Sessions laeuft aller OSC-Verkehr ueber den Session-Host.

**Feedback [gesichert]:** Ja. Beispiele: `/eos/out/ping`, `/eos/out/user`, `/eos/out/get/version`, `/eos/out/get/patch/count`, `/eos/out/get/cue/<liste>/<index>/<teil>/...`, `/eos/out/event/cue/<liste>/<cue>/fire` bzw. `stop`/`resume` mit Label, `/eos/out/event/sub/<id>`, `/eos/out/event/macro/<id>`, `/eos/out/cmd` mit Kommandozeile und Fehlerflag. Leere Antwort auf `/eos/out/get/...` bedeutet: Ziel existiert nicht.

**Offen:** Die genauen Adressen fuer aktive/ausstehende Cue (`/eos/out/active/cue/...`, `/eos/out/pending/...`) stehen in dem von mir gelesenen Teil des Dictionary nicht, ich kenne sie aus der Praxis, habe sie aber nicht verifiziert. Vor dem Bau des Adapters in der Original-Seite nachlesen. Ebenso offen: ob die Eos-TCP-Verbindung bei Port 3032 zusaetzliche Handshakes braucht (nach Dokumentation nicht).

Quellen:
- https://www.etcconnect.com/WebDocs/Controls/EosFamilyOnlineHelp/en/Content/23_Show_Control/08_OSC/Using_OSC_with_Eos/Eos_OSC_Setup.htm
- https://www.etcconnect.com/WebDocs/Controls/EosFamilyOnlineHelp/en/Content/23_Show_Control/08_OSC/Using_OSC_with_Eos/Eos_OSC_Conventions.htm
- https://www.etcconnect.com/WebDocs/Controls/EosFamilyOnlineHelp/en/Content/23_Show_Control/08_OSC/OSC_Dictionary.htm
- https://support.etcconnect.com/ETC/Consoles/Eos_Family/Software_and_Programming/TCP_port_for_OSC_communication_with_Eos_Software

## ChamSys MagicQ

**Status:** Die MagicQ-OSC-Seite (https://secure.chamsys.co.uk/help/documentation/magicq/osc.html) war nicht lesbar, sie leitet auf ein neueres Handbuch um, dessen Adresse ich nicht fand. Alles Folgende zu MagicQ ist daher **[vermutet]**, abgeleitet aus dem Schwesterprodukt QuickQ und einem Forenbeitrag.

**Was gesichert ist (QuickQ 10, gleiche Firma):** QuickQ sendet fest auf UDP-Port 9000 und empfaengt auf 8000, nicht aenderbar. Adressen: `/pb/<n>` Float 0.0 bis 1.0 oder Int 0 bis 100 setzt den Fader, `/pb/<n>/go`, `/pause`, `/release`, `/flash`. Feedback ueber `/feedback/pb`, `/feedback/exec`, `/feedback/pb+exec` und `/feedback/off`. Format der Feedbackmeldungen steht nicht in der Seite.
Quelle: https://secure.chamsys.co.uk/docs/quickq/10.0/open-sound-control/touchosc.html

**MagicQ [vermutet]:** Ein QLab-Forenbeitrag nennt `/pb/<playback>/<cue>` zum Springen auf einen Cue und `/pb/1 100` fuer den Fader. Die Ports werden in den Netzwerkeinstellungen eingestellt. Ob die Adressen wie bei QuickQ funktionieren, ist nicht bestaetigt. Quelle: https://groups.google.com/g/qlab/c/Uifmc1YSKKE

**MagicQ Remote-Ports [gesichert]** (nicht OSC): MagicQ Remote App UDP 4920, inter-console UDP 4910 und TCP 4911, Playback-Sync UDP 6553. Quelle: https://info.chamsyslighting.com/article/467-magicq-remote-ports

**Offen:** alle MagicQ-OSC-Ports, vollstaendiges Adressschema, Feedbackformat. Naechster Schritt: aktuelles MagicQ-Handbuch (Kapitel Open Sound Control) im Browser oeffnen.

## Obsidian Onyx

**Gesichert:** Onyx hat eine OSC-Schnittstelle. Aktivierung am Pult unter Network -> Settings -> Interfaces (OSC auf dem Remote-Adapter), danach Seite OSC, Devices: Name, IP-Adresse des Geraets und "Incoming Port" des Geraets eintragen. Auf PC sind OSC in den Modi FREE und NOVA gesperrt (Testlizenz moeglich).
Quelle: https://support.obsidiancontrol.com/Content/Onyx_Manual/Networking/OSC.htm

**Offen:** Die Seite nennt keine Portnummern. Das Adressschema steht laut Seite in einem separaten PDF "OSC MAPPING V1.20" (https://files.obsidiancontrol.com/s/yndNn7FsaB9Fyay), das ich nicht lesen konnte. Ob Feedback gesendet wird, ist offen. Dass das Pult an die eingetragene Geraete-IP sendet (also Feedback an ein Geraet) ist aus dem Setup-Ablauf **[vermutet]**.

## Infinity Chimp 300.G2

Quelle: lokal gelesenes Handbuch "55014_FULL_MANUAL_GB_V2-05.pdf", Kapitel 14.8 (Seiten 85 bis 87 gedruckt, 86 bis 88 in der PDF) und MIDI Input Mapping (Seite 80 gedruckt). Die Tabellen habe ich als Seitenbild gelesen, die Verschachtelung der Pfade ist daher gesichert. Das aeltere Handbuch V1-09 enthaelt kein OSC-Kapitel (nur MIDI Input). OSC gibt es also erst ab einer neueren Software-Version, welche genau, ist offen.

**Allgemein [gesichert]:** OSC-Eingang auf jedem Pult der Chimp-Serie. Aktivierung: Setup -> Input Output -> Tab "OSC Connection" -> "Enable OSC Input". Die Seite zeigt "Clients Connected". OSC laeuft ueber UDP, das Handbuch rät bei WLAN fuer showkritische Aufgaben ab. Es gibt TouchOSC-Beispieldateien auf der Highlite-Website (Downloads des Chimp300 G2).

**TouchOSC-Konfiguration laut Bildschirmfoto [gesichert]:** Host = Konsolen-IP. "OSC Port (outgoing): 8000", "OSC Port (incoming): 9000" (aus Sicht der App: die App sendet an die Konsole auf 8000 und empfaengt auf 9000). Optionen: "Accelerometer (/accxyz)" an, "Send Ping (/ping)" an, "Delay: 60s".
- [vermutet] Der Ping kommt von der App an die Konsole (alle 60 s), damit die Konsole den Client in "Clients Connected" fuehrt. Das Handbuch sagt es nicht. Dass die Konsole ihre Rueckmeldungen nur an gemeldete Clients sendet, ist ebenfalls [vermutet].
- [offen] Ob der Ping Argumente braucht, ob die Konsole darauf antwortet, an welche IP und welchen Port sie Rueckmeldungen schickt (vermutlich Absender-IP, Port 9000).

**Pfade [gesichert]**, alle mit Praefix `/chimp`. Daten bei Tasten: 0 = losgelassen, 1 = gedrueckt.
- `/chimp/fader/<1-30>/go`, `/pause`, `/flash` (Taste), `/value` (Fader, "0 < 1000"), `/name` (String)
- `/chimp/fader/page/next`, `/previous`, `/template` (Taste), `/name` (String)
- `/chimp/master/<1-4>/flash` (Taste), `/value` ("0 < 1000"): laut Handbuch (Frontpanel, Seite 25) die vier "Special Faders" ganz rechts mit Tasten s1 bis s4 (Gruppen oder Special Masters wie Speedmaster). Der Grand Master hat keinen festen Fader, er wird einem Fader zugewiesen (Handbuch Kap. 21)
- `/chimp/executor/<1-10>/flash` (Taste), `/name` (String)
- `/chimp/executor/page/next`, `/previous`, `/template` (Taste), `/name` (String)
- `/chimp/virtual_executor/<1-128>/flash` (Taste), `/name` (String)
- `/chimp/programmer/keypad/<taste>` mit record, edit, delete, copy, move, name, open, select, link, load, off, skip, goto, time, fixture, group, preset, cuelist, cue, effect, minus, plus, thru, full, at, fw_slash, backspace, 0 bis 9, dot, enter, shift, home, set
- `/chimp/programmer/blind`, `/highlight`, `/fan`, `/clear`: je `/btn` (Taste) und `/led` (0 = aus, 1 = an)
- `/chimp/programmer/select/<all_none|next|previous|even_odd|first_second_half|random|shuffle_selection|invert>` (Taste)
- `/chimp/programmer/feature/select/<intensity|position|color|gobo|beam|shaper|control|special>` (Taste)
- `/chimp/programmer/commandline/content` (String), `/chimp/programmer/commandline/error_led` (0/1)
- `/chimp/programmer/encoder/<1-4>/btn` (Taste), `/inc` ("-5 < 5", variabler Wert), `/text1`, `/text2` (String)
- `/chimp/programmer/pan_tilt` ("0 < 1", XY-Wert), `/chimp/use_accel` (Taste), `/chimp/sync` (Taste)

**Richtung [vermutet]:** Die Tabelle nennt keine Richtung. Aus den Namen: `/name`, `/led`, `/error_led`, `/content`, `/text1`, `/text2` sind Ausgaben der Konsole (Rueckmeldung), Tasten, `/value`, `/inc`, `/pan_tilt` Eingaben. `/value` koennte auch Rueckmeldung sein.

**Was das Handbuch zur Rueckrichtung sagt (Stand 2026-12-19, Seiten 85 bis 87):** Es nennt nur die Pfadtabelle, keine Richtung. Als Ausgaben des Pults sind nur nach den Namen zu vermuten: `/name` (Fader, Executor, Virtual Executor, Seiten), `/led` (Blind, Highlight, Fan, Clear), `commandline/content` und `error_led`, `encoder/<n>/text1` und `text2`, evtl. `/value`. Fuer die **Merkmalseite der Encoder** (Intensity, Position, ...) gibt es nur Tasten (`feature/select/...`), keine LED und keinen Statuspfad. Ob und wann das Pult Werte der Fader-Seiten nach einem Seitenwechsel schickt, ist nicht belegt. `/chimp/sync` ist als Taste gelistet, seine Wirkung nicht beschrieben. Die App sendet es nach dem Verbinden und nach jedem Seitenwechsel und wertet alles Ankommende aus.
- Folge in der App: Seitenname, Fader-Namen, Executor-Namen und Encoder-Texte werden angezeigt, sobald sie kommen. Die Merkmalseite zeigt die App als Merker der letzten eigenen Wahl und setzt ihn auf "unbekannt", wenn sich die Encoder-Texte ohne eigenen Tastendruck aendern (am Pult umgeschaltet).

**Nutzung durch GrandOSC (Stand 2026-12-19):**
- Gesendet und in der UI genutzt: alle Keypad-Tasten, `blind`/`highlight`/`fan`/`clear` (`/btn`), alle `select/...`-Werkzeuge, alle `feature/select/...`, `encoder/<1-4>/inc` und `/btn`, `fader/<1-30>/value`, `/go`, `/pause`, `/flash`, `fader/page/next|previous`, `master/<1-4>/value` und `/flash`, `pan_tilt`, `sync`, `/ping`.
- Empfangen und angezeigt: `/name` (Fader, Seiten), `/led` (Blind, Highlight, Fan, Clear), `commandline/content` (Zeile und Loesch-Rueckfrage), `commandline/error_led`, `encoder/<n>/text1|text2`, Fader-`/value` als Rueckmeldung, sofern gesendet.
- Nicht in der UI (Wunsch Maxi: keine Executors/Makros am Chimp): `executor/<1-10>/...`, `executor/page/...`, `virtual_executor/<1-128>/...`, `use_accel`.
- Framing/Shaper: Fuer einzelne Fixture-Attribute gibt es keinen Pfad, nur die Shaper-Merkmalseite und die vier relativen Encoder; die Belegung ist am virtuellen Chimp gelesen (siehe unten), die Wirkung der Encoder-Schritte nicht.

**Gegen virtuellen Infinity Chimp getestet (UTM, "Chimp OnPC", Show SP5 mit 6 Fixtures OPUS SP5, 2026-12-19):**
- [getestet] OSC aktiv und per UDP erreichbar. `/ping` (Quellport 9000) wird mit `/pong` ohne Argumente beantwortet, Absender Port 8000. Die VM bekommt per DHCP wechselnde IPs (zuerst .40, nach Neustart .42): Adresse nicht festschreiben.
- [getestet] Die Konsole sendet Rueckmeldungen als `#bundle` (mehrere Nachrichten je Datagramm). Der Decoder der App muss Bundles lesen (tut er).
- [getestet] `/chimp/sync` (Tastendruck 1, dann 0) loest einen Vollabzug aus: `fader/<1-10>/value` (Float 0 bis 1000) und `/name`, `master/<1-4>/value` und `/name`, `executor/<n>/name`, `virtual_executor/<n>/name`, `programmer/keypad/shift` (LED), `clear|blind|fan|highlight/led`, `commandline/content` und `error_led`, `encoder/<1-4>/text1|text2`, `use_accel`.
- [getestet] Keypad-Tasten mit Float 1.0 und 0.0 wirken: `commandline/content` meldet den Text sofort ("Fixture 1 Thru 3", danach "... @"). `keypad/delete` meldet "Delete". `highlight/btn` meldet `highlight/led` = 1.
- [getestet] Merkmalsseiten und Encoder-Texte (Fixture OPUS SP5): Position = Pan, Tilt, Pan / Tilt Ctrl, PT Speed. Color = Hue, Saturation, Value (text2 meldet 0 Grad, 0 %, 100 %). Beam = Focus, Zoom, Iris, Frost. Gobo = Gobo 1, Gobo 1 Rotation. **Shaper = Frame 1a, 1b, 2a, 2b** auf den Encodern 1 bis 4. Ein weiterer Druck auf `shaper` schaltet die Seite weiter: Seite 2 = Frame 3a, 3b, 4a, 4b, Seite 3 = Frame Rotation (nur Encoder 1), danach wieder Seite 1. Die Belegung haengt vom Fixture-Typ ab.
- [getestet, negativ] Auf `encoder/1/inc`, `pan_tilt` (zwei Floats 0 bis 1) und `fader/2/value` (500) kam keine Rueckmeldung; ihre Wirkung am Bildschirm wurde nicht geprueft. Encoder-Werte stehen nicht in `text2` des Shapers.
- [getestet, Bildschirm] `encoder/<n>/inc` wirkt: Dimmer 2 Aufrufe mit 5 -> 2 %. Relative Encoder-Schritte sind auf den Shaper-Seiten untauglich (Chimp beschleunigt nach Tempo, kein Stand zurueckgemeldet). Absolut geht es ueber den Wertedialog: `encoder/<n>/btn` oeffnet "Set Value for Frame 1a", dann Ziffern ueber `keypad/<ziffer>` (in Hundertsteln: 45 -> 0,45, 100 -> 1,00) und `keypad/enter`. Am virtuellen Chimp geprueft: 0,45 / 0,1 / 0 / 1 exakt. Die richtige Seite erkennt die App am Text von Encoder 1 und schaltet mit `feature/select/shaper` weiter. Ein Wert braucht etwa 2 s.
- Folge fuer die App: Die Shaper-Ansicht waehlt die Seite durch wiederholtes Druecken von `shaper` und liest die Seite aus der Beschriftung von Encoder 1 (`Frame 1`, `Frame 3`, `Frame Rot`). Eine Drehung je Messer gibt es am Chimp nicht.

**Nicht vorhanden [gesichert]:** Es gibt keinen OSC-Befehl, der eine Kommandozeile als Text entgegennimmt. Die Kommandozeile kann nur ueber Keypad-Tasten bedient und als Text (`commandline/content`) gelesen werden. Es gibt keine Ping-Antwort in der Tabelle.

**Fehler am echten Pult (2026-12-12, vom Nutzer gemeldet):** Chimp mit der neuesten Software, IP richtig, Netzwerkfreigabe erteilt: in der App tat sich nichts, am Pult erschien kein Client.
- **Ursache im Code, behoben:** Die App wartete auf eine Ping-Antwort, die das Handbuch nicht kennt, und sendete ohne Antwort keine Befehle. Jetzt ist sie sofort sendebereit, Schweigen trennt nicht.
- **[offen]** Warum "Clients Connected" leer blieb. Ohne Pult nicht klaerbar. Die App hat deshalb acht Sende-Varianten zum Durchschalten (Menue Pult, "Chimp-Schnelltest"):

| Einstellung | Vorgabe | Alternativen |
|---|---|---|
| Quellport | der Empfangsport 9000 (ein Socket fuer Senden und Empfangen) | zufaellig |
| `/ping` (alle 5 s) | mit leerem Typ-Tag `,` | ohne Typ-Tag, aus |
| Zahlentyp | Float | Int |

Entscheidend ist am Pult die Zeile "Clients Connected", danach "Show Current OSC Input".

**Offen [wichtig]:**
- Datentyp der Argumente (Int oder Float). Fuer Tasten und Werte nennt das Handbuch nur Wertebereiche. TouchOSC sendet ueblicherweise Floats.
- Bedeutung von "0 < 1000" beim Fader: vermutlich 0 bis 1000, nicht verifiziert.
- Ob Fader-/Master-Werte als Rueckmeldung kommen, wenn am Pult bewegt wird.
- Ab welcher Software-Version OSC existiert.

**MIDI Input Mapping [gesichert]** (Handbuch Seite 80, Aktivierung: Setup -> Input Output -> Tab "Midi Input" -> "Enable Midi Input"; MIDI-Kanal nicht genannt):
- Note On/Off 0 bis 59: Executor, Seiten 1 bis 6 mit je 10 Executoren
- Note On/Off 60 bis 91: Virtual Executor 1 bis 32
- Note On/Off 100 bis 102: Master Speed Tapsync 1 bis 3
- Note On/Off 103 bis 105: Master Fade Tapsync 1 bis 3
Der Chimp hat MIDI In, Out und Thru (DIN). Faderwerte per Controller sind im Handbuch nicht genannt [offen].

## Avolites Titan

**Gesichert:** In der Titan-Dokumentation und im Handbuchindex taucht OSC nicht auf. Stattdessen gibt es eine Web-API ueber HTTP auf Port 4430 mit Pfaden unter `/titan/`, Antworten als JSON. Playback-Steuerung per GET-Script-Request (FirePlaybackAtLevel, KillPlayback, ToggleLatchPlayback, KillAllPlaybacks). Feedback nur per Polling (Get-Anfragen, Handles mit Feld "Active"). Ausserdem MIDI und DMX-Trigger.
Quellen: https://api.avolites.com/19.2, https://manual.avolites.com/docs/alpha-index, https://manual.avolites.com/docs/running-the-show/midi-dmx-or-audio-triggering

**Offen:** ob eine neuere Titan-Version doch OSC kennt (Release Notes V17 und V19 nicht durchgelesen), Authentifizierung der API, genaue Pfadsyntax. Die Aussage "kein OSC" gilt nur fuer die Quellen, die ich gelesen habe.

**Folge fuer GrandOSC:** Ein Titan-Adapter braeuchte HTTP als Transport (Polling), nicht OSC.

## grandMA2

**OSC [vermutet, ueberwiegend belegt durch Abwesenheit]:** Ich habe in der grandMA2-Dokumentation keine native OSC-Schnittstelle gefunden. Ein Forenbeitrag stuetzt das ("I don't think MA lighting software speaks OSC at all"), das ist aber nur eine Nutzermeinung. Gilt also als nicht vorhanden, bis jemand das Gegenteil belegt.

**Telnet [gesichert]:** Port 30000 (nicht 23). Zusaetzlich Port 30001 mit schreibgeschuetztem Zugriff auf den System Monitor. Aktivierung unter Setup -> Console -> Global Settings -> Telnet, "Login Enabled". Es muss ein Login fuer einen Benutzer der Show gesendet werden, Benutzername und Passwort sind case-sensitive. Alles, was in der Kommandozeile geht, geht auch per Telnet. Die Konsole muss in einer Session sein. Am Pult nur ueber Ethernet 1. Die exakte Login-Syntax stand in meiner Quelle nicht, aus der Praxis ist es `Login "user" "pass"` **[vermutet]**. Zugriff auf Fixture-Setup oder Schedule per Telnet sperrt andere Benutzer ohne Warnung.
Quellen: https://help2.malighting.com/Page/grandMA2/remote_control_telnet/en/3.3, https://naostage.github.io/Kratos/v1.6.5/tutorials/tuto_gma2_telnet

**MIDI Show Control [gesichert]:** Setup -> Midi Show Control. Modus Disabled, Ethernet oder MIDI. Bei Ethernet UDP, Standardport 6004 (6000 bis 6100). Jede UDP-Nachricht braucht einen 12-Byte-Header: `47 4D 41 00 4D 53 43 00` gefolgt von einer 4-Byte-Laenge (little endian, inklusive Header). Befehle: Go (01), Stop (02), Resume (03), Timed_Go (04), Set (06, Fader), Fire (07, Makros 1 bis 255), Go_Off (0B). Device-ID 00 bis 6F, Gruppen 70 bis 7E, 7F = alle.
Quelle: https://help2.malighting.com/Page/grandMA2/remote_control_msc/en/3.3

**Feedback:** Telnet liefert Textausgabe der Konsole (Format nicht dokumentiert, nur Screenshot in der Quelle). MSC ist laut den gelesenen Quellen nur Eingang plus optional Senden bei Aktion. Echtes Zustandsfeedback fuer Fader und Tasten: nicht gefunden.

## Folgen fuer GrandOSC

1. **MA3 und Eos sind die zwei Pulte mit sauber belegter OSC-Dokumentation.** Eos zuerst nach MA3 bauen, weil Ping und Subscribe das Verbindungsmodell sauber stuetzen.
2. **Der Kern braucht TCP-Framing (Laengenpraefix und SLIP)** fuer Eos. Der bisherige UDP-Transport reicht nicht.
3. **Keine OSC-Bundles an MA3 senden.**
4. **Adressen nie hart im Kern kodieren.** MA3-Prefix, Page-, Fader- und Key-Namen sind am Pult frei einstellbar, die Playback-Adressen aendern sich zwischen Versionen. Versionsprofile im Adapter.
5. **Verbindungsstatus pro Pult:** Eos hat `/eos/ping`, MA3 hat nichts. Dafuer braucht der Adapter-Vertrag ein optionales "Liveness"-Verfahren.
6. **Nicht-OSC-Pulte (grandMA2, Titan) brauchen einen Textkanal-Transport** (Telnet, HTTP). Entscheidung dazu gehoert in ROADMAP.md, nicht in diese Datei.
7. **Chimp ist gelesen und gebaut (Adapter, nur simuliert getestet).** Onyx und MagicQ erst nach Pruefen der Originalunterlagen, nicht auf Basis dieser Datei bauen.

## Nicht erledigt

- Kein Hardwaretest, keine Mitschnitte.
- Onyx-OSC-Mapping-PDF und MagicQ-OSC-Seite waren nicht lesbar. Das Chimp-Kapitel wurde nachgetragen (lokales Handbuch).
- Eos-Cue-Feedbackadressen (active/pending) nicht verifiziert.

## GrandOSC Runtime-Protokoll (Version 1, eigenes Protokoll)

Fuer grandMA3 mit den Plugins in `Plugins/MA3`. Selbst entworfen, nicht von einem anderen Produkt uebernommen. **Teststatus: nur gegen das simulierte Mock-Pult geprueft, die Lua-Plugins sind an keinem MA3 gelaufen.**

### Wege

| Weg | Port (Vorgabe) | Inhalt |
|---|---|---|
| App -> OSC des Pults | UDP 8005 | `/cmd`, `/PageN/FaderNNN`, `/PageN/KeyNNN` (wie oben) |
| App -> Runtime-Plugin | UDP 8006 | alles unter `/gosc/` |
| Pult und Runtime -> App | UDP 8009 | Befehlsecho und alles unter `/gosc/` |

Texte sind UTF-8 (in der Runtime auf 64 Byte gekuerzt), Farben `int` 0xRRGGBB oder -1, Pegel `float` 0 bis 1. Ein Datagramm ist eine OSC-Nachricht, keine Bundles.

### App an Runtime

| Adresse | Typen | Bedeutung |
|---|---|---|
| `/gosc/hello` | ii | Protokollversion, Empfangsport (0 = Absenderport). Zugleich Ping, alle 2 s |
| `/gosc/refresh` | | Momentaufnahme anfordern |
| `/gosc/page` | i | Executor-Seite, 0 = der Seite des Pults folgen |
| `/gosc/layout` | i | Layout-Platz 1 bis 8 laden |
| `/gosc/bye` | | abmelden |

Ohne vorheriges `hello` ignoriert die Runtime alles. Nach 15 s ohne Gruss vergisst sie den Empfaenger. Es gibt keine Anmeldung: Wer den Port im Netz erreicht, kann mitlesen, wie auch beim OSC des Pults. Nur in einem eigenen Lichtnetz verwenden.

### Runtime an App

| Adresse | Typen | Inhalt |
|---|---|---|
| `/gosc/pong` | iis | Protokollversion, Sitzungsnummer (neu bei jedem Start), Plugin-Version |
| `/gosc/snapshot/begin` | i | Nummer der Momentaufnahme |
| `/gosc/snapshot/end` | ii | Nummer, Anzahl der gezaehlten Nachrichten (alles ausser `cells`, `prompt`). Kommt weniger an, fordert die App `refresh` an |
| `/gosc/page` | is | Seite, Name |
| `/gosc/exec` | iiisifs | Seite, Executor, Flags (1 belegt, 2 laeuft), Name, Farbe, Master-Pegel, Cue. Executoren 101-115, 201-215, 301-315, 401-415 |
| `/gosc/layoutslot`, `/gosc/group`, `/gosc/preset` | isi | Platz 1 bis 8, Name (leer = frei), Farbe. Presets aus Pool 21 |
| `/gosc/grid/begin` | iisi | Platz, Layout-Nummer, Name, Zellenzahl |
| `/gosc/grid/cells` | (isiiii)... | Index, Kennung, x, y, Breite, Hoehe |
| `/gosc/grid/end` | i | Platz |
| `/gosc/cells` | (iifi)... | Index, Farbe, Dimmer (-1 = unbekannt), Flags (1 ausgewaehlt) |
| `/gosc/prompt` | s | Prompt |
| `/gosc/error` | s | Fehlertext |

Nach dem ersten `hello` und nach jedem `refresh` folgt eine Momentaufnahme in Schueben, danach nur noch Aenderungen.

### Befehle der App

Go+, Go-, Pause: `/cmd` `Go+ Page p.n`. Auswahl: `SelectFixtures Fixture a + Fixture b` (hoechstens 20 je Zeile), `SelectFixtures Group n`. Phaser-Preset: `At Preset 21.n`. Fader und Tasten ueber die OSC-Adressen des Pults.

### Verbindungsfolge in der App

"Waiting for Runtime" (nichts empfangen) -> "OSC feedback received" (Pult sendet, Runtime noch nicht) -> "Connected" (`pong` oder Runtime-Daten). Im Kern: `ConsoleState.phase`.

### Plugins installieren

1. Alle sechs Dateien aus `Plugins/MA3` nach `~/MALightingTechnology/gma3_library/datapools/plugins/GrandOSC/` kopieren (Konsole: gleicher Ordner auf USB-Stick).
2. In MA3 im Plugin-Pool drei leere Felder bearbeiten, jeweils Import: `GrandOSC_Setup.xml`, `GrandOSC_Runtime.xml`, `GrandOSC_Layout.xml`.
3. Setup antippen: IP des Geraets mit der App, Ports 8005, 8009, 8006. Es legt die OSC-Zeilen "GrandOSC Input" und "GrandOSC Echo" an und schaltet Enable Input und Output ein. In Menu -> In & Out -> OSC pruefen; die Ports duerfen mit vorhandenen Zeilen nicht kollidieren.
4. Layout antippen, dann Runtime antippen. Runtime noch einmal antippen beendet sie. Nach dem Laden eines Shows beide erneut starten.

### Offen (am Pult zu klaeren)

- Laesst sich `require("socket")` in einem Benutzer-Plugin nutzen? MA3 liefert LuaSocket mit und nutzt es in eigenen Plugins.
- Teilen sich zwei Plugins globale Variablen (Layout meldet sich bei der Runtime)?
- Eigenschaftsnamen der Layout-Elemente (`PosX`, `PositionW`, `Object`), `Page:Children()`, `CurrentChild`.
- Format des Befehlsechos. Angenommen: `/cmd` mit Text.
- Ob `Store OSC "Name"` die Zeile anlegt und benennt.
- Live-Farbe und Dimmer je Fixture werden nicht gelesen, nur die Appearance-Farbe.

**grandMA3 Attributwerte [getestet am onPC 2.5.1.1]:** `Attribute "Blade1A" At 0.3` setzt 0,30 (physisch). Prozent geht nicht: Werte darueber werden auf das Maximum des Fixtures geklemmt, `Percent` und `%` helfen nicht. Namen mit Leerzeichen (`"Blade 1A"`) liefern Object not found. Pan/Tilt in Grad.

**Chimp Encoder inc auf Color [getestet am virtuellen Chimp]:** Die Wirkung eines Schritts waechst stark mit seinem Betrag (Beschleunigung). Bei 0,7 s Abstand: Hue +15 -> 9 Grad, +20 -> 22, +30 -> 61, +40 -> 121; Saturation +20 -> 9 %, +30 -> 24 %. Sehr grosse Einzelwerte (60) sind unberechenbar. Rueckmeldung ueber `encoder/<n>/text2`.
