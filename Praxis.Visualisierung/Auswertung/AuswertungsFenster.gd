extends AcceptDialog

const DIAGRAMM = preload("res://Auswertung/BestandsDiagramm.gd")
const VERGLEICHSDIAGRAMM = preload("res://Auswertung/RollenvergleichDiagramm.gd")
const AUSLASTUNGSDIAGRAMM = preload("res://Auswertung/PersonalAuslastungsDiagramm.gd")
const VERGLEICHSBRUECKE = preload("res://Anbindung/PersonalVergleichBridge.cs")
const STIL = preload("res://UI/OberflaechenStil.gd")
const TITEL := {"Rezeption": "Rezeption", "Schwester": "Schwestern", "Arzt": "Ärzte"}
const FENSTERGROESSE := Vector2i(1020, 690)
const FENSTERRAND := Vector2i(40, 76)

var _lauf := -1
var _hinweis: Label
var _karten := {}
var _vergleichsdaten: Array = []
var _vergleichsauswahl: OptionButton
var _vergleichsdiagramm: Control
var _ohne_auslastungsdiagramm: Control
var _mit_auslastungsdiagramm: Control
var _vergleichszahlen: Label
var _vergleichshinweis: Label
var _szenariohinweis: Label
var _vergleich_plan := {}
var _vergleich_ergebnisse: VBoxContainer
var _vergleich_berechnen: Button
var _vergleich_quelle: Label
var _vergleich_job := ""
var _vergleich_prozess := -1
var _vergleichsoptionen: Array = []
var _vergleich_ausgeschlossen := ""
var _auslastungstitel: Label

func _ready() -> void:
	title = "Simulationsauswertung"
	exclusive = true
	transient = true
	# Die Stationsreiter scrollen. Ihre Inhalte sollen die Fenstergröße nicht bestimmen.
	wrap_controls = false
	theme = _auswertungsthema()
	min_size = Vector2i(360, 280)
	get_ok_button().text = "Schließen"
	# Der Dialog begrenzt diese Huelle auf den Platz oberhalb seiner Schaltflaechen.
	# Lange, anfangs noch nicht umgebrochene Reiterinhalte duerfen sie nicht aufziehen.
	var inhaltsbereich := Control.new()
	inhaltsbereich.clip_contents = true
	add_child(inhaltsbereich)
	var inhalt := VBoxContainer.new()
	inhalt.add_theme_constant_override("separation", 10)
	inhaltsbereich.add_child(inhalt)
	inhalt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hinweis = Label.new()
	_hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hinweis.add_theme_color_override("font_color", Color("#526b7e"))
	inhalt.add_child(_hinweis)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inhalt.add_child(tabs)
	for station in TITEL:
		var tab := ScrollContainer.new()
		tab.name = TITEL[station]
		tab.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		tabs.add_child(tab)
		var stapel := VBoxContainer.new()
		stapel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stapel.add_theme_constant_override("separation", 10)
		tab.add_child(stapel)
		_karten[station] = {
			"warten": _diagramm_bauen(stapel, "Warteschlange", Color("#a44a16")),
			"service": _diagramm_bauen(stapel, "Laufende Bedienungen", Color("#176782")),
		}
	_vergleich_bauen(tabs)
	var legende := Label.new()
	legende.text = "Wartebereich inkl. Abbrüchen. Bis Bedienbeginn nur bediente Fälle inkl. Weg aus dem Wartebereich. Offene Intervalle zählen nur im Verlauf."
	legende.add_theme_font_size_override("font_size", 13)
	legende.add_theme_color_override("font_color", Color("#526b7e"))
	legende.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inhalt.add_child(legende)

func _vergleich_bauen(tabs: TabContainer) -> void:
	var tab := ScrollContainer.new()
	tab.name = "Rollenvergleich"
	tab.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tabs.add_child(tab)
	var stapel := VBoxContainer.new()
	stapel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stapel.add_theme_constant_override("separation", 12)
	tab.add_child(stapel)
	var quelle := Label.new()
	_vergleich_quelle = quelle
	quelle.text = "Personal und Raeume vor dem Start einstellen. Nach dem Lauf werden hier passende Personalvergleiche angeboten."
	quelle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quelle.add_theme_color_override("font_color", Color("#526b7e"))
	stapel.add_child(quelle)
	_vergleichsauswahl = OptionButton.new()
	_vergleichsauswahl.custom_minimum_size = Vector2(370, 36)
	for eintrag in _vergleichsdaten:
		var besetzung: Dictionary = eintrag["varianten"][0]["personal"]
		_vergleichsauswahl.add_item("%s · %dR/%dS/%dA" % [eintrag["szenario"],
			int(besetzung["Rezeption"]), int(besetzung["Schwester"]), int(besetzung["Arzt"])])
	_vergleichsauswahl.item_selected.connect(_vergleich_anzeigen)
	stapel.add_child(_vergleichsauswahl)
	_szenariohinweis = Label.new()
	_szenariohinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stapel.add_child(_szenariohinweis)
	_vergleich_berechnen = Button.new()
	_vergleich_berechnen.text = "Vergleiche für diese Ausgangskonfiguration berechnen"
	_vergleich_berechnen.disabled = true
	_vergleich_berechnen.pressed.connect(_vergleiche_berechnen)
	stapel.add_child(_vergleich_berechnen)
	_vergleich_ergebnisse = VBoxContainer.new()
	_vergleich_ergebnisse.add_theme_constant_override("separation", 12)
	stapel.add_child(_vergleich_ergebnisse)
	stapel = _vergleich_ergebnisse
	var karte := PanelContainer.new()
	karte.add_theme_stylebox_override("panel", STIL.flaeche("#ffffff", "#d9e4ec"))
	stapel.add_child(karte)
	var karteninhalt := VBoxContainer.new()
	karte.add_child(karteninhalt)
	var titel_label := Label.new()
	titel_label.text = "Änderung der mittleren Wartezeiten durch Rollenwechsel"
	titel_label.add_theme_font_size_override("font_size", 18)
	karteninhalt.add_child(titel_label)
	_vergleichsdiagramm = VERGLEICHSDIAGRAMM.new()
	karteninhalt.add_child(_vergleichsdiagramm)
	var auslastungstitel := Label.new()
	_auslastungstitel = auslastungstitel
	auslastungstitel.text = "Gesamtauslastung pro Person · 480 Minuten Öffnungszeit"
	auslastungstitel.add_theme_font_size_override("font_size", 18)
	stapel.add_child(auslastungstitel)
	var diagrammzeile := HBoxContainer.new()
	diagrammzeile.add_theme_constant_override("separation", 10)
	stapel.add_child(diagrammzeile)
	_ohne_auslastungsdiagramm = _auslastungskarte_bauen(diagrammzeile)
	_mit_auslastungsdiagramm = _auslastungskarte_bauen(diagrammzeile)
	_vergleichszahlen = Label.new()
	_vergleichszahlen.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vergleichszahlen.add_theme_font_size_override("font_size", 15)
	stapel.add_child(_vergleichszahlen)
	_vergleichshinweis = Label.new()
	_vergleichshinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vergleichshinweis.add_theme_color_override("font_color", Color("#526b7e"))
	stapel.add_child(_vergleichshinweis)
	if not _vergleichsdaten.is_empty():
		_vergleich_anzeigen(0)
	else:
		_vergleich_ergebnisse.hide()

func vergleich_vorbereiten(plan: Dictionary) -> void:
	_vergleich_abbrechen()
	_vergleich_plan = plan.duplicate(true)
	_vergleichsdaten.clear()
	_vergleich_ergebnisse.hide()
	_vergleichsauswahl.clear()
	var optionen = JSON.parse_string(VERGLEICHSBRUECKE.new().Optionen(JSON.stringify(plan)))
	if not optionen is Dictionary or optionen.has("fehler"):
		_vergleich_quelle.text = "Vergleich konnte nicht vorbereitet werden."
		return
	_vergleichsoptionen = optionen["szenarien"]
	_vergleich_ausgeschlossen = "\n".join(PackedStringArray(optionen["ausgeschlossen"]))
	for szenario in _vergleichsoptionen:
		_vergleichsauswahl.add_item(str(szenario["name"]))
	_vergleich_quelle.text = "Ausgangskonfiguration dieses abgeschlossenen Laufs · %.1f Minuten geöffnet. Die Vergleiche behalten die im Baumodus vorbereiteten Räume. Ein Zugang nutzt nur einen bereits freien geeigneten Platz bzw. Raum." % float(plan["oeffnungsdauerMinuten"])
	_szenariohinweis.text = _vergleich_ausgeschlossen
	_vergleich_berechnen.disabled = false

func _vergleiche_berechnen() -> void:
	if _vergleich_plan.is_empty() or _vergleich_prozess >= 0:
		return
	var ordner := "res://.godot/rollenvergleich" if OS.has_feature("editor") else "user://rollenvergleich"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ordner))
	_vergleich_job = ProjectSettings.globalize_path(ordner.path_join(str(Time.get_ticks_usec())))
	var datei := FileAccess.open(_vergleich_job + "-plan.json", FileAccess.WRITE)
	if datei == null:
		_szenariohinweis.text = "Vergleichseingabe konnte nicht gespeichert werden."
		return
	datei.store_string(JSON.stringify(_vergleich_plan))
	datei.close()
	var args := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--script", "res://Auswertung/VergleichWorker.gd", "--", _vergleich_job + "-plan.json", _vergleich_job + "-ergebnis.json"])
	_vergleich_prozess = OS.create_process(OS.get_executable_path(), args)
	_vergleich_berechnen.disabled = _vergleich_prozess >= 0
	_szenariohinweis.text = "Vergleiche werden berechnet …" if _vergleich_prozess >= 0 else "Vergleichsprozess konnte nicht gestartet werden."

func _process(_delta: float) -> void:
	if _vergleich_prozess < 0 or OS.is_process_running(_vergleich_prozess):
		return
	_vergleich_prozess = -1
	_vergleich_berechnen.disabled = false
	var datei := _vergleich_job + "-ergebnis.json"
	if not FileAccess.file_exists(datei):
		_szenariohinweis.text = "Der Vergleich konnte nicht berechnet werden."
		return
	var daten = JSON.parse_string(FileAccess.get_file_as_string(datei))
	if not daten is Dictionary:
		_szenariohinweis.text = "Die Vergleichsausgabe ist unvollständig. Bitte erneut berechnen."
		return
	vergleich_daten_laden(daten)

func vergleich_daten_laden(daten: Dictionary) -> void:
	if daten.has("fehler"):
		_szenariohinweis.text = "Vergleich fehlgeschlagen: " + str(daten["fehler"])
		return
	var auswahl := maxi(0, _vergleichsauswahl.selected)
	_vergleich_ausgeschlossen = "\n".join(PackedStringArray(daten.get("ausgeschlossen", [])))
	_vergleichsdaten = daten.get("resultate", [])
	_vergleichsauswahl.clear()
	for eintrag in _vergleichsdaten:
		eintrag["oeffnungsdauerMinuten"] = daten.get("oeffnungsdauerMinuten", 480)
		eintrag["seed"] = daten.get("seed", 42)
		var personal: Dictionary = eintrag["varianten"][0]["personal"]
		_vergleichsauswahl.add_item("%s · %dR/%dS/%dA" % [eintrag["szenario"], personal["Rezeption"], personal["Schwester"], personal["Arzt"]])
	if not _vergleichsdaten.is_empty():
		_vergleich_ergebnisse.show()
		auswahl = mini(auswahl, _vergleichsdaten.size() - 1)
		_vergleichsauswahl.select(auswahl)
		_vergleich_anzeigen(auswahl)

func _vergleich_abbrechen() -> void:
	if _vergleich_prozess >= 0 and OS.is_process_running(_vergleich_prozess):
		OS.kill(_vergleich_prozess)
	_vergleich_prozess = -1

func _exit_tree() -> void:
	_vergleich_abbrechen()

func _vergleich_anzeigen(index: int) -> void:
	if index < 0 or index >= _vergleichsdaten.size():
		if index >= 0 and index < _vergleichsoptionen.size():
			_szenariohinweis.text = str(_vergleichsoptionen[index].get("hinweis", "Ausgangsbesetzung dieses Laufs.")) + "\n" + _vergleich_ausgeschlossen
		return
	var varianten: Array = _vergleichsdaten[index]["varianten"]
	if varianten.size() != 2:
		return
	var ohne: Dictionary = varianten[0]
	var mit: Dictionary = varianten[1]
	_auslastungstitel.text = "Gesamtauslastung pro Person · %.1f Minuten Öffnungszeit" % float(_vergleichsdaten[index].get("oeffnungsdauerMinuten", 480))
	_szenariohinweis.text = str(_vergleichsdaten[index].get("hinweis", "")) + "\n" + _vergleich_ausgeschlossen
	_vergleichsdiagramm.anzeigen(ohne, mit, str(_vergleichsdaten[index]["szenario"]))
	_ohne_auslastungsdiagramm.anzeigen(ohne["personenauslastungProzent"], ohne["wegeauslastungProPersonProzent"], "Ohne Rollenwechsel")
	_mit_auslastungsdiagramm.anzeigen(mit["personenauslastungProzent"], mit["wegeauslastungProPersonProzent"], "Mit Rollenwechsel")
	var wartezeilen := PackedStringArray()
	for i in range(VERGLEICHSDIAGRAMM.SCHLUESSEL.size()):
		var schluessel: String = VERGLEICHSDIAGRAMM.SCHLUESSEL[i]
		wartezeilen.append("%s Ø: %s → %s min (n=%d → %d)" % [VERGLEICHSDIAGRAMM.BEZEICHNUNGEN[i],
			_wert_text(ohne[schluessel]), _wert_text(mit[schluessel]),
			int(ohne["messungen"][schluessel]), int(mit["messungen"][schluessel])])
	_vergleichszahlen.text = "\n".join(wartezeilen) + "\nAbgeschlossene Arztbehandlungen: %d → %d    |    Behandlungszeit Team: %.2f → %.2f %%    |    Bewegungszeit Team: %.2f → %.2f %%" % [
		int(ohne["arztAbgeschlossen"]), int(mit["arztAbgeschlossen"]),
		float(ohne["behandlungsauslastungProzent"]), float(mit["behandlungsauslastungProzent"]),
		float(ohne["wegeauslastungProzent"]), float(mit["wegeauslastungProzent"])]
	_vergleichshinweis.text = "Reihenfolge: ohne → mit Rollenwechsel. Gleiche Patienteneintritte, ein Seed. Das Zeitdiagramm zeigt ausschließlich Warten ohne Patientenwege und ohne Bedien-/Behandlungszeiten. Stationsmittelwerte gelten pro bedientem Besuch, einschließlich eines zweiten Rezeptionsbesuchs. Abgebrochene Wartevorgänge ohne Bedienbeginn gehen nicht in diese Mittelwerte ein. Bei unterschiedlichen Fallzahlen sind Mittelwerte nur eingeschränkt vergleichbar. Beide Auslastungsdiagramme zeigen weiterhin Behandlung plus Personalbewegung bezogen auf die Öffnungszeit. Aus einem Arbeitstag folgt keine allgemeine Auslastungsgrenze."

func _wert_text(wert) -> String:
	return "— (keine Fälle)" if wert == null else "%.2f" % float(wert)

func _auslastungskarte_bauen(eltern: HBoxContainer) -> Control:
	var karte := PanelContainer.new()
	karte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	karte.add_theme_stylebox_override("panel", STIL.flaeche("#ffffff", "#d9e4ec"))
	eltern.add_child(karte)
	var diagramm := AUSLASTUNGSDIAGRAMM.new()
	karte.add_child(diagramm)
	return diagramm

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
	_vergleich_abbrechen()
	_vergleich_plan.clear()
	_vergleichsdaten.clear()
	_vergleich_ergebnisse.hide()
	_vergleich_berechnen.disabled = true
	_lauf = -1
	hide()

func aktualisieren(lauf: int, daten: Dictionary) -> void:
	if _lauf == lauf:
		return
	_lauf = lauf
	_hinweis.text = "Abgeschlossener Lauf · %.1f min geöffnet · %.1f min Nachlauf" % [
		daten["oeffnungsdauer"], daten["nachlauf"]]
	for station in TITEL:
		var reihen: Dictionary = daten["stationen"][station]
		var zusatz := _dauertext("Bis Bedienbeginn", reihen["wartezeit_bis_beginn"])
		_zeige_reihe(_karten[station]["warten"], reihen["warten"], daten["dauer"], "Im Wartebereich", zusatz)
		_zeige_reihe(_karten[station]["service"], reihen["service"], daten["dauer"], "Bedienzeit")

func oeffnen() -> void:
	if _lauf < 0:
		return
	var verfuegbar := Vector2i(get_parent().get_viewport().get_visible_rect().size) - FENSTERRAND
	popup_centered(FENSTERGROESSE.min(verfuegbar).max(min_size))

func _zeige_reihe(karte: Dictionary, reihe: Dictionary, dauer: float, zeitname: String, zusatz := "") -> void:
	var text := "Ø %.2f Personen gleichzeitig   ·   Spitze %d" % [reihe["mittel_bestand"], reihe["maximal"]]
	text += "   |   " + _dauertext(zeitname, reihe["statistik"])
	if int(reihe["offen"]) > 0:
		text += "   |   Offen bei Laufende: %d" % reihe["offen"]
	if not zusatz.is_empty():
		text += "\n" + zusatz
	karte["kennzahlen"].text = text
	karte["diagramm"].anzeigen(reihe, dauer, karte["farbe"])

func _dauertext(zeitname: String, statistik: Dictionary) -> String:
	if int(statistik["anzahl"]) == 0:
		return zeitname + ": keine abgeschlossenen Intervalle"
	return "%s Ø %.2f min, max. %.2f min (n=%d)" % [
		zeitname, statistik["mittelwert"], statistik["maximum"], statistik["anzahl"]]
