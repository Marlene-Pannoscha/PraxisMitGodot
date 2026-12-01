extends Control

const RAND := Vector2(33, 11)
const UNTERER_RAND := 34.0
const ACHSENFARBE := Color("#40586a")
const RASTERFARBE := Color("#dce6ee")
const PLOTFLAECHE := Color("#f6f9fc")

var _punkte := PackedVector2Array()
var _dauer := 1.0
var _maximum := 1
var _farbe := Color("#255c89")

func _init() -> void:
	custom_minimum_size.y = 184
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func anzeigen(daten: Dictionary, dauer: float, farbe: Color) -> void:
	_punkte = daten["punkte"]
	_dauer = dauer if dauer > 0.0 else 1.0
	_maximum = maxi(1, int(daten["maximal"]))
	_farbe = farbe
	queue_redraw()

func _draw() -> void:
	var flaeche := Rect2(RAND, size - RAND - Vector2(30, UNTERER_RAND))
	if flaeche.size.x <= 0.0 or flaeche.size.y <= 0.0:
		return
	draw_rect(flaeche, PLOTFLAECHE)
	_achsen_zeichnen(flaeche)
	_verlauf_zeichnen(flaeche)

func _verlauf_zeichnen(flaeche: Rect2) -> void:
	var linie := PackedVector2Array()
	var fuellung := Color(_farbe, 0.13)
	for punkt in _punkte:
		var position := flaeche.position + Vector2(punkt.x / _dauer, 1.0 - punkt.y / _maximum) * flaeche.size
		if not linie.is_empty():
			var vorher := linie[-1]
			var stufenecke := Vector2(position.x, vorher.y)
			if flaeche.end.y > vorher.y and position.x > vorher.x:
				draw_rect(Rect2(vorher, Vector2(position.x - vorher.x, flaeche.end.y - vorher.y)), fuellung)
			linie.append(stufenecke)
		linie.append(position)
	if linie.size() > 1:
		draw_polyline(linie, _farbe, 2.5, true)

func _achsen_zeichnen(flaeche: Rect2) -> void:
	var font := get_theme_default_font()
	var schritt := maxi(1, ceili(float(_maximum) / 4.0))
	var raster := range(0, _maximum, schritt)
	raster.append(_maximum)
	for bestand in raster:
		var y := flaeche.end.y - float(bestand) / _maximum * flaeche.size.y
		draw_line(Vector2(flaeche.position.x, y), Vector2(flaeche.end.x, y), RASTERFARBE)
		draw_string(font, Vector2(4, y + 4), str(bestand), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ACHSENFARBE)
	var abschnitte := 4 if flaeche.size.x >= 410.0 else 2
	for tick in range(abschnitte + 1):
		var anteil := float(tick) / abschnitte
		var x := flaeche.position.x + anteil * flaeche.size.x
		draw_line(Vector2(x, flaeche.position.y), Vector2(x, flaeche.end.y), RASTERFARBE)
		var minute := _dauer * anteil
		var text := "%d min" % roundi(minute) if is_equal_approx(minute, roundf(minute)) else "%.1f min" % minute
		var breite := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(clampf(x - breite * 0.5, 0.0, size.x - breite), flaeche.end.y + 21),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ACHSENFARBE)
