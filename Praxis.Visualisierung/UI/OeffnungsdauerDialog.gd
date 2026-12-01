extends ConfirmationDialog

signal start_bestaetigt(stunden: float, schnell: bool)

const STIL = preload("res://UI/OberflaechenStil.gd")

var stunden_feld: LineEdit
var _schnell := false
var _meldung: Label

func _ready() -> void:
	title = "Öffnungsdauer der Praxis"
	exclusive = true
	transient = true
	wrap_controls = false
	dialog_hide_on_ok = false
	theme = STIL.erstellen()
	get_cancel_button().text = "Abbrechen"
	STIL.primaer(get_ok_button())
	confirmed.connect(_bestaetigen)
	canceled.connect(hide)
	var inhalt := VBoxContainer.new()
	inhalt.add_theme_constant_override("separation", 12)
	add_child(inhalt)
	var frage := Label.new()
	frage.text = "Wie viele Stunden soll die Praxis ab 08:00 Uhr geöffnet sein?"
	frage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inhalt.add_child(frage)
	stunden_feld = LineEdit.new()
	stunden_feld.placeholder_text = "Stunden, z. B. 7,5"
	stunden_feld.select_all_on_focus = true
	stunden_feld.text_submitted.connect(func(_text: String) -> void: _bestaetigen())
	inhalt.add_child(stunden_feld)
	var hinweis := Label.new()
	hinweis.text = "Auch Teilstunden sind möglich. Aufnahmestopp und Nachlauf folgen der Simulationskonfiguration."
	hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inhalt.add_child(hinweis)
	_meldung = Label.new()
	_meldung.add_theme_color_override("font_color", Color("#a12626"))
	_meldung.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inhalt.add_child(_meldung)

func oeffnen(stunden: float, schnell: bool) -> void:
	_schnell = schnell
	_meldung.text = ""
	stunden_feld.text = str(stunden).replace(".", ",")
	get_ok_button().text = "Nur Simulation starten" if schnell else "Simulation starten"
	popup_centered(Vector2i(530, 290))
	stunden_feld.grab_focus()

func fehler_anzeigen(text: String) -> void:
	_meldung.text = text

func _bestaetigen() -> void:
	if not visible:
		return
	var text := stunden_feld.text.strip_edges().replace(",", ".")
	if not text.is_valid_float():
		fehler_anzeigen("Bitte eine gültige Stundenzahl eingeben.")
		return
	start_bestaetigt.emit(text.to_float(), _schnell)
