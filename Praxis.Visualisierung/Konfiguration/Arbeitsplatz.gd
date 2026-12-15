extends RefCounted

const KONFIGURATION = preload("res://Konfiguration/KonfigurationLader.gd")

var id: String
var rolle: String
var raum_id: String
var position: Vector2
var patienten_position: Vector2
var winkel_grad: float
var daten: Dictionary

func _init(eintrag: Dictionary) -> void:
	daten = eintrag
	id = String(eintrag["id"])
	rolle = String(eintrag.get("qualifikation", ""))
	raum_id = String(eintrag.get("raum_id", ""))
	position = KONFIGURATION.punkt2(eintrag["position"])
	patienten_position = KONFIGURATION.punkt2(eintrag.get("patienten_position", eintrag["position"]))
	winkel_grad = float(eintrag.get("winkel_grad", 0.0))
