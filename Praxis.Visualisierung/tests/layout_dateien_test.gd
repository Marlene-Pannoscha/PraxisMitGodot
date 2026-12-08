extends SceneTree
const LAYOUT = preload("res://PraxisLayout.gd")
const DATEIEN = preload("res://Konfiguration/Praxislayout/LayoutDateien.gd")
const TEST_ORDNER := "user://layout-aufteilung-test"
var fehler := 0

class TestLayout:
	extends "res://PraxisLayout.gd"
	func konfigurationspfad() -> String:
		return "user://layout-aufteilung-test/layout.json"

func pruefe(wahr: bool, text: String) -> void:
	print(("OK: " if wahr else "FEHLER: ") + text)
	if not wahr:
		fehler += 1

func _initialize() -> void:
	var hashes := {}
	for ordner in [LAYOUT.PROJEKT_DATEI.get_base_dir(), LAYOUT.STANDARD_DATEI.get_base_dir()]:
		for name in DirAccess.get_files_at(ordner):
			var pfad: String = ordner.path_join(name)
			hashes[pfad] = FileAccess.get_sha256(pfad)
	var aktiv = LAYOUT.new()
	pruefe(aktiv.laden(LAYOUT.PROJEKT_DATEI).is_empty(), "Aktives Layout aus Teildateien geladen")
	var standard = LAYOUT.new()
	pruefe(standard.laden(LAYOUT.STANDARD_DATEI).is_empty(), "Standard aus Teildateien geladen")
	var entwurf = TestLayout.new()
	entwurf.aus_json_text(aktiv.als_json_text())
	pruefe(entwurf.speichern().is_empty(), "Standard-Speicherpfad schreibt aufgeteiltes Layout")
	var geladen = TestLayout.new()
	pruefe(geladen.laden().is_empty() and geladen.daten == aktiv.daten, "Alle Werte beim Speichern und Laden erhalten")
	entwurf.verschieben(0, entwurf.position(0) + Vector2(0.5, 0))
	entwurf.daten["raeume"][0]["name"] = "Testpraxis"
	entwurf.daten["zukunft"] = {"wert": 42}
	pruefe(entwurf.speichern().is_empty(), "Raumverschiebung und Erweiterungsfelder gespeichert")
	var ladefehler: String = geladen.laden()
	pruefe(ladefehler.is_empty(), "Bearbeitetes Layout wieder ladbar: " + ladefehler)
	for feld in entwurf.daten:
		pruefe(JSON.parse_string(JSON.stringify(geladen.daten.get(feld))) == JSON.parse_string(JSON.stringify(entwurf.daten[feld])), "Bearbeiteter Bereich erhalten: " + feld)
	var raum_datei := TEST_ORDNER.path_join("raeume.json")
	var vorher: Dictionary = geladen.daten.duplicate(true)
	DirAccess.remove_absolute(raum_datei)
	pruefe(not geladen.laden().is_empty() and geladen.daten == vorher, "Fehlende Teildatei meldet Fehler und erhaelt geladenen Stand")
	pruefe(entwurf.speichern().is_empty(), "Fehlende Datei wiederhergestellt")
	var datei := FileAccess.open(raum_datei, FileAccess.WRITE)
	datei.store_string('{"schema_version": 2}')
	datei.close()
	pruefe(not geladen.laden().is_empty() and geladen.daten == vorher, "Doppelte Felder werden ohne Modellveraenderung abgelehnt")
	pruefe(entwurf.aus_json_text(entwurf.standard_json_text()).is_empty() and entwurf.speichern().is_empty(), "Reset schreibt Standard als aktiven Teildateisatz")
	pruefe(geladen.laden().is_empty() and geladen.daten == standard.daten, "Reset nach Neustart vollstaendig und ohne alte Erweiterungen")
	for pfad in hashes:
		pruefe(FileAccess.get_sha256(pfad) == hashes[pfad], "Quelldatei unveraendert: " + pfad)
	for name in DirAccess.get_files_at(TEST_ORDNER):
		DirAccess.remove_absolute(TEST_ORDNER.path_join(name))
	DirAccess.remove_absolute(TEST_ORDNER)
	print("LAYOUT-DATEIEN: " + ("BESTANDEN" if fehler == 0 else "FEHLGESCHLAGEN"))
	quit(0 if fehler == 0 else 1)
