extends RefCounted
## Erzeugt die Bedienleiste und meldet Benutzeraktionen an den Aufrufer.
const STIL = preload("res://UI/OberflaechenStil.gd")

signal modus_geaendert(index: int)
signal personal_angefordert
signal baumodus_angefordert
signal start_pause_angefordert
signal reset_angefordert
signal geschwindigkeit_geaendert(wert: float)
signal kamera_reset_angefordert
signal auswertung_angefordert
signal schnelllauf_angefordert

var modus_auswahl: OptionButton
var personal_button: Button
var statistik_label: Label
var play_button: Button
var reset_button: Button
var speed_label: Label
var speed_slider: HSlider
var zeit_label: Label
var status_label: Label
var auswertung_button: Button
var schnelllauf_button: Button

func bauen(haupt: Control) -> void:
	haupt.theme = STIL.erstellen()
	var hintergrund := ColorRect.new()
	hintergrund.color = Color("#edf3f7")
	hintergrund.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hintergrund.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hintergrund.z_index = -2
	haupt.add_child(hintergrund)
	var kopf := VBoxContainer.new()
	kopf.position = Vector2(24, 18)
	kopf.add_theme_constant_override("separation", 4)
	haupt.add_child(kopf)
	var titel := Label.new()
	titel.text = "Arztpraxis"
	titel.add_theme_font_size_override("font_size", 28)
	kopf.add_child(titel)
	var untertitel := Label.new()
	untertitel.text = "3D-Simulation  ·  Rechte Maustaste: drehen  ·  Mausrad: Zoom"
	untertitel.add_theme_font_size_override("font_size", 13)
	untertitel.add_theme_color_override("font_color", Color("#60778b"))
	kopf.add_child(untertitel)
	# Gemeinsame Zeile statt einzeln positionierter, ueberlappender Buttons.
	var werkzeuge := HBoxContainer.new()
	werkzeuge.position = Vector2(656, 30)
	werkzeuge.add_theme_constant_override("separation", 10)
	haupt.add_child(werkzeuge)
	modus_auswahl = OptionButton.new()
	modus_auswahl.custom_minimum_size = Vector2(250, 44)
	modus_auswahl.add_item("Offline · direkt in Godot")
	modus_auswahl.add_item("WebSocket · Server")
	modus_auswahl.tooltip_text = "Datenquelle der Simulation auswählen"
	modus_auswahl.item_selected.connect(modus_geaendert.emit)
	werkzeuge.add_child(modus_auswahl)
	personal_button = _button("Personal einstellen", Vector2(190, 44))
	personal_button.tooltip_text = "Personalzahlen und manuelle Einsatzrollen für den nächsten Lauf einstellen"
	personal_button.pressed.connect(personal_angefordert.emit)
	werkzeuge.add_child(personal_button)
	var bau_schalter := _button("Baumodus", Vector2(142, 44))
	bau_schalter.tooltip_text = "Räume und Arbeitsplätze bearbeiten"
	bau_schalter.pressed.connect(baumodus_angefordert.emit)
	werkzeuge.add_child(bau_schalter)
	# Rahmen fangen keine Mausereignisse ab; die 3D-Flaeche bleibt gleich gross.
	_karte(haupt, Rect2(20, 108, 1240, 514))
	_karte(haupt, Rect2(22, 634, 1236, 40))
	statistik_label = Label.new()
	statistik_label.position = Vector2(38, 642)
	statistik_label.add_theme_font_size_override("font_size", 14)
	haupt.add_child(statistik_label)
	var steuerung := HBoxContainer.new()
	steuerung.position = Vector2(22, 690)
	steuerung.size = Vector2(1236, 44)
	steuerung.add_theme_constant_override("separation", 12)
	haupt.add_child(steuerung)
	play_button = _button("Start", Vector2(90, 44))
	STIL.primaer(play_button)
	play_button.pressed.connect(start_pause_angefordert.emit)
	steuerung.add_child(play_button)
	reset_button = _button("Reset", Vector2(74, 44))
	reset_button.tooltip_text = "Aktuellen Simulationslauf zurücksetzen"
	reset_button.pressed.connect(reset_angefordert.emit)
	steuerung.add_child(reset_button)
	speed_label = Label.new()
	speed_label.text = "Geschwindigkeit: 1.00x"
	speed_label.custom_minimum_size = Vector2(153, 44)
	speed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	speed_label.add_theme_font_size_override("font_size", 14)
	steuerung.add_child(speed_label)
	speed_slider = HSlider.new()
	speed_slider.min_value = 0.5
	speed_slider.max_value = 5.0
	speed_slider.step = 0.25
	speed_slider.value = 1.0
	speed_slider.custom_minimum_size = Vector2(116, 44)
	speed_slider.tooltip_text = "Wiedergabegeschwindigkeit: 0,5× bis 5×"
	speed_slider.value_changed.connect(geschwindigkeit_geaendert.emit)
	steuerung.add_child(speed_slider)
	var abstand := Control.new()
	abstand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	steuerung.add_child(abstand)
	zeit_label = Label.new()
	zeit_label.text = "Simulation: 00:00:00 | Praxis: 08:00:00"
	zeit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	zeit_label.add_theme_font_size_override("font_size", 14)
	steuerung.add_child(zeit_label)
	var kamera_button := _button("Ansicht zurücksetzen", Vector2(184, 44))
	kamera_button.pressed.connect(kamera_reset_angefordert.emit)
	steuerung.add_child(kamera_button)
	auswertung_button = _button("Auswertung", Vector2(118, 44))
	auswertung_button.tooltip_text = "Diagramme des abgeschlossenen Simulationslaufs"
	auswertung_button.disabled = true
	auswertung_button.pressed.connect(auswertung_angefordert.emit)
	steuerung.add_child(auswertung_button)
	schnelllauf_button = _button("Nur Simulation", Vector2(130, 44))
	schnelllauf_button.tooltip_text = "Offline-Tag ab 08:00 Uhr ohne Animation ausführen und die Auswertung öffnen"
	schnelllauf_button.disabled = true
	schnelllauf_button.pressed.connect(schnelllauf_angefordert.emit)
	steuerung.add_child(schnelllauf_button)
	status_label = Label.new()
	status_label.position = Vector2(24, 752)
	status_label.size = Vector2(1232, 40)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color("#60778b"))
	haupt.add_child(status_label)

static func _button(text: String, mindestgroesse: Vector2) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = mindestgroesse
	return button

static func _karte(haupt: Control, bereich: Rect2) -> void:
	var panel := Panel.new()
	panel.position = bereich.position
	panel.size = bereich.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", STIL.flaeche("#ffffff", "#d6e2eb"))
	haupt.add_child(panel)

func wiedergabe_anzeigen(geschwindigkeit: float, laeuft: bool, offline: bool) -> void:
	speed_slider.set_value_no_signal(geschwindigkeit)
	speed_label.text = "Geschwindigkeit: %.2fx" % geschwindigkeit
	play_button.text = ("Pause" if offline else "Stop") if laeuft else "Start"

func uhr_anzeigen(minute: float) -> void:
	var sekunden := int(minute * 60.0)
	zeit_label.text = "Simulation: %s | Praxis: %s" % [_uhrzeit(sekunden), _uhrzeit(sekunden + 8 * 3600)]

static func _uhrzeit(sekunden: int) -> String:
	@warning_ignore("integer_division")
	return "%02d:%02d:%02d" % [sekunden / 3600, sekunden / 60 % 60, sekunden % 60]

func patientenstatistik_anzeigen(zustaende: Array[Dictionary]) -> void:
	var warten := 0
	var in_behandlung := 0
	for info in zustaende:
		if info["richtung"] != Vector2.ZERO:
			continue
		var station: String = info["station"]
		if "Warten" in station or "Wartezimmer" in station:
			warten += 1
		elif station in ["Arzt", "Schwester", "Rezeption"]:
			in_behandlung += 1
	statistik_label.text = "In der Praxis: %d   |   an Wartepositionen: %d   |   an Stationen: %d" % [zustaende.size(), warten, in_behandlung]
