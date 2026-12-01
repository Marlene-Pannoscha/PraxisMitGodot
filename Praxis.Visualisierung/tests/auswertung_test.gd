extends SceneTree

const AUSWERTUNG = preload("res://Anbindung/StationsberichtBridge.cs")
const HAUPTSZENE = preload("res://Main.tscn")

var _fehler := 0

func _initialize() -> void:
	call_deferred("_testen")

func _pruefe(bedingung: bool, meldung: String) -> void:
	if not bedingung:
		push_error(meldung)
		_fehler += 1

func _ereignis(minute: float, typ: String, id: int = 1) -> Dictionary:
	return {"zeit": minute, "eventTyp": typ, "patientId": id}

func _pruefe_kennzahlen() -> void:
	var daten := AUSWERTUNG.new().Berechnen([
		_ereignis(1, "betritt_rezeption_warteschlange"),
		_ereignis(2, "betritt_rezeption_warteschlange", 2),
		_ereignis(3, "betritt_rezeption"),
		_ereignis(3, "startet_rezeption"),
		_ereignis(4, "bricht_ab_wegen_feierabend_rezeption", 2),
		_ereignis(5, "beendet_rezeption"),
		_ereignis(6, "betritt_wartezimmer_schwester"),
		_ereignis(7, "betritt_schwester_warteschlange"),
		_ereignis(8, "verlaesst_wartezimmer_schwester"),
		_ereignis(9, "startet_schwester_prozess"),
		_ereignis(9, "schwester_frei", 3),
		_ereignis(10, "startet_schwester_prozess", 3),
	], 10.0, 7.0)
	var rezeption: Dictionary = daten["stationen"]["Rezeption"]
	_pruefe(rezeption["warten"]["dauern"] == PackedFloat64Array([2.0, 2.0]), "Wartezeiten einschließlich Abbruch")
	_pruefe(is_equal_approx(rezeption["warten"]["mittel_bestand"], 0.4) and rezeption["warten"]["maximal"] == 2,
		"Zeitgewichteter und maximaler Warteschlangenbestand")
	_pruefe(rezeption["service"]["dauern"] == PackedFloat64Array([2.0]), "Bedienzeit aus Start und Ende")
	_pruefe(rezeption["bis_beginn"] == PackedFloat64Array([2.0]), "Abbruch zählt nur beim Wartebereich")
	_pruefe(daten["nachlauf"] == 3.0 and rezeption["wartezeit_bis_beginn"]["mittelwert"] == 2.0,
		"Nachlauf und Dauerstatistik kommen fertig aus dem Kern")
	var schwester: Dictionary = daten["stationen"]["Schwester"]
	_pruefe(schwester["warten"]["dauern"] == PackedFloat64Array([2.0]), "Wartebeginn wird nicht doppelt gezählt")
	_pruefe(schwester["bis_beginn"] == PackedFloat64Array([3.0, 1.0]), "Kernwartezeit enthält Wegezeit und Direktzugang")
	_pruefe(schwester["service"]["offen"] == 2 and schwester["service"]["dauern"].is_empty(),
		"Offene Behandlungen bilden keine abgeschlossene Dauer")
	_pruefe(daten["stationen"]["Arzt"]["warten"]["maximal"] == 0, "Leere Station bleibt auswertbar")

func _testen() -> void:
	_pruefe_kennzahlen()
	for pfad in OS.get_cmdline_user_args():
		_pruefe_kernreferenz(pfad)
	var szene = HAUPTSZENE.instantiate()
	root.add_child(szene)
	var button: Button = szene.auswertung_button
	var schnelllauf: Button = szene.schnelllauf_button
	var fenster: AcceptDialog = szene.auswertungsfenster
	_pruefe(szene.simulation_bereit and button.disabled, "Auswertung vor dem Start gesperrt")
	szene.simulation.Starten()
	szene.simulation.Fortschalten(0.1)
	_pruefe(button.disabled, "Auswertung während des Laufs gesperrt")
	szene.simulation.Fortschalten(10000.0)
	_pruefe(not button.disabled, "Vollständiger Lauf schaltet die Auswertung frei")
	button.pressed.emit()
	await process_frame
	_pruefe(fenster.visible, "Auswertungsbutton öffnet das Fenster")
	var sichtbereich := Rect2i(Vector2i.ZERO, Vector2i(root.get_visible_rect().size))
	var fensterbereich := Rect2i(fenster.position, fenster.size)
	_pruefe(sichtbereich.encloses(fensterbereich), "Fenster %s passt in Ansicht %s" % [fensterbereich, sichtbereich])
	_pruefe(fenster.get_ok_button().get_global_rect().end.y <= fenster.size.y, "Schließen bleibt erreichbar")
	var tabs := fenster.find_children("*", "TabContainer", true, false)
	_pruefe(tabs.size() == 1 and tabs[0].get_tab_count() == 3, "Drei Stationsreiter vorhanden")
	if tabs.size() == 1:
		for index in range(tabs[0].get_tab_count()):
			tabs[0].current_tab = index
			await process_frame
			var tab: ScrollContainer = tabs[0].get_tab_control(index)
			var diagramme := tab.get_child(0)
			_pruefe(tab.size.y > 0.0 and diagramme.get_child_count() == 2,
				"Jeder Stationsreiter zeigt zwei Diagrammkarten")
			if sichtbereich.size.y >= 780:
				_pruefe(not tab.get_v_scroll_bar().visible, "Beide Diagramme passen bei normaler Fensterhöhe")
		fenster.size = Vector2i(610, 470)
		await process_frame
		var kleiner_tab: ScrollContainer = tabs[0].get_current_tab_control()
		_pruefe(kleiner_tab.get_v_scroll_bar().visible, "Bei kleiner Höhe scrollt nur der Stationsreiter")
		_pruefe(fenster.get_ok_button().get_global_rect().end.y <= fenster.size.y, "Schließen bleibt beim Verkleinern erreichbar")
	var erster_lauf := int(szene.simulation.ZustandLesen()["lauf"])
	fenster.hide()
	szene.simulation.Starten()
	_pruefe(button.disabled, "Ein neuer Lauf sperrt die alte Auswertung")
	szene.simulation.Fortschalten(10000.0)
	_pruefe(not button.disabled and int(fenster.get("_lauf")) != erster_lauf,
		"Der zweite Lauf erzeugt einen neuen Bericht")
	_pruefe_schnelllauf(szene, button, schnelllauf, fenster)
	_pruefe_oeffnungsdauer(szene, schnelllauf)
	szene.simulation.Zuruecksetzen()
	_pruefe(button.disabled and not fenster.visible, "Reset verwirft den Bericht")
	szene.queue_free()
	await process_frame
	print("AUSWERTUNG: ", "BESTANDEN" if _fehler == 0 else "FEHLGESCHLAGEN")
	quit(1 if _fehler > 0 else 0)

func _pruefe_schnelllauf(szene, auswertung: Button, schnelllauf: Button, fenster: AcceptDialog) -> void:
	var normal: Array = szene.ereignisse.map(func(ereignis: Dictionary) -> Dictionary:
		return {"zeit": ereignis["zeit"], "eventTyp": ereignis["eventTyp"], "patientId": ereignis["patientId"]})
	_pruefe(not schnelllauf.disabled and schnelllauf.get_index() == auswertung.get_index() + 1,
		"Nur Simulation erscheint direkt hinter Auswertung")
	_pruefe(schnelllauf.get_global_rect().end.x <= root.get_visible_rect().end.x,
		"Die Bedienleiste bleibt vollständig sichtbar")
	schnelllauf.pressed.emit()
	szene.oeffnungsdauer_dialog.confirmed.emit()
	var zustand: Dictionary = szene.simulation.ZustandLesen()
	_pruefe(bool(zustand["abgeschlossen"]) and not bool(zustand["laeuft"]), "Schnelllauf endet ohne Frame-Taktung")
	_pruefe(szene.simulation.AuswertungsereignisseLesen() == normal, "Schnelllauf liefert dieselben Auswertungsereignisse")
	_pruefe(szene.ereignisse.is_empty() and szene.patienten_figuren.is_empty(), "Schnelllauf erzeugt keine Patientenfiguren")
	_pruefe(fenster.visible and not auswertung.disabled, "Schnelllauf öffnet die aktuelle Auswertung")
	fenster.hide()
	szene.simulation.Starten()
	szene.simulation.Fortschalten(0.5)
	_pruefe(not szene.nur_simulation and not szene.ereignisse.is_empty(),
		"Der normale Start funktioniert nach dem Schnelllauf wieder mit Visualisierung")
	var belegung: Dictionary = szene.simulation.ZustandLesen()["belegung"]
	_pruefe(belegung["in_praxis"] > 0 and szene.statistik_label.text.begins_with(
		"In der Praxis: %d" % belegung["in_praxis"]), "Live-Anzeige übernimmt die Belegung aus dem Kern")

func _pruefe_oeffnungsdauer(szene, schnelllauf: Button) -> void:
	szene.simulation.Zuruecksetzen()
	var vorher: Dictionary = szene.simulation.ZustandLesen()
	var nachlauf := float(vorher["dauer"]) - float(vorher["oeffnungsdauer"])
	var dialog: ConfirmationDialog = szene.oeffnungsdauer_dialog
	szene.play_button.pressed.emit()
	_pruefe(dialog.visible and not szene.laeuft, "Neuer Start fragt zuerst nach der Öffnungsdauer")
	dialog.get_cancel_button().pressed.emit()
	_pruefe(not dialog.visible and szene.simulation.ZustandLesen() == vorher, "Abbrechen lässt den Lauf unverändert")
	_pruefe(not String(szene.simulation.NeuenLaufStarten(0.0, false)).is_empty(), "Ungültige Öffnungsdauer wird abgewiesen")

	szene.play_button.pressed.emit()
	szene.oeffnungsdauer_dialog.stunden_feld.text = "abc"
	dialog.confirmed.emit()
	_pruefe(dialog.visible and szene.simulation.ZustandLesen() == vorher, "Ungültiger Text hält die Abfrage offen")
	szene.oeffnungsdauer_dialog.stunden_feld.text = "3,5"
	dialog.confirmed.emit()
	var zustand: Dictionary = szene.simulation.ZustandLesen()
	_pruefe(szene.laeuft and is_equal_approx(float(zustand["oeffnungsdauer"]), 210.0), "3,5 Stunden gelten im animierten Lauf")
	_pruefe(is_equal_approx(float(zustand["dauer"]), 210.0 + nachlauf), "Die gewählte Öffnungsdauer erhält den Nachlauf")
	szene.play_button.pressed.emit()
	szene.play_button.pressed.emit()
	_pruefe(not dialog.visible and szene.laeuft, "Fortsetzen benötigt keine erneute Eingabe")
	szene.simulation.Fortschalten(27.5)
	_pruefe("Nachlauf" in szene.status_label.text, "Godot meldet nach 3,5 Stunden die Schließung")

	schnelllauf.pressed.emit()
	szene.oeffnungsdauer_dialog.stunden_feld.text = "2.5"
	dialog.confirmed.emit()
	zustand = szene.simulation.ZustandLesen()
	var ereignisse: Array = szene.simulation.AuswertungsereignisseLesen()
	var eintritte := ereignisse.filter(func(ev: Dictionary) -> bool: return ev["eventTyp"] == "betritt_klinik")
	_pruefe(bool(zustand["abgeschlossen"]) and is_equal_approx(float(zustand["oeffnungsdauer"]), 150.0),
		"2,5 Stunden gelten auch im Schnelllauf")
	_pruefe(not eintritte.is_empty() and eintritte.all(func(ev: Dictionary) -> bool: return float(ev["zeit"]) < 150.0),
		"Der Kern teilt die Ankünfte nach der gewählten Öffnungsdauer ein")
	_pruefe(is_equal_approx(float(zustand["dauer"]), 150.0 + nachlauf), "Die Auswertung erhält den angepassten Zeithorizont")
	_pruefe("150.0 min geöffnet" in szene.auswertungsfenster.get("_hinweis").text,
		"Die Auswertung zeigt die gewählte Öffnungsdauer")
	szene.auswertungsfenster.hide()

func _pruefe_kernreferenz(pfad: String) -> void:
	var referenz = JSON.parse_string(FileAccess.get_file_as_string(pfad))
	if not referenz is Dictionary:
		_pruefe(false, "Kernreferenz fehlt oder ist ungültig")
		return
	var daten := AUSWERTUNG.new().Berechnen(referenz["ereignisse"], 0.0, 0.0)
	for name in daten["stationen"]:
		var kern: Dictionary = referenz["stationen"][name.to_lower()]
		var station: Dictionary = daten["stationen"][name]
		_pruefe(_dauern_gleich(station["bis_beginn"], kern["warten"]), name + ": Einzelwartezeiten stimmen mit dem Kern überein")
		_pruefe(_dauern_gleich(station["service"]["dauern"], kern["bedienung"]), name + ": Einzelbedienzeiten stimmen mit dem Kern überein")
		_pruefe(int(station["service"]["maximal"]) <= int(referenz["personal"][name]),
			name + ": Gleichzeitige Bedienungen überschreiten die Personalzahl nicht")
		_pruefe_bestand(station["warten"], daten["dauer"], name + " Wartebereich")
		_pruefe_bestand(station["service"], daten["dauer"], name + " Bedienung")
		print("%s: %d Bedienungen, Ø Wartezeit bis Bedienbeginn %.3f min, Ø Bedienzeit %.3f min" % [
			name, kern["bedienung"].size(), _mittelwert(kern["warten"]), _mittelwert(kern["bedienung"])])

func _pruefe_bestand(reihe: Dictionary, dauer: float, name: String) -> void:
	var punkte: PackedVector2Array = reihe["punkte"]
	var flaeche := 0.0
	var spitze := 0.0
	for index in punkte.size():
		spitze = maxf(spitze, punkte[index].y)
		if index > 0:
			flaeche += (punkte[index].x - punkte[index - 1].x) * punkte[index - 1].y
	_pruefe(absf(flaeche / dauer - float(reihe["mittel_bestand"])) < 0.0001 and spitze == float(reihe["maximal"]),
		name + ": Diagrammstufen stimmen mit Durchschnitt und Spitze überein")

func _dauern_gleich(ist: PackedFloat64Array, erwartet: Array) -> bool:
	if ist.size() != erwartet.size():
		return false
	ist = ist.duplicate()
	ist.sort()
	erwartet.sort()
	for index in ist.size():
		if absf(ist[index] - float(erwartet[index])) > 0.00000001:
			return false
	return true

func _mittelwert(werte: Array) -> float:
	var summe := 0.0
	for wert in werte:
		summe += float(wert)
	return summe / maxi(werte.size(), 1)
