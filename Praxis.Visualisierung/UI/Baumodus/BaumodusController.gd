extends RefCounted

const LAYOUT = preload("res://PraxisLayout.gd")
const PRUEFUNG = preload("res://Layout/LayoutPruefung.gd")
const PERSONAL = preload("res://Personal/PersonalVerwaltung.gd")

var entwurf: LAYOUT = LAYOUT.new()

func oeffnen(json_text: String, quelle := "Baumodus") -> String:
	var fehler: String = entwurf.aus_json_text(json_text, quelle)
	if fehler.is_empty():
		entwurf.baumodus_vorbereiten()
	return fehler

func geometrie_aendern(index: int, position: Vector2, groesse: Vector2, raster: bool) -> String:
	return entwurf.geometrie_setzen(index, position, groesse, raster)

func geometriefeld_aendern(index: int, feld: String, wert: float) -> String:
	var position := entwurf.position(index)
	var groesse := entwurf.groesse(index)
	match feld:
		"x": position.x = wert
		"z": position.y = wert
		"breite": groesse.x = wert
		"tiefe": groesse.y = wert
	if not groesse.is_equal_approx(entwurf.groesse(index)):
		position = entwurf.position_mit_fester_tuerkante(index, groesse)
	return geometrie_aendern(index, position, groesse, false)

func raum_umbenennen(index: int, eingabe: String) -> bool:
	var neuer_name := eingabe.strip_edges()
	if neuer_name.is_empty():
		return false
	entwurf.raeume[index]["name"] = neuer_name
	return true

func verschieben(index: int, position: Vector2) -> String:
	var bisher := entwurf.position(index)
	var delta := position - bisher
	var ziel := bisher + Vector2(entwurf.raster(delta.x), entwurf.raster(delta.y))
	return geometrie_aendern(index, ziel, entwurf.groesse(index), false)

func hinzufuegen(typ: String, form: String, position: Vector2, groesse: Vector2) -> String:
	var fehler: String = entwurf.platzierung_pruefen(position, groesse, -1, false, form)
	if fehler.is_empty():
		entwurf.hinzufuegen(typ, position, form, groesse, false)
	return fehler

func entfernen(index: int) -> void:
	entwurf.entfernen(index)

func verwerfen() -> void:
	entwurf = LAYOUT.new()

func uebernahme_vorbereiten(json_text: String, bisher: Dictionary, personal: Array,
		vorlagen: Array, offline: bool, bereit: bool) -> Dictionary:
	var kandidat = LAYOUT.new()
	var fehler: String = kandidat.aus_json_text(json_text, "Baumodus")
	if fehler.is_empty():
		fehler = "\n".join(PRUEFUNG.pruefe_entwurf(kandidat, LAYOUT.EDITIERBARE_TYPEN))
	if not fehler.is_empty() or not offline:
		return {"fehler": fehler, "entwurf": kandidat}
	if not bereit:
		return {"fehler": "Die Offline-Simulation muss vor dem Umbau gueltig geladen sein.", "entwurf": kandidat}
	var plan := PERSONAL.baumodus_planen(bisher, kandidat.daten, personal, vorlagen)
	if String(plan["fehler"]).is_empty():
		kandidat.daten["offline_personal"] = plan["konfiguration"]
	return {"fehler": plan["fehler"], "entwurf": kandidat}
