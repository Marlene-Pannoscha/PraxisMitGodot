extends SceneTree
## Exportiert den aktuellen Offline-Grundriss ohne eine Nutzerkonfiguration zu speichern.
const VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
const KONFIGURATION = preload("res://Konfiguration/KonfigurationLader.gd")

func _initialize() -> void:
	call_deferred("exportieren")

func exportieren() -> void:
	var szene = load("res://Main.tscn").instantiate()
	root.add_child(szene)
	await process_frame
	szene.set_process(false)
	if not szene.simulation_bereit:
		quit(1)
		return
	var wege: Array = []
	for von in szene.layout_daten["arbeitsplaetze"]:
		for nach in szene.layout_daten["arbeitsplaetze"]:
			if von["id"] == nach["id"]:
				continue
			var punkte: Array = []
			for punkt in szene.timeline.raum_wege.wegpunkte(KONFIGURATION.punkt2(von["position"]), KONFIGURATION.punkt2(nach["position"])):
				punkte.append([punkt.x, punkt.y])
			wege.append({"von": von["id"], "nach": nach["id"], "punkte": punkte})
	var aktuell: Array = VERWALTUNG.personen_aus_plan(szene.personal_plan)
	var szenarien: Array = [{"name": "Aktuelle Besetzung", "personen": aktuell, "starts": szene.personal_plan}]
	var zahlen: Dictionary = VERWALTUNG.personen_zahlen(aktuell, "stammrolle")
	zahlen["Schwester"] = int(zahlen["Schwester"]) + 1
	var entwurf: Dictionary = VERWALTUNG.personen_erstellen(zahlen, szene.personal_vorlagen, aktuell)
	var plan: Dictionary = VERWALTUNG.personen_planen(entwurf["personen"], szene.layout_daten["arbeitsplaetze"], VERWALTUNG.zuordnungen_behalten(entwurf["personen"], szene.personal_plan))
	if String(plan["fehler"]).is_empty():
		szenarien.append({"name": "Eine weitere Schwester-Vorlage (S2)", "personen": entwurf["personen"], "starts": plan["plaetze"]})
	var ausgabe := {"arbeitsplaetze": szene.layout_daten["arbeitsplaetze"], "wege": wege, "szenarien": szenarien}
	var argumente := OS.get_cmdline_user_args()
	if argumente.size() != 1:
		push_error("Ausgabepfad nach -- angeben")
		quit(1)
		return
	var datei := FileAccess.open(argumente[0], FileAccess.WRITE)
	datei.store_string(JSON.stringify(ausgabe, "\t"))
	datei.close()
	print("PERSONALVERGLEICH-EXPORT: ", argumente[0])
	quit(0)
