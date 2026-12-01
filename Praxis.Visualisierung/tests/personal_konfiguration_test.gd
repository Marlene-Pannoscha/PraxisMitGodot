extends SceneTree
## Integration: Godot liest Personal aus dem ausgelieferten Simulationskern.

const KONFIGURATION = preload("res://Konfiguration/KonfigurationLader.gd")
const VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
var fehler := 0

func pruefe(bedingung: bool, text: String) -> void:
	if bedingung:
		print("OK: ", text)
	else:
		push_error(text)
		fehler += 1

func _initialize() -> void:
	pruefe(not FileAccess.file_exists("res://Konfiguration/personal.json"), "Keine zweite Personal-JSON im Godot-Projekt")
	var konfiguration: Dictionary = KONFIGURATION.lesen("personal.json")
	var personen: Array = konfiguration.get("personal", [])
	pruefe(not personen.is_empty(), "Personal wird ueber die C#-Bridge aus SimSharp geladen")
	pruefe(VERWALTUNG.personen_pruefen(personen).is_empty(), "Kerndaten bleiben mit der Godot-Personalanzeige kompatibel")
	var matrix := {"S1": ["Schwester", "Rezeption"], "S2": ["Schwester"],
		"S3": ["Schwester", "Rezeption"], "R1": ["Rezeption", "Schwester"],
		"A1": ["Arzt", "Schwester"], "A2": ["Arzt"]}
	pruefe(personen.size() == matrix.size(), "Genau sechs Vorlagen erreichen Godot")
	for person in personen:
		pruefe(matrix.has(person["id"]) and matrix[person["id"]] == person["qualifikationen"], "Matrix für " + String(person["id"]))
	var erweitert: Dictionary = VERWALTUNG.personen_erstellen({"Rezeption": 1, "Schwester": 4, "Arzt": 2}, personen)
	var extra_ids: Array = erweitert["personen"].map(func(p): return p["id"])
	pruefe(extra_ids.has("S1") and extra_ids.has("S2") and extra_ids.has("S3") and extra_ids.has("S4"), "Zusatzpersonal kollidiert nicht mit migrierten Standard-IDs")
	var erste_schwester: Array = personen.filter(func(p): return p["id"] == "S1")
	var naechste: Dictionary = VERWALTUNG._weitere_person("Schwester", erste_schwester, [], personen)
	pruefe(naechste["id"] == "S2" and naechste["qualifikationen"] == ["Schwester"], "Auch der Baumodus verwendet zuerst die unveränderte nächste Vorlage")
	var flexibel := {}
	for person in personen:
		if person["id"] == "S1":
			flexibel = VERWALTUNG.person_normalisieren(person)
	pruefe(flexibel.get("qualifikationen") == ["Schwester", "Rezeption"], "Die individuelle Rollenmatrix erreicht Godot")
	pruefe(flexibel.get("modell") == "Schwester" and flexibel.get("einsatzrolle") == "Schwester", "Modell und Startrolle entsprechen der Matrix")
	print("PERSONALKONFIGURATION-GODOT: ", "BESTANDEN" if fehler == 0 else "FEHLGESCHLAGEN")
	quit(1 if fehler > 0 else 0)
