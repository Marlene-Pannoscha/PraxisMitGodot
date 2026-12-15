extends RefCounted

const ARBEITSPLATZ = preload("res://Konfiguration/Arbeitsplatz.gd")

var alle: Array[ARBEITSPLATZ] = []
var _nach_id: Dictionary = {}
var _nach_rolle: Dictionary = {}

func _init(eintraege: Array) -> void:
	for eintrag in eintraege:
		var platz := ARBEITSPLATZ.new(eintrag)
		alle.append(platz)
		_nach_id[platz.id] = platz
		if not _nach_rolle.has(platz.rolle):
			_nach_rolle[platz.rolle] = []
		_nach_rolle[platz.rolle].append(platz)

func finden(id: String) -> ARBEITSPLATZ:
	return _nach_id.get(id)

func fuer_rollennummer(rolle: String, nummer: int) -> ARBEITSPLATZ:
	var passende: Array = _nach_rolle.get(rolle, [])
	if passende.is_empty() or nummer < 1:
		return null
	return passende[(nummer - 1) % passende.size()]
