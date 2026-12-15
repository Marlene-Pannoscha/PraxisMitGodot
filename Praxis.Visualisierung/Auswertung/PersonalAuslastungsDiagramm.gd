extends Control
## Gestapelte Auslastung pro Person für eine Variante des Szenarienvergleichs.
## Die Klassenattribute speichern die angezeigten Daten. anzeigen() aktualisiert sie;
## _draw() zeichnet daraus die Balken direkt mit den Godot-Zeichenbefehlen.

const BEHANDLUNG := Color("#4d86b4")
const BEWEGUNG := Color("#d28a3b")
const TEXT := Color("#294457")
const ACHSE := Color("#bbcbd5")

var _behandlung: Dictionary = {}
var _bewegung: Dictionary = {}
var _titel := ""
var _personen: Array = []

func _init() -> void:
	custom_minimum_size = Vector2(420, 390)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

func anzeigen(behandlung: Dictionary, bewegung: Dictionary, titel: String) -> void:
	_behandlung = behandlung
	_bewegung = bewegung
	_titel = titel
	_personen = behandlung.keys()
	_personen.sort()
	queue_redraw()

func _draw() -> void:
	if _personen.is_empty():
		return
	var font := get_theme_default_font()
	var links := 49.0
	var rechts := size.x - 14.0
	var oben := 80.0
	var unten := size.y - 100.0
	var hoehe := maxf(1.0, unten - oben)
	var schritt := (rechts - links) / _personen.size()
	var balkenbreite := minf(46.0, schritt * 0.6)
	draw_string(font, Vector2(4, 20), _titel, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TEXT)
	draw_rect(Rect2(4, 32, 12, 10), BEHANDLUNG)
	draw_string(font, Vector2(21, 42), "Behandlungszeit (B)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	draw_rect(Rect2(202, 32, 12, 10), BEWEGUNG)
	draw_string(font, Vector2(219, 42), "Bewegungszeit (W)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	draw_string(font, Vector2(4, 65), "Auslastung (%)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	# Beide Varianten verwenden dieselbe Skala von 0 bis 100 Prozent.
	for prozent in range(0, 101, 20):
		var y := unten - prozent / 100.0 * hoehe
		draw_line(Vector2(links, y), Vector2(rechts, y), ACHSE.lightened(0.55), 1.0)
		draw_string(font, Vector2(4, y + 4), str(prozent), HORIZONTAL_ALIGNMENT_RIGHT, links - 12, 11, TEXT)
	draw_line(Vector2(links, oben), Vector2(links, unten), ACHSE)
	draw_line(Vector2(links, unten), Vector2(rechts, unten), ACHSE)
	for i in range(_personen.size()):
		var id: String = str(_personen[i])
		var feld_x := links + i * schritt
		var x := feld_x + (schritt - balkenbreite) * 0.5
		var behandlung := float(_behandlung[id])
		var bewegung := float(_bewegung.get(id, 0.0))
		var b_hoehe := behandlung / 100.0 * hoehe
		var w_hoehe := bewegung / 100.0 * hoehe
		if behandlung > 0.0:
			draw_rect(Rect2(x, unten - b_hoehe, balkenbreite, b_hoehe), BEHANDLUNG)
		if bewegung > 0.0:
			draw_rect(Rect2(x, unten - b_hoehe - w_hoehe, balkenbreite, w_hoehe), BEWEGUNG)
		draw_string(font, Vector2(feld_x, unten - b_hoehe - w_hoehe - 7), "%.1f %%" % (behandlung + bewegung),
			HORIZONTAL_ALIGNMENT_CENTER, schritt, 12, TEXT)
		draw_string(font, Vector2(feld_x, unten + 22), id, HORIZONTAL_ALIGNMENT_CENTER, schritt, 13, TEXT)
		# Kleine Bewegungsanteile werden exakt gezeichnet und zusaetzlich beziffert.
		draw_string(font, Vector2(feld_x, unten + 43), "B: %.1f %%" % behandlung,
			HORIZONTAL_ALIGNMENT_CENTER, schritt, 11, BEHANDLUNG)
		draw_string(font, Vector2(feld_x, unten + 60), "W: %.2f %%" % bewegung,
			HORIZONTAL_ALIGNMENT_CENTER, schritt, 11, BEWEGUNG.darkened(0.2))
	draw_string(font, Vector2(4, size.y - 8), "Gesamtauslastung = Behandlung + Bewegung", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
