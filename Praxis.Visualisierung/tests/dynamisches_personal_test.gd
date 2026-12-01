extends SceneTree
## Vollstaendige Offline-Anbindung ohne Server und ohne Schreiben einer Nutzerkonfiguration.

const VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
var fehler := 0

func pruefe(bedingung: bool, text: String) -> void:
	if bedingung:
		print("OK: ", text)
	else:
		push_error(text)
		fehler += 1

func _initialize() -> void:
	call_deferred("testen")

func testen() -> void:
	var szene = load("res://Main.tscn").instantiate()
	root.add_child(szene)
	await process_frame
	szene.set_process(false)
	pruefe(szene.simulation_bereit, "Offline-Simulation mit gemeinsamem Tagespool geladen")
	if not szene.simulation_bereit:
		szene.queue_free()
		quit(1)
		return
	pruefe(szene.simulation.PersonalZustaendeLesen().size() == szene.personal_plan.size(), "Nur eingestellte Personen haben Laufzeitzustaende")
	var zahlen := {"Rezeption": 1, "Schwester": 2, "Arzt": 2}
	var personen: Array = VERWALTUNG.personen_erstellen(zahlen, szene.personal_vorlagen)["personen"]
	for person in personen:
		if person["id"] == "S1":
			person["id"] = "flex_team_test"
	pruefe(szene._personal_uebernehmen(zahlen, personen).is_empty(), "Beliebige stabile ID mit mehreren Qualifikationen wird uebernommen")
	pruefe(szene.simulation.PersonalZustaendeLesen().size() == 5, "Neue Besetzung erzeugt genau fuenf Personen")
	var bewegt := false
	for schritt in 500:
		szene.simulation.Fortschalten(0.02)
		for zustand in szene.simulation.PersonalZustaendeLesen():
			if zustand["zustand"] != "Unterwegs":
				continue
			bewegt = true
			for figur in szene.personal_figuren:
				if figur.personal_id == zustand["id"]:
					var punkt: Vector2 = zustand["position"]
					pruefe(Vector2(figur.position.x, figur.position.z).distance_to(punkt) < 0.001, "Die Figur steht an der vom Kern berechneten Wegposition")
			break
		if bewegt:
			break
	pruefe(bewegt, "Personalwege werden waehrend des echten Patientenablaufs sichtbar")
	szene.simulation.Pausieren()
	var pause: Array = szene.simulation.PersonalZustaendeLesen()
	szene.simulation.Fortschalten(10)
	pruefe(szene.simulation.PersonalZustaendeLesen() == pause, "Pause haelt Personalzustand und Wegposition an")
	szene.simulation.Starten()
	szene.simulation.Fortschalten(10000)
	var erster_lauf: Array = szene.ereignisse.duplicate(true)
	var flexibel_rollen := {}
	var ziele_ok := true
	for ev in erster_lauf:
		if ev.get("personalId", "") == "flex_team_test":
			flexibel_rollen[ev["personalRolle"]] = true
		if String(ev.get("personalId", "")).is_empty():
			continue
		var platz_id := String(ev.get("arbeitsplatzId", ""))
		ziele_ok = ziele_ok and szene.timeline.arbeitsplaetze.has(platz_id) and not String(ev.get("raumId", "")).is_empty()
	pruefe(ziele_ok, "Patientenereignisse verwenden die Arbeitsplatz- und Raumziele des Kerns")
	pruefe(flexibel_rollen.has("Schwester") and flexibel_rollen.has("Rezeption"), "Dieselbe frei benannte Person arbeitet im Tageslauf in beiden erlaubten Rollen")
	var frei := true
	for zustand in szene.simulation.PersonalZustaendeLesen():
		frei = frei and zustand["zustand"] == "Frei"
	pruefe(frei and szene.simulation.ZustandLesen()["abgeschlossen"], "Der Tag endet ohne offene Personalaufgaben")
	szene._reset_simulation()
	szene.simulation.Starten()
	szene.simulation.Fortschalten(10000)
	pruefe(szene.ereignisse == erster_lauf, "Reset reproduziert Ereignisse und zufaellige Arbeitsplatzwahl mit gleichem Seed")
	szene.queue_free()
	await process_frame
	print("DYNAMISCHES-PERSONAL-GODOT: ", "BESTANDEN" if fehler == 0 else "FEHLGESCHLAGEN")
	quit(1 if fehler > 0 else 0)
