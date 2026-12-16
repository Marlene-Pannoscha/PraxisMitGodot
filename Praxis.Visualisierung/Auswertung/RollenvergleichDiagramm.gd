extends Control
## Veränderung der reinen mittleren Wartezeiten (mit minus ohne).
## Patientenwege sowie Bedien- und Behandlungszeiten sind nicht enthalten.
## Die Klassenattribute halten beide Varianten und den Szenarionamen bereit.
## Berechnungen der Simulation bleiben außerhalb dieser reinen Darstellungsklasse.

const BEZEICHNUNGEN := ["Rezeption", "Schwester", "Arzt"]
const SCHLUESSEL := ["reineWartezeitRezeption", "reineWartezeitSchwester", "reineWartezeitArzt"]
const GRUEN := Color("#238356")
const ORANGE := Color("#bf6730")
const ACHSE := Color("#a9bac6")
const TEXT := Color("#294457")

var _ohne: Dictionary = {}
var _mit: Dictionary = {}
var _szenario := ""

func _init() -> void:
	custom_minimum_size = Vector2(420, 213)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func anzeigen(ohne: Dictionary, mit: Dictionary, szenario: String) -> void:
	_ohne = ohne
	_mit = mit
	_szenario = szenario
	queue_redraw()

func _draw() -> void:
	if _ohne.is_empty() or _mit.is_empty():
		return
	var font := get_theme_default_font()
	var links := 132.0
	var rechts := size.x - 105.0
	var mitte := (links + rechts) * 0.5
	var halbbreite := (rechts - links) * 0.5
	var maximum := 1.0
	for schluessel in SCHLUESSEL:
		if _mit.get(schluessel) != null and _ohne.get(schluessel) != null:
			maximum = maxf(maximum, absf(float(_mit[schluessel]) - float(_ohne[schluessel])))
	maximum = ceilf(maximum)
	var oben := 36.0
	var unten := 156.0
	draw_line(Vector2(mitte, oben - 12), Vector2(mitte, unten), ACHSE, 1.5)
	draw_string(font, Vector2(links, 20), "kürzer", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, GRUEN)
	draw_string(font, Vector2(mitte - 18, 20), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	draw_string(font, Vector2(rechts - 40, 20), "länger", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ORANGE)
	for i in range(SCHLUESSEL.size()):
		var y := oben + i * 43.0
		draw_string(font, Vector2(4, y + 14), BEZEICHNUNGEN[i], HORIZONTAL_ALIGNMENT_LEFT, 125, 14, TEXT)
		if _mit.get(SCHLUESSEL[i]) == null or _ohne.get(SCHLUESSEL[i]) == null:
			draw_string(font, Vector2(links, y + 14), "kein Vergleich: keine bedienten Fälle", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
			continue
		var wert := float(_mit[SCHLUESSEL[i]]) - float(_ohne[SCHLUESSEL[i]])
		var ende := mitte + wert / maximum * (halbbreite - 9.0)
		var balken := Rect2(Vector2(minf(mitte, ende), y), Vector2(absf(ende - mitte), 19))
		if absf(wert) >= 0.005:
			draw_rect(balken, GRUEN if wert < 0.0 else ORANGE)
		var zahl := "%+.2f min" % wert if absf(wert) >= 0.005 else "0.00 min"
		draw_string(font, Vector2(rechts + 10, y + 15), zahl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	draw_string(font, Vector2(links, 181), "Reine Wartezeit: mit Rollenwechsel minus ohne Rollenwechsel", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	draw_string(font, Vector2(4, 205), "Szenario: %s · ein Arbeitstag, Seed 42" % _szenario,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
