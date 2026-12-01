extends RefCounted
## Bereitet Personendaten fuer die Kernplanung vor und stellt die zugeordneten Figuren dar.
## Einsatzrollen gelten fuer einen ganzen Lauf. Keine automatischen Rollenwechsel.
## Ablauf: Personenliste erstellen -> Qualifikationen pruefen -> Arbeitsplaetze planen.
## Die Arbeitsplatzplanung delegiert an den Simulationskern.

const PLANUNG = preload("res://Anbindung/ArbeitsplatzplanungBridge.cs")
const PERSONAL = preload("res://Personal/Personal.gd")
const ROLLEN: Array[String] = ["Rezeption", "Schwester", "Arzt"]

## Alte Eintraege ohne Stamm-/Einsatzrolle bleiben lesbar.
## Ohne neue Felder gelten die erste Qualifikation als Stammrolle und diese als Einsatzrolle.
static func person_normalisieren(person: Dictionary) -> Dictionary:
	var qualifikationen = person.get("qualifikationen", [])
	var stammrolle := String(person.get("stammrolle", qualifikationen[0] if qualifikationen is Array and not qualifikationen.is_empty() else ""))
	return {"id": String(person.get("id", "")), "qualifikationen": qualifikationen,
		"stammrolle": stammrolle, "einsatzrolle": String(person.get("einsatzrolle", stammrolle)),
		"modell": String(person.get("modell", stammrolle))}

## Prueft die gesamte Personenliste vor der Planung; ein leerer Text bedeutet Erfolg.
## Eine gueltige Stammrolle allein erlaubt keinen Einsatz ohne passende Qualifikation.
static func personen_pruefen(personen: Array) -> String:
	var ids := {}
	for eintrag in personen:
		if not eintrag is Dictionary:
			return "Ungueltiger Personaleintrag."
		var person := person_normalisieren(eintrag)
		var id := String(person["id"])
		if id.is_empty() or ids.has(id):
			return "Fehlende oder doppelte Personal-ID: " + id
		ids[id] = true
		if not person["qualifikationen"] is Array or person["qualifikationen"].is_empty():
			return "Qualifikationen fehlen: " + id
		for rolle in person["qualifikationen"]:
			if rolle not in ROLLEN:
				return "Unbekannte Qualifikation: " + id + " / " + str(rolle)
		if person["stammrolle"] not in person["qualifikationen"] or person["einsatzrolle"] not in person["qualifikationen"]:
			return "Stamm- und Einsatzrolle brauchen eine passende Qualifikation: " + id
		if person["modell"] not in ROLLEN:
			return "Unbekanntes Personalmodell: " + id
	return ""

## Jede Person zaehlt genau einmal: nach Einsatzrolle fuer den Kern oder nach Stammrolle
## fuer die Zahlenfelder. Zwei Qualifikationen ergeben niemals zwei Arbeitskraefte.
static func personen_zahlen(personen: Array, feld := "einsatzrolle") -> Dictionary:
	var zahlen := {"Rezeption": 0, "Schwester": 0, "Arzt": 0}
	for person in personen:
		var rolle := String(person.get(feld, ""))
		if zahlen.has(rolle):
			zahlen[rolle] += 1
	return zahlen

static func stammzahlen_pruefen(anzahlen: Dictionary) -> String:
	if anzahlen.size() != ROLLEN.size():
		return "Bitte genau die drei Personalrollen angeben."
	for rolle in ROLLEN:
		if typeof(anzahlen.get(rolle)) != TYPE_INT or int(anzahlen[rolle]) < 1:
			return "Mindestens eine Person je Stammrolle einstellen: " + rolle
	return ""

static func startbesetzung_planen(gespeichert: Variant, zahlen: Dictionary, arbeitsplaetze: Array,
		vorlagen: Array) -> Dictionary:
	var plan := {}
	if gespeichert != null:
		if not gespeichert is Dictionary:
			return {"fehler": "Ungueltige Offline-Personalkonfiguration im Layout."}
		plan = konfiguration_planen(gespeichert, arbeitsplaetze)
		if not String(plan["fehler"]).is_empty() or plan.has("personen"):
			return plan
		zahlen = plan["anzahlen"]
	var entwurf := personen_erstellen(zahlen, vorlagen)
	if not String(entwurf["fehler"]).is_empty():
		return entwurf
	var personen: Array = entwurf["personen"]
	var zuordnungen := zuordnungen_behalten(personen, plan.get("plaetze", []))
	return personen_planen(personen, arbeitsplaetze, zuordnungen)

static func einsatzwechsel_planen(anzahlen: Dictionary, personen: Array, aktive_plaetze: Array,
		arbeitsplaetze: Array, vorlagen: Array) -> Dictionary:
	var fehler := stammzahlen_pruefen(anzahlen)
	if not fehler.is_empty():
		return {"fehler": fehler}
	if personen.is_empty():
		var entwurf := personen_erstellen(anzahlen, vorlagen, personen_aus_plan(aktive_plaetze))
		if not String(entwurf["fehler"]).is_empty():
			return entwurf
		personen = entwurf["personen"]
	else:
		fehler = personen_pruefen(personen)
		if not fehler.is_empty():
			return {"fehler": fehler}
		if personen_zahlen(personen, "stammrolle") != anzahlen:
			return {"fehler": "Personenliste passt nicht zu den eingestellten Stammrollen."}
	return personen_planen(personen, arbeitsplaetze, zuordnungen_behalten(personen, aktive_plaetze))

## Die Zahlenfelder verwalten Personen nach Stammrolle, unabhaengig vom Einsatz.
## Vorhandene IDs und Rollen bleiben erhalten. Die Anzahl bestimmt, wie viele Vorlagen
## tatsaechlich eingestellt sind; eine Vorlage allein stellt keine weitere Person ein.
static func personen_erstellen(anzahlen: Dictionary, vorlagen: Array, bisher: Array = []) -> Dictionary:
	var fehler := personen_pruefen(vorlagen)
	if fehler.is_empty():
		fehler = personen_pruefen(bisher)
	if not fehler.is_empty():
		return {"fehler": fehler, "personen": []}
	fehler = stammzahlen_pruefen(anzahlen)
	if not fehler.is_empty():
		return {"fehler": fehler, "personen": []}
	var personen: Array = []
	var ids := {}
	for rolle in ROLLEN:
		var kandidaten: Array = []
		var bekannt := {}
		# Aktive Einstellungen haben Vorrang vor den Startwerten aus personal.json.
		# So setzt eine Aenderung der Personenzahl bestehende Einsatzrollen nicht zurueck.
		for eintrag in bisher + vorlagen:
			var person := person_normalisieren(eintrag)
			if person["stammrolle"] == rolle and not bekannt.has(person["id"]):
				kandidaten.append(person)
				bekannt[person["id"]] = true
		for index in int(anzahlen[rolle]):
			var person: Dictionary
			if index < kandidaten.size():
				person = kandidaten[index].duplicate(true)
			else:
				# Zusatzpersonal entsteht erst durch die gewaehlte Anzahl im Fenster.
				# Freie IDs werden gesucht; eine feste zweite Schwester gibt es hier nicht.
				var nummer := 1
				var id := "%s_%d" % [rolle.to_snake_case(), nummer]
				while ids.has(id) or bekannt.has(id) or vorlagen.any(func(p): return String(p["id"]) == id) or bisher.any(func(p): return String(p["id"]) == id):
					nummer += 1
					id = "%s_%d" % [rolle.to_snake_case(), nummer]
				person = _person_neu(id, rolle, kandidaten)
			if ids.has(person["id"]):
				return {"fehler": "Doppelte Personal-ID: " + String(person["id"]), "personen": []}
			ids[person["id"]] = true
			personen.append(person)
	return {"fehler": "", "personen": personen}

## Wandelt besetzte Arbeitsplaetze wieder in Personen um, etwa zum Oeffnen des Fensters
## oder zum Speichern im Layout. Positionen und Kernnummern werden getrennt neu geplant.
static func personen_aus_plan(plaetze: Array) -> Array:
	var personen: Array = []
	for platz in plaetze:
		var rolle := String(platz["rolle"])
		personen.append({"id": String(platz["personal_id"]), "stammrolle": String(platz.get("stammrolle", rolle)),
			"einsatzrolle": rolle, "qualifikationen": platz.get("qualifikationen", [rolle]).duplicate(),
			"modell": String(platz.get("modell", rolle))})
	return personen

## Kern-IDs werden je Einsatzrolle neu nummeriert; die Person-ID bleibt stabil.
## Beispiel: schwester_2 arbeitet als rezeption_2; schwester_3 kann dann als zweite
## Schwester des Kerns arbeiten. Die Zuordnung verhindert falsche Patientenwege.
static func personen_planen(personen: Array, arbeitsplaetze: Array, zuordnungen: Dictionary = {}) -> Dictionary:
	var fehler := personen_pruefen(personen)
	if not fehler.is_empty():
		return {"fehler": fehler, "plaetze": []}
	var normalisiert: Array = []
	for person in personen:
		normalisiert.append(person_normalisieren(person))
	var zahlen := personen_zahlen(normalisiert)
	# Die vorhandene Offline-Schnittstelle verlangt mindestens eine Person je Einsatzrolle.
	# Die einzige Schwester darf deshalb erst nach Einstellung einer weiteren wechseln.
	for rolle in ROLLEN:
		if zahlen[rolle] < 1:
			return {"fehler": "Mindestens eine Person muss als %s eingesetzt bleiben. Bitte weiteres Personal einstellen oder die Einsatzrolle aendern." % rolle, "plaetze": []}
	var plan := _arbeitsplatzplan(normalisiert, arbeitsplaetze, zuordnungen)
	if not String(plan["fehler"]).is_empty():
		return plan
	var personen_nach_id := _nach_id(normalisiert)
	for platz in plan["plaetze"]:
		var person: Dictionary = personen_nach_id[platz["personal_id"]]
		platz["stammrolle"] = person["stammrolle"]
		platz["qualifikationen"] = person["qualifikationen"].duplicate()
		platz["modell"] = person["modell"]
	plan["anzahlen"] = zahlen
	plan["personen"] = normalisiert
	return plan

## Bei einem Rollenwechsel nur den bisherigen, nun unpassenden Arbeitsplatz freigeben.
static func zuordnungen_behalten(personen: Array, plaetze: Array) -> Dictionary:
	var bisher := {}
	for platz in plaetze:
		bisher[platz["personal_id"]] = platz
	var zuordnungen := {}
	for person in personen:
		var id: String = person["id"]
		var platz: Dictionary = bisher.get(id, {})
		if platz.get("rolle") == person["einsatzrolle"]:
			zuordnungen[id] = platz["arbeitsplatz_id"]
	return zuordnungen

## Erst den gesamten Plan pruefen, damit bei Platzmangel keine unvollstaendige Besetzung entsteht.
## Explizite Zuordnungen bleiben erhalten; weitere Personen erhalten freie passende Plaetze.
static func planen(anzahlen: Dictionary, arbeitsplaetze: Array, zuordnungen: Dictionary = {}) -> Dictionary:
	for rolle in anzahlen:
		if rolle not in ROLLEN:
			return {"fehler": "Unbekannte Personalrolle: " + str(rolle), "plaetze": []}
	var einsaetze: Array = []
	for rolle in ROLLEN:
		if not anzahlen.has(rolle) or typeof(anzahlen[rolle]) != TYPE_INT or int(anzahlen[rolle]) < 0:
			return {"fehler": "Fehlende oder ungueltige Personalzahl: " + rolle, "plaetze": []}
		if int(anzahlen[rolle]) > arbeitsplaetze.size():
			var anzahl := arbeitsplaetze.filter(func(platz): return platz.get("qualifikation", "") == rolle).size()
			return {"fehler": "%s: %d Personen aus der Simulation, aber nur %d passende Arbeitsplaetze im Godot-Layout. Bitte die Raumdateien erweitern." % [rolle, anzahlen[rolle], anzahl], "plaetze": []}
		for index in int(anzahlen[rolle]):
			einsaetze.append({"id": "%s_%d" % [rolle.to_snake_case(), index + 1], "einsatzrolle": rolle})
	return _arbeitsplatzplan(einsaetze, arbeitsplaetze, zuordnungen, false)

static func _arbeitsplatzplan(einsaetze: Array, arbeitsplaetze: Array, zuordnungen: Dictionary, mit_kern_id := true) -> Dictionary:
	var plan: Dictionary = PLANUNG.new().Plane(einsaetze, arbeitsplaetze, zuordnungen)
	if not String(plan["fehler"]).is_empty():
		return plan
	var nach_id := _nach_id(arbeitsplaetze)
	var ergebnis: Array[Dictionary] = []
	for belegung in plan["plaetze"]:
		var platz: Dictionary = nach_id[belegung["arbeitsplatz_id"]]
		var position: Array = platz["position"]
		ergebnis.append({
			"personal_id": belegung["personal_id"],
			"arbeitsplatz_id": belegung["arbeitsplatz_id"],
			"rolle": belegung["rolle"], "raum_id": String(platz.get("raum_id", "")),
			"position": Vector2(float(position[0]), float(position[1])),
			"winkel": deg_to_rad(float(platz["winkel_grad"])),
			"wegpunkte": platz.get("wegpunkte", []).duplicate(true)})
		if mit_kern_id:
			ergebnis[-1]["kern_id"] = "%s_%d" % [String(belegung["rolle"]).to_snake_case(), belegung["kern_nummer"]]
	return {"fehler": "", "plaetze": ergebnis}

static func _nach_id(eintraege: Array) -> Dictionary:
	var ergebnis := {}
	for eintrag in eintraege:
		ergebnis[String(eintrag.get("id", ""))] = eintrag
	return ergebnis

## Speichert die Verbindung der stabilen Personal-ID zum konkreten Arbeitsplatz.
static func zuordnungen_aus_plan(plaetze: Array) -> Dictionary:
	var ergebnis := {}
	for platz in plaetze:
		ergebnis[String(platz["personal_id"])] = String(platz["arbeitsplatz_id"])
	return ergebnis

static func konfiguration_planen(konfiguration: Dictionary, arbeitsplaetze: Array) -> Dictionary:
	var zuordnungen = konfiguration.get("zuordnungen")
	if not zuordnungen is Dictionary:
		return {"fehler": "Offline-Personal braucht Arbeitsplatzzuordnungen.", "plaetze": []}
	if konfiguration.has("personen"):
		if not konfiguration["personen"] is Array:
			return {"fehler": "Ungueltige gespeicherte Personenliste.", "plaetze": []}
		var plan := personen_planen(konfiguration["personen"], arbeitsplaetze, zuordnungen)
		return _pruefe_alte_summen(konfiguration, plan)

	var summen := _gespeicherte_anzahlen(konfiguration.get("anzahlen"))
	if not String(summen["fehler"]).is_empty():
		return {"fehler": summen["fehler"], "plaetze": []}
	var plan := planen(summen["anzahlen"], arbeitsplaetze, zuordnungen)
	plan["anzahlen"] = summen["anzahlen"]
	return plan

static func _pruefe_alte_summen(konfiguration: Dictionary, plan: Dictionary) -> Dictionary:
	if not konfiguration.has("anzahlen") or not String(plan["fehler"]).is_empty():
		return plan
	var summen := _gespeicherte_anzahlen(konfiguration["anzahlen"])
	if not String(summen["fehler"]).is_empty():
		return {"fehler": summen["fehler"], "plaetze": []}
	if summen["anzahlen"] != plan["anzahlen"]:
		return {"fehler": "Gespeicherte Personalzahlen passen nicht zu den Einsatzrollen.", "plaetze": []}
	return plan

## Das alte Format speichert nur Zahlen. JSON liest diese als float.
static func _gespeicherte_anzahlen(eingabe: Variant) -> Dictionary:
	if not eingabe is Dictionary:
		return {"fehler": "Offline-Personal ohne Personenliste braucht Personalzahlen."}
	var zahlen := {}
	for rolle in eingabe:
		var wert = eingabe[rolle]
		if typeof(wert) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(wert)) or float(wert) != floor(float(wert)) or float(wert) < 1 or float(wert) > 2147483647:
			return {"fehler": "Ungueltige gespeicherte Personalzahl: " + str(rolle)}
		zahlen[rolle] = int(wert)
	return {"fehler": "", "anzahlen": zahlen}

## Ein neuer Arzt-/Schwesternraum erhaelt genau eine weitere Person in diesem Raum.
## Bestehende Besetzungen bleiben erhalten. Entfernte Raeume nehmen ihre Personen mit.
## Das Ergebnis ist ein Entwurf; erst der Aufrufer speichert und startet den Kern neu.
static func baumodus_planen(bisher: Dictionary, entwurf: Dictionary, aktive_plaetze: Array, vorlagen: Array = []) -> Dictionary:
	var umbau: Dictionary = PLANUNG.new().PlaneUmbau(bisher["raeume"], entwurf["raeume"],
		bisher["arbeitsplaetze"], entwurf["arbeitsplaetze"], aktive_plaetze)
	if not String(umbau["fehler"]).is_empty():
		return umbau
	var personen: Array = []
	var zuordnungen: Dictionary = umbau["zuordnungen"]
	for platz in aktive_plaetze:
		if platz["personal_id"] in umbau["verbleibend"]:
			personen.append(personen_aus_plan([platz])[0])
	for eintrag in umbau["neu"]:
		var person := _weitere_person(eintrag["rolle"], personen, aktive_plaetze, vorlagen)
		personen.append(person)
		if not String(eintrag["arbeitsplatz_id"]).is_empty():
			zuordnungen[person["id"]] = eintrag["arbeitsplatz_id"]
	var plan := personen_planen(personen, entwurf["arbeitsplaetze"], zuordnungen)
	if String(plan["fehler"]).is_empty():
		# Nur ein Entwurf: Vorschau und Abbrechen veraendern den aktiven Lauf nicht.
		# Main.gd speichert dies erst beim Uebernehmen unter offline_personal in praxis-layout.json.
		# Beim Neustart setzt die Offline-Anbindung die Zahlen ueber die vorhandene SimSharp-Schnittstelle.
		plan["konfiguration"] = {"personen": personen_aus_plan(plan["plaetze"]),
			"zuordnungen": zuordnungen_aus_plan(plan["plaetze"])}
	return plan

## Erzeugt fuer den Bauentwurf eine freie ID ohne die Identitaet einer alten Person zu kopieren.
static func _weitere_person(rolle: String, personen: Array, alte_plaetze: Array, vorlagen: Array = []) -> Dictionary:
	var nummer := 1
	var id := "%s_%d" % [rolle.to_snake_case(), nummer]
	while personen.any(func(p): return String(p["id"]) == id) or alte_plaetze.any(func(p): return String(p["personal_id"]) == id):
		nummer += 1
		id = "%s_%d" % [rolle.to_snake_case(), nummer]
	return _person_neu(id, rolle, personen + vorlagen)

## Zusatzpersonal uebernimmt Qualifikationen und Modell der letzten Vorlage seiner
## Stammrolle. So bleiben die erste Schwester fest und ab der zweiten beide Einsaetze
## moeglich, ohne eine feste Personalanzahl im Code. Neue IDs starten in ihrer Stammrolle.
static func _person_neu(id: String, rolle: String, vorlagen: Array) -> Dictionary:
	var qualifikationen: Array = [rolle]
	var modell := rolle
	for eintrag in vorlagen:
		var vorlage := person_normalisieren(eintrag)
		if vorlage["stammrolle"] == rolle:
			qualifikationen = vorlage["qualifikationen"].duplicate()
			modell = String(vorlage["modell"])
	return {"id": id, "qualifikationen": qualifikationen, "stammrolle": rolle, "einsatzrolle": rolle, "modell": modell}

## Figuren erst nach erfolgreicher Planung erstellen. Standorte kommen ausschliesslich aus dem Layout.
static func erstellen(welt: Node3D, plaetze: Array) -> Array[Node3D]:
	var figuren: Array[Node3D] = []
	for platz in plaetze:
		var figur := Node3D.new()
		figur.set_script(PERSONAL)
		figur.personal_id = String(platz["personal_id"])
		# Dieselbe Arbeitsplatzzuordnung verwendet die Patienten-Timeline fuer die Wege zur Person.
		figur.arbeitsplatz_id = String(platz["arbeitsplatz_id"])
		figur.name = "Personal_" + figur.personal_id
		# Aufgabe und Aussehen getrennt setzen, bevor _ready() durch add_child() startet.
		figur.rolle = String(platz["rolle"])
		figur.modell = String(platz.get("modell", platz["rolle"]))
		var punkt: Vector2 = platz["position"]
		figur.position = Vector3(punkt.x, 0.06, punkt.y)
		figur.rotation.y = float(platz["winkel"])
		figur.wegpunkte = platz.get("wegpunkte", [])
		welt.add_child(figur)
		figuren.append(figur)
	return figuren
