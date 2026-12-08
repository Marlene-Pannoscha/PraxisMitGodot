extends RefCounted
## Dateiformat und Aufteilung; das Laufzeitmodell bleibt ein einziges Dictionary.

const BEREICHE := {
	"grundlagen.json": ["schema_version", "raster", "boden", "wandhoehe", "wandstaerke"],
	"raeume.json": ["raeume"],
	"tueren.json": ["tueren"],
	"waende.json": ["waende"],
	"arbeitsplaetze.json": ["arbeitsplaetze"],
	"warteplaetze.json": ["warteplaetze"],
	"ausstattung.json": ["ausstattung"],
	"beschriftungen.json": ["beschriftungen"],
	"statusleuchten.json": ["statusleuchten"],
	"stationen.json": ["stationen"],
	"offline-personal.json": ["offline_personal"]
}

static func lesen(pfad: String) -> Dictionary:
	var dokument := _json_lesen(pfad)
	if not dokument["fehler"].is_empty():
		return dokument
	var daten: Dictionary = dokument["daten"]
	if not daten.has("layout_dateien"):
		return dokument # Einzeldateien bleiben fuer Import und bestehende Tests lesbar.
	if daten.size() != 1 or not daten["layout_dateien"] is Array or daten["layout_dateien"].is_empty():
		return {"fehler": "Ungueltige Layout-Dateiliste: " + pfad}
	var gesamt := {}
	var gelesen := {}
	for name in daten["layout_dateien"]:
		if not name is String or name.is_empty() or name.get_file() != name or not name.ends_with(".json") or gelesen.has(name):
			return {"fehler": "Ungueltiger oder doppelter Teildateiname in " + pfad}
		gelesen[name] = true
		var teil := _json_lesen(pfad.get_base_dir().path_join(name))
		if not teil["fehler"].is_empty():
			return teil
		for feld in teil["daten"]:
			if feld == "layout_dateien" or gesamt.has(feld):
				return {"fehler": "Doppeltes oder reserviertes Layoutfeld %s in %s" % [feld, name]}
			gesamt[feld] = teil["daten"][feld]
	return {"fehler": "", "daten": gesamt}

static func _json_lesen(pfad: String) -> Dictionary:
	if not FileAccess.file_exists(pfad):
		return {"fehler": "Praxislayout-Datei fehlt: " + pfad}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(pfad)) != OK or not json.data is Dictionary:
		return {"fehler": "Ungueltiges JSON: %s, Zeile %d (%s)" % [pfad, json.get_error_line(), json.get_error_message()]}
	return {"fehler": "", "daten": json.data}

static func speichern(pfad: String, daten: Dictionary) -> String:
	var ordner := pfad.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(ordner) != OK:
		return "Layoutordner kann nicht erstellt werden: " + ordner
	var dokumente := {}
	var zugeordnet := {}
	var dateien: Array = []
	for name in BEREICHE:
		var teil := {}
		for feld in BEREICHE[name]:
			if daten.has(feld):
				teil[feld] = daten[feld]
				zugeordnet[feld] = true
		if not teil.is_empty():
			dateien.append(name)
			dokumente[ordner.path_join(name)] = JSON.stringify(teil, "  ") + "\n"
	# Auch zukuenftige, noch unbekannte Felder beim Speichern erhalten.
	var zusaetzlich := {}
	for feld in daten:
		if not zugeordnet.has(feld):
			zusaetzlich[feld] = daten[feld]
	if not zusaetzlich.is_empty():
		dateien.append("erweiterungen.json")
		dokumente[ordner.path_join("erweiterungen.json")] = JSON.stringify(zusaetzlich, "  ") + "\n"
	dokumente[pfad] = JSON.stringify({"layout_dateien": dateien}, "  ") + "\n"
	# Erst alle Dateien vorbereiten; bei Schreibfehlern bleibt der alte Stand erhalten.
	var vorher := {}
	var vorbereitet: Array[String] = []
	for ziel in dokumente:
		vorher[ziel] = FileAccess.get_file_as_string(ziel) if FileAccess.file_exists(ziel) else null
		var datei := FileAccess.open(ziel + ".tmp", FileAccess.WRITE)
		if datei == null:
			_temp_entfernen(vorbereitet)
			return "Layout-Teildatei kann nicht vorbereitet werden: " + ziel
		vorbereitet.append(ziel)
		datei.store_string(dokumente[ziel])
		datei.flush()
		var status := datei.get_error()
		datei.close()
		if status != OK:
			_temp_entfernen(vorbereitet)
			return "Fehler beim Schreiben der Layout-Teildatei: " + ziel
	var ersetzt: Array[String] = []
	for ziel in dokumente:
		if DirAccess.rename_absolute(ziel + ".tmp", ziel) != OK:
			var ruecknahme_fehler := ""
			for alt in ersetzt:
				if vorher[alt] == null:
					if DirAccess.remove_absolute(alt) != OK:
						ruecknahme_fehler += "\nRuecknahme fehlgeschlagen: " + alt
				else:
					var datei := FileAccess.open(alt, FileAccess.WRITE)
					if datei == null:
						ruecknahme_fehler += "\nRuecknahme fehlgeschlagen: " + alt
					else:
						datei.store_string(vorher[alt])
						datei.close()
			_temp_entfernen(vorbereitet)
			return "Layout-Teildatei kann nicht ersetzt werden: " + ziel + ruecknahme_fehler
		ersetzt.append(ziel)
	return ""

static func _temp_entfernen(ziele: Array[String]) -> void:
	for ziel in ziele:
		if FileAccess.file_exists(ziel + ".tmp"):
			DirAccess.remove_absolute(ziel + ".tmp")
