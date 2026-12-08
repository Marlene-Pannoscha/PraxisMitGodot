# Deklaratives Praxislayout

Das Layout ist fachlich in kleine JSON-Dateien aufgeteilt. Godot fuehrt sie zu
einem gemeinsamen Layoutmodell zusammen und validiert alle Verknuepfungen.
Alle Werte der beiden bisherigen grossen Layoutdateien wurden beibehalten.

- [Aktiv/layout.json](./Aktiv/layout.json): Einstieg fuer die eingerichtete Praxis.
- [Standard/layout.json](./Standard/layout.json): Einstieg fuer die Reset-Vorlage.

Die Einstiegsdatei enthaelt nur `layout_dateien`, eine Liste von Dateinamen im
selben Ordner. Jedes Datenfeld darf insgesamt nur einmal vorkommen. Fehlende
Dateien, ungueltiges JSON und doppelte Felder werden als Ladefehler gemeldet.

## Welche Datei bearbeite ich?

| Datei im aktiven Layout | Inhalt und praktischer Anlass |
| --- | --- |
| [grundlagen.json](./Aktiv/grundlagen.json) | Schema, Raster, Boden und Wandmasse |
| [raeume.json](./Aktiv/raeume.json) | Raumbezeichnungen, Typen, Positionen, Groessen und Verweise |
| [tueren.json](./Aktiv/tueren.json) | Zugaenge, Breiten und Raumverbindungen |
| [waende.json](./Aktiv/waende.json) | Wandsegmente und Tueroeffnungen |
| [arbeitsplaetze.json](./Aktiv/arbeitsplaetze.json) | Qualifikationen, Personal- und Patientenpositionen, Wege |
| [warteplaetze.json](./Aktiv/warteplaetze.json) | Sitzpositionen wartender Patienten |
| [ausstattung.json](./Aktiv/ausstattung.json) | Tische, Stuehle, Liegen und Box-Moebel |
| [beschriftungen.json](./Aktiv/beschriftungen.json) | Frei platzierbare 3D-Texte |
| [statusleuchten.json](./Aktiv/statusleuchten.json) | Leuchten und ihre Zuordnungen |
| [stationen.json](./Aktiv/stationen.json) | Stationspositionen fuer Patientenwege |
| [offline-personal.json](./Aktiv/offline-personal.json) | Personen, Einsatzrollen und Arbeitsplatzzuordnungen |

Die entsprechenden Dateien stehen auch unter Standard. Die Standardvorlage
hatte kein Offline-Personal; dort wurde deshalb keine solche Datei hinzugefuegt.
Schluessel innerhalb der Teildateien bleiben unveraendert, etwa `{"raeume": [...]}`.

## Schema 2

- `boden`, `wandhoehe`, `wandstaerke`: globale 3D-Eigenschaften
- `raeume`: ID, Typ, Position, Groesse, Farbe und Verweise auf Rauminhalte
- `tueren`: verbundene Raum-IDs, Position und Breite
- `waende`: Anfang, Ende und Tuer-Oeffnungen
- `arbeitsplaetze`: Qualifikation, Personalposition und optionale Patientenposition
- `warteplaetze`: Sitzpositionen fuer Patienten
- `ausstattung`: `box`, `stuhl`, `tisch` oder `liege`
- `statusleuchten`: Raum-, Stations- und Arbeitsplatzbezug
- `stationen`: stabile IDs fuer die schrittweise Umstellung der Patientenwege
- `beschriftungen`: frei platzierbare 3D-Texte

Grundrisspositionen verwenden `[x, z]`, 3D-Positionen `[x, y, z]` und
Raumgroessen `[breite, bodendicke, tiefe]`. Alle Werte sind Meter.

## Praktisch in Godot bearbeiten

1. Projekt starten und den Baumodus oeffnen.
2. Raum umbenennen, verschieben, vergroessern, hinzufuegen oder entfernen.
   Zugehoerige Waende, Tueren, Moebel und Plaetze werden wie bisher mitbearbeitet.
3. Vorschau pruefen. **Uebernehmen & neu aufbauen** speichert den vollstaendigen
   Entwurf in die Teildateien unter Aktiv. JSON-Formatierung kann sich dabei aendern.
4. **Abbrechen** verwirft den Entwurf ohne Speichern.
5. **Layout zuruecksetzen** liest Standard und speichert nach der bestehenden
   Sicherheitsabfrage dessen Inhalt unter Aktiv. Standard bleibt unveraendert.

Manuelle Aenderungen bei beendeter Simulation vornehmen und danach neu starten.
Nicht gleichzeitig manuell editieren und im Baumodus speichern: Godot speichert
den gesamten geladenen Entwurf. Raumpositionen besser im Baumodus aendern,
damit verknuepfte Positionen mitwandern. Es gibt keine versteckte aktive Kopie.

Beim Speichern werden zuerst alle temporaeren Dateien geschrieben und dann die
Zieldateien ersetzt, zuletzt die Einstiegsdatei. Bei einem Fehler beim Ersetzen
wird versucht, bereits ersetzte Dateien zurueckzusetzen. Das schuetzt nicht vor
Stromausfall waehrend des Ersetzens; den gesamten Aktiv-Ordner regelmaessig sichern.

## Empfehlungen fuer eine echte Praxis

Die fachliche Aufteilung erleichtert die Sichtung durch verschiedene Beteiligte.
Stabile Raum-, Personen- und Arbeitsplatz-IDs erhalten die Verknuepfungen;
Anzeigenamen duerfen sich aendern. Bei manuellen Aenderungen muessen `raum_id`
und die ID-Listen im Raum zusammenpassen. Fuer mehrere Praxen jeweils einen
vollstaendigen Satz verwalten und freigegebene Staende versionieren oder sichern.
Die Anwendung waehlt derzeit genau Aktiv; eine Mehrpraxis-Auswahl ist nicht
implementiert. Eine Datei pro Raum lohnt sich erst bei deutlich groesseren
Grundrissen, da Tueren und Wege mehrere Raeume verbinden. Patientenakten
gehoeren nicht in diese Layoutkonfiguration.

Ein Arbeitsplatz beschreibt einen moeglichen Platz und seine benoetigte
Qualifikation. Im Offline-Baumodus bekommt jeder neue Arzt-/Schwesternraum
beim Uebernehmen eine zusaetzliche Person direkt in diesem Raum. Die aktive
Besetzung steht unter `offline_personal.personen`. Dort ist die Einsatzrolle
je Person gespeichert. `offline_personal.zuordnungen` verknuepft stabile
Personen-IDs mit Arbeitsplatz-IDs. Die Einsatzanzahlen werden beim Laden aus
den Personen ermittelt. Alte Layouts mit `offline_personal.anzahlen` bleiben
lesbar. Enthaelt ein alter Stand beide Angaben, muessen sie zusammenpassen.
Vergroessern allein erhoeht die Personalzahl nicht. Eine separate `besetzung.json`
ist offline nicht noetig und wurde entfernt; sie kann fuer den spaeteren
Server-Modus wieder angelegt werden.

Die im Offline-Startdialog gewaehlte Oeffnungsdauer ist eine Laufzeiteinstellung
und wird nicht im Layout gespeichert.

## Exportierte Anwendung und Einzeldateien

Im Projekt wird [Aktiv/layout.json](./Aktiv/layout.json) geladen. Beim Export den
gesamten Ordner `Konfiguration/Praxislayout/Aktiv` neben die EXE kopieren,
einschliesslich aller gelisteten Teildateien. Diese externen Dateien werden vom
Baumodus gespeichert. Standard muss mit seinen JSON-Dateien als Projektressource
in den Export aufgenommen werden (Exportfilter `*.json`).

[PraxisLayout.gd](../../PraxisLayout.gd) bietet weiterhin das vollstaendige JSON
fuer Baumodus und Vorschau im Speicher an. Explizites Laden vollstaendiger alter
Einzeldateien und Speichern an einen eigenen Einzeldateipfad (z. B.
`user://entwurf.json`) bleibt moeglich. Ein Speicherziel mit Dateiname `layout.json`
verwendet das aufgeteilte Format. Alte Dateien im Projektstamm werden nicht mehr
automatisch geladen.
