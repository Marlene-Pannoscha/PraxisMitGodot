extends RefCounted
## Ordnet SimSharp-Ereignisse der Timeline und dem visuellen Layout zu.

const TIMELINE = preload("res://Patienten/PatientenTimeline.gd")

var timeline := TIMELINE.new()
var ereignisse: Array[Dictionary] = []

func zuruecksetzen() -> void:
	ereignisse.clear()
	timeline.laden(ereignisse)

func erfassen(ereignis: Dictionary, layout: Dictionary) -> void:
	var zugeordnet := mit_layoutziel(ereignis, layout)
	ereignisse.append(zugeordnet)
	timeline.ereignis_hinzufuegen(zugeordnet)

# Der vom Kern gelieferte Arbeitsplatz hat Vorrang vor den numerischen Trace-IDs.
func mit_layoutziel(ereignis: Dictionary, layout_daten: Dictionary) -> Dictionary:
	var ergebnis: Dictionary = ereignis.duplicate(true)
	if not String(ergebnis.get("arbeitsplatzId", "")).is_empty():
		for platz in layout_daten["arbeitsplaetze"]:
			if String(platz["id"]) == String(ergebnis["arbeitsplatzId"]):
				ergebnis["raumId"] = String(platz["raum_id"])
				break
		return ergebnis
	var rolle := ""
	var personal_nummer := 0
	if int(ergebnis.get("arztId", 0)) > 0:
		rolle = "Arzt"
		personal_nummer = int(ergebnis["arztId"])
	elif int(ergebnis.get("schwesterId", 0)) > 0:
		rolle = "Schwester"
		personal_nummer = int(ergebnis["schwesterId"])
	if rolle.is_empty():
		return ergebnis
	var arbeitsplatz: Dictionary = timeline.arbeitsplatz_fuer_personal(rolle, personal_nummer)
	if not arbeitsplatz.is_empty():
		ergebnis["arbeitsplatzId"] = String(arbeitsplatz["id"])
		ergebnis["raumId"] = String(arbeitsplatz["raum_id"])
	return ergebnis
