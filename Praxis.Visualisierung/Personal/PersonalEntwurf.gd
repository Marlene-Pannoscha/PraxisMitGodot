extends RefCounted

const VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")

var personen: Array = []
var standardwerte: Dictionary = {}
var arbeitsplaetze: Array = []
var _vorlagen: Array = []
var _fehler := ""

func vorbereiten(standard: Dictionary, plaetze: Array, aktiv: Array, vorlagen: Array) -> void:
	standardwerte = standard.duplicate()
	arbeitsplaetze = plaetze
	_vorlagen = vorlagen.duplicate(true)
	personen = aktiv.duplicate(true)
	_fehler = ""

func personen_aktualisieren(stammzahlen: Dictionary) -> void:
	var ergebnis := VERWALTUNG.personen_erstellen(stammzahlen, _vorlagen, personen)
	_fehler = String(ergebnis["fehler"])
	if _fehler.is_empty():
		personen = ergebnis["personen"]

func standard_laden() -> void:
	personen.clear()
	personen_aktualisieren(standardwerte)

func einsatz_waehlen(person_index: int, rolle: String) -> void:
	personen[person_index]["einsatzrolle"] = rolle

func pruefen() -> String:
	if not _fehler.is_empty():
		return _fehler
	return String(VERWALTUNG.personen_planen(personen, arbeitsplaetze)["fehler"])

func einsatz_moeglich(person_index: int, rolle: String) -> bool:
	var person: Dictionary = personen[person_index]
	if person["einsatzrolle"] == rolle:
		return true
	# Nur die geaenderte Person kopieren. Der Planer liest die anderen Eintraege.
	var kandidat := personen.duplicate()
	kandidat[person_index] = person.duplicate()
	kandidat[person_index]["einsatzrolle"] = rolle
	return String(VERWALTUNG.personen_planen(kandidat, arbeitsplaetze)["fehler"]).is_empty()
