extends RefCounted
## Verwaltet die Figuren und setzt die Positionen der Timeline um.

const PATIENT = preload("res://Patienten/Patient.gd")
const TIMELINE = preload("res://Patienten/PatientenTimeline.gd")
const ABSTAND = preload("res://Patienten/PatientenAbstand.gd")

var figuren: Dictionary = {}
var abstand := ABSTAND.new()
var letzte_punkte := {}
var letzte_richtungen := {}
var letzte_minute := -INF

func konfigurieren(layout: Dictionary) -> void:
	abstand.konfigurieren(layout)
	letzte_punkte.clear()
	letzte_richtungen.clear()
	letzte_minute = -INF

func aktualisieren(timeline: TIMELINE, minute: float, delta: float, welt: Node3D, warteplaetze: Array) -> void:
	var zustaende := {}
	for id in timeline.patienten:
		var info := timeline.zustand(id, minute)
		if info.is_empty() or info.get("ausgetreten", true):
			_entfernen(id)
			continue
		# Ausschliesslich lesen: keine neuen Ereignisse, Wartezeiten oder Reservierungen.
		var vorschau := timeline.zustand(id, minute + ABSTAND.VORAUSSCHAU_SEKUNDEN / 60.0)
		var vorher := timeline.zustand(id, minute - ABSTAND.VORAUSSCHAU_SEKUNDEN / 60.0)
		var punkt: Vector2 = info["position"]
		var spielraum := 1.0
		for rand in [vorher, vorschau]:
			if not rand.is_empty() and (rand.get("richtung", Vector2.ZERO) as Vector2).length_squared() <= 0.001:
				spielraum = minf(spielraum, punkt.distance_to(rand["position"]) / ABSTAND.MAX_VERSATZ)
		info["spielraum"] = spielraum
		info["vorschau"] = vorschau.get("position", punkt)
		zustaende[id] = info
	var anzeige := abstand.positionen(zustaende, minute)
	var richtungen := {}
	for id in zustaende:
		var info: Dictionary = zustaende[id]
		var figur: Node3D = figuren.get(id)
		if figur == null:
			figur = _erzeugen(id, welt, warteplaetze)
		var punkt: Vector2 = anzeige[id]
		var richtung: Vector2 = info.get("richtung", Vector2.ZERO)
		if minute == letzte_minute and letzte_richtungen.has(id):
			richtung = letzte_richtungen[id]
		elif minute > letzte_minute and letzte_punkte.has(id) and richtung.length_squared() > 0.001:
			var anzeige_richtung: Vector2 = punkt - letzte_punkte[id]
			if anzeige_richtung.length_squared() > 0.000001:
				richtung = anzeige_richtung
		richtungen[id] = richtung
		figur.aktualisieren(Vector3(punkt.x, 0.06, punkt.y), Vector3(richtung.x, 0, richtung.y), delta, String(info["station"]))
	letzte_punkte = anzeige
	letzte_richtungen = richtungen
	letzte_minute = minute

func zuruecksetzen() -> void:
	for figur in figuren.values():
		figur.queue_free()
	figuren.clear()
	abstand.zuruecksetzen()
	letzte_punkte.clear()
	letzte_richtungen.clear()
	letzte_minute = -INF

func _entfernen(id: String) -> void:
	if not figuren.has(id):
		return
	var figur: Node3D = figuren[id]
	figur.visible = false
	figur.queue_free()
	figuren.erase(id)

func _erzeugen(id: String, welt: Node3D, warteplaetze: Array) -> Node3D:
	var figur := PATIENT.new()
	figur.warteplaetze = warteplaetze
	welt.add_child(figur)
	figuren[id] = figur
	var nummer := Label3D.new()
	nummer.text = id
	nummer.position.y = 2.1
	nummer.font_size = 40
	nummer.pixel_size = 0.014
	nummer.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nummer.no_depth_test = true
	figur.add_child(nummer)
	return figur
