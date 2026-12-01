@tool
extends RefCounted
## Ordnet die vorhandenen Raumdaten nach IDs. Keine Wegplanung oder Raumverwaltung.

var daten: Dictionary
var raeume: Dictionary = {}
var tueren: Dictionary = {}
var arbeitsplaetze: Dictionary = {}
var warteplaetze: Dictionary = {}
var ausstattung: Dictionary = {}
var statusleuchten: Dictionary = {}

func _init(eingabe: Dictionary) -> void:
	daten = eingabe
	for raum in daten.get("raeume", []):
		raeume[raum["id"]] = raum
	for tuer in daten.get("tueren", []):
		tueren[tuer["id"]] = tuer
	for platz in daten.get("arbeitsplaetze", []):
		arbeitsplaetze[platz["id"]] = platz
	for platz in daten.get("warteplaetze", []):
		warteplaetze[platz["id"]] = platz
	for objekt in daten.get("ausstattung", []):
		ausstattung[objekt["id"]] = objekt
	for leuchte in daten.get("statusleuchten", []):
		statusleuchten[leuchte["id"]] = leuchte

static func punkt(werte: Array) -> Vector2:
	return Vector2(float(werte[0]), float(werte[1]))
