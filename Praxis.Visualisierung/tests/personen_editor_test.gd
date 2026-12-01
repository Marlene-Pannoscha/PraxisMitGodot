extends SceneTree
## Echte Offline-Oberfläche: Personen, Fähigkeiten und gespeicherter individueller Entwurf.
const VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
const TEST_PFAD := "user://personen-editor-test.json"
var fehler := 0

class TestLayout:
	extends "res://PraxisLayout.gd"
	func konfigurationspfad() -> String:
		return "user://personen-editor-test.json"

func pruefe(wert: bool, text: String) -> void:
	if wert:
		print("OK: ", text)
	else:
		push_error(text)
		fehler += 1

func person(personen: Array, id: String) -> Dictionary:
	for eintrag in personen:
		if eintrag.get("id", eintrag.get("personal_id", "")) == id:
			return eintrag
	return {}

func _initialize() -> void:
	call_deferred("testen")

func testen() -> void:
	# Standardgrundriss als isolierte Testdatei, unabhängig von Nutzereinstellungen.
	var layout := TestLayout.new()
	pruefe(layout.aus_json_text(layout.standard_json_text()).is_empty(), "Standardgrundriss vorbereitet")
	pruefe(layout.speichern(TEST_PFAD).is_empty(), "Isoliertes Testlayout gespeichert")
	var szene = load("res://Main.tscn").instantiate()
	szene.praxis_layout = TestLayout.new()
	root.add_child(szene)
	await process_frame
	szene.set_process(false)
	pruefe(szene.simulation_bereit, "Offline-Simulation bereit")
	szene.personal_button.pressed.emit()
	var fenster = szene.personal_fenster
	pruefe(fenster.eingaben() == {"Rezeption": 1, "Schwester": 1, "Arzt": 2} and fenster.personen_eingaben().size() == 4,
		"Standard ist genau eine Rezeption, eine Schwester und zwei Ärzte")
	var lauf_vorher: Dictionary = szene.simulation.ZustandLesen()
	fenster.neue_stammrolle.select(2)
	fenster.hinzufuegen_button.pressed.emit()
	var a3 := person(fenster.personen_eingaben(), "A3")
	pruefe(a3.get("stammrolle") == "Arzt" and a3.get("qualifikationen") == ["Arzt"], "A3 entsteht mit gewählter Stammrolle und nur dieser Qualifikation")
	pruefe(fenster.qualifikations_felder["A3"]["Arzt"].disabled and fenster.qualifikations_felder["A3"]["Arzt"].button_pressed, "Stammqualifikation ist verpflichtend")
	fenster.qualifikations_felder["A3"]["Schwester"].button_pressed = true
	pruefe(person(fenster.personen_eingaben(), "A3")["qualifikationen"] == ["Arzt", "Schwester"], "Weitere Qualifikation über Checkbox gewählt")
	pruefe(fenster.get_ok_button().disabled, "Fehlender dritter Arzt-Startplatz sperrt Übernehmen")
	fenster._person_entfernen("A3")
	fenster.neue_stammrolle.select(1)
	fenster.hinzufuegen_button.pressed.emit()
	pruefe(person(fenster.personen_eingaben(), "S4").get("stammrolle") == "Schwester", "S4 kollidiert nicht mit reservierten Vorlagen S1 bis S3")
	fenster._person_entfernen("S4")
	fenster._person_entfernen("S1")
	pruefe(not person(fenster.personen_eingaben(), "S1").is_empty(), "Letzte Person einer Stammrolle bleibt erhalten")
	fenster.neue_stammrolle.select(0)
	fenster.hinzufuegen_button.pressed.emit()
	pruefe(person(fenster.personen_eingaben(), "R2").get("qualifikationen") == ["Rezeption"], "R2 wird individuell hinzugefügt")
	fenster.qualifikations_felder["R2"]["Schwester"].button_pressed = true
	fenster.qualifikations_felder["S1"]["Rezeption"].button_pressed = false
	pruefe(person(fenster.personen_eingaben(), "S1")["qualifikationen"] == ["Schwester"], "Auch vorhandene Person individuell bearbeitbar")
	pruefe(szene.simulation.ZustandLesen() == lauf_vorher, "Entwurf verändert weder Uhr noch aktiven Lauf")
	fenster.get_cancel_button().pressed.emit()
	szene.personal_button.pressed.emit()
	pruefe(person(fenster.personen_eingaben(), "R2").is_empty() and person(fenster.personen_eingaben(), "S1")["qualifikationen"].has("Rezeption"), "Abbrechen verwirft Personen und Fähigkeitsänderungen")
	fenster.neue_stammrolle.select(0)
	fenster.hinzufuegen_button.pressed.emit()
	fenster.qualifikations_felder["R2"]["Schwester"].button_pressed = true
	fenster.qualifikations_felder["S1"]["Rezeption"].button_pressed = false
	fenster.get_ok_button().pressed.emit()
	pruefe(not fenster.visible and szene.simulation.PersonalZustaendeLesen().size() == 5, "Übernehmen startet mit genau fünf individuellen Personen")
	szene.personal_button.pressed.emit()
	pruefe(person(fenster.personen_eingaben(), "R2")["qualifikationen"] == ["Rezeption", "Schwester"] and person(fenster.personen_eingaben(), "S1")["qualifikationen"] == ["Schwester"], "Wiederöffnen erhält individuelle Fähigkeiten")
	fenster.felder["Schwester"].value = 2
	pruefe(person(fenster.personen_eingaben(), "R2")["qualifikationen"] == ["Rezeption", "Schwester"], "Zahlenänderung erhält individuelle Personen")
	fenster.get_cancel_button().pressed.emit()
	var gespeichert := TestLayout.new()
	gespeichert.aus_json_text(JSON.stringify(szene.layout_daten))
	var bauplan: Dictionary = VERWALTUNG.baumodus_planen(gespeichert.daten, gespeichert.daten, szene.personal_plan)
	gespeichert.daten["offline_personal"] = bauplan["konfiguration"]
	pruefe(gespeichert.speichern(TEST_PFAD).is_empty(), "Individuelle Besetzung im isolierten Layout gespeichert")
	szene.simulation.Fortschalten(10000)
	pruefe(szene.simulation.ZustandLesen()["abgeschlossen"], "Individuelles Personal läuft bis Tagesende")
	szene.queue_free()
	await process_frame
	var neu = load("res://Main.tscn").instantiate()
	neu.praxis_layout = TestLayout.new()
	root.add_child(neu)
	await process_frame
	neu.set_process(false)
	var geladen: Array = VERWALTUNG.personen_aus_plan(neu.personal_plan)
	pruefe(neu.simulation_bereit and person(geladen, "S1")["qualifikationen"] == ["Schwester"] and person(geladen, "R2")["qualifikationen"] == ["Rezeption", "Schwester"], "Neuladen überschreibt individuelle Fähigkeiten nicht mit Vorlagen")
	neu.personal_button.pressed.emit()
	neu.personal_fenster._standardwerte_laden(&"standard")
	pruefe(neu.personal_fenster.personen_eingaben().size() == 4 and neu.personal_fenster.eingaben() == {"Rezeption": 1, "Schwester": 1, "Arzt": 2}, "Standardwerte setzen den Entwurf auf vier Personen zurück")
	pruefe(person(neu.personal_fenster.personen_eingaben(), "S1")["qualifikationen"] == ["Schwester", "Rezeption"], "Standardwerte stellen die Vorlagenfähigkeiten wieder her")
	neu.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PFAD))
	print("PERSONEN-EDITOR: ", "BESTANDEN" if fehler == 0 else "FEHLGESCHLAGEN")
	quit(1 if fehler else 0)
