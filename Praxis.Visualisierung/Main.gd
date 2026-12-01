extends Control

# Originaler SimSharp-Kern, separate Godot-Darstellung.
# Die Simulation entscheidet; diese Datei zeichnet und animiert.

const SIMULATION_BRIDGE = preload("res://Anbindung/SimulationBridge.cs")
const OFFLINE_BRIDGE = preload("res://Anbindung/OfflineSimulationBridge.cs")
const TIMELINE = preload("res://Patienten/PatientenTimeline.gd")
var timeline: TIMELINE
var oeffnungsdauer := SIMULATIONSENDE
var fehler := false
const SIMULATIONSENDE := 480.0
const PATIENT_SCRIPT = preload("res://Patienten/Patient.gd")
const PERSONAL_VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
const PERSONAL_FENSTER = preload("res://UI/PersonalMatrix.gd")
const BAU_FENSTER = preload("res://UI/Baukonfiguration.gd")
const STEUERUNG = preload("res://UI/Steuerung.gd")
var bedienleiste := STEUERUNG.new()
const PRAXIS_ANSICHT = preload("res://Raum3D/PraxisAnsicht.tscn")
const PRAXIS_3D = preload("res://Raum3D/Praxis.tscn")
const KONFIGURATION = preload("res://Konfiguration/KonfigurationLader.gd")
const PRAXIS_LAYOUT = preload("res://PraxisLayout.gd")
var layout_daten: Dictionary = {}
const ANSICHT := Rect2(22, 110, 1236, 510)
const GRUPPEN_UPDATE_INTERVALL := 0.2
const PRAXIS_KAMERA = preload("res://Raum3D/PraxisKamera.gd")
var kamera: PRAXIS_KAMERA
var kamera_winkel: float:
	get:
		return kamera.winkel
	set(wert):
		kamera.winkel = wert
var kamera_zoom: float:
	get:
		return kamera.zoom
	set(wert):
		kamera.zoom = wert

var ereignisse: Array[Dictionary] = []
var patienten: Dictionary = {} # PatientId -> Ereignis-Timeline
var laufzeit := 0.0
var laeuft := false
var geschwindigkeit := 1.0
var simulationsminuten_pro_sekunde := 8.0
var status_label: Label:
	get:
		return bedienleiste.status_label
var play_button: Button:
	get:
		return bedienleiste.play_button
var letzter_trace_status := ""
var patienten_welt: Node3D
var patienten_figuren: Dictionary = {}
const GRUPPEN_ANZEIGE = preload("res://Patienten/GruppenAnzeige.gd")
var gruppen_anzeige := GRUPPEN_ANZEIGE.new()
var gruppen_blasen: Array[Node3D]:
	get:
		return gruppen_anzeige.blasen
var gruppen_update_rest := 0.0
const ZIMMERLEUCHTEN = preload("res://Raum3D/Zimmerleuchten.gd")
var zimmeranzeige := ZIMMERLEUCHTEN.new()
var zimmer_leuchten: Dictionary:
	get:
		return zimmeranzeige.leuchten
var personal_figuren: Array[Node3D] = []
var personal_plan: Array = []
# Startvorlagen liefern Identitaet, Qualifikationen und Aussehen. Die aktive
# Arbeitsplatzbelegung steht getrennt in personal_plan und bleibt bis zum Neustart bestehen.
var personal_vorlagen: Array = []
var wiedergabe_ende := SIMULATIONSENDE
var simulation: Node
var simulation_bereit := false
var simulationslauf := 0
var live_ereignisse := 0
var reset_button: Button:
	get:
		return bedienleiste.reset_button
var modus_auswahl: OptionButton:
	get:
		return bedienleiste.modus_auswahl
var offline_modus := true
var personal_button: Button:
	get:
		return bedienleiste.personal_button
var personal_fenster: ConfirmationDialog
var bau_fenster: ConfirmationDialog
var praxis_layout = PRAXIS_LAYOUT.new()
var layout_welt: Node3D
var layout_knoten: Array[Node3D] = []
var baumodus := false
var ausgewaehlter_raum := -1
var raum_ziehen := false
var raum_ziehversatz := Vector2.ZERO
var praxis_3d: Node3D
var bau_vorschau_daten: Dictionary = {}
var bau_vorschau_geplant := false

func _ready() -> void:
	var layout_fehler: String = praxis_layout.laden()
	if not layout_fehler.is_empty():
		push_error(layout_fehler)
	else:
		layout_daten = praxis_layout.daten
	timeline = TIMELINE.new(layout_daten)
	# Eingebettetes Fenster bleibt mit der 3D-Ansicht in einem Anwendungsfenster.
	get_viewport().gui_embed_subwindows = true
	_baue_steuerung()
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
	offline_modus = index == 0
	simulation_bereit = false
	fehler = false
	personal_fenster.hide()
	personal_button.disabled = not offline_modus
	_entferne_personal()
	if is_instance_valid(simulation):
		simulation.queue_free()
	ereignisse.clear()
	_patientendarstellung_zuruecksetzen()
	simulationslauf = 0
	laufzeit = 0.0
	laeuft = false
	live_ereignisse = 0
	simulation = OFFLINE_BRIDGE.new() if offline_modus else SIMULATION_BRIDGE.new()
	add_child(simulation)
	if offline_modus and simulation.has_method("LayoutKonfigurationSetzen"):
		simulation.LayoutKonfigurationSetzen(maxi(1, praxis_layout.anzahl("Arzt")),
			maxi(1, praxis_layout.anzahl("Schwester")), maxi(1, praxis_layout.anzahl("Rezeption")),
			praxis_layout.flaeche("Arzt"), praxis_layout.flaeche("Schwester"), praxis_layout.flaeche("Wartezimmer"))
	simulation.ZustandGeaendert.connect(_simulation_zustand)
	# Verbindung vom C#-Kern zur Darstellung: Jede Patientenmeldung landet im Handler unten.
	simulation.EreignisAufgetreten.connect(_simulation_ereignis)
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
	simulation_bereit = true
	simulation.Initialisieren()
	_aktualisiere_patienten(0.0)

func _process(delta: float) -> void:
	var zeit_vorher := laufzeit
	if simulation_bereit:
		simulation.Fortschalten(delta)
	# Im Offline-Modus leitet sich auch die Animationsfortschaltung ausschließlich
	# aus der tatsächlich erreichten zentralen Simulationszeit ab.
	var animations_delta := 0.0
	if offline_modus:
		animations_delta = maxf(0.0, laufzeit - zeit_vorher) / simulationsminuten_pro_sekunde
	elif laeuft:
		animations_delta = delta * geschwindigkeit
	_aktualisiere_patienten(animations_delta)
	gruppen_update_rest -= delta
	if gruppen_update_rest <= 0.0:
		gruppen_update_rest = GRUPPEN_UPDATE_INTERVALL
		_aktualisiere_gruppenblasen()
	for figur in personal_figuren:
		figur.aktualisieren(animations_delta)

func _baue_patienten_ebene() -> void:
	var ansicht := PRAXIS_ANSICHT.instantiate() as SubViewportContainer
	patienten_welt = ansicht.get_node("Viewport/Welt")
	layout_welt = patienten_welt.get_node("EditierbaresPraxislayout")
	kamera = patienten_welt.get_node("Kamera")
	praxis_3d = PRAXIS_3D.instantiate()
	praxis_3d.layout_daten = layout_daten
	patienten_welt.add_child(praxis_3d)
	patienten_welt.move_child(praxis_3d, 0)
	add_child(ansicht)
	zimmeranzeige.aufbauen(patienten_welt, praxis_layout)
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

## Verbindet die Godot-Personen mit dem vorhandenen Offline-Kern: Erst die gesamte
## Besetzung pruefen, danach Einsatzkapazitaeten uebergeben und Figuren erstellen.
func _baue_personal() -> String:
	var plaetze: Array
	if offline_modus:
		var konfiguration: Dictionary = KONFIGURATION.lesen("personal.json")
		if not konfiguration.get("personal") is Array:
			return "personal.json braucht eine gueltige Personenliste."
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
		if plan["anzahlen"] != simulation.PersonalzahlenLesen():
			# Der Kern erhaelt ausschliesslich Anzahlen je Einsatzrolle. Qualifikationen,
			# stabile IDs und Aussehen bleiben in Godot; Kern-Quelldateien werden nicht geaendert.
			var kern_fehler: String = simulation.PersonalzahlenAnwenden(plan["anzahlen"])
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
	personal_figuren = PERSONAL_VERWALTUNG.erstellen(patienten_welt, plaetze)
	if offline_modus:
		simulation.PersonalplaetzeAnwenden(plaetze)
		timeline.personal_zuordnen(plaetze)

func _entferne_personal() -> void:
	for figur in personal_figuren:
		figur.visible = false
		figur.queue_free()
	personal_figuren.clear()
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
## personen bestimmen die tatsaechlichen Kernkapazitaeten fuer den neuen Tag.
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
		fehlermeldung = simulation.PersonalzahlenAnwenden(plan["anzahlen"])
	if not fehlermeldung.is_empty():
		personal_fenster.fehler_anzeigen(fehlermeldung)
		return fehlermeldung
	# Erst nach erfolgreicher Kernvorbereitung die alten Figuren ersetzen. Die neue
	# Figur derselben Person steht direkt an ihrem neu zugeteilten Arbeitsplatz.
	_entferne_personal()
	_personalplan_anwenden(plan["plaetze"])
	fehler = false
	simulation_bereit = true
	play_button.disabled = false
	reset_button.disabled = false
	# Initialisieren setzt Timeline und Patienten gemeinsam mit der Kernuhr zurueck.
	simulation.Initialisieren()
	_aktualisiere_gruppenblasen()
	personal_fenster.hide()
	simulation.Starten()
	return ""

func _input(event: InputEvent) -> void:
	if not is_instance_valid(kamera):
		return
	if event is InputEventMouseButton:
		if baumodus and event.button_index == MOUSE_BUTTON_LEFT and ANSICHT.has_point(event.position):
			if event.pressed:
				var mausposition := _maus_auf_boden(event.position)
				ausgewaehlter_raum = _raum_an_position(mausposition)
				raum_ziehen = ausgewaehlter_raum >= 0
				if raum_ziehen:
					raum_ziehversatz = bau_fenster.entwurf.position(ausgewaehlter_raum) - mausposition
				_layout_anzeigen()
			else:
				raum_ziehen = false
			get_viewport().set_input_as_handled()
			return
		kamera.maustaste(event, ANSICHT.has_point(event.position))
	elif event is InputEventMouseMotion:
		if baumodus and raum_ziehen:
			bau_fenster.raum_in_3d_verschieben(ausgewaehlter_raum, _maus_auf_boden(event.position) + raum_ziehversatz)
			_layout_anzeigen()
			return
		kamera.mausbewegung(event.relative)

func _maus_auf_boden(maus: Vector2) -> Vector2:
	return kamera.bodenpunkt(maus - ANSICHT.position)

func _raum_an_position(punkt: Vector2) -> int:
	var modell = bau_fenster.entwurf if baumodus else praxis_layout
	for index in range(modell.raeume.size() - 1, -1, -1):
		var raum: Dictionary = modell.raeume[index]
		if String(raum.get("typ", "")) not in PRAXIS_LAYOUT.EDITIERBARE_TYPEN:
			continue
		var mitte: Vector2 = modell.position(index)
		var raum_groesse: Vector2 = modell.groesse(index)
		if absf(punkt.x - mitte.x) <= raum_groesse.x / 2.0 and absf(punkt.y - mitte.y) <= raum_groesse.y / 2.0:
			return index
	return -1

func _layout_anzeigen() -> void:
	if not is_instance_valid(layout_welt):
		return
	for knoten in layout_knoten:
		knoten.queue_free()
	layout_knoten.clear()
	var modell = bau_fenster.entwurf if baumodus else praxis_layout
	var farben := {"Arzt": Color("#58a85b"), "Schwester": Color("#8c6cc4"),
		"Wartezimmer": Color("#4d9ed4"), "Rezeption": Color("#d5944c")}
	for index in modell.raeume.size():
		var raum: Dictionary = modell.raeume[index]
		if String(raum.get("typ", "")) not in PRAXIS_LAYOUT.EDITIERBARE_TYPEN:
			continue
		var mitte: Vector2 = modell.position(index)
		var raum_groesse: Vector2 = modell.groesse(index)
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
	kamera.zuruecksetzen()

func _grundriss_zu_3d(punkt: Vector2) -> Vector3:
	# Die Timeline verwendet jetzt die X-/Z-Meterkoordinaten der 3D-Praxis.
	return Vector3(punkt.x, 0.06, punkt.y)

func _aktualisiere_patienten(delta: float) -> void:
	var sichtbare_zustaende: Array[Dictionary] = []
	for patient_id in patienten.keys():
		var info := _position_patient(patient_id)
		var sichtbar: bool = not info.is_empty() and not info.get("ausgetreten", true)
		if not patienten_figuren.has(patient_id):
			if not sichtbar:
				continue
			var figur := Node3D.new()
			figur.set_script(PATIENT_SCRIPT)
			figur.wartepositionen = timeline.wartepositionen
			patienten_welt.add_child(figur)
			patienten_figuren[patient_id] = figur
			var nummer := Label3D.new()
			nummer.text = str(patient_id)
			nummer.position.y = 2.1
			nummer.font_size = 40
			nummer.pixel_size = 0.014
			nummer.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			nummer.no_depth_test = true
			figur.add_child(nummer)
		var figur: Node3D = patienten_figuren[patient_id]
		figur.visible = sichtbar
		if not sichtbar:
			figur.queue_free()
			patienten_figuren.erase(patient_id)
			continue
		sichtbare_zustaende.append(info)
		var punkt: Vector2 = info["position"]
		var richtung: Vector2 = info.get("richtung", Vector2.ZERO)
		figur.aktualisieren(_grundriss_zu_3d(punkt), Vector3(richtung.x, 0, richtung.y), delta, String(info["station"]))
	zimmeranzeige.aktualisieren(sichtbare_zustaende)
	bedienleiste.patientenstatistik_anzeigen(sichtbare_zustaende)

func _aktualisiere_gruppenblasen() -> void:
	gruppen_anzeige.aktualisieren(patienten_figuren, patienten_welt)

func _baue_steuerung() -> void:
	bedienleiste.modus_geaendert.connect(_modus_wechseln)
	bedienleiste.personal_angefordert.connect(_personal_oeffnen)
	bedienleiste.baumodus_angefordert.connect(_baumodus_umschalten)
	bedienleiste.start_pause_angefordert.connect(_start_pause)
	bedienleiste.reset_angefordert.connect(_reset_simulation)
	bedienleiste.geschwindigkeit_geaendert.connect(_geschwindigkeit_geaendert)
	bedienleiste.kamera_reset_angefordert.connect(_kamera_zuruecksetzen)
	bedienleiste.bauen(self)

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
	if is_instance_valid(praxis_3d):
		praxis_3d.layout_daten = bau_vorschau_daten
		praxis_3d.build_layout()

func _bau_dialog_uebernehmen(json_text: String) -> void:
	var ergebnis := _bau_entwurf_vorbereiten(json_text)
	var entwurf = ergebnis["entwurf"]
	var meldung := String(ergebnis["fehler"])
	if meldung.is_empty():
		meldung = entwurf.speichern()
	if not meldung.is_empty():
		status_label.text = meldung
		bau_fenster.fehler_anzeigen(meldung)
		return
	get_tree().reload_current_scene()

func _bau_entwurf_vorbereiten(json_text: String) -> Dictionary:
	return bau_fenster.controller.uebernahme_vorbereiten(json_text, praxis_layout.daten,
		personal_plan, personal_vorlagen, offline_modus, simulation_bereit)

func _bau_dialog_verwerfen() -> void:
	baumodus = false
	raum_ziehen = false
	ausgewaehlter_raum = -1
	bau_fenster.controller.verwerfen()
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

func _patientendarstellung_zuruecksetzen() -> void:
	timeline.laden([])
	patienten = timeline.patienten
	for figur in patienten_figuren.values():
		figur.queue_free()
	patienten_figuren.clear()

func _start_pause() -> void:
	if not simulation_bereit:
		return
	if laeuft:
		simulation.Pausieren()
	else:
		simulation.Starten()

func _reset_simulation() -> void:
	if simulation_bereit:
		simulation.Zuruecksetzen()

func _geschwindigkeit_geaendert(wert: float) -> void:
	if simulation_bereit:
		simulation.GeschwindigkeitSetzen(wert)

func _simulation_zustand(zustand: Dictionary) -> void:
	var neuer_lauf := int(zustand["lauf"])
	if neuer_lauf != simulationslauf:
		simulationslauf = neuer_lauf
		ereignisse.clear()
		_patientendarstellung_zuruecksetzen()
	laufzeit = float(zustand["zeit"])
	geschwindigkeit = float(zustand["geschwindigkeit"])
	laeuft = bool(zustand["laeuft"])
	live_ereignisse = int(zustand["ereigniszahl"])
	wiedergabe_ende = float(zustand["dauer"])
	oeffnungsdauer = float(zustand["oeffnungsdauer"])
	simulationsminuten_pro_sekunde = float(zustand.get("minutenProSekunde", simulationsminuten_pro_sekunde))
	bedienleiste.wiedergabe_anzeigen(geschwindigkeit, laeuft, offline_modus)
	letzter_trace_status = "%s: %d Patienten, %d Ereignisse. %s" % ["Offline" if offline_modus else "WebSocket", patienten.size(), live_ereignisse, String(zustand.get("status", ""))]
	_aktualisiere_status()
	if not laeuft:
		_aktualisiere_patienten(0.0)

func _simulation_ereignis(ereignis: Dictionary) -> void:
	# Ereigniskette: SimulationsDaten.LogEvent -> C#-Bridge -> dieses Signal -> Timeline -> Figur.
	# PatientenTimeline wertet "betritt_klinik" aus; sie berechnet keine eigenen Ankunftszeiten.
	var zugeordnet := _ereignis_mit_layoutziel(ereignis)
	ereignisse.append(zugeordnet)
	# Nur bereits vom Kern erzeugte Ereignisse werden dargestellt.
	timeline.ereignis_hinzufuegen(zugeordnet)
	patienten = timeline.patienten
	_aktualisiere_patienten(0.0)

func _ereignis_mit_layoutziel(ereignis: Dictionary) -> Dictionary:
	var ergebnis: Dictionary = ereignis.duplicate(true)
	if not String(ergebnis.get("arbeitsplatzId", "")).is_empty():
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

func _aktualisiere_status() -> void:
	bedienleiste.uhr_anzeigen(laufzeit)
	status_label.text = letzter_trace_status
	if laufzeit > oeffnungsdauer and laufzeit < wiedergabe_ende:
		status_label.text = letzter_trace_status + " Ankunftszeitraum beendet; Originalnachlauf läuft."

func _position_patient(patient_id: String) -> Dictionary:
	return timeline.zustand(patient_id, laufzeit)
