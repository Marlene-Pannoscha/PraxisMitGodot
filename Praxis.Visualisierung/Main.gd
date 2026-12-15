extends Control

# Originaler SimSharp-Kern, separate Godot-Darstellung.
# Die Simulation entscheidet; diese Datei zeichnet und animiert.

var sitzung := preload("res://Anbindung/Simulationssitzung.gd").new()
var patientenereignisse := preload("res://Patienten/Patientenereignisse.gd").new()
var patientendarstellung := preload("res://Patienten/Patientendarstellung.gd").new()
var patientengruppen := preload("res://Patienten/Patientengruppen.gd").new()
var timeline = patientenereignisse.timeline
var fehler := false
const PERSONAL_VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
const PERSONAL_FENSTER = preload("res://UI/PersonalMatrix.gd")
const BAU_FENSTER = preload("res://UI/Baukonfiguration.gd")
const STEUERUNG = preload("res://UI/Steuerung.gd")
const PRAXIS_3D = preload("res://Raum3D/Praxis.tscn")
const KONFIGURATION = preload("res://Konfiguration/KonfigurationLader.gd")
const PRAXIS_LAYOUT = preload("res://PraxisLayout.gd")
const ARBEITSPLAETZE = preload("res://Konfiguration/Arbeitsplaetze.gd")
var arbeitsplatzliste: ARBEITSPLAETZE
var raum_wege := preload("res://Raum3D/RaumWege.gd").new()
var personaldarstellung := preload("res://Personal/Personaldarstellung.gd").new()
var layout_daten: Dictionary = KONFIGURATION.layout()
const ANSICHT := Rect2(22, 110, 1236, 510)
var kamera: Camera3D
var kamera_winkel := 45.0
var kamera_neigung := 48.0
var kamera_zoom := 22.0
var kamera_drehen := false
var statistik_label: Label
var auswertung_button: Button
var schnelllauf_button: Button
var auswertungsfenster := preload("res://Auswertung/AuswertungsFenster.gd").new()
var _vergleichsplan_basis := {}
var oeffnungsdauer_dialog := preload("res://UI/OeffnungsdauerDialog.gd").new()
var diagnose := preload("res://UI/Diagnose.gd").new()
var nur_simulation: bool:
	get: return sitzung.nur_simulation


var ereignisse: Array[Dictionary] = patientenereignisse.ereignisse
var patienten: Dictionary = {} # PatientId -> Ereignis-Timeline
var laufzeit: float:
	get: return sitzung.minute
	set(wert): sitzung.minute = wert
var laeuft: bool:
	get: return sitzung.laeuft
var status_label: Label
var zeit_label: Label
var speed_label: Label
var play_button: Button
var speed_slider: HSlider
var letzter_trace_status := ""
var patienten_welt: Node3D
var patienten_figuren: Dictionary = patientendarstellung.figuren
var gruppen_blasen: Array[Node3D] = patientengruppen.blasen
var zimmer_leuchten: Dictionary = {}
var personal_figuren: Array[Node3D]:
	get: return personaldarstellung.figuren
var personal_plan: Array = []
# Startvorlagen liefern Identitaet, Qualifikationen und Aussehen. Die aktive
# personal_plan speichert Startplaetze; die aktuelle Arbeitsplatzreservierung verwaltet der Kern.
var personal_vorlagen: Array = []
var simulation: Node:
	get: return sitzung.bridge
var simulation_bereit: bool:
	get: return sitzung.bereit
var simulationslauf: int:
	get: return sitzung.lauf
var live_ereignisse: int:
	get: return sitzung.ereigniszahl
var reset_button: Button
var modus_auswahl: OptionButton
var offline_modus: bool:
	get: return sitzung.offline
var personal_button: Button
var personal_fenster: ConfirmationDialog
var bau_fenster: ConfirmationDialog
var praxis_layout = PRAXIS_LAYOUT.new()
var layout_welt: Node3D
var layout_knoten: Array[Node3D] = []
var baumodus := false
var ausgewaehlter_raum := -1
var raum_ziehen := false
var praxis_3d: Node3D
var bau_vorschau_daten: Dictionary = {}
var bau_vorschau_geplant := false

func _ready() -> void:
	var layout_fehler: String = praxis_layout.laden()
	if not layout_fehler.is_empty():
		push_error(layout_fehler)
	else:
		layout_daten = praxis_layout.daten
	arbeitsplatzliste = ARBEITSPLAETZE.new(layout_daten["arbeitsplaetze"])
	raum_wege.konfigurieren(layout_daten)
	timeline.konfigurieren(layout_daten)
	patientendarstellung.konfigurieren(layout_daten)
	# Eingebettetes Fenster bleibt mit der 3D-Ansicht in einem Anwendungsfenster.
	get_viewport().gui_embed_subwindows = true
	_baue_steuerung()
	add_child(auswertungsfenster)
	add_child(oeffnungsdauer_dialog)
	oeffnungsdauer_dialog.start_bestaetigt.connect(_neuen_lauf_starten)
	_baue_patienten_ebene()
	_layout_anzeigen()
	personal_fenster = PERSONAL_FENSTER.new()
	add_child(personal_fenster)
	personal_fenster.uebernehmen.connect(_personal_uebernehmen)
	bau_fenster = BAU_FENSTER.new()
	add_child(bau_fenster)
	bau_fenster.vorschau.connect(_bau_dialog_vorschau)
	bau_fenster.uebernehmen.connect(_bau_dialog_uebernehmen)
	bau_fenster.verworfen.connect(_bau_dialog_verwerfen)
	bau_fenster.zurueckgesetzt.connect(_bau_dialog_zurueckgesetzt)
	_modus_wechseln(0)

func _modus_wechseln(index: int) -> void:
	_auswertung_zuruecksetzen()
	schnelllauf_button.disabled = true
	oeffnungsdauer_dialog.hide()
	fehler = false
	personal_fenster.hide()
	_entferne_personal()
	_patienten_zuruecksetzen()
	letzter_trace_status = "0 Patienten im Original-Darstellungsplan. Bereit."
	_aktualisiere_status()
	sitzung.modus_wechseln(index == 0, _simulation_zustand, _simulation_ereignis)
	personal_button.disabled = not offline_modus
	add_child(simulation)
	diagnose.verbinden(simulation)
	if offline_modus and simulation.has_method("LayoutKonfigurationSetzen"):
		simulation.LayoutKonfigurationSetzen(maxi(1, praxis_layout.anzahl("Arzt")),
			maxi(1, praxis_layout.anzahl("Schwester")), maxi(1, praxis_layout.anzahl("Rezeption")),
			praxis_layout.flaeche("Arzt"), praxis_layout.flaeche("Schwester"), praxis_layout.flaeche("Wartezimmer"))
	var ladefehler: String = simulation.Laden()
	if offline_modus:
		personal_button.disabled = simulation.PersonalStandardwerteLesen().is_empty()
	if ladefehler.is_empty():
		ladefehler = _baue_personal()
	if not ladefehler.is_empty():
		fehler = true
		status_label.text = "Simulation konnte nicht geladen werden: " + ladefehler
		play_button.disabled = true
		reset_button.disabled = true
		# Eine gueltige Personenkonfiguration kann trotzdem unbesetzte Einsatzrollen
		# ergeben. Dann darf der Nutzer die Besetzung im Fenster korrigieren.
		if offline_modus and not personal_vorlagen.is_empty() and PERSONAL_VERWALTUNG.personen_pruefen(personal_vorlagen).is_empty() and not personal_button.disabled:
			_personal_oeffnen()
		return
	play_button.disabled = false
	reset_button.disabled = false
	sitzung.bereit = true
	simulation.Initialisieren()
	_aktualisiere_patienten(0.0)

func _process(delta: float) -> void:
	if nur_simulation:
		return
	var animations_delta := sitzung.fortschalten(delta)
	_aktualisiere_patienten(animations_delta)
	patientengruppen.fortschalten(delta, patienten_figuren, patienten_welt)
	for figur in personal_figuren:
		figur.aktualisieren(animations_delta)
	_aktualisiere_personalzustand()

func _baue_patienten_ebene() -> void:
	# Grundriss, Möbel und Figuren teilen dieselbe echte 3D-Welt.
	var container := SubViewportContainer.new()
	container.position = ANSICHT.position
	container.size = ANSICHT.size
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(ANSICHT.size)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	patienten_welt = Node3D.new()
	viewport.add_child(patienten_welt)
	praxis_3d = PRAXIS_3D.instantiate()
	patienten_welt.add_child(praxis_3d)
	layout_welt = Node3D.new()
	layout_welt.name = "EditierbaresPraxislayout"
	patienten_welt.add_child(layout_welt)
	_baue_zimmerleuchten()
	kamera = Camera3D.new()
	kamera.projection = Camera3D.PROJECTION_ORTHOGONAL
	patienten_welt.add_child(kamera)
	kamera.current = true
	_kamera_aktualisieren()
	var licht := DirectionalLight3D.new()
	licht.rotation_degrees = Vector3(-55, -30, 0)
	licht.light_energy = 0.55
	patienten_welt.add_child(licht)
	var umgebung := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#dce6ec")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.35
	umgebung.environment = environment
	patienten_welt.add_child(umgebung)
	var beschriftungen: Array = layout_daten.get("beschriftungen", []).duplicate()
	for raum in layout_daten["raeume"]:
		if raum.has("beschriftung"):
			beschriftungen.append(raum["beschriftung"])
	for daten in beschriftungen:
		var schild := Label3D.new()
		schild.text = String(daten["text"])
		schild.position = KONFIGURATION.punkt3(daten["position"])
		schild.font_size = 32
		schild.pixel_size = 0.018
		schild.modulate = Color("#18334a")
		schild.outline_modulate = Color.WHITE
		schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		schild.no_depth_test = true
		patienten_welt.add_child(schild)

## Verbindet die Personalvorlagen des Kerns mit dem vorhandenen Offline-Lauf: Erst die gesamte
## Besetzung pruefen, danach Einsatzkapazitaeten uebergeben und Figuren erstellen.
# ROLLENWECHSEL - Einstieg beim Laden: Vorlagen lesen, eingestellte Personen bestimmen,
# gespeicherte Startplaetze pruefen und daraus den Einsatzplan fuer den Kern aufbauen.
# Die Standardbesetzung bleibt 1 Rezeption, 1 Schwester und 2 Aerzte; weitere Vorlagen stellen niemanden ein.
func _baue_personal() -> String:
	var plaetze: Array
	if offline_modus:
		var konfiguration: Dictionary = KONFIGURATION.lesen("personal.json")
		if not konfiguration.get("personal") is Array:
			return "Die Simulations-Personalkonfiguration braucht eine gueltige Personenliste."
		personal_vorlagen = konfiguration["personal"].duplicate(true)
		var vorlagen_fehler: String = PERSONAL_VERWALTUNG.personen_pruefen(personal_vorlagen)
		if not vorlagen_fehler.is_empty():
			return vorlagen_fehler
		var plan := {}
		var zahlen: Dictionary = simulation.PersonalzahlenLesen()
		var zuordnungen := {}
		if layout_daten.has("offline_personal"):
			# Ein im Baumodus gespeicherter Personenplan hat Vorrang vor den Startvorlagen.
			# Dadurch bleiben bereits uebernommene Einsatzrollen beim Laden erhalten.
			if not layout_daten["offline_personal"] is Dictionary:
				return "Ungueltige Offline-Personalkonfiguration im Layout."
			plan = PERSONAL_VERWALTUNG.konfiguration_planen(layout_daten["offline_personal"], layout_daten["arbeitsplaetze"])
			if not String(plan["fehler"]).is_empty():
				return String(plan["fehler"])
			zahlen = plan["anzahlen"]
			zuordnungen = layout_daten["offline_personal"]["zuordnungen"]
		if not plan.has("personen"):
			# Ohne gespeicherte Personen werden die eingestellten Stammzahlen mit den
			# Vorlagen verbunden. So funktionieren auch aeltere Layouts weiter.
			var entwurf: Dictionary = PERSONAL_VERWALTUNG.personen_erstellen(zahlen, personal_vorlagen)
			if not String(entwurf["fehler"]).is_empty():
				return String(entwurf["fehler"])
			# Alte Layoutzuordnungen gelten nur, solange die Einsatzrolle noch passt.
			var alte_plaetze: Array = plan.get("plaetze", [])
			if not alte_plaetze.is_empty():
				zuordnungen = PERSONAL_VERWALTUNG.zuordnungen_behalten(entwurf["personen"], alte_plaetze)
			plan = PERSONAL_VERWALTUNG.personen_planen(entwurf["personen"], layout_daten["arbeitsplaetze"], zuordnungen)
		if not String(plan["fehler"]).is_empty():
			return String(plan["fehler"])
		plan = PERSONAL_VERWALTUNG.plan_mit_aktuellen_vorlagen(plan, personal_vorlagen, layout_daten["arbeitsplaetze"])
		if not String(plan["fehler"]).is_empty():
			return String(plan["fehler"])
		var kern_fehler := _dynamischen_personalplan_anwenden(plan)
		if not kern_fehler.is_empty():
			return kern_fehler
		plaetze = plan["plaetze"]
	else:
		# Das bestehende Serverprotokoll liefert noch keine Personalzahlen.
		# Eine spaeter wieder angelegte explizite Besetzung ist optional; ohne sie keine Personalfiguren.
		plaetze = KONFIGURATION.personal_plaetze()
	_personalplan_anwenden(plaetze)
	return ""

## Figuren und Patienten-Timeline erhalten denselben Plan, damit Personal und
## behandelter Patient denselben Arbeitsplatz als Ziel verwenden.
func _personalplan_anwenden(plaetze: Array) -> void:
	personal_plan = plaetze
	personaldarstellung.erstellen(patienten_welt, plaetze)
	if offline_modus:
		timeline.personal_zuordnen(plaetze)
		_aktualisiere_personalzustand()

## Layoutwege sind Eingabedaten. Auswahl, Reservierung und Zeitberechnung erfolgen im Kern.
# Fuer jedes Paar von Arbeitsplaetzen eine geometrische Wegliste als reine Daten erzeugen.
# SimSharp berechnet daraus Personalwegezeiten; Godot waehlt hier keine laufende Aufgabe.
# Patientenwegezeiten bleiben bislang separat konfigurierte feste Zeiten.
func _dynamischen_personalplan_anwenden(plan: Dictionary) -> String:
	var wege: Array = []
	for von in arbeitsplatzliste.alle:
		for nach in arbeitsplatzliste.alle:
			if von.id == nach.id:
				continue
			wege.append({"von": von.id, "nach": nach.id, "punkte": raum_wege.wegpunkte(von.position, nach.position)})
	var personen: Array = plan.get("personen", PERSONAL_VERWALTUNG.personen_aus_plan(plan["plaetze"]))
	var vergleichswege: Array = []
	for weg in wege:
		var punkte: Array = []
		for punkt in weg["punkte"]:
			punkte.append([punkt.x, punkt.y])
		vergleichswege.append({"von": weg["von"], "nach": weg["nach"], "punkte": punkte})
	var starts: Array = []
	for platz in plan["plaetze"]:
		starts.append({"personal_id": platz["personal_id"], "arbeitsplatz_id": platz["arbeitsplatz_id"]})
	var vergleichsplan := {"personen": personen.duplicate(true), "starts": starts,
		"arbeitsplaetze": layout_daten["arbeitsplaetze"].duplicate(true), "wege": vergleichswege}
	var kern_fehler: String = simulation.PersonalEinsatzplanAnwenden(personen, layout_daten["arbeitsplaetze"], plan["plaetze"], wege)
	if kern_fehler.is_empty():
		_vergleichsplan_basis = vergleichsplan
	return kern_fehler

# Stabile Personen-ID statt Rollen-Nummer zum Wiederfinden der Figur verwenden.
# Eine Schwesterfigur bleibt dieselbe Person, auch wenn sie jetzt Rezeption uebernimmt.
func _aktualisiere_personalzustand() -> void:
	if not offline_modus or not is_instance_valid(simulation) or not simulation.has_method("PersonalZustaendeLesen"):
		return
	var freie_am_platz := {}
	for zustand in simulation.PersonalZustaendeLesen():
		var figur := personaldarstellung.zustand_anwenden(zustand, arbeitsplatzliste)
		if figur != null and String(zustand["zustand"]) == "Frei":
			var id := String(zustand["standortId"])
			if not freie_am_platz.has(id):
				freie_am_platz[id] = []
			freie_am_platz[id].append(figur)
	# Freie Personen koennen denselben zuletzt benutzten Arbeitsplatz behalten.
	# Nur ihre 3D-Modelle leicht auseinanderziehen; Kernstandort und Einsatz bleiben gleich.
	for id in freie_am_platz:
		var figuren: Array = freie_am_platz[id]
		if figuren.size() < 2:
			continue
		for index in range(figuren.size()):
			figuren[index].position.x += (float(index) - float(figuren.size() - 1) * 0.5) * 0.85

func _entferne_personal() -> void:
	personaldarstellung.zuruecksetzen()
	personal_plan.clear()
	timeline.personal_zuordnen([])

func _personal_oeffnen() -> void:
	if not offline_modus or personal_button.disabled:
		return
	# Der Dialog bearbeitet Kopien; bis zum Uebernehmen bleibt die aktive Besetzung bestehen.
	personal_fenster.vorbereiten(simulation.PersonalzahlenLesen(), simulation.PersonalStandardwerteLesen(),
		layout_daten["arbeitsplaetze"], PERSONAL_VERWALTUNG.personen_aus_plan(personal_plan), personal_vorlagen)
	personal_fenster.popup_centered()

## Eingaben veraendern den aktiven Lauf erst, wenn Validierung und neuer Vorlauf erfolgreich sind.
## anzahlen bezeichnet eingestellte Personen nach Stammrolle. Die Einsatzrollen in
## personen bestimmen nur die Startpositionen; Aufgaben werden anschliessend im Kern verteilt.
# UI-Entwurf erst vollstaendig pruefen und im Kern vorbereiten. Nur im Erfolgsfall
# Figuren ersetzen und den Tag neu starten; Abbrechen oder Fehler lassen den alten Lauf bestehen.
func _personal_uebernehmen(anzahlen: Dictionary, personen: Array = []) -> String:
	var fehlermeldung := ""
	if not offline_modus:
		fehlermeldung = "Personal kann nur im Offline-Modus eingestellt werden."
	else:
		for rolle in PERSONAL_VERWALTUNG.ROLLEN:
			if not anzahlen.has(rolle) or typeof(anzahlen[rolle]) != TYPE_INT or int(anzahlen[rolle]) < 1:
				fehlermeldung = "Bitte für jede Rolle eine ganze Anzahl von mindestens 1 angeben."
				break
	var plan := {}
	if fehlermeldung.is_empty():
		if personen.is_empty():
			# Bestehende Aufrufer duerfen weiterhin nur Zahlen uebergeben. Ihre aktiven
			# Personen und Einsatzrollen werden dann in die neue Besetzung uebernommen.
			var entwurf: Dictionary = PERSONAL_VERWALTUNG.personen_erstellen(anzahlen, personal_vorlagen, PERSONAL_VERWALTUNG.personen_aus_plan(personal_plan))
			fehlermeldung = String(entwurf["fehler"])
			personen = entwurf["personen"]
		else:
			# Die zusaetzliche Pruefung schuetzt auch direkte Aufrufe ausserhalb des Dialogs.
			fehlermeldung = PERSONAL_VERWALTUNG.personen_pruefen(personen)
			if fehlermeldung.is_empty() and PERSONAL_VERWALTUNG.personen_zahlen(personen, "stammrolle") != anzahlen:
				fehlermeldung = "Personenliste passt nicht zu den eingestellten Stammrollen."
	if fehlermeldung.is_empty():
		plan = PERSONAL_VERWALTUNG.personen_planen(personen, layout_daten["arbeitsplaetze"], PERSONAL_VERWALTUNG.zuordnungen_behalten(personen, personal_plan))
		fehlermeldung = String(plan["fehler"])
	if fehlermeldung.is_empty():
		fehlermeldung = _dynamischen_personalplan_anwenden(plan)
	if not fehlermeldung.is_empty():
		personal_fenster.fehler_anzeigen(fehlermeldung)
		return fehlermeldung
	# Erst nach erfolgreicher Kernvorbereitung die alten Figuren ersetzen. Die neue
	# Figur derselben Person steht direkt an ihrem neu zugeteilten Arbeitsplatz.
	_entferne_personal()
	_personalplan_anwenden(plan["plaetze"])
	fehler = false
	sitzung.bereit = true
	play_button.disabled = false
	reset_button.disabled = false
	# Initialisieren setzt Timeline und Patienten gemeinsam mit der Kernuhr zurueck.
	simulation.Initialisieren()
	_aktualisiere_gruppenblasen()
	personal_fenster.hide()
	simulation.Starten()
	return ""

func _baue_zimmerleuchten() -> void:
	for daten in layout_daten["statusleuchten"]:
		var leuchte := Node3D.new()
		leuchte.name = "Statusleuchte_" + String(daten["id"])
		leuchte.position = KONFIGURATION.punkt3(daten["position"])
		var kugel := MeshInstance3D.new()
		kugel.name = "Licht"
		var mesh := SphereMesh.new()
		mesh.radius = 0.22
		mesh.height = 0.44
		kugel.mesh = mesh
		kugel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leuchte.add_child(kugel)
		var beschriftung := Label3D.new()
		beschriftung.name = "Status"
		beschriftung.position = Vector3(0, 0.4, 0)
		beschriftung.font_size = 32
		beschriftung.pixel_size = 0.012
		beschriftung.outline_size = 8
		beschriftung.outline_modulate = Color(0.02, 0.05, 0.04, 1.0)
		beschriftung.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		beschriftung.no_depth_test = true
		leuchte.add_child(beschriftung)
		patienten_welt.add_child(leuchte)
		zimmer_leuchten[String(daten["id"])] = leuchte
		_setze_zimmerleuchte(String(daten["id"]), false)

func _aktualisiere_zimmerleuchten() -> void:
	var belegt := {}
	for raum in praxis_layout.raeume:
		if String(raum.get("typ", "")) in ["Arzt", "Schwester"]:
			belegt[String(raum["id"])] = false
	for patient_id in patienten.keys():
		var info := _position_patient(patient_id)
		if info.is_empty() or bool(info.get("ausgetreten", true)):
			continue
		var station := String(info.get("station", ""))
		var punkt: Vector2 = info.get("position", Vector2.ZERO)
		if station in ["Arzt", "Schwester"]:
			var erwarteter_typ := station
			for raum_index in praxis_layout.raeume.size():
				var raum: Dictionary = praxis_layout.raeume[raum_index]
				if String(raum.get("typ", "")) == erwarteter_typ and Geometry2D.is_point_in_polygon(punkt, praxis_layout._raum_polygon(raum_index)):
					belegt[String(raum["id"])] = true
					break
	for zimmer_id in zimmer_leuchten.keys():
		_setze_zimmerleuchte(zimmer_id, bool(belegt.get(zimmer_id, false)))

func _setze_zimmerleuchte(zimmer_id: String, belegt: bool) -> void:
	if not zimmer_leuchten.has(zimmer_id):
		return
	var leuchte: Node3D = zimmer_leuchten[zimmer_id]
	var kugel := leuchte.get_node("Licht") as MeshInstance3D
	var material := StandardMaterial3D.new()
	var farbe := Color("#e53935") if belegt else Color("#28b463")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = farbe
	material.emission_enabled = true
	material.emission = farbe
	material.emission_energy_multiplier = 2.0
	kugel.material_override = material
	var status := leuchte.get_node("Status") as Label3D
	status.text = "BELEGT" if belegt else "FREI"
	status.modulate = farbe

func _kamera_aktualisieren() -> void:
	var yaw := deg_to_rad(kamera_winkel)
	var pitch := deg_to_rad(kamera_neigung)
	kamera.position = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * 35.0
	kamera.look_at(Vector3.ZERO)
	kamera.size = kamera_zoom

func _input(event: InputEvent) -> void:
	if not is_instance_valid(kamera):
		return
	if event is InputEventMouseButton:
		if baumodus and event.button_index == MOUSE_BUTTON_LEFT and ANSICHT.has_point(event.position):
			if event.pressed:
				ausgewaehlter_raum = _raum_an_position(_maus_auf_boden(event.position))
				raum_ziehen = ausgewaehlter_raum >= 0
				_layout_anzeigen()
			else:
				raum_ziehen = false
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			kamera_drehen = event.pressed and ANSICHT.has_point(event.position)
		if event.pressed and ANSICHT.has_point(event.position):
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				kamera_zoom = maxf(14.0, kamera_zoom - 1.0)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				kamera_zoom = minf(34.0, kamera_zoom + 1.0)
			_kamera_aktualisieren()
	elif event is InputEventMouseMotion:
		if baumodus and raum_ziehen:
			praxis_layout.verschieben(ausgewaehlter_raum, _maus_auf_boden(event.position))
			_praxis_vorschau_aktualisieren()
			_layout_anzeigen()
		elif kamera_drehen:
			kamera_winkel -= event.relative.x * 0.35
			kamera_neigung = clampf(kamera_neigung + event.relative.y * 0.2, 25.0, 80.0)
			_kamera_aktualisieren()

func _maus_auf_boden(maus: Vector2) -> Vector2:
	var lokal := maus - ANSICHT.position
	var start := kamera.project_ray_origin(lokal)
	var richtung := kamera.project_ray_normal(lokal)
	if absf(richtung.y) < 0.0001:
		return Vector2.ZERO
	var treffer := start + richtung * (-start.y / richtung.y)
	return Vector2(treffer.x, treffer.z)

func _raum_an_position(punkt: Vector2) -> int:
	for index in range(praxis_layout.raeume.size() - 1, -1, -1):
		var raum: Dictionary = praxis_layout.raeume[index]
		if String(raum.get("typ", "")) not in PRAXIS_LAYOUT.EDITIERBARE_TYPEN:
			continue
		var mitte := praxis_layout.position(index)
		var raum_groesse := praxis_layout.groesse(index)
		if absf(punkt.x - mitte.x) <= raum_groesse.x / 2.0 and absf(punkt.y - mitte.y) <= raum_groesse.y / 2.0:
			return index
	return -1

func _layout_anzeigen() -> void:
	if not is_instance_valid(layout_welt):
		return
	for knoten in layout_knoten:
		knoten.queue_free()
	layout_knoten.clear()
	var farben := {"Arzt": Color("#58a85b"), "Schwester": Color("#8c6cc4"),
		"Wartezimmer": Color("#4d9ed4"), "Rezeption": Color("#d5944c")}
	for index in praxis_layout.raeume.size():
		var raum: Dictionary = praxis_layout.raeume[index]
		if String(raum.get("typ", "")) not in PRAXIS_LAYOUT.EDITIERBARE_TYPEN:
			continue
		var mitte := praxis_layout.position(index)
		var raum_groesse := praxis_layout.groesse(index)
		var knoten := Node3D.new()
		knoten.position = Vector3(mitte.x, 0.08, mitte.y)
		var boden := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(raum_groesse.x, 0.08, raum_groesse.y)
		boden.mesh = mesh
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var farbe: Color = farben[String(raum["typ"])]
		farbe.a = 0.72 if baumodus else 0.12
		if index == ausgewaehlter_raum:
			farbe = Color(1.0, 0.82, 0.18, 0.88)
		material.albedo_color = farbe
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		boden.material_override = material
		knoten.add_child(boden)
		var label := Label3D.new()
		label.text = String(raum["typ"])
		label.position.y = 0.25
		label.font_size = 30
		label.pixel_size = 0.013
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.visible = baumodus
		knoten.add_child(label)
		layout_welt.add_child(knoten)
		layout_knoten.append(knoten)

func _praxis_vorschau_aktualisieren() -> void:
	layout_daten = praxis_layout.daten
	if is_instance_valid(praxis_3d):
		praxis_3d.layout_daten = layout_daten
		praxis_3d.build_layout()

func _kamera_zuruecksetzen() -> void:
	kamera_winkel = 45.0
	kamera_neigung = 48.0
	kamera_zoom = 22.0
	_kamera_aktualisieren()

func _aktualisiere_patienten(delta: float) -> void:
	patientendarstellung.aktualisieren(timeline, laufzeit, delta, patienten_welt, layout_daten.get("warteplaetze", []))
	_aktualisiere_zimmerleuchten()

func _aktualisiere_gruppenblasen() -> void:
	patientengruppen.aktualisieren(patienten_figuren, patienten_welt)

func _baue_steuerung() -> void:
	STEUERUNG.bauen(self)

func _baumodus_umschalten() -> void:
	baumodus = true
	raum_ziehen = false
	if laeuft and simulation_bereit:
		simulation.Pausieren()
	var meldung: String = bau_fenster.vorbereiten(praxis_layout.als_json_text(), praxis_layout.standard_json_text())
	if not meldung.is_empty():
		status_label.text = meldung
		baumodus = false
		return
	_bau_dialog_vorschau(bau_fenster.entwurf.daten)
	bau_fenster.popup_centered()
	_layout_anzeigen()

func _bau_dialog_vorschau(daten: Dictionary) -> void:
	bau_vorschau_daten = daten
	if bau_vorschau_geplant:
		return
	bau_vorschau_geplant = true
	get_tree().create_timer(0.06).timeout.connect(_bau_vorschau_anwenden)

func _bau_vorschau_anwenden() -> void:
	bau_vorschau_geplant = false
	if bau_vorschau_daten.is_empty():
		return
	layout_daten = bau_vorschau_daten
	if is_instance_valid(praxis_3d):
		praxis_3d.layout_daten = layout_daten
		praxis_3d.build_layout()

func _bau_dialog_uebernehmen(json_text: String) -> void:
	var ergebnis := _bau_entwurf_vorbereiten(json_text)
	var entwurf = ergebnis["entwurf"]
	var meldung := String(ergebnis["fehler"])
	if meldung.is_empty():
		meldung = entwurf.speichern()
	if not meldung.is_empty():
		status_label.text = meldung
		bau_fenster.meldung.text = meldung
		bau_fenster.meldung.add_theme_color_override("font_color", Color("#a12626"))
		return
	get_tree().reload_current_scene()

func _bau_entwurf_vorbereiten(json_text: String) -> Dictionary:
	var entwurf = PRAXIS_LAYOUT.new()
	var meldung: String = entwurf.aus_json_text(json_text, "Baumodus")
	if meldung.is_empty() and offline_modus:
		if not simulation_bereit:
			meldung = "Die Offline-Simulation muss vor dem Umbau gueltig geladen sein."
		else:
			# Neue Personen erhalten auch beim Bauen ihre Qualifikationen aus den Vorlagen.
			var plan: Dictionary = PERSONAL_VERWALTUNG.baumodus_planen(praxis_layout.daten, entwurf.daten, personal_plan, personal_vorlagen)
			meldung = String(plan["fehler"])
			if meldung.is_empty():
				entwurf.daten["offline_personal"] = plan["konfiguration"]
	return {"fehler": meldung, "entwurf": entwurf}

func _bau_dialog_verwerfen() -> void:
	baumodus = false
	bau_vorschau_daten = {}
	layout_daten = praxis_layout.daten
	_praxis_vorschau_aktualisieren()
	_layout_anzeigen()

func _bau_dialog_zurueckgesetzt(standard_json: String) -> void:
	baumodus = false
	bau_fenster.hide()
	var meldung: String = praxis_layout.aus_json_text(standard_json, "Standardlayout")
	if meldung.is_empty():
		meldung = praxis_layout.speichern()
	if not meldung.is_empty():
		status_label.text = meldung
		return
	# Die gesamte Visualisierung neu laden, damit neben dem Grundriss auch
	# Moebel, Personal, Tueren, Leuchten und Wege den gespeicherten Stand nutzen.
	get_tree().call_deferred("reload_current_scene")

func _patienten_zuruecksetzen() -> void:
	patientenereignisse.zuruecksetzen()
	patienten = timeline.patienten
	patientendarstellung.zuruecksetzen()

func _wiedergabe_angefordert() -> void:
	if not simulation_bereit:
		return
	if sitzung.braucht_oeffnungsdauer():
		oeffnungsdauer_dialog.oeffnen(sitzung.oeffnungsdauer / 60.0, false)
		return
	_start_pause()

func _start_pause() -> void:
	sitzung.wiedergabe_umschalten()

func _nur_simulation_starten() -> void:
	if offline_modus and simulation_bereit:
		oeffnungsdauer_dialog.oeffnen(sitzung.oeffnungsdauer / 60.0, true)

func _neuen_lauf_starten(stunden: float, schnell: bool) -> void:
	if not offline_modus or not simulation_bereit:
		return
	var meldung := sitzung.neuen_lauf_starten(stunden, schnell)
	if not meldung.is_empty():
		oeffnungsdauer_dialog.fehler_anzeigen(meldung)
		return
	oeffnungsdauer_dialog.hide()
	if schnell:
		auswertungsfenster.oeffnen()

func _auswertung_zuruecksetzen() -> void:
	auswertungsfenster.zuruecksetzen()
	auswertung_button.disabled = true

func _reset_simulation() -> void:
	sitzung.zuruecksetzen()

func _geschwindigkeit_geaendert(wert: float) -> void:
	sitzung.geschwindigkeit_setzen(wert)

func _simulation_zustand(zustand: Dictionary) -> void:
	if sitzung.zustand_uebernehmen(zustand):
		_auswertung_zuruecksetzen()
		_patienten_zuruecksetzen()
	_aktualisiere_personalzustand()
	_aktualisiere_auswertung()
	STEUERUNG.wiedergabe_anzeigen(speed_slider, speed_label, play_button,
		sitzung.geschwindigkeit, offline_modus, laeuft)
	STEUERUNG.belegung_anzeigen(statistik_label, zustand["belegung"])
	letzter_trace_status = "%s: %d Patienten, %d Ereignisse. %s" % ["Offline" if offline_modus else "WebSocket", patienten.size(), live_ereignisse, String(zustand.get("status", ""))]
	if nur_simulation:
		letzter_trace_status = "%s · %d Ereignisse ausgewertet." % [String(zustand["status"]), live_ereignisse]
		_aktualisiere_gruppenblasen()
	_aktualisiere_status()
	if not laeuft:
		_aktualisiere_patienten(0.0)

func _aktualisiere_auswertung() -> void:
	if sitzung.abgeschlossen and auswertung_button.disabled:
		var vergleichsplan := _vergleichsplan_basis.duplicate(true)
		vergleichsplan["oeffnungsdauerMinuten"] = sitzung.oeffnungsdauer
		auswertungsfenster.vergleich_vorbereiten(vergleichsplan)
		auswertungsfenster.aktualisieren(simulationslauf, simulation.StationsberichtLesen())
		auswertung_button.disabled = false
	schnelllauf_button.disabled = not (simulation_bereit and offline_modus)

func _simulation_ereignis(ereignis: Dictionary) -> void:
	patientenereignisse.erfassen(ereignis, layout_daten)
	patienten = timeline.patienten
	_aktualisiere_patienten(0.0)

func _ereignis_mit_layoutziel(ereignis: Dictionary) -> Dictionary:
	return patientenereignisse.mit_layoutziel(ereignis, layout_daten)

func _aktualisiere_status() -> void:
	STEUERUNG.uhr_anzeigen(zeit_label, laufzeit)
	status_label.text = letzter_trace_status
	if laufzeit > sitzung.oeffnungsdauer and laufzeit < sitzung.laufdauer:
		status_label.text += " Ankunftszeitraum beendet; Nachlauf läuft."

func _position_patient(patient_id: String) -> Dictionary:
	return timeline.zustand(patient_id, laufzeit)
