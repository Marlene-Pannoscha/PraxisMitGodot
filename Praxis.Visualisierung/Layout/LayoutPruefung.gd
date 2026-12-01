extends RefCounted

static func pruefe_entwurf(modell, editierbare_typen: Array) -> PackedStringArray:
	var fehler: PackedStringArray = modell.validieren()
	_pruefe_fluranschluesse(modell, fehler)
	_pruefe_raumtypen(modell, editierbare_typen, fehler)
	return fehler

static func _pruefe_fluranschluesse(modell, fehler: PackedStringArray) -> void:
	for index in modell.raeume.size():
		var raum: Dictionary = modell.raeume[index]
		if String(raum.get("typ", "")) != "Flur" and not modell.hat_direkten_fluranschluss(index):
			fehler.append("%s braucht eine eigene Tuer direkt zum Flur." % String(raum.get("name", raum.get("id", "Raum"))))

static func _pruefe_raumtypen(modell, typen: Array, fehler: PackedStringArray) -> void:
	for typ in typen:
		if modell.anzahl(typ) < 1:
			fehler.append("Mindestens ein Raum vom Typ %s ist erforderlich." % typ)

static func pruefe_daten(daten: Dictionary, raumtypen: Array) -> PackedStringArray:
	var fehler := PackedStringArray()
	if int(daten.get("schema_version", 0)) != 2:
		fehler.append("schema_version muss 2 sein")
	for feld in ["boden", "raeume", "tueren", "waende", "stationen", "beschriftungen", "arbeitsplaetze", "warteplaetze", "ausstattung", "statusleuchten"]:
		if not daten.has(feld):
			fehler.append("Pflichtfeld fehlt: " + feld)
	if not fehler.is_empty():
		return fehler
	var ids := _pruefe_raeume(daten["raeume"], raumtypen, fehler)
	_pruefe_raumobjekte(daten, ids, fehler)
	var tuer_ids := _pruefe_tueren_und_waende(daten, ids, fehler)
	_pruefe_verweise(daten, tuer_ids, fehler)
	_pruefe_beschriftungen_und_stationen(daten, fehler)
	return fehler

static func _pruefe_raeume(raeume: Array, raumtypen: Array, fehler: PackedStringArray) -> Dictionary:
	var ids := {}
	for raum in raeume:
		var id := String(raum.get("id", ""))
		if id.is_empty() or ids.has(id):
			fehler.append("Fehlende oder doppelte Raum-ID: " + id)
		ids[id] = true
		for feld in ["tueren", "arbeitsplaetze", "warteplaetze"]:
			if not raum.has(feld):
				fehler.append("Raum " + id + ": " + feld + " fehlt")
		if String(raum.get("typ", "")) not in raumtypen:
			fehler.append("Unbekannter Raumtyp in " + id)
		if not _zahlen(raum.get("position", []), 3) or not _positive_groesse(raum.get("groesse", [])):
			fehler.append("Ungueltige Position oder Groesse in " + id)
		if raum.has("grundriss"):
			var polygon: Array = raum["grundriss"]
			if polygon.size() < 3 or polygon.any(func(p): return not _zahlen(p, 2)):
				fehler.append("Ungueltiger polygonaler Grundriss in " + id)
			else:
				var polygon_punkte := PackedVector2Array()
				for punkt in polygon:
					polygon_punkte.append(Vector2(float(punkt[0]), float(punkt[1])))
				if Geometry2D.triangulate_polygon(polygon_punkte).is_empty():
					fehler.append("Polygon kann nicht als Raumflaeche erzeugt werden: " + id)
	return ids

static func _pruefe_raumobjekte(daten: Dictionary, ids: Dictionary, fehler: PackedStringArray) -> void:
	for gruppe in ["arbeitsplaetze", "warteplaetze", "ausstattung", "statusleuchten"]:
		var gruppen_ids := {}
		for eintrag in daten[gruppe]:
			var id := String(eintrag.get("id", ""))
			if id.is_empty() or gruppen_ids.has(id):
				fehler.append("Fehlende oder doppelte ID in " + gruppe + ": " + id)
			gruppen_ids[id] = true
			if not ids.has(String(eintrag.get("raum_id", ""))):
				fehler.append("Unbekannte Raum-ID in %s: %s" % [gruppe, id])
			if not _zahlen(eintrag.get("position", []), 2):
				fehler.append("Ungueltige Position in %s: %s" % [gruppe, id])
			if gruppe == "arbeitsplaetze" and String(eintrag.get("qualifikation", "")) not in ["Arzt", "Schwester", "Rezeption"]:
				fehler.append("Ungueltige Arbeitsplatzqualifikation: " + id)
			if gruppe == "arbeitsplaetze" and eintrag.has("patienten_position") and not _zahlen(eintrag["patienten_position"], 2):
				fehler.append("Ungueltige Patientenposition am Arbeitsplatz: " + id)
			if gruppe == "ausstattung" and String(eintrag.get("typ", "")) not in ["box", "stuhl", "tisch", "liege"]:
				fehler.append("Unbekannter Ausstattungstyp: " + id)
			if gruppe == "ausstattung" and String(eintrag.get("typ", "")) == "box" and (not _zahlen(eintrag.get("groesse", []), 3) or not eintrag.has("farbe")):
				fehler.append("Box-Ausstattung braucht groesse und farbe: " + id)

static func _pruefe_tueren_und_waende(daten: Dictionary, ids: Dictionary, fehler: PackedStringArray) -> Dictionary:
	var tuer_ids := {}
	for tuer in daten["tueren"]:
		var id := String(tuer.get("id", ""))
		if id.is_empty() or tuer_ids.has(id):
			fehler.append("Fehlende oder doppelte Tuer-ID: " + id)
		tuer_ids[id] = tuer
		var verbindung: Array = tuer.get("verbindung", [])
		if verbindung.size() != 2 or not _zahlen(tuer.get("position", []), 2) or float(tuer.get("breite", 0)) <= 0:
			fehler.append("Ungueltige Tuer: " + id)
		for raum_id in verbindung:
			if raum_id != "Draussen" and not ids.has(String(raum_id)):
				fehler.append("Tuer %s verweist auf unbekannten Raum %s" % [id, raum_id])
	var wand_ids := {}
	for wand in daten["waende"]:
		var id := String(wand.get("id", ""))
		if id.is_empty() or wand_ids.has(id):
			fehler.append("Fehlende oder doppelte Wand-ID: " + id)
		wand_ids[id] = true
		if not _zahlen(wand.get("von", []), 2) or not _zahlen(wand.get("bis", []), 2):
			fehler.append("Ungueltige Wand: " + String(wand.get("id", "")))
		for tuer_id in wand.get("tueren", []):
			if not tuer_ids.has(String(tuer_id)):
				fehler.append("Wand verweist auf unbekannte Tuer: " + String(tuer_id))
	return tuer_ids

static func _pruefe_verweise(daten: Dictionary, tuer_ids: Dictionary, fehler: PackedStringArray) -> void:
	var referenzen := {"arbeitsplaetze": {}, "warteplaetze": {}, "ausstattung": {}, "statusleuchten": {}}
	for gruppe in referenzen:
		for eintrag in daten[gruppe]:
			referenzen[gruppe][String(eintrag["id"])] = eintrag
	for raum in daten["raeume"]:
		for tuer_id in raum.get("tueren", []):
			if not tuer_ids.has(String(tuer_id)) or raum["id"] not in tuer_ids[String(tuer_id)].get("verbindung", []):
				fehler.append("Ungueltiger Tuerverweis in Raum " + String(raum["id"]))
		for gruppe in referenzen:
			for objekt_id in raum.get(gruppe, []):
				if not referenzen[gruppe].has(String(objekt_id)) or String(referenzen[gruppe][String(objekt_id)].get("raum_id", "")) != String(raum["id"]):
					fehler.append("Ungueltiger %s-Verweis in Raum %s: %s" % [gruppe, raum["id"], objekt_id])

static func _pruefe_beschriftungen_und_stationen(daten: Dictionary, fehler: PackedStringArray) -> void:
	for id in daten["stationen"]:
		if not _zahlen(daten["stationen"][id], 2):
			fehler.append("Ungueltige Stationsposition: " + String(id))
	for beschriftung in daten["beschriftungen"]:
		if not beschriftung.has("text") or not _zahlen(beschriftung.get("position", []), 3):
			fehler.append("Ungueltige Beschriftung: " + String(beschriftung.get("id", "")))

static func _zahlen(werte, minimum: int) -> bool:
	if not werte is Array or werte.size() < minimum:
		return false
	for index in minimum:
		if typeof(werte[index]) not in [TYPE_INT, TYPE_FLOAT]:
			return false
	return true

static func _positive_groesse(werte) -> bool:
	return _zahlen(werte, 3) and float(werte[0]) > 0 and float(werte[1]) > 0 and float(werte[2]) > 0
