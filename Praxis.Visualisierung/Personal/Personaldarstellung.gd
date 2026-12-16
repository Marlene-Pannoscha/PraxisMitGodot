extends RefCounted

const VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
const ARBEITSPLAETZE = preload("res://Konfiguration/Arbeitsplaetze.gd")

var figuren: Array[Node3D] = []
var _nach_id: Dictionary = {}

func erstellen(welt: Node3D, plaetze: Array) -> void:
	zuruecksetzen()
	figuren.assign(VERWALTUNG.erstellen(welt, plaetze))
	for figur in figuren:
		_nach_id[figur.personal_id] = figur

func zustand_anwenden(zustand: Dictionary, arbeitsplaetze: ARBEITSPLAETZE) -> Node3D:
	var figur: Node3D = _nach_id.get(String(zustand["id"]))
	if not is_instance_valid(figur):
		return null
	var platz := arbeitsplaetze.finden(String(zustand["standortId"]))
	var winkel := deg_to_rad(platz.winkel_grad) if platz != null else 0.0
	figur.simulationszustand_anwenden(zustand, winkel)
	return figur

func zuruecksetzen() -> void:
	for figur in figuren:
		figur.visible = false
		figur.queue_free()
	figuren.clear()
	_nach_id.clear()
