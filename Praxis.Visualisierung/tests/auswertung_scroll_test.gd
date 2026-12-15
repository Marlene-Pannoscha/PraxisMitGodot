extends SceneTree

const FENSTER = preload("res://Auswertung/AuswertungsFenster.gd")
var _fehler := 0

func _initialize() -> void:
	call_deferred("_testen")

func _pruefe(bedingung: bool, meldung: String) -> void:
	if not bedingung:
		push_error(meldung)
		_fehler += 1

func _testen() -> void:
	var fenster := FENSTER.new()
	root.add_child(fenster)
	fenster.vergleich_daten_laden(JSON.parse_string(FileAccess.get_file_as_string("res://Auswertung/Messwerte-Rollenvergleich-Aktuell.json")))
	fenster.popup(Rect2i(0, 0, 1020, 690))
	# Headless hat keinen nutzbaren Bildschirm fuer die Popup-Groessenbegrenzung.
	fenster.size = Vector2i(1020, 690)
	var tabs: TabContainer = fenster.find_children("*", "TabContainer", true, false)[0]
	tabs.current_tab = 3
	for i in range(8):
		await process_frame
	var tab: ScrollContainer = tabs.get_tab_control(3)
	_pruefe(tab.get_v_scroll_bar().visible, "Rollenvergleich zeigt bei Ueberlaenge eine Scrollleiste")
	_pruefe(tab.get_global_rect().end.y < fenster.get_ok_button().get_global_rect().position.y,
		"Der Reiter endet oberhalb von Schliessen")
	var maus := InputEventMouseMotion.new()
	maus.position = fenster.get("_vergleichsdiagramm").get_global_rect().get_center()
	fenster.push_input(maus, true)
	await process_frame
	var rad := InputEventMouseButton.new()
	rad.position = maus.position
	rad.button_index = MOUSE_BUTTON_WHEEL_DOWN
	rad.pressed = true
	fenster.push_input(rad, true)
	await process_frame
	_pruefe(tab.scroll_vertical > 0, "Mausrad ueber dem Diagramm scrollt den Reiter")
	tab.scroll_vertical = 100000
	await process_frame
	_pruefe(tab.get_global_rect().encloses(fenster.get("_vergleichshinweis").get_global_rect()),
		"Der letzte Ergebnishinweis ist nach Scrollen ganz sichtbar")
	fenster.size = Vector2i(610, 470)
	for i in range(8):
		await process_frame
	_pruefe(tab.get_v_scroll_bar().visible and tab.get_h_scroll_bar().visible,
		"Im kleinen Fenster sind beide Scrollrichtungen erreichbar")
	fenster.queue_free()
	await process_frame
	print("AUSWERTUNG SCROLLEN: ", "BESTANDEN" if _fehler == 0 else "FEHLGESCHLAGEN")
	quit(0 if _fehler == 0 else 1)
