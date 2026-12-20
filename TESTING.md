# TESTING

Kategorien: automatisiert (laeuft per `swift test` oder xcodebuild), Hardware (an echtem Pult), nur simuliert (gegen Mock-Pult oder Fake), nicht getestet.
Stand 2026-12-05. Keine Hardware und kein onPC bisher getestet. Package: 84 automatisierte Tests, alle gruen. Beide App-Ziele (GrandOSC-macOS, GrandOSC-iOS fuer iPad und iPhone) bauen.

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
| Chimp-Verbindung ohne Antwort, Sende-Varianten, gemeinsamer Port 9000, OSC-Bytes | automatisiert + nur simuliert | Loopback-Mitschnitt. Am echten Pult nach dem Fix **nicht getestet**; davor (2026-12-12) kam laut Nutzer nichts an |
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
| Lichtengine (Patch-Pruefung, Szenen, Fades, Chaser-Richtungen, Beat-Sync, HTP/Prioritaet, Effekte, Mover-Grenzen und 16 Bit, Flash/Solo/Gruppen, Super Scene, Tap und MIDI-Clock) | automatisiert | `LightingTests`, reine Logik mit Zeit von aussen |
| Art-Net- und sACN-Paketbau | automatisiert gegen eigene Erwartung | Bytefolgen aus der Spezifikation aus dem Gedaechtnis, an keinem Node getestet |
| Trigger-Belegung, Art-Net-Eingang-Parser, DMX-In-Flanken, Beat-Erkennung (synthetische Impulse), OFL-Import (selbst geschriebenes JSON) | automatisiert | `LightingRound2Tests`, 109 Tests gesamt |
| Show speichern und laden (Roundtrip, Version, Backup), GDTF-Import (ZIP gespeichert und Deflate, Modi, Feinkanaele, kaputte Eingaben) | automatisiert | `ShowGDTFTests`, 113 Tests gesamt, GDTF nur mit selbst gebautem ZIP |
| 3D-Visualizer, 2D-Ansicht, Patch-/Profil-Editor, Mikrofon-Beat, Sperre, MIDI-/Art-Net-Eingang in der App | nur gebaut | mac und iPad bauen, nicht bedient, kein Screenshot |
| DMX-Ausgabe ins Netz, Licht-Fenster am Mac, Licht in Werkzeuge (iPad) | nur gebaut | beide App-Ziele bauen, Oberflaeche nicht bedient |
| Daslight-Funktionen insgesamt | siehe docs/DASLIGHT.md | Matrix mit machbar/nicht machbar, Chimp-Empfang von Art-Net/sACN offen |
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

## Nachtrag 2026-12-05
| Bereich | Status | Wie |
|---|---|---|
| Sektionslogik fuer ein Pult ueber drei Geraete (Zuweisung, Revision, Ablehnung doppelter Sektionen) | automatisiert | `PultSectionsTests` |
| Kopplung ueber MultipeerConnectivity zwischen echten Geraeten | nicht getestet | nur ein Simulator, Transport kompiliert und startet |
| Sektionsansicht (Zuschnitt der Spalten) | nur simuliert | iPad Simulator, Sektion links, Screenshot |
| Gemeinsame Seite wirkt auf Widget-Ziele | nicht umgesetzt | nur Zustand synchronisiert |
| MIDI-Nachrichten und Bindings | automatisiert | `swift test`, virtueller Loopback |
| MIDI Learn und Tastenbelegung in der App | nur simuliert | Mac, Mapping-Modus eingeschaltet und Element gewaehlt, keine echte MIDI-Hardware |
| Werkzeuge (Tap-Tempo, Pan/Tilt, Merkmal-Tasten, Farbe) | automatisiert (Adapter-Ausgabe), Hardware nicht getestet | Chimp: Merkmal-Tasten und Pan/Tilt (Argumentform angenommen). Eos und MA3: Farbe und Pan/Tilt per Kommandozeile (Syntax angenommen). Tempo sendet kein Pult (Chimp nur per MIDI) |
| Gemeinsame Pultseite wirkt auf Fader und Tasten | automatisiert (Zielumschreibung) | Kopplung selbst (Multipeer) auf Simulatoren noch ungeprueft, Hardware nicht getestet |
| Sicherung der Einstellungen und Mappings (JSON) | automatisiert (Rundreise, Fehlerfaelle) | Datei-Dialog in der App nicht geprueft |
| Gesamtpult am Mac, Chimp- und MA3-Profil | nur simuliert | Mac-App, Screenshots unter docs/screenshots/20261205-2230-mac-gesamtpult |
| Eos-Profil Gesamtpult | nur gebaut | Zielzuordnung nur wenige Tasten, Sichtpruefung steht aus |
| iPhone hoch und quer | nur simuliert | iPhone 17 Simulator, docs/screenshots/20261205-2300-iphone |
| Tastennamen im Gesamtpult (Chimp keypad, Eos) | Annahme | aus Doku abgeleitet, nicht am Pult geprueft |
| Englisch/Deutsch (String-Katalog, Info.plist-Text) | nicht getestet | Katalog von Hand geschrieben, in der Cloud-Umgebung nicht gebaut (kein Xcode). Auf dem Mac bauen und beide Sprachen im Simulator ansehen. |
| App-Icon, Privacy-Manifest, Versionsvariablen | nicht getestet | nicht gebaut |

Erststart am Pult: 1. grandMA3 onPC oder Pult: OSC-Eintrag in In & Out anlegen (UDP, Port wie in der App), Receive Command = Yes, in der App Verbinden, zuerst Fader 201 und eine Taste pruefen und Abweichungen notieren. 2. Eos: TCP-Port und OSC-Receive aktivieren, Taste Blind pruefen. 3. Chimp: UDP-Port laut Handbuch, einen Fader und einen Encoder pruefen. Ergebnisse in diese Tabelle eintragen.

Chimp-Nachbau (2026-12-06): eine Flaeche "Pult" mit Info-Display oben (zeigt nur echte App-Daten: Verbindung, Faderstaende, Fehler), kurze Fader, Encoder und Tastenfeld mittig, Master und Ziffernblock rechts. Proportionen nach Thomann-Produktfoto (schraege Draufsicht, nur ungefaehr), Handbuch-Abbildung lag nicht vor. Status: nur simuliert, Vergleich mit echtem Pult steht aus.

## Nachtrag 2026-12-06: MA3 Kommandozeile, Encoder, Performance

Ursache "Ziffern gehen nicht": Die MA3-Ziffern und Schluesselwoerter (7, At, Thru, Please ...) hatten gar kein Ziel (Elemente gedaempft, ohne Wirkung). Die MA3 nimmt per OSC keine einzelnen Tasten der Kommandozeile an, nur `/cmd` mit ganzem Text. Jetzt baut die App lokal eine Kommandozeile (Display oben, auch per Tastatur editierbar) und sendet sie mit "Please" als einen `/cmd`. Direktbefehle (Go+, Pause, Blind, Highlight, Oops ...) gehen sofort.

- Automatisiert: Zeilenpuffer (Aufbau, Ziffern kleben, Rueckschritt), MA3-Tastenbelegung, relative Encoder-Befehle (`Attribute "Pan" At + 5`, Level-Rad `At + 2`). 95 Tests gruen.
- Gegen echtes grandMA3 onPC 2.5.1.1 (Mac, 192.168.178.80:8000, iPad-Simulator als Sender): Pro "Please" und pro Encoder-Raste legt onPC einen Undo-Schritt an (Dateien in `onpc/temp/undo`), also kommt jeder `/cmd` an. Nicht belegt: ob der Befehlstext syntaktisch akzeptiert wird und was er in der 3D-Ansicht bewirkt, weil von onPC kein Fenster-Screenshot zu bekommen war (kein Fenster fuer die Automatisierung sichtbar). Auch ein bewusst unsinniger Befehl erzeugte einen Undo-Schritt, der Undo-Zaehler allein beweist also nur den Empfang.
- Nur Simulator: Touch-Down-Aufleuchten, Encoder-Drehgeste (Kreisbahn), Haptik. Nicht auf echtem iPad gemessen.
- Performance: nicht mit Instruments profiliert. Behoben wurden konkrete Ursachen im Code: ein Beobachtungs-Slot pro Widget statt eines Dictionaries, das bei jeder Bewegung alle Fader und Tasten neu zeichnete; Feder-Animation an der Faderkappe und Tasten-Animationen entfernt; Saturations-Filter und Compositing-Gruppe pro Widget entfernt; Haptik-Generatoren vorbereitet; Dauer-Puls im Statuspunkt nur noch beim Suchen.

## Nachtrag 2026-12-06: MA3 Neubau Drehregler und Level-Rad

Drehregler (Encoder, kleine Knoepfe) und Level-Rad haben eine eigene UIKit-Touch-Flaeche (`TouchSurface`, `touchesBegan/Moved/Ended`, keine Gestenerkennung, keine Wartezeit). Winkel um den Mittelpunkt mit Sprungkorrektur, nahe der Mitte senkrechtes Ziehen, Zeiger dreht ohne Animation mit, Haptik pro Raste. Optik neu nach Zielbild (Rahmen, Knopf mit Strichen, Leuchtring nur aktiv, Metallrolle mit waagerechten Rillen).

- Automatisiert: Winkel-Sprungkorrektur und Rastenzaehlung (`KnobMathTests`), 134 Tests gruen.
- Simulator: Kreisgeste auf Encoder 3 dreht den Zeiger mit, Wischen am Rad laeuft. Nicht geprueft: Haptik, Mehrfinger-Betrieb, Gefuehl auf echtem iPad.

## Nachtrag 2026-12-12: MA3 Runtime-Protokoll und Plugins

| Was | Status |
|---|---|
| Protokoll (Adapter, Zustandsmodell, Widget-Index, Codec) | automatisiert, 143 Tests gruen |
| Gesamtkette ueber zwei UDP-Ports im Loopback gegen `MockRuntime` | nur simuliert |
| Lua-Plugins Setup, Runtime, Layout | nicht getestet. Kein Lua-Interpreter auf dem Mac, also auch keine Syntaxpruefung |
| Test mit grandMA3 onPC 2.5.1.1 | offen. onPC startet, in der geladenen Show ist OSC aus, und die Freigabe zur Bedienung der Oberflaeche blieb unbeantwortet |
| Runtime-Adapter in der App | nicht eingebaut, noch nicht waehlbar |

## Chimp-Haertung (2026-12-12)

Aus einer zweiten Fehlersuche: Transportfehler werden angezeigt, ein belegter Port wird benannt und nach dem Trennen sicher freigegeben, OSC-Bundles werden entpackt, Druecken und Loslassen bleiben in Reihenfolge, Hinweise zu Netz, Sperre und macOS-Freigabe. Status: automatisiert (Loopback und reine Logik). Neuverbinden nach der Geraetesperre und alles am echten Chimp: **nicht getestet**.

## Pult-Oberflaeche fuer die grandMA3 Plugins (2026-12-12)

| Bereich | Status |
|---|---|
| Layout-Geometrie und Wisch-Auswahl (Rechentest) | automatisiert |
| Control, Faders + Encoder, Faders, Executors, Layout, Wischauswahl gegen das Mock-Pult (iPad-Simulator hoch und quer) | nur simuliert |
| iPhone-Ansicht, Mac-Fenster (nur gebaut), Plugin-Export, Farbschemata, Aufteilungsgriff | nicht getestet |
| Befehle gegen echtes grandMA3, auch `FaderMaster Master 2.1 At`, `Attribute "..." At + n` und die Lua-Plugins | nicht getestet (Syntax angenommen) |

- 2026-12-12: Pultwahl als sichtbare Liste, auch bei laufender Verbindung waehlbar, ein Wechsel trennt. Nur im iPad-Simulator bedient (Wechsel von grandMA3 (Plugins) zu Chimp), iPhone und Mac nur gebaut.

## Neue einheitliche Oberflaeche (2026-12-13)
| Gegenstand | Status | Notiz |
|---|---|---|
| `swift test` (Kern) | Automatisiert | 152 gruen. Die neue Oberflaeche hat keine eigenen Tests. |
| Ansichten iPad hoch, iPhone hoch | Nur simuliert | Demo-Modus, per Bildschirmfoto geprueft. Fader, Tasten und Dialoge nicht von Hand durchgespielt. |
| iPad quer, Mac, MIDI-Lernen, Umbenennen | Nicht getestet | Nur gebaut. |
| grandMA3 und Chimp an echter Gegenstelle | Nicht getestet | Master, Encoder, Pools (Group, Preset, Macro, Store) senden ungepruefte MA3-Befehle. |

## grandMA3 onPC 2.5.1.1 (2026-12-13)
| Gegenstand | Status | Notiz |
|---|---|---|
| Befehle, Executor-Fader, Tasten, Grand Master, Encoder Dimmer/Pan/Tilt | Hardware (onPC) | Als OSC-Pakete wie die App sie sendet, aus einem Testskript. Tabelle in docs/PROTOCOLS.md. |
| Rueckmeldung Grand Master, Sequenz-Status | Automatisiert | Paketform aus onPC-Mitschnitt. |
| App (iPhone-Simulator) gegen onPC: Tastenfeld, Gruppen, Dimmer-Preset, Macro, Clear, Go, Go zurueck, Seitenwechsel, Fader | Hardware (onPC) | Preset-Aufruf war falsch, repariert (`At Preset`) und am onPC bestaetigt. |
| Highlight, Blind | Nicht getestet | Pult nimmt den Befehl an, Wirkung nicht belegt. |
| App auf echtem Geraet, echtes Pult, Rueckmeldung in der App | Nicht getestet | |

## Fader-Uebernahme (2026-12-13)
| Gegenstand | Status | Notiz |
|---|---|---|
| Logik (unbekannt, Pickup, Relativ, Rampe) | Automatisiert | 4 Tests in `FaderTakeoverTests`. |
| iPad hoch: Ziehen am unbekannten Master sendet nichts, Halten fragt nach, Pickup greift erst am Wert | Nur simuliert | Von Hand im Demo-Modus bedient. |
| Relativ-Modus, Rampe, MIDI, Seitenwechsel und Reconnect in der App, echtes Pult | Nicht getestet | |

## Chimp-Eingabe, Uebersicht, Querformat (2026-12-19)
| Gegenstand | Status | Notiz |
|---|---|---|
| Abschnitt loeschen (Anschlaege aus der Pult-Textzeile), Rueckmeldung Seitenname, Executor-Namen, Encoder-Texte, Fehler-LED | Automatisiert | `ChimpTests`, Mock-Pult. |
| Symbole, Auswahlwerkzeuge, Uebersicht, Encoder-Taste, XY-Pad, Zaehlen der Fader-Seite | Nur simuliert | Demo-Modus. Das echte Pult meldet Namen und Texte nur, wenn die Annahmen in docs/PROTOCOLS.md stimmen. |
| iPhone quer (kompakte Hoehe) | Nur simuliert | Simulator, siehe docs/screenshots/20261219-chimp-eingabe. |
| Alles am echten Chimp, `/chimp/sync`, Pan/Tilt als zwei Argumente | Nicht getestet | |

## Nachtrag 2026-12-19 (FaderBay-Abgleich)
| Bereich | Status | Wie |
|---|---|---|
| Kurzformat der Zaehler, Hex-Farben | automatisiert | `DisplayFormatTests`, 161 Tests gesamt |
| Eigene Farben, Sicherung export/import, Paketzeile im Verbindungsdialog | nur simuliert | iPhone-17-Simulator, Dialog gesehen, Export- und Einlese-Dialog nicht bedient. Sicherungs-Format selbst automatisiert (`SettingsBackupTests`). Chimp weiter nie am Pult getestet. |

## Pultansicht, Tastenreihenfolge, Unterwegs (2026-12-19)
| Gegenstand | Status | Notiz |
|---|---|---|
| Pultansicht Chimp und MA3, Tastenanordnung der Eingabe | Nur simuliert | Simulator, Demo-Modus. |
| Gehaltene Tasten loslassen, Neuverbinden bei Netzwechsel, Display anlassen | Nicht getestet | Nur im Code. Braucht ein echtes Geraet im WLAN mit Netzwechsel und Sperre. |

## Chimp Rueckmeldung Seitenwechsel und Merkmalseite (2026-12-19)
| Gegenstand | Status | Notiz |
|---|---|---|
| Einblendung beim Seitenwechsel, Abgleich nach Seitenwechsel, Merker der Merkmalseite | Nur simuliert (Code geschrieben, Mac-Build offen) | Das Mock-Pult antwortet auf /chimp/sync, ein echter Chimp wurde nie gefragt. |
| Ob der Chimp bei Seitenwechsel oder Sync Werte und Namen sendet, Encoder-Texte bei Merkmalwechsel am Pult | Nicht getestet | Handbuch nennt nur Pfade. |

## Chimp: Executoren, Loeschen bestaetigen, Hilfe (2026-12-19)
| Gegenstand | Status | Notiz |
|---|---|---|
| Ansicht Executors (e1 bis e10, 128 virtuelle), Rueckfrage vor Delete und Enter, Hilfetexte de/en | Nur simuliert (Mac-Build und Simulator offen) | Rueckfrage setzt voraus, dass das Pult die Kommandozeile meldet. |
| Ring-Stellung und Jog-Winkel (`KnobMath`) | automatisiert | `RingTests`, 163 Tests gesamt |
| Encoder-Doppelring, Jog-Rad, Farbwechsel | nur simuliert | iPad-Simulator, Jog per Touch-Pfad gedreht, Rad dreht sich. Gesendete Schritte am Pult nicht geprueft. |
| Executors- und Layout-Ansicht mit Runtime-Schalter | nur simuliert | iPad-Simulator, Demo mit `MockRuntime` (Kacheln, 100 Zellen, Gruppen, Presets sichtbar). Antippen von Zellen und Tasten nicht bedient. Echte GrandOSC-Plugins nie gelaufen, kein onPC, kein Pult. Chimp nicht betroffen. |

## Nachtrag 2026-12-19 (Runde 3)
| Bereich | Status | Wie |
|---|---|---|
| Layout-Auswahl (Gummiband-Rechteck, Treffer, Zusammenfuehren, additiv) | automatisiert | `LayoutSelectionTests`, 166 Tests gesamt |
| Layout: Zelle antippen, Gummiband, Executors-Kachel antippen (Go+), Jog dreht Encoder samt Ring | nur simuliert | iPad-Pro-11-Simulator, Demo mit `MockRuntime`, per Touch bedient, gesendete Befehle im Verlauf gesehen. Dabei einen Fehler gefunden (Tippflaeche nur auf der ersten Zelle) und behoben. |
| Plugin-Export (ShareLink mit den sechs Dateien) | nur gebaut | Dateien liegen im App-Paket (geprueft), Teilen-Dialog nicht bedient |
| Echtes Pult, echte Plugins | nicht getestet | kein onPC, kein Pult. SelectFixtures ersetzt die Auswahl: Annahme, am Pult nicht geprueft. |

## Chimp: Makros und Bediensperre (2026-12-19)
- Automatisiert: `ChimpMacroTests` (Tastenfolgen parsen, Namen kuerzen, Delete/Move-Schutz), 169 Tests im Paket.
- Nur simuliert (iPad-Simulator, Demo): Makro anlegen und ausfuehren, Validierungsmeldung, Bediensperre mit 2 s Halten zum Entsperren.
- Nicht getestet: Makro mit Delete/Move (Rueckfrage) in der Oberflaeche, Ausfuehrung am echten Chimp. Hardware: nie am Pult geprueft.

## Chimp: iPad quer, Warnleiste (2026-12-19)
- Nur simuliert (iPad-Simulator, Querformat, Demo): Pult, Executors, Encoder, Pools, Makros angeschaut und bedient, Screenshots in docs/screenshots/20261219-ipad-quer/.
- Warnleiste bei Verbindungsverlust (`connectionAlarm`): gebaut, macOS und iOS kompilieren. In der Oberflaeche nicht ausgeloest, weil der Demo-Modus keinen Verbindungsverlust simuliert.
- Delete-Rueckfrage in der Oberflaeche nicht ausgeloest: Der Demo-Chimp meldet keine Kommandozeile zurueck. Nur Logik getestet.
- Nur am echten Pult oder per TestFlight pruefbar: alle Chimp-Adressen, Rueckmeldungen, Haptik, Verhalten bei WLAN-Wechsel, Makros am Pult.

## 2026-12-19: Makros, Executor-Ansicht (Chimp), Playback (Chimp) und "Wort weg" entfernt
Encoder in Encoder-Ansicht und Pult-Ansicht als Jog-Rad (Kreisbewegung), Pan/Tilt-Feld nur bei Merkmalseite Position, Chimp-Eingabe wie am Pult angeordnet. Status: siehe Eintrag der Mac-Pruefung unten, bis dahin **nicht gebaut**.

## 2026-12-19: Farbfeld, Pan/Tilt immer frei, Pult-Ansicht fuellt die Flaeche
Farbfeld (12 Farbtoene x 5 Stufen + Grau) ersetzt den kleinen Farbwaehler; Chimp bleibt relativ ueber Encoder 1 bis 3, Startwert Weiss angenommen, **am Pult nicht getestet**. Pan/Tilt-Feld ohne Sperre. Pult-Raster wird je Richtung bis 1,6-fach gestreckt. Bau und Screenshots siehe Mac-Pruefung, bis dahin **nicht gebaut**.

## Tab "Fader + Knobs", grandMA3 (2026-12-19)
- Nur simuliert (iPad-Simulator, Querformat, grandMA3-Demo): Tab erscheint, Jog-Raeder und Faderreihe 201 bis 215 werden angezeigt, Wisch ueber ein Rad ausgefuehrt. Sichtbare Wirkung der Raeder in der Demo nicht gesondert geprueft, die Rad-Logik ist dieselbe wie im Encoder-Tab.
- Nicht getestet: an echtem grandMA3 oder onPC.

## Grand-Master-Rad, Pruefrunde (2026-12-19)
- Grand-Master-Rad im Tab "Fader + Knobs" (grandMA3): schaltet den Grand Master in 2-Prozent-Schritten ueber denselben Weg wie der Master-Fader. Ohne gemeldeten Stand (Demo, oder Pult meldet nichts) bleibt das Rad stumm und zeigt "?". Nur gebaut und im Simulator angezeigt, Wirkung nicht geprueft.
- Lokalisierung: alle 502 Texte haben eine englische Fassung (per Skript geprueft).
- Mac-Fenster-Screenshots (nur App-Fenster, Demo, via -showcase): docs/screenshots/20261219-mac/.

## Farbwaehler, Position 2x2, luftigeres Pult (2026-12-19)
- Farbwaehler (Encoder-Tab, Merkmal Color und grandMA3): Reiter Raster, Spektrum, Regler (RGB). Senden begrenzt auf alle 70 ms beim Wischen. Nur im iPad-Simulator (Demo) geprueft: Anzeige und Bedienung. Wirkung am echten Chimp/grandMA3: nicht getestet.
- Position beim Chimp: vier Encoder in 2x2, daneben das Pan/Tilt-Feld. Simulator geprueft.
- Pult-Tab: je Element ein Abstand, Anzeige geprueft (iPad hoch/quer). Nur Simulator.
- Nicht umgesetzt: Eingabe-Tastenlayout nach grauem Referenzbild (Bild nicht lesbar), Fixtures-/Magic-Sheet-Ansicht (folgt).

## Eingabe-Tab Chimp, neue Tastengruppierung (2026-12-19)
- Chimp: drei Blocks links (Fixt./Group/Preset/Effect/Cue; Rec bis Open; Goto bis Pg +), rechts Hlt/Fan/Clear und Ziffernblock mit Back, /, -, +, Thru, Full, At, breiter Enter. Gruppierung nach Beschreibung des Referenzfotos, die Beschriftung einzelner Tasten (z. B. Reihe unten links) ist eine Annahme und am echten Pult nicht gegengeprueft. Alle Pfade sind dokumentierte Chimp-Tasten. iPad quer im Simulator geprueft (Screenshot docs/screenshots/20261219-ui/ipad-eingabe-chimp.png). Wirkung am echten Chimp: nicht getestet.

## Einstellungen mit Seitenleiste (2026-12-19)
- Die Einstellungen (Verbindungsdialog) haben jetzt links eine Seitenleiste (Verbindung, Bedienung, Darstellung, MIDI, Daten und Plugins, Hilfe) mit je einer Seite. Inhalt und Schalter unveraendert, nur neu gruppiert. iPad quer im Simulator geprueft (docs/screenshots/20261219-ui/ipad-einstellungen.png), macOS-Build ok. iPhone und Mac-Fenster nicht gesondert angesehen. Die Kopfzeile "Pakete RX/TX" gab es schon in der Statusgruppe.

## Framing-Shaper (2026-12-19)
- Entfernt wurden das Chimp-Layout-Raster und die Form-Bewegung (Kreis/Acht).
- Neu: Tab Shaper fuer grandMA3 und Chimp. Vier Messer (Ende A, Ende B, Drehung je Messer) und Gesamtdrehung, Presets, Zuruecksetzen. grandMA3: Attributbefehl `Attribute "Blade1A" At 50` (Namen Blade1A bis Blade4B, Blade1Rot, ShaperRot nach GDTF, ob ein Fixture sie so fuehrt, haengt vom Typ ab: Annahme). Chimp: Shaper-Merkmalseite waehlen, dann Encoder 1 bis 4 (A, B, Drehung, Gesamtdrehung) relativ um etwa 2 % je Schritt; die Zuordnung der Encoder ist eine Annahme, das Messerpaar waehlt man am Pult. Keine Rueckmeldung, die Ansicht zeigt nur den hier gesetzten Stand.
- Automatisiert: Adaptertest (Attributname, Wertebereich, Chimp nicht unterstuetzt als Tool). Simulator: Ansicht, Handles, Preset sendet erwartete Befehle (Demo). Am echten Pult und am virtuellen Chimp nicht getestet.

## App-Store-Screenshots (2026-12-19)
Zehn Motive je Sprache (de, en) fuer iPad 13 Zoll quer (2752x2064) in `AppStore/screenshots/<de|en>/ipad-13/`, aufgenommen im Simulator mit Demo-Pult (Chimp: Pult, Eingabe, Encoder, Shaper, Pools; grandMA3: Playback, Fader + Knobs, Encoder, Shaper, Pools). Eigene Rahmen, keine fremden Bilder. iPhone-Motive stehen noch aus.

## Virtueller Infinity Chimp (UTM, 2026-12-19)
Gegen "Infinity Chimp OnPC" in UTM (Bridge-Netz, Show SP5) per UDP geprueft, mit Bildschirm, aber nur mit einem Python-Skript und noch nicht mit der App selbst:
- Getestet: `/ping` -> `/pong`, `/sync` -> Vollabzug als Bundles, Keypad-Tasten (Float 1.0/0.0) mit Rueckmeldung `commandline/content`, `delete` -> "Delete", `highlight/led`, Merkmalsseiten mit Encoder-Beschriftungen.
- Korrigiert: Die Shaper-Belegung war falsch angenommen. Am Chimp sind es Frame 1a, 1b, 2a, 2b (Seite 1), Frame 3a bis 4b (Seite 2), Frame Rotation (Seite 3), durchgeschaltet mit der Taste `shaper`. Adapter und Ansicht angepasst, Messerdrehung am Chimp deaktiviert.
- Geprueft am Bildschirm (2026-12-19, nachmittags): `encoder/inc` aendert Dimmer und die Frame-Werte der Shaper-Seiten, aber sehr fein (etwa 400 Einheiten fuer den ganzen Weg, bei 1,00 gedeckelt). Chimp-Shaper absolut ueber den Wertedialog (siehe PROTOCOLS): iPad-Simulator mit echter Verbindung zur virtuellen Chimp-VM, Voreinstellungen Trapez und Keil getippt, alle acht Frame-Werte beider Fixtures am Chimp-Bildschirm exakt wie vorgegeben (Hardware-Chimp nicht getestet). Live-Ziehen: am Chimp wird der Wert beim Loslassen gesetzt (UI sagt das und zeigt den Fortschritt, nur gebaut, am Chimp nicht per Touch geprueft). grandMA3 nicht am Pult getestet. Ob die Messerform am Pult wie in der App aussieht, ist offen.
- Nicht geprueft: Wirkung von `pan_tilt` und Fader-Werten am Bildschirm; die App selbst gegen die VM (Simulator und VM liegen im selben LAN, das wurde nicht durchgespielt). Echtes Pult weiter ungetestet.

- Chimp Farbe: Color-Seite hat Hue/Saturation/Value auf Encoder 1 bis 3 und meldet die Werte als Text (am virtuellen Chimp gemessen). Die App regelt jetzt darauf (Abstand lesen, Schritt senden). Nur gebaut, noch nicht gegen die VM geprueft.
- Chimp Shaper-Tempo: Wartezeiten auf 0,5 s / 0,08 s / 0,35 s gesenkt, nur gebaut. Zu knappe Zeiten (0,2 / 0,02 / 0,15) brachen am virtuellen Chimp ab (Wert nicht gesetzt, Auswahl verloren).
- Pult-Tab: Fein/Grob der Drehgeber (Standard Grob, Faktor 8), Tippen auf die Fader-Bahn springt auf den Wert, Encoder-Tab Color 2x2: nur im Simulator gesehen.
- Chimp Tab Fader + Knobs (vier Encoder mit Pult-Texten, Fein/Grob, Playback-Fader 1 bis 30 in Zehnerbaenken, Special Faders) und Pools wie grandMA3 (Reiter Fixtures, Groups, Presets, Effects, Cuelists, At-Leiste 0/25/50/75/Full, Clear, Record, Name): nur im Simulator gesehen. Presets und Effects tippen Taste und Nummer wie Groups, das ist am Chimp nicht geprueft.
- grandMA3 Shaper am onPC 2.5.1.1 geprueft (Hardware: nur onPC, kein Pult): Attribute `Blade1A` bis `Blade4B` und `ShaperRot` gibt es (Seite Shapers 1 bis 3), `Blade<n>Rot` hatte das Test-Fixture nicht. Werte sind physisch (Readout Natural), nicht Prozent: Blades 0 bis 1 (Fixture begrenzt, hier 0,55), Drehung in Grad. Die App sendete bisher Prozent und wurde ueber das Maximum geklemmt (falsch). Behoben: Blades 0 bis 1, Drehung +-45 Grad, per OSC `/cmd` gegen onPC bestaetigt (ShaperRot -20 angezeigt). Auch Pan/Tilt sind Grad, nicht Prozent (50 -> 50,00 Grad): jetzt um die Mitte mit angenommenem Bereich 540/270 Grad, der Bereich ist ungeprueft.
- Virtueller Chimp (UTM, Show SP5, Fixtures 1 und 2 OPUS SP5), Stand 2026-12-20: OSC antwortet erst, wenn eine Show geoeffnet ist. Shaper-Preset Trapez exakt gesetzt (8 Werte, beide Fixtures) mit 1,0 s nach Encoder-Druck, 0,12 s je Ziffer, 0,7 s nach Enter, etwa 20 s je Preset. Schnellere Zeiten (0,8/0,1/0,5 s) liessen etwa jeden achten Wert aus. Wichtig: Fehlt der Dialog, werden die Ziffern als Fixture-Auswahl gelesen und die Auswahl geht verloren. Farbe: Encoder-Wirkung am Chimp waechst mit dem Betrag des Schritts (Hue Grad = 0,1 s^2 - 0,9 s, Saturation Prozent = 0,027 s^2, bei 0,7 s Abstand), die App regelt deshalb mit diesem Modell nach (bis zu 24 Runden, etwa 17 s). Gemessen: Tippen auf ein Grün ergab Hue 112 statt etwa 124, Saturation 54 %, Value 84 %: nah dran, nicht auf das Grad genau. Presets und Effects: Tasten und Nummer werden angenommen (Effects-Fenster oeffnet), der Effects-Pool der Show ist leer, Wirkung eines Effekts ungeprueft.

## LuTTOSC, Entfernen von Classic und Chimp-Fader+Knobs (2026-12-20)
| Gegenstand | Status | Notiz |
|---|---|---|
| Patch-Abfrage-Logik (`LuTTCore.PatchProbe`), Sheet-Daten | Automatisiert (Test geschrieben, in der Cloud nicht gelaufen) | Kein Swift in der Cloud. `swift test` am Mac ausfuehren. |
| Oberflaeche Magic Sheet, Fixtures, Gruppen, Leiste, Target `LuTTOSC-iOS` | Nicht gebaut, nicht getestet | Nur geschrieben, xcodegen und Build stehen aus. |
| Fehlermeldung des echten Chimp bei nicht vorhandenem Fixture | Nicht getestet | Annahme: `commandline/error_led` geht an. Am virtuellen Chimp zu pruefen. |
| Classic entfernt, Chimp ohne Fader+Knobs | Nicht gebaut | `GrandOSC.xcodeproj` muss mit `xcodegen generate` neu erzeugt werden. |
