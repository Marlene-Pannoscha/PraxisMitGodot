extends AcceptDialog

const AUSWERTUNG = preload("res://Auswertung/StationsAuswertung.gd")
const DIAGRAMM = preload("res://Auswertung/BestandsDiagramm.gd")
const STIL = preload("res://UI/OberflaechenStil.gd")
const TITEL := {"Rezeption": "Rezeption", "Schwester": "Schwestern", "Arzt": "Ärzte"}
const FENSTERGROESSE := Vector2i(1020, 690)
const FENSTERRAND := Vector2i(40, 76)

var _lauf := -1
var _hinweis: Label
var _karten := {}

func _ready() -> void:
	title = "Simulationsauswertung"
	exclusive = true
	transient = true
	# Die Stationsreiter scrollen. Ihre Inhalte sollen die Fenstergröße nicht bestimmen.
	wrap_controls = false
	theme = _auswertungsthema()
	min_size = Vector2i(360, 280)
	get_ok_button().text = "Schließen"
	var inhalt := VBoxContainer.new()
	inhalt.add_theme_constant_override("separation", 10)
	add_child(inhalt)
	_hinweis = Label.new()
	_hinweis.add_theme_color_override("font_color", Color("#526b7e"))
	inhalt.add_child(_hinweis)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inhalt.add_child(tabs)
	for station in AUSWERTUNG.STATIONEN:
		var tab := ScrollContainer.new()
		tab.name = TITEL[station]
		tab.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(tab)
		var stapel := VBoxContainer.new()
		stapel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stapel.add_theme_constant_override("separation", 10)
		tab.add_child(stapel)
		_karten[station] = {
			"warten": _diagramm_bauen(stapel, "Warteschlange", Color("#a44a16")),
			"service": _diagramm_bauen(stapel, "Laufende Bedienungen", Color("#176782")),
		}
	var legende := Label.new()
	legende.text = "Wartebereich inkl. Abbrüchen. Bis Bedienbeginn nur bediente Fälle inkl. Weg aus dem Wartebereich. Offene Intervalle zählen nur im Verlauf."
	legende.add_theme_font_size_override("font_size", 13)
	legende.add_theme_color_override("font_color", Color("#526b7e"))
	legende.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inhalt.add_child(legende)

func _diagramm_bauen(eltern: VBoxContainer, bezeichnung: String, farbe: Color) -> Dictionary:
	var karte := PanelContainer.new()
	karte.add_theme_stylebox_override("panel", STIL.flaeche("#ffffff", "#d9e4ec"))
	eltern.add_child(karte)
	var zeilen := VBoxContainer.new()
	zeilen.add_theme_constant_override("separation", 3)
	karte.add_child(zeilen)
	var kopf := Label.new()
	kopf.text = bezeichnung
	kopf.add_theme_font_size_override("font_size", 17)
	kopf.add_theme_color_override("font_color", farbe)
	zeilen.add_child(kopf)
	var kennzahlen := Label.new()
	kennzahlen.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kennzahlen.add_theme_font_size_override("font_size", 14)
	zeilen.add_child(kennzahlen)
	var diagramm := DIAGRAMM.new()
	zeilen.add_child(diagramm)
	return {"kennzahlen": kennzahlen, "diagramm": diagramm, "farbe": farbe}

func _auswertungsthema() -> Theme:
	var layout := STIL.erstellen()
	var panel := STIL.flaeche("#eef4f8", "#d6e2eb")
	panel.set_content_margin_all(10)
	layout.set_stylebox("panel", "TabContainer", panel)
	layout.set_stylebox("tab_selected", "TabContainer", STIL.flaeche("#ffffff", "#9ebaca"))
	layout.set_stylebox("tab_unselected", "TabContainer", STIL.flaeche("#e6edf3"))
	layout.set_stylebox("tab_hovered", "TabContainer", STIL.flaeche("#dbeaf2", "#a9c2d0"))
	for zustand in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		layout.set_color(zustand, "TabContainer", Color("#24465c"))
	return layout

func zuruecksetzen() -> void:
	_lauf = -1
	hide()

func aktualisieren(lauf: int, ereignisse: Array, ende: float, oeffnungsdauer: float) -> void:
	if _lauf == lauf:
		return
	var daten := AUSWERTUNG.berechnen(ereignisse, ende)
	_lauf = lauf
	_hinweis.text = "Abgeschlossener Lauf · %.1f min geöffnet · %.1f min Nachlauf" % [
		oeffnungsdauer, maxf(0.0, float(daten["dauer"]) - oeffnungsdauer)]
	for station in AUSWERTUNG.STATIONEN:
		var reihen: Dictionary = daten["stationen"][station]
		var zusatz := _dauertext("Bis Bedienbeginn", reihen["bis_beginn"])
		_zeige_reihe(_karten[station]["warten"], reihen["warten"], daten["dauer"], "Im Wartebereich", zusatz)
		_zeige_reihe(_karten[station]["service"], reihen["service"], daten["dauer"], "Bedienzeit")

func oeffnen() -> void:
	if _lauf < 0:
		return
	var verfuegbar := Vector2i(get_parent().get_viewport().get_visible_rect().size) - FENSTERRAND
	popup_centered(FENSTERGROESSE.min(verfuegbar).max(min_size))

func _zeige_reihe(karte: Dictionary, reihe: Dictionary, dauer: float, zeitname: String, zusatz := "") -> void:
	var text := "Ø %.2f Personen gleichzeitig   ·   Spitze %d" % [reihe["mittel_bestand"], reihe["maximal"]]
	text += "   |   " + _dauertext(zeitname, reihe["dauern"])
	if int(reihe["offen"]) > 0:
		text += "   |   Offen bei Laufende: %d" % reihe["offen"]
	if not zusatz.is_empty():
		text += "\n" + zusatz
	karte["kennzahlen"].text = text
	karte["diagramm"].anzeigen(reihe, dauer, karte["farbe"])

func _dauertext(zeitname: String, folgen: PackedFloat64Array) -> String:
	if folgen.is_empty():
		return zeitname + ": keine abgeschlossenen Intervalle"
	var summe := 0.0
	var maximum := 0.0
	for minuten in folgen:
		summe += minuten
		maximum = maxf(maximum, minuten)
	return "%s Ø %.2f min, max. %.2f min (n=%d)" % [zeitname, summe / folgen.size(), maximum, folgen.size()]
