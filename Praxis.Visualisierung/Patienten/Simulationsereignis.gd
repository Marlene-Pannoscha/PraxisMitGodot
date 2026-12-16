extends RefCounted

var patient_id: int
var typ: String
var zeit: float
var bewegungsdauer_minuten: float
var arbeitsplatz_id: String
var arzt_nummer: int
var schwester_nummer: int

func _init(daten: Dictionary) -> void:
	patient_id = int(daten.get("patientId", 0))
	typ = String(daten.get("eventTyp", ""))
	zeit = float(daten.get("zeit", 0.0))
	bewegungsdauer_minuten = float(daten.get("bewegungsdauerMinuten", 0.0))
	arbeitsplatz_id = String(daten.get("arbeitsplatzId", ""))
	arzt_nummer = int(daten.get("arztId", 1))
	schwester_nummer = int(daten.get("schwesterId", 1))
