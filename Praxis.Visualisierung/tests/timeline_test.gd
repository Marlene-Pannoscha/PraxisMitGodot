extends SceneTree
const TIMELINE = preload("res://Patienten/PatientenTimeline.gd")
const KONFIGURATION = preload("res://Konfiguration/KonfigurationLader.gd")
var fehler := 0
func pruefe(wahr: bool, text: String) -> void:
	if not wahr:
		push_error(text)
		fehler += 1
	else:
		print("OK: " + text)
func ev(t: float, typ: String, id: int = 1, arzt: int = 0, schwester: int = 0) -> Dictionary:
	return {"zeit": t, "eventTyp": typ, "patientId": id, "arztId": arzt, "schwesterId": schwester}
func _initialize() -> void:
	var t = TIMELINE.new()
	var plan: Array = [ev(0, "betritt_klinik"), ev(0, "geht_zur_rezeption"),
		ev(1, "betritt_rezeption_warteschlange"), ev(2, "betritt_rezeption"), ev(2, "startet_rezeption"),
		ev(5, "prognose_pruefung"), ev(10, "beendet_rezeption"), ev(10, "geht_ins_wartezimmer_schwester"),
		ev(11, "betritt_wartezimmer_schwester"), ev(12, "geht_zur_schwester"), ev(13, "betritt_schwesterzimmer"),
		ev(13, "startet_schwester_prozess", 1, 0, 2), ev(15, "beendet_schwester_prozess"),
		ev(15, "geht_ins_wartezimmer_fuer_arzt"), ev(16, "betritt_wartezimmer_fuer_arzt"),
		ev(20, "geht_zum_arzt"), ev(21, "betritt_arztzimmer"), ev(21, "startet_arzt_behandlung", 1, 2),
		ev(30, "beendet_arzt_behandlung"), ev(30, "geht_nach_arzt_zur_rezeption"),
		ev(31, "betritt_rezeption_warteschlange"), ev(32, "startet_rezeption"), ev(35, "geht_zum_ausgang"), ev(36, "verlaesst_klinik")]
	t.laden(plan)
	pruefe(t.zustand("1", -1).is_empty(), "Vor Eintritt unsichtbar")
	var a: Dictionary = t.zustand("1", 3)
	var b: Dictionary = t.zustand("1", 9)
	pruefe(a["position"] == b["position"] and a["richtung"] == Vector2.ZERO, "Während Behandlung stehen, auch über Prognosemeldungen hinweg")
	var unterwegs: Dictionary = t.zustand("1", 10.5)
	pruefe(unterwegs["richtung"] != Vector2.ZERO and unterwegs["position"] != b["position"], "Nur innerhalb protokollierter Wege bewegen")
	pruefe(t.zustand("1", 14)["station"] == "Schwester", "Schwesterstation erkannt")
	var schwester_platz: Dictionary = t.arbeitsplatz_fuer_personal("Schwester", 2)
	var schwester_ziel := KONFIGURATION.punkt2(schwester_platz.get("patienten_position", schwester_platz["position"]))
	pruefe(t.zustand("1", 14)["position"] == schwester_ziel, "Schwester-ID wird auf den konfigurierten Arbeitsplatz abgebildet")
	pruefe(t.zustand("1", 25)["station"] == "Arzt", "Arztstation erkannt")
	var arzt_platz: Dictionary = t.arbeitsplatz_fuer_personal("Arzt", 2)
	var arzt_ziel := KONFIGURATION.punkt2(arzt_platz.get("patienten_position", arzt_platz["position"]))
	pruefe(t.zustand("1", 25)["position"] == arzt_ziel, "Arzt-ID wird auf den konfigurierten Arbeitsplatz abgebildet")
	pruefe(t.zustand("1", 33)["station"] == "Rezeption", "Rückkehr zur Rezeption erkannt")
	pruefe(not t.zustand("1", 35.9)["ausgetreten"] and t.zustand("1", 36)["ausgetreten"], "Erst beim Original-Austrittsereignis ausblenden")
	var inkrementell = TIMELINE.new()
	for ereignis in plan:
		inkrementell.ereignis_hinzufuegen(ereignis)
	var identisch := true
	for minute in [0.0, 3.0, 10.5, 14.0, 25.0, 35.9, 36.0]:
		identisch = identisch and inkrementell.zustand("1", minute) == t.zustand("1", minute)
	pruefe(identisch, "Inkrementelle Timeline entspricht dem vollständigen Aufbau")
	t.laden([ev(0, "wartet_vor_oeffnung"), ev(1, "abgewiesen_vor_klinik_wegen_aufnahmeprognose")])
	pruefe(t.zustand("1", 10).is_empty(), "Außerhalb abgewiesene Personen bleiben unsichtbar")
	t.laden([ev(0, "betritt_klinik"), ev(1, "prognose_abbruch"), ev(1, "geht_zum_ausgang"), ev(2, "verlaesst_klinik")])
	pruefe(t.zustand("1", 1.5)["richtung"] != Vector2.ZERO and t.zustand("1", 2)["ausgetreten"], "Prognoseabbruch folgt dem Originalweg zum Ausgang")
	var layout := KONFIGURATION.layout()
	layout["stationen"]["Eingang"] = [12.5, 8.25]
	var eigene_timeline = TIMELINE.new(layout)
	eigene_timeline.ereignis_hinzufuegen(ev(0, "betritt_klinik"))
	pruefe(eigene_timeline.zustand("1", 0)["position"] == Vector2(12.5, 8.25),
		"Die Timeline liest Stationskoordinaten aus dem uebergebenen Layout")

	var enge_ereignisse := [ev(10, "betritt_klinik"), ev(10.00001, "verlaesst_klinik")]
	eigene_timeline.laden(enge_ereignisse)
	pruefe(eigene_timeline.patienten["1"].size() == 2, "Dateiimport behaelt unterschiedliche Zeitpunkte exakt")
	eigene_timeline.laden([])
	for ereignis in enge_ereignisse:
		eigene_timeline.ereignis_hinzufuegen(ereignis)
	pruefe(eigene_timeline.patienten["1"].size() == 1, "Live-Timeline behaelt die Rundungstoleranz")
	print("TIMELINE: ", "BESTANDEN" if fehler == 0 else "FEHLGESCHLAGEN")
	quit(1 if fehler > 0 else 0)
