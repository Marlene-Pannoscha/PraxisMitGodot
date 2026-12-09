extends SceneTree
const ABSTAND = preload("res://Patienten/PatientenAbstand.gd")
const DARSTELLUNG = preload("res://Patienten/Patientendarstellung.gd")
const TIMELINE = preload("res://Patienten/PatientenTimeline.gd")
var fehler := 0

func pruefe(wahr: bool, text: String) -> void:
	print(("OK: " if wahr else "FEHLER: ") + text)
	if not wahr:
		fehler += 1

func zustand(punkt: Vector2, richtung: Vector2) -> Dictionary:
	return {"position": punkt, "richtung": richtung, "vorschau": punkt + richtung.normalized() * 0.8, "spielraum": 1.0}

func offenes_layout() -> Dictionary:
	return {"raeume": [{"id": "Flur", "typ": "Flur", "position": [0, 0, 0], "groesse": [12, 0.04, 8]}], "tueren": [], "waende": [], "arbeitsplaetze": [], "warteplaetze": []}

func _initialize() -> void:
	call_deferred("testen")

func testen() -> void:
	var abstand = ABSTAND.new()
	abstand.konfigurieren(offenes_layout())
	var infos := {"1": zustand(Vector2(-0.1, 0), Vector2.RIGHT), "2": zustand(Vector2(0.1, 0), Vector2.LEFT)}
	var original: Dictionary = infos.duplicate(true)
	var punkte: Dictionary = abstand.positionen(infos, 0.0)
	pruefe(punkte["1"].distance_to(punkte["2"]) >= 0.65, "Gegenverkehr: Figuren halten im freien Flur Abstand")
	pruefe(infos == original, "Ausweichberechnung veraendert keine Timeline-Eingaben")
	pruefe(abstand.positionen(infos, 0.0) == punkte, "Pause: wiederholter Aufruf verschiebt keine Figur")
	abstand.zuruecksetzen()
	infos = {"1": zustand(Vector2.ZERO, Vector2.RIGHT), "2": zustand(Vector2.ZERO, Vector2.RIGHT)}
	punkte = abstand.positionen(infos, 0.0)
	pruefe(punkte["1"].distance_to(punkte["2"]) >= 0.65, "Gleichrichtung: deckungsgleiche Figuren werden seitlich getrennt")
	abstand.zuruecksetzen()
	infos = {"1": zustand(Vector2.ZERO, Vector2.RIGHT), "2": zustand(Vector2.ZERO, Vector2.DOWN)}
	punkte = abstand.positionen(infos, 0.0)
	pruefe(punkte["1"].distance_to(punkte["2"]) >= 0.65, "Kreuzende Wege: seitliches Ausweichen im freien Raum")
	abstand.zuruecksetzen()
	infos = {"1": zustand(Vector2.ZERO, Vector2.RIGHT), "2": zustand(Vector2.ZERO, Vector2.ZERO)}
	punkte = abstand.positionen(infos, 0.0)
	pruefe(punkte["2"] == Vector2.ZERO and punkte["1"].length() >= 0.6, "Wartender Patient bleibt fest, bewegter Patient weicht aus")
	var eng := offenes_layout()
	eng["raeume"][0]["groesse"] = [12, 0.04, 0.6]
	eng["waende"] = [{"von": [-6, -0.3], "bis": [6, -0.3]}, {"von": [-6, 0.3], "bis": [6, 0.3]}]
	abstand.konfigurieren(eng)
	punkte = abstand.positionen(infos, 0.0)
	pruefe(absf(punkte["1"].y) <= 0.3 - ABSTAND.KOERPERRADIUS, "Engstelle: Wandabstand hat Vorrang vor Patiententrennung")
	var mit_tuer := offenes_layout()
	mit_tuer["waende"] = [{"von": [-3, 0], "bis": [3, 0]}]
	mit_tuer["tueren"] = [{"position": [0, 0], "breite": 1.5}]
	abstand.konfigurieren(mit_tuer)
	pruefe(abstand._frei(Vector2(0, -0.3), Vector2(0, 0.3)), "Seitenschritt durch echte Tueroeffnung erlaubt")
	pruefe(not abstand._frei(Vector2(2, -0.3), Vector2(2, 0.3)), "Seitenschritt durch geschlossene Wand abgelehnt")
	pruefe(not abstand._frei(Vector2(0.7, -0.3), Vector2(0.7, 0.3)), "Koerperradius am Tuerrahmen beruecksichtigt")
	var l_form := offenes_layout()
	l_form["raeume"][0]["grundriss"] = [[-2, -2], [2, -2], [2, 0], [0, 0], [0, 2], [-2, 2]]
	abstand.konfigurieren(l_form)
	pruefe(not abstand._frei(Vector2(-0.1, 0.5), Vector2(0.5, -0.1)), "L-Form: keine Abkuerzung durch die ausgesparte Ecke")
	# Echte Timeline und echte Figuren: zwei Patienten treffen sich auf demselben Weg.
	var timeline = TIMELINE.new()
	timeline.konfigurieren(offenes_layout())
	timeline.patienten = {
		"1": [eintrag(0.0, Vector2(-2, 0), true), eintrag(0.1, Vector2(2, 0), false)],
		"2": [eintrag(0.0, Vector2(2, 0), true), eintrag(0.1, Vector2(-2, 0), false)]}
	var timeline_vorher: Dictionary = timeline.patienten.duplicate(true)
	var darstellung = DARSTELLUNG.new()
	darstellung.konfigurieren(offenes_layout())
	var welt := Node3D.new()
	root.add_child(welt)
	var minimum := INF
	var pause_stabil := true
	for schritt in range(121):
		var minute := float(schritt) / 1200.0
		darstellung.aktualisieren(timeline, minute, 0.05, welt, [])
		var a: Vector3 = darstellung.figuren["1"].position
		var b: Vector3 = darstellung.figuren["2"].position
		minimum = minf(minimum, a.distance_to(b))
		if schritt == 55:
			var blick: Vector3 = darstellung.figuren["1"].rotation
			darstellung.aktualisieren(timeline, minute, 0, welt, [])
			pause_stabil = darstellung.figuren["1"].position == a and darstellung.figuren["1"].rotation == blick
	pruefe(minimum >= 0.6, "Durchgehende Begegnung: kleinster Figurenabstand %.3f m" % minimum)
	pruefe(pause_stabil, "Pause waehrend des Ausweichens haelt Position und Blickrichtung fest")
	pruefe(darstellung.figuren["1"].position.is_equal_approx(Vector3(2, 0.06, 0)) and darstellung.figuren["2"].position.is_equal_approx(Vector3(-2, 0.06, 0)), "Beide Figuren erreichen ihr exaktes Ziel zur vorgegebenen Ankunftszeit")
	pruefe(timeline.patienten == timeline_vorher, "Ereignisse und Ankunftszeiten bleiben unveraendert")
	var endpunkt: Vector3 = darstellung.figuren["1"].position
	darstellung.aktualisieren(timeline, 0.1, 0, welt, [])
	pruefe(darstellung.figuren["1"].position == endpunkt, "Angehaltene Darstellung bleibt stabil")
	darstellung.zuruecksetzen()
	pruefe(darstellung.figuren.is_empty() and darstellung.abstand.versatz.is_empty(), "Reset entfernt Figuren und Ausweichzustand")
	welt.queue_free()
	await process_frame
	print("PATIENTEN-ABSTAND: " + ("BESTANDEN" if fehler == 0 else "FEHLGESCHLAGEN"))
	quit(0 if fehler == 0 else 1)

func eintrag(zeit: float, punkt: Vector2, bewegt: bool) -> Dictionary:
	return {"zeit": zeit, "punkt": punkt, "bewegung": bewegt, "station": "Flur", "typ": "Test", "ausgetreten": false}
