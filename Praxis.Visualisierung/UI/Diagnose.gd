extends MenuButton

const FELDER := ["aktiv", "plaetze", "rollen", "listen", "pause", "log"]
var bridge: Node

func _ready() -> void:
	text = "Diagnose"
	custom_minimum_size = Vector2(118, 44)
	tooltip_text = "F8 schaltet die Personalprüfungen ein oder aus"
	var menue := get_popup()
	menue.hide_on_checkable_item_selection = false
	for titel in ["Assertions aktivieren     F8", "Arbeitsplatzreservierungen", "Personalqualifikationen",
			"Idle-Queue-Konsistenz", "Bei Verletzung pausieren", "Prüfungen protokollieren"]:
		menue.add_check_item(titel)
	menue.set_item_tooltip(4, "Vorlauf und Schnelllauf brechen bei einer Verletzung ab.")
	menue.set_item_tooltip(5, "Jeden geprüften Schritt in die Godot-Konsole schreiben")
	menue.add_separator()
	menue.add_item("Geprüfte Schritte")
	menue.add_item("Verletzungen")
	menue.set_item_disabled(7, true)
	menue.set_item_disabled(8, true)
	menue.index_pressed.connect(_umschalten)
	menue.about_to_popup.connect(_aktualisieren)
	menue.window_input.connect(_taste)

func verbinden(simulation: Node) -> void:
	get_popup().hide()
	bridge = simulation
	disabled = not bridge.has_method("DiagnoseLesen")
	if disabled:
		text = "Diagnose"
	else:
		_aktualisieren()

func _input(event: InputEvent) -> void:
	if not get_popup().visible:
		_taste(event)

func _taste(event: InputEvent) -> void:
	if disabled or not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_F8:
		return
	_umschalten(0)
	if get_popup().visible:
		get_popup().set_input_as_handled()
	else:
		get_viewport().set_input_as_handled()

func _umschalten(index: int) -> void:
	if index == 0:
		bridge.AssertionsSetzen(not bridge.AssertionsAktivLesen())
	else:
		var daten: Dictionary = bridge.DiagnoseLesen()
		var feld: String = FELDER[index]
		daten[feld] = not daten[feld]
		bridge.DiagnoseSetzen(daten.plaetze, daten.rollen, daten.listen, daten.pause, daten.log)
	_aktualisieren()

func _process(_delta: float) -> void:
	if not disabled and get_popup().visible:
		_aktualisieren()

func _aktualisieren() -> void:
	var daten: Dictionary = bridge.DiagnoseLesen()
	text = "Diagnose ✓" if daten.aktiv and (daten.plaetze or daten.rollen or daten.listen) else "Diagnose"
	var menue := get_popup()
	for i in FELDER.size():
		menue.set_item_checked(i, daten[FELDER[i]])
		menue.set_item_disabled(i, i > 0 and not daten.aktiv)
	menue.set_item_text(7, "Geprüfte Schritte   %d" % daten.schritte)
	menue.set_item_text(8, "Verletzungen   %d" % daten.fehler)
	menue.set_item_tooltip(8, daten.meldung)
