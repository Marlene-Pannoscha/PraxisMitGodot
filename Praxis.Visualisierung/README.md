# Praxis.Visualisierung

Godot-3D-Darstellung der bestehenden SimSharp-Arztpraxis. Der Offline-Modus
fuehrt den Originalkern direkt aus; der WebSocket-Modus bleibt separat.

## Start

Das Godot-Projekt liegt in diesem Ordner. Hauptszene ist `Main.tscn`.

- Start/Pause und Reset steuern den aktuellen Simulationsmodus.
- Der Geschwindigkeitsregler steuert die gemeinsame Simulationsuhr.
- Rechte Maustaste dreht die Kamera, das Mausrad zoomt.
- `Personal einstellen` bearbeitet nur Personalzahlen des Offline-Laufs.
- `Baumodus` bietet eine visuelle Bauoberfläche für Raumtyp, Name, Position,
  Breite und Tiefe auf einem 0,5-m-Raster.

## Aufbau der Visualisierung

| Skript | Verantwortung |
|---|---|
| [Main.gd](Main.gd) | Verbindet die Hauptszene mit Simulationssitzung, Bedienung, Personal und Baumodus. |
| [Simulationssitzung.gd](Anbindung/Simulationssitzung.gd) | Wählt die Offline- oder WebSocket-Bridge, verarbeitet deren Zustandsmeldungen und berechnet daraus den Animationstakt. |
| [Patientenereignisse.gd](Patienten/Patientenereignisse.gd) | Ordnet Ereignisse den Layoutzielen zu und pflegt die Patienten-Timeline. Vom Kern gelieferte Arbeitsplatz-IDs haben Vorrang. |
| [Patientendarstellung.gd](Patienten/Patientendarstellung.gd) und [Patientengruppen.gd](Patienten/Patientengruppen.gd) | Verwalten Figuren, Nummernschilder und Gruppenanzeigen in der 3D-Szene. |
| [Steuerung.gd](UI/Steuerung.gd) und [Baukonfiguration.gd](UI/Baukonfiguration.gd) | Bauen die Bedienleiste und den Baumodusdialog auf. Die Bedienleiste zeigt die von der Bridge gemeldete Belegung an. |

Die Bridge-Signale verbinden SimSharp mit der Godot-Szene. Ereignisse
aktualisieren die Timeline, Zustandsmeldungen die Sitzung und die Bedienleiste.
Im Offline-Modus folgt die Animation der tatsächlich erreichten Simulationszeit.

## Eine deklarative Layoutquelle

Die Patientenanzeige verwendet eine rein visuelle Abstandsregel in
[PatientenAbstand.gd](Patienten/PatientenAbstand.gd). Bewegte Figuren pruefen
andere Patienten mit 0,8 Sekunden Vorschau und versuchen, etwa 0,7 Meter Abstand
zwischen ihren Mittelpunkten einzuhalten. Dazu weichen sie seitlich um maximal
0,65 Meter aus; Warten und Sitzplaetze bleiben unveraendert. Seitliche Korrekturen
werden gegen Raumflaechen und Wandsegmente mit Tueroeffnungen geprueft.

Die [Patientendarstellung.gd](Patienten/Patientendarstellung.gd) wendet diese
Korrekturen ausschliesslich auf die angezeigten Figuren an. Timeline, SimSharp,
Wegezeiten, Warteschlangen und Behandlung bleiben unveraendert. Am Ende eines
Weges gilt wieder die exakte Zielposition zum vorgegebenen Zeitpunkt. Pause
haelt auch den Ausweichzustand an; Reset loescht ihn.

Dies ist eine begrenzte Abstandsoptimierung, keine garantierte physikalische
Kollisionsfreiheit. In engen Durchgaengen, dichten Gruppen, bei grossen
Zeitspruengen oder zusammenfallenden festen Zielplaetzen sind Ueberlagerungen
weiterhin moeglich. Eine Kollisionspruefung gegen Moebel und Personal ist nicht
enthalten. Der gezielte Test steht in
[patienten_abstand_test.gd](tests/patienten_abstand_test.gd).

Der Benutzer beschreibt die vollstaendige Praxis in
[Konfiguration/Praxislayout/Aktiv/layout.json](./Konfiguration/Praxislayout/Aktiv/layout.json)
und den dort gelisteten Teildateien. Godot fuehrt sie zusammen, validiert das
gemeinsame Modell und erzeugt daraus:

- Boden, Raeume und Farben
- Waende und Tueroeffnungen
- Warteplaetze und Stuehle
- Tische, Liegen und frei beschriebene Box-Moebel
- Arbeitsplaetze und Patientenpositionen
- Statusleuchten und Beschriftungen
- Stations-IDs fuer die Patientendarstellung

Grundrisspunkte sind `[x, z]`, 3D-Punkte `[x, y, z]`; alle Werte sind Meter.
Ein neues Moebel wird beispielsweise nur als Eintrag unter `ausstattung`
angelegt und ueber `raum_id` sowie die ID-Liste des Raumes zugeordnet.

Es gibt keine zweite oder versteckte Layoutkopie unter `user://`. Der Baumodus
bearbeitet dasselbe gemeinsame Layoutmodell, speichert es in die Teildateien
unter Aktiv und laedt die Szene danach neu. Manuelle Aenderungen an der JSON werden
beim naechsten Start unmittelbar sichtbar; GDScript muss dafuer nicht angepasst
werden.

Die Datei muss nicht in einem externen Editor geöffnet werden. `Baumodus`
öffnet ein Konfigurationsfenster nach dem Vorbild der Personalverwaltung. Dort
wählt der Benutzer einen Raum aus und ändert Name, Position der Raummitte,
Breite und Tiefe über verständlich beschriftete Eingabefelder. Negative
Positionswerte bedeuten links beziehungsweise hinten, positive Werte rechts
beziehungsweise vorne. Räume lassen sich außerdem nach Typ hinzufügen
oder entfernen. Die 3D-Praxis wird während der Eingabe als Vorschau aktualisiert;
`Übernehmen & neu aufbauen` speichert den Entwurf dauerhaft. `Abbrechen` verwirft
ihn.

`Layout zurücksetzen` stellt nach einer Ja/Nein-Sicherheitsabfrage die
unveränderliche Vorlage unter [Standard](./Konfiguration/Praxislayout/Standard/) wieder her. Nach der
Bestätigung wird sie in den aktiven Teildateien gespeichert und die
komplette Visualisierung neu geladen. Dabei gehen alle individuellen
Layoutänderungen verloren.

Ein im Baumodus neu angelegter Raum erhält automatisch vier Außenwände. Beim
Verschieben oder Ändern von Breite und Tiefe werden seine Wände neu berechnet;
beim Entfernen des Raums werden sie ebenfalls entfernt.

Zusätzlich erhält jeder neue Raum eine Tür zum Flur. Arzt-, Schwester- und
Rezeptionsräume bekommen einen passenden Arbeitsplatz, eine Patientenposition
und einen konfigurierten Zugangsweg von der Tür zum Arbeitsplatz. Tür,
Arbeitsplatz und Wegpunkte folgen späteren Positions- und Größenänderungen. Neu
zugewiesenes Personal läuft beim Aufbau über diese Wegpunkte an seinen Platz.

## Interaktiver 2D-Grundriss

Der Baumodus zeigt die Praxis zusätzlich als Draufsicht mit 0,5-m-Raster:

- Raum anklicken und per Drag-and-drop verschieben
- ausgewählten Raum an seitlichen Griffen in der Breite und an freien oberen/
  unteren Griffen in der Tiefe ändern; Eckgriffe ändern beide Maße
- beim Ziehen bleiben Gegenkante und Flurwand fest; Griffe lassen sich auch
  außerhalb des Raumrandes greifen, der Mauszeiger zeigt die mögliche Richtung
- Raumtyp und Form wählen, unter „Neuer Raum: B × T“ die Breite und Tiefe einstellen
- `+ Raum platzieren` anklicken und die Raummitte im Grundriss setzen; die Vorschau
  zeigt die gesamte gewählte Fläche grün (gültig) oder rot (ungültig)
- alle gültigen Änderungen unmittelbar in der 3D-Praxis sehen

Eine Änderung wird nur angenommen, wenn der Raum innerhalb des Praxisbodens
liegt, keinen anderen Raum überschneidet und mit einer ausreichend langen Kante
direkt an den Flur grenzt. Ein geometrisch freier,
aber isolierter Platz wird mit einer verständlichen Meldung abgelehnt. Die Tür
wird automatisch an der ermittelten Anschlussseite angeordnet.

Die Kapazität passt sich an die Raumfläche an. Wartezimmer erzeugen ungefähr
einen Warteplatz samt sichtbarem Stuhl je 5,8 m². Arztzimmer erhalten ungefähr
einen Arbeitsplatz je 30 m², Schwester- und Rezeptionsräume einen je 20 m².
Beim Verkleinern werden überzählige Plätze entfernt, beim Vergrößern neue Plätze
erzeugt und innerhalb des Raums verteilt. Vergrößern allein ändert die
Personalanzahl nicht; weitere Personen dafür werden separat eingestellt.

Beim Platzieren kann neben `Rechteck` auch `L-Form` gewählt werden. Eine L-Form
wird als Polygon mit sechs Außenkanten gespeichert. 2D-Grundriss, 3D-Boden,
Wände, Türzuordnung und Kapazitätsberechnung verwenden die tatsächliche
Polygonform. Breite und Tiefe skalieren die komplette Form proportional;
Drag-and-drop verschiebt sie als zusammenhängenden Raum.

Im Godot-Projekt liegt die aktive Konfiguration unter
[Konfiguration/Praxislayout/Aktiv](./Konfiguration/Praxislayout/Aktiv/). Bei einer
exportierten Anwendung wird dieser Ordner mit allen Teildateien neben die EXE
kopiert; diese externen Dateien werden geladen und vom Baumodus gespeichert.

Details zum Schema stehen in
[Konfiguration/Praxislayout/README.md](./Konfiguration/Praxislayout/README.md).

## Personal und Raumkapazitaet

Arbeitsplaetze im Layout beschreiben Position und Qualifikation. Im Offline-Modus
erhält jeder neu hinzugefügte Arzt- oder Schwesternraum beim Übernehmen genau
eine zusätzliche Person direkt in diesem Raum. Bestehende Besetzungen bleiben
erhalten. Entfernen eines solchen Raums entfernt dessen zugeordnetes Personal;
mindestens eine Person je Rolle bleibt erforderlich. Vergrößern und Verkleinern
allein ändern die Personalzahl nicht. Bei zu wenigen Arbeitsplätzen wird die
Übernahme mit einer Meldung abgewiesen. Die Rezeption wird nicht automatisch
aufgestockt.

Die aktive Offline-Besetzung steht unter `offline_personal` im Layout. Der
Baumodus speichert die Personen mit ihren Einsatzrollen und die Zuordnungen
von Personen-IDs zu Arbeitsplatz-IDs. Beim Start ermittelt Godot daraus die
Einsatzanzahlen für SimSharp. Ältere Formate mit Anzahlen bleiben lesbar.
Personalfiguren und Patientenwege verwenden
dieselbe Zuordnung. Vorschau und Abbrechen ändern die aktive Besetzung nicht.
„Layout zurücksetzen“ stellt auch die ursprünglichen Personalwerte wieder her.
Das Personalfenster kann die Zahlen weiterhin für den laufenden Prozess ändern;
ein anschließendes Übernehmen im Baumodus übernimmt diese aktiven Werte mit.

Eine separate `besetzung.json` ist offline nicht erforderlich und wurde entfernt.
Für den späteren Server-Modus kann sie wieder unter `Konfiguration/` angelegt
werden. Ohne diese optionale Datei erzeugt der Server-Modus vorerst keine
Personalfiguren. Die gemeinsame [personal.json](../simSharpSimulation/simSharpSimulation/Ressourcen/personal.json)
liegt jetzt bei den Simulationsressourcen. Personen-IDs, Stammrollen und individuelle
Qualifikationen werden dort gepflegt. Startrollen und Modellangaben bleiben erhalten.
Godot liest die Daten über [PersonalKonfigurationBridge.cs](./Anbindung/PersonalKonfigurationBridge.cs)
und den zentralen C#-Lader; eine zweite Personal-JSON in Godot gibt es nicht.

Im SimSharp-Quellcode liegt die [PersonalDefinition](../simSharpSimulation/simSharpSimulation/Ressourcen/PersonalDefinition.cs)
zusammen mit dem [PersonalKonfiguration-Lader](../simSharpSimulation/simSharpSimulation/Ressourcen/PersonalKonfiguration.cs)
unter Ressourcen. Der [PersonalRollenPool](../simSharpSimulation/simSharpSimulation/Prozess/PersonalRollenPool.cs)
liegt bei den Prozessen. Die bestehenden Projektdateien binden diese Quellen ein
und kopieren die JSON in die Ausgabe von Kern, Server und Godot. Nach Änderungen
der JSON neu bauen und die Anwendung neu starten.

Das Personenmodell prueft nur seine fachlichen Eigenschaften. JSON-Parsing und
Dateizugriff liegen im Konfigurationslader. Eine einzelne Reservierung mit Freigabe
ist in [PersonalAnforderung.cs](../simSharpSimulation/simSharpSimulation/Prozess/PersonalAnforderung.cs)
gekapselt; der Rollenpool verwaltet ausschliesslich freie Personen und wartende Aufgaben.

Die Startbesetzung verwendet weiterhin die eingestellten Personenzahlen; zusätzliche
Vorlagen stellen keine zusätzlichen Personen ein. Im Offline-Modus bekommt jeder
Simulationstag einen gemeinsamen Rollenpool fuer Rezeption, Schwester und Arzt.
Jede eingestellte Person hat einen eigenen Laufzeitzustand: frei, unterwegs oder
beschaeftigt, mit Standort, Ziel und aktueller Aufgabe. Alle individuellen
Qualifikationen werden beruecksichtigt, unabhaengig von der Personal-ID.

Eine Aufgabe reserviert gleichzeitig eine passende freie Person und einen
freien Arbeitsplatz der benoetigten Rolle. Arzt und Schwester bevorzugen dabei
ihren eigenen konfigurierten Startarbeitsplatz. Ist dieser nicht verfuegbar,
waehlt der Rollenpool einen anderen freien geeigneten Raum mit einem eigenen,
reproduzierbaren Zufallsgenerator. Pro Arzt-/Schwesterraum darf nur eine Aufgabe
reserviert sein, auch wenn dort mehrere Arbeitsplaetze stehen. Das gilt bereits
waehrend des Personalweges und bis zum Aufgabenende. Mehrere Rezeptionstische im
gleichen Empfang koennen weiterhin parallel arbeiten. Ohne neue Aufgabe bleibt freies
Personal am aktuellen Standort. Ein Abbruch waehrend des Weges gibt die Person
erst nach ihrer Ankunft frei. Nach Feierabend werden keine neuen Behandlungen
begonnen; laufende Behandlungen werden abgeschlossen.

Die geometrischen Wege werden beim Laden aus dem vorhandenen Layout erzeugt;
eine manuell gepflegte Wegematrix ist dafuer nicht erforderlich. Der Kern
berechnet Personalwegezeiten aus Weglaenge und Gehgeschwindigkeit (standardmaessig
1,2 Meter/Sekunde). Godot zeichnet die Positionen des Kerns. Fuer den gleichen Seed
sind Vorschau, Tageslauf und Reset reproduzierbar. Die Rollenentscheidung benoetigt
keinen Server und keine Godot-Referenz im Kern.

Das vorhandene Prognosemodell schaetzt weiterhin mit getrennten Rollenkapazitaeten.
Es ist eine Naeherung und bildet die gemeinsame Verfuegbarkeit mehrfach
qualifizierter Personen sowie alle neuen Personalwege noch nicht exakt ab.

### Rollenvergleich nach einem abgeschlossenen Lauf

Personal und Raeume werden vor dem Start ueber Personalfenster und Baumodus
vorbereitet. Der Reiter Rollenvergleich uebernimmt genau diese Besetzung, die
Startplaetze, den Grundriss, die Wege und die gewaehlte Oeffnungsdauer. Dort werden
keine zusaetzlichen Raeume angelegt. Der Button zum Berechnen startet einen
getrennten Godot-Prozess; die abgeschlossene Live-Simulation bleibt unveraendert.

Angeboten werden die Ausgangsbesetzung sowie je ein passender Personalzugang und
Personalabgang pro Stammrolle. Zusaetzliche Aerzte und Schwestern setzen einen
bereits vorbereiteten freien geeigneten Raum voraus. Ein weiterer Tisch in einem
belegten Behandlungsraum reicht nicht. Zusaetzliche Personen besitzen nur die
Qualifikation ihrer Stammrolle. Beim Abgang wird die entfernte Personen-ID genannt;
alle vorhandenen Raeume bleiben erhalten.

Jede Variante wird mit und ohne Rollenwechsel berechnet. Auch abweichende
Start-Einsatzrollen behalten denselben physischen Startort; ohne Rollenwechsel
wird die Person nur fuer ihre Stammrolle eingesetzt. Fehlende Messwerte werden
als nicht definiert dargestellt. Bei unterschiedlichen Abschlusszahlen beziehen
sich Mittelwerte auf unterschiedliche Gruppen bedienter Patienten. Das bestehende
Prognosemodell verwendet weiterhin mindestens eine Kapazitaet je Rolle; der echte
Personalpool enthaelt hingegen ausschliesslich die verbliebenen Personen.

Die Diagramme werden in der Oberflaeche angezeigt und koennen per Screenshot
festgehalten werden. Eine eigene PNG-Exportfunktion ist nicht vorgesehen.
Bereits gespeicherte Bilder bleiben erhalten.

Die Darstellung ist in zwei Control-Klassen getrennt: RollenvergleichDiagramm
zeichnet die Differenzen reiner Wartezeiten, PersonalAuslastungsDiagramm die gestapelten
Personenanteile. Beide halten ihre Anzeigedaten in Klassenattributen und zeichnen
direkt mit Godot. Eine separate Zeichenhilfe ist nicht erforderlich.
VergleichWorker bleibt der SceneTree-Einstiegspunkt des eigenen Berechnungsprozesses,
damit statische Simulationseinstellungen des Hauptfensters unveraendert bleiben.

Im Rollenvergleich enthalten die Wartezeiten keine Patientenwege und keine Bedien-
oder Behandlungszeiten. Gemessen wird ab Eintritt in den jeweiligen Wartebereich
bis zum Bedienbeginn abzueglich der Patientenbewegung zur Station. Warten auf noch
anreisendes Personal bleibt enthalten. Stationsmittelwerte beruecksichtigen nur
bediente Besuche, einschliesslich eines zweiten Rezeptionsbesuchs. Das Diagramm
zeigt die drei Stationen Rezeption, Schwester und Arzt. Die bisherige Aufenthaltsdauer
wird in diesem Diagramm nicht mehr angezeigt.

Die zentrale Personalvorlagen-Matrix lautet:

| ID | Stammrolle | Erlaubte Rollen |
|---|---|---|
| S1 | Schwester | Schwester, Rezeption |
| S2 | Schwester | Schwester |
| S3 | Schwester | Schwester, Rezeption |
| R1 | Rezeption | Rezeption, Schwester |
| A1 | Arzt | Arzt, Schwester |
| A2 | Arzt | Arzt |

Das sind Vorlagen, keine automatisch eingestellten sechs Personen. Die Zahlenfelder
bestimmen die Besetzung. Aufgaben werden unter den aktuell ausfuehrbaren Anfragen
nach Arzt, Schwester, Rezeption sortiert, innerhalb jeder Rolle nach Anforderungsreihenfolge (FIFO).
Unter den geeigneten freien Personen wird zuerst die passende Stammrolle bevorzugt.
Ist keine Stammkraft frei, hilft anderes qualifiziertes Personal aus. Innerhalb
beider Gruppen werden weniger erlaubte Rollen bevorzugt; bei gleicher Anzahl bleibt
die FIFO-Reihenfolge der freien Personen bestehen. Es gibt keine Unterbrechung einer
bereits reservierten Aufgabe oder eines begonnenen Weges.

Beim Laden bestehender Offline-Layouts werden die alten Standard-Personal-IDs
schwester_1/2/3, rezeption_1 und arzt_1/2 in S1/2/3, R1 und A1/2 ueberfuehrt.
Bekannte Vorlagen erhalten die aktuellen Faehigkeiten aus dem Kern. Eigene IDs
bleiben bestehen. Passende Startplaetze und die Besetzung werden erhalten;
eine inzwischen unzulaessige Startrolle faellt auf die Stammrolle zurueck.
Das Laden schreibt die gespeicherte Layoutdatei nicht zurueck.

Im Personalfenster kann zuerst die Stammrolle einer neuen Person gewählt und
diese mit „Person hinzufügen“ ergänzt werden. Neue IDs folgen A3/A4, S4/S5 oder
R2/R3; bereits verwendete und für Vorlagen reservierte IDs werden übersprungen.
Neue Personen beginnen mit ihrer Stammqualifikation. Weitere Fähigkeiten lassen
sich je Person über Checkboxen wählen; die Stammqualifikation bleibt verpflichtend.
Auch vorhandene Personen sind bearbeitbar. „Entfernen“ lässt mindestens eine Person
je Stammrolle bestehen. Die Zahlenfelder bleiben als alternative Mengeneingabe erhalten.

Alle Eingaben sind zunächst ein lokaler Entwurf. „Übernehmen & neu starten“ prüft
die Startplätze und übergibt die Personenliste an den Simulationskern. Eine zusätzliche
Arztperson braucht weiterhin einen freien Arzt-Startplatz. „Standardwerte“ stellt
den Entwurf auf eine Rezeption, eine Schwester und zwei Ärzte mit Vorlagenfähigkeiten
zurück. Die Schaltfläche verändert den aktiven Lauf erst nach dem Übernehmen.
Individuell bearbeitete Fähigkeiten werden im Personenplan gekennzeichnet und bei
einem späteren Speichern des Layouts mitgespeichert; sie werden beim Laden nicht
mehr durch die zentrale Vorlage überschrieben. Die zentrale Personal-JSON bleibt unverändert.

Die Anzahl der Arzt- und Schwesternraeume sowie deren Flaechen werden vor dem
Offline-Lauf an die bestehende SimSharp-Konfiguration uebergeben. Dabei werden
die Raumkapazitäten gesetzt; die Offline-Personalbesetzung wird zusätzlich
als vollstaendige Personenliste mit den Layout-Arbeitsplaetzen an den Kern uebergeben.

## Architektur

| Bereich | Datei |
| --- | --- |
| Laden, Speichern, Validieren, Baumodus-Daten | [PraxisLayout.gd](./PraxisLayout.gd) |
| Gemeinsamer Konfigurationszugang | [KonfigurationLader.gd](./Konfiguration/KonfigurationLader.gd) |
| 3D-Aufbau | [Praxis.gd](./Raum3D/Praxis.gd), [Raum.gd](./Raum3D/Raum.gd) |
| ID- und Referenzpruefung | [RaumLayout.gd](./Raum3D/RaumLayout.gd) |
| Deklarative Moebeltypen | [Ausstattung.gd](./Raum3D/Ausstattung/Ausstattung.gd) |
| Patientenpositionen | [PatientenTimeline.gd](./Patienten/PatientenTimeline.gd) |
| Personalplanung | [PersonalVerwaltung.gd](./Personal/PersonalVerwaltung.gd) |
| SimSharp-Anbindung | [Anbindung/](./Anbindung/) |
| Automatisierte Pruefungen | [tests/](./tests/) |

Die Behandlungspositionen werden bereits ueber Arbeitsplatz-IDs aufgeloest.
Die vorhandene Weggeometrie in `RaumWege.gd` bleibt fuer Kompatibilitaet noch
bestehen und kann schrittweise durch eine vollstaendig ID-basierte Navigation
ersetzt werden.
