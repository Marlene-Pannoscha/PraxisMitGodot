# Refactoring der Godot-Visualisierung

## Ausgangslage und Reihenfolge

Die Basismessung umfasst den vorhandenen lokalen Stand einschliesslich des
Baumodus-Controllers und der Anbindung an die Arbeitsplatzplanung. Analysiert
wurden Hauptszene, Bedienleiste, Baumodus, Layout und Persistenz, Raumaufbau und
Ausstattung, Personal, Timeline, Figuren, Wegsuche sowie beide C#-Bridges.

1. Layout und Ereignisse zuerst vereinheitlichen. Die Hauptszene, die Timeline,
   die 3D-Praxis und einzelne Figuren luden Teile desselben Layouts erneut.
   Die Timeline hatte zwei Implementierungen fuer die Auswertung eines Ereignisses.
2. Darstellung aus Main herausloesen. Kamera, Gruppenblasen und Zimmerleuchten
   hatten eigene Zustaende und Lebenszyklen. Die Bedienleiste kannte private
   Methoden von Main und belegte dessen UI-Felder direkt.
3. Wiederholte Arbeit im laufenden Betrieb reduzieren. Raumgrenzen wurden
   bei Wegabfragen umgerechnet, Zimmerleuchten pro Aktualisierung mit neuen
   Materialien versehen und Projektionsdaten mehrfach aus der Timeline gelesen.
4. Validierung vereinheitlichen und Altcode entfernen. Layoutmodell und
   Raumindex prueften viele derselben IDs und Referenzen. Drei private
   Geometrie- und Erreichbarkeitsmethoden hatten keine Aufrufer.

## Ergebnis und Dateien

| Bereich | Aenderung | Dateien |
| --- | --- | --- |
| Szenenkoordination | Main verbindet Layout, Simulationssignale, Baumodus und Darstellung. Die laufende Figurenprojektion speist Zimmerleuchten und Statistik mit denselben Patientenzustaenden. | Main.gd, Main.tscn |
| Bedienung | Die Bedienleiste besitzt ihre Controls, sendet Signale und formatiert Uhr, Wiedergabe und Statistik. | UI/Steuerung.gd |
| 3D-Ansicht | Viewport, Licht und Umgebung sind als Szene deklariert. Die Kamera verwaltet Zoom, Rotation und Bodenprojektion. Die vorher doppelt instanziierte 3D-Praxis in Main.tscn entfiel. | Raum3D/PraxisAnsicht.tscn und Raum3D/PraxisKamera.gd neu |
| Raumaufbau und Konfiguration | LayoutPruefung validiert die IDs und Verweise. RaumLayout liefert nur noch die 3D-Indizes. Praxis.gd baut die validierten Daten auf. | Konfiguration/KonfigurationLader.gd, Layout/LayoutPruefung.gd, PraxisLayout.gd, Raum3D/Praxis.gd, Raum3D/RaumLayout.gd |
| Wegsuche | Raum-IDs und Polygone werden beim Konfigurieren indexiert. Die vorhandene Routenwahl und ihre Rueckfallpfade gelten weiter. | Raum3D/RaumWege.gd |
| Patienten | Import und Live-Modus teilen die Ereignisauswertung. Exakte bzw. tolerante Zeitkompaktierung bleiben erhalten. Figuren und Timeline beziehen Stations- und Sitzpositionen aus dem aktiven Layout. | Patienten/PatientenTimeline.gd, Patienten/Patient.gd |
| Anzeigen | Gruppenanzeige verwaltet wiederverwendete Blasen. Zimmerleuchten verwenden zwei gemeinsame Materialien und aktualisieren Nodes nur bei einem Statuswechsel. | Patienten/GruppenAnzeige.gd und Raum3D/Zimmerleuchten.gd neu |
| Offline-Anbindung | Ein Index ueber die naechsten Ereignisse je Patient erspart der Prognose fuer Wegdauer und Ziel das Durchsuchen fremder Patientenereignisse. | Anbindung/OfflineSimulationBridge.cs |
| Tests und Dokumentation | Layout-Injektion und Zeitkompaktierung getestet. Zimmerleuchten-Test auf den neuen Aktualisierungspfad umgestellt, mit denselben Erwartungen. | tests/timeline_test.gd, tests/zimmerleuchten_test.gd, README.md, dieser Bericht |

Godot erzeugte zu den drei neuen GDScript-Dateien UID-Dateien. Keine Datei
wurde entfernt. Der bestehende Baumodus-Controller und die Personalplanung
blieben in dieser Etappe erhalten. Der SimSharp-Quellstand und beide
produktiven Layout-/Personal-JSON-Dateien wurden in dieser Etappe nicht
geaendert.

## Vergleich

Gezaehlt wurden physische Zeilen aller produktiven .gd- und .cs-Dateien unter
Praxis.Visualisierung. Tests wurden separat gezaehlt. Generierte .godot-,
bin- und obj-Dateien, Assets, .uid und Szenendateien sind aus der Script-LOC
ausgeschlossen. Die zweite Zeile zieht leere Zeilen und Zeilen mit
Kommentar-Praefix ab. Sie ist keine AST-basierte Anweisungszaehlung.

| Metrik | Vorher | Nachher |
| --- | ---: | ---: |
| Produktive Script-LOC | 5.508 | 5.462 |
| Produktive nichtleere Codezeilen ohne Kommentar-Praefix | 4.846 | 4.799 |
| Produktive Script-Dateien | 24 | 27 |
| Durchschnittliche Scriptlaenge | 229,5 | 202,3 |
| Groesstes Script, PraxisLayout.gd | 918 | 872 |
| Main.gd | 840 | 626 |
| GDScript-Funktionsdeklarationen | 284 | 290 |
| Funktionsdeklarationen in Main.gd | 43 | 35 |
| Test-/Hilfsskripte unter tests | 19 | 19 |
| Test-/Hilfs-LOC | 1.660 | 1.674 |

Die produktiven Script-LOC sinken um 46 Zeilen bzw. 0,84 Prozent. Main.gd
sinkt um 214 Zeilen bzw. 25,48 Prozent. Die geaenderten Szenendateien
enthalten zusammen 35 zusaetzliche Deklarationszeilen. Script- und
Szenen-Zeilen zusammen sinken damit netto um 11 Zeilen.

Kopplung und Duplikation wurden anhand konkreter Aufrufpfade verglichen.
Die Bedienleiste haengt nicht mehr von privaten Main-Methoden ab. Import und
Live-Timeline teilen einen Ereignispfad. Layoutmodell und Renderer verwenden
dieselbe Validierung. Ein sprachuebergreifendes Werkzeug fuer verlaessliche
Klassen-/Methodenmetriken, zyklomatische und kognitive Komplexitaet,
Maintainability Index und Testabdeckung stand fuer diesen Vergleich nicht
zur Verfuegung. Diese Werte wurden daher nicht hochgerechnet. Der Effekt
der entfernten Lade-, Such- und Renderarbeit wurde am Code verifiziert,
ohne einen FPS-Messwert abzuleiten.

## Verifikation und bekannte Befunde

- Vor dem Umbau liefen Offline, Gruppenblasen, Praxislayout, Baumodus-Personal
  und Raumziehen als Basistests.
- .NET-Solution und .NET-Bridgepruefung bestanden. Build mit 0 Fehlern und
  0 Warnungen. Godot-Editorimport im Headless-Modus mit Exit 0 und ohne
  Fehler- oder Warnzeilen im Importlog.
- 13 von 17 Godot-Funktionstests bestanden. Dazu gehoeren Offline-Uhr,
  WebSocket-Integration mit lokalem SimSharp-Server, Timeline, Patientenwege
  durch Tueren, Gruppenblasen, Rezeption-Sitzpose, Personal, Personalfenster,
  Einsatzrollen, Praxislayout, kleine Raeume, Raumziehen und Baumodus-Personal.
- Vier Tests zeigen dieselben Befunde im Vergleichsstand. Konfiguration
  erwartet eine andere Warteplatzzahl. Patient-Sitzen erwartet einen Stuhl
  an einer festen Koordinate. Raum3D meldet Wanddurchquerungen sowie
  Abweichungen bei Groesse und Sitzpose. Zimmerleuchten meldet die fehlende
  Belegungsanzeige fuer das Schwesternzimmer im Testszenario. Die Anzahl der
  Raum3D-Fehlermeldungen betrug in beiden Laeufen 137.

Die Tests sichern das Bedienverhalten und numerische Szenenparameter ab.
Eine manuelle visuelle Abnahme im Editor wurde nicht durchgefuehrt.

## Kritische Bewertung

Die groesste Verbesserung ist die Abgrenzung der Verantwortlichkeiten. Die
Gesamt-LOC sinken moderat. Main bleibt der Koordinator fuer Moduswechsel,
Besetzung und Baumodus. PraxisLayout.gd bleibt das laengste Skript, weil
Geometrieaenderungen dort mehrere abgeleitete Layoutdaten synchron halten.
RaumWege.gd enthaelt weiterhin geometrische Rueckfallwege mit festen
Koordinaten. Sie sollten erst nach einer eigenen Wegregression ersetzt
werden. Die vier bekannten Testbefunde sind die sinnvollsten
Ausgangspunkte fuer weitere Arbeit am Raum- und Figurenverhalten.
