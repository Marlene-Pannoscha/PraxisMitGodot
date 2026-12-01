extends ConfirmationDialog
## Offline-Personalfenster. Eingaben sind Entwuerfe, bis ein neuer Lauf gestartet wird.

# Erst dieses Signal uebergibt den geprueften Entwurf an Main.gd.
# anzahlen sind Stammzahlen; die Kernkapazitaeten werden aus personen berechnet.
signal uebernehmen(anzahlen: Dictionary, personen: Array)

const VERWALTUNG = preload("res://Personal/PersonalVerwaltung.gd")
const STIL = preload("res://UI/OberflaechenStil.gd")
const BEZEICHNUNGEN := {"Rezeption": "Rezeption", "Schwester": "Schwestern", "Arzt": "Ärzte"}
var felder: Dictionary = {}
var aktiv_labels: Dictionary = {}
var platz_labels: Dictionary = {}
var standardwerte: Dictionary = {}
var arbeitsplaetze: Array = []
var meldung: Label
# Lokale Kopie: Aenderungen der Personenzahl beeinflussen den aktiven Lauf noch nicht.
var personen: Array = []
var vorlagen: Array = []
var personen_tabelle: GridContainer
var einsatz_label: Label
var personen_fehler := ""
var neue_stammrolle: OptionButton
var hinzufuegen_button: Button
var qualifikations_felder: Dictionary = {}

func _ready() -> void:
	title = "Personal – Offline"
	size = Vector2i(780, 710)
	min_size = size
	exclusive = true
	transient = true
	get_ok_button().text = "Übernehmen & neu starten"
	get_cancel_button().text = "Abbrechen"
	dialog_hide_on_ok = false
	confirmed.connect(_uebernehmen)
	canceled.connect(hide)
	close_requested.connect(hide)
	# Helle Oberflaeche passend zum Hauptfenster; die Zahlenfelder behalten ihre Eingaberahmen.
	theme = STIL.erstellen()
	STIL.primaer(get_ok_button())
	add_button("Standardwerte", false, "standard")
	custom_action.connect(_standardwerte_laden)
	var inhalt := VBoxContainer.new()
	inhalt.add_theme_constant_override("separation", 10)
	add_child(inhalt)
	var hinweis := Label.new()
	hinweis.text = "Person hinzufügen: Stammrolle wählen, danach Qualifikationen ankreuzen.\nÜbernehmen verwirft den aktuellen Lauf und startet neu ab 08:00 Uhr."
	inhalt.add_child(hinweis)
	var tabelle := GridContainer.new()
	tabelle.columns = 4
	tabelle.add_theme_constant_override("h_separation", 24)
	tabelle.add_theme_constant_override("v_separation", 8)
	inhalt.add_child(tabelle)
	for text in ["Stammrolle", "Personen aktuell", "Personen neu", "Arbeitsplätze"]:
		var kopf := Label.new()
		kopf.text = text
		tabelle.add_child(kopf)
	for rolle in VERWALTUNG.ROLLEN:
		var name_label := Label.new()
		name_label.text = BEZEICHNUNGEN[rolle]
		name_label.custom_minimum_size.x = 130
		tabelle.add_child(name_label)
		var aktiv := Label.new()
		tabelle.add_child(aktiv)
		aktiv_labels[rolle] = aktiv
		var feld := SpinBox.new()
		feld.min_value = 1
		feld.max_value = 100
		feld.step = 1
		feld.custom_minimum_size.x = 110
		feld.update_on_text_changed = true
		feld.value_changed.connect(_eingabe_geaendert)
		tabelle.add_child(feld)
		felder[rolle] = feld
		var platz := Label.new()
		tabelle.add_child(platz)
		platz_labels[rolle] = platz
	var ueberschrift := Label.new()
	ueberschrift.text = "Personal und Qualifikationen"
	inhalt.add_child(ueberschrift)
	var hinzufuegen := HBoxContainer.new()
	inhalt.add_child(hinzufuegen)
	var stamm_hinweis := Label.new()
	stamm_hinweis.text = "Stammrolle der neuen Person:"
	hinzufuegen.add_child(stamm_hinweis)
	neue_stammrolle = OptionButton.new()
	for rolle in VERWALTUNG.ROLLEN:
		neue_stammrolle.add_item(rolle)
	hinzufuegen.add_child(neue_stammrolle)
	hinzufuegen_button = Button.new()
	hinzufuegen_button.text = "Person hinzufügen"
	hinzufuegen_button.pressed.connect(_person_hinzufuegen)
	hinzufuegen.add_child(hinzufuegen_button)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 140
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inhalt.add_child(scroll)
	personen_tabelle = GridContainer.new()
	personen_tabelle.columns = 5
	personen_tabelle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	personen_tabelle.add_theme_constant_override("h_separation", 18)
	personen_tabelle.add_theme_constant_override("v_separation", 6)
	scroll.add_child(personen_tabelle)
	einsatz_label = Label.new()
	inhalt.add_child(einsatz_label)
	meldung = Label.new()
	meldung.custom_minimum_size = Vector2(700, 64)
	meldung.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meldung.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inhalt.add_child(meldung)
	var fuss := Label.new()
	fuss.text = "Freies Personal übernimmt automatisch passende Aufgaben.\nQualifikationen und eingestellte Personen bestimmen die möglichen Einsätze.\nDie Simulationsdateien werden nicht gespeichert."
	inhalt.add_child(fuss)

## Bei jedem Oeffnen den aktiven Zustand kopieren. So sind zuvor abgebrochene Entwuerfe weg.
## Zahlen und Personalvorlagen stammen aus dem Kern; Godot bearbeitet nur den lokalen Entwurf.
# ROLLENWECHSEL - Beim Oeffnen tiefe Kopien der aktiven Besetzung anlegen.
# Bis Uebernehmen bleibt alles ein Entwurf; Abbrechen verwirft auch Faehigkeitsaenderungen.
# Vorlagen definieren die Standards, werden aber nicht alle automatisch eingestellt.
func vorbereiten(aktuell: Dictionary, standard: Dictionary, plaetze: Array, aktive_personen: Array = [], personal_vorlagen: Array = []) -> void:
	standardwerte = standard.duplicate()
	arbeitsplaetze = plaetze
	vorlagen = personal_vorlagen.duplicate(true)
	personen = aktive_personen.duplicate(true)
	# Eine Schwester an der Rezeption bleibt im oberen Zahlenfeld eine eingestellte
	# Schwester. Ihre Rezeptionskapazitaet steht erst in der Anzeige "Neuer Lauf".
	var stammzahlen: Dictionary = VERWALTUNG.personen_zahlen(personen, "stammrolle") if not personen.is_empty() else aktuell
	for rolle in VERWALTUNG.ROLLEN:
		aktiv_labels[rolle].text = str(stammzahlen[rolle])
		felder[rolle].max_value = maxf(100, float(stammzahlen[rolle]))
		felder[rolle].set_value_no_signal(int(stammzahlen[rolle]))
		var anzahl := 0
		for platz in plaetze:
			if platz.get("qualifikation", "") == rolle:
				anzahl += 1
		platz_labels[rolle].text = str(anzahl) + " vorhanden"
	_personen_aktualisieren()

func _eingabe_geaendert(_wert: float) -> void:
	_personen_aktualisieren()

## Nach einer Aenderung der Zahlenfelder die Personenliste neu aufbauen.
## Vorhandene Einsaetze bleiben erhalten. Vorlagen bestimmen die Qualifikationen
## und Startrollen der neu eingestellten Personen; die Laufzeitvergabe erfolgt im Kern.
# Die Zahlenfelder sind eine alternative Mengeneingabe. Vorhandene individuelle
# Personen zuerst erhalten, danach fehlende Personen aus Vorlagen/mit neuer ID ergaenzen.
func _personen_aktualisieren() -> void:
	var entwurf: Dictionary = VERWALTUNG.personen_erstellen(eingaben(), vorlagen, personen)
	personen_fehler = String(entwurf["fehler"])
	if personen_fehler.is_empty():
		personen = entwurf["personen"]
	_tabelle_aufbauen()

# Pro Person Stammrolle, erlaubte Aufgaben und die nur angezeigte Startrolle darstellen.
# Die Checkboxen erlauben Aufgaben, weisen aber keine aktuelle Aufgabe zu.
# Die Stammqualifikation bleibt aktiviert und gesperrt, damit jede Person ihre Stammrolle ausueben darf.
func _tabelle_aufbauen() -> void:
	qualifikations_felder.clear()
	for kind in personen_tabelle.get_children():
		personen_tabelle.remove_child(kind)
		kind.queue_free()
	for text in ["Person", "Stammrolle", "Qualifikationen", "Startrolle", ""]:
		var kopf := Label.new()
		kopf.text = text
		personen_tabelle.add_child(kopf)
	for person in personen:
		var name_label := Label.new()
		name_label.text = String(person["id"])
		personen_tabelle.add_child(name_label)
		var stammrolle := Label.new()
		stammrolle.text = String(person["stammrolle"])
		personen_tabelle.add_child(stammrolle)
		var qualifikationen := HBoxContainer.new()
		personen_tabelle.add_child(qualifikationen)
		var id := String(person["id"])
		qualifikations_felder[id] = {}
		for rolle in VERWALTUNG.ROLLEN:
			var feld := CheckBox.new()
			feld.text = rolle
			feld.button_pressed = rolle in person["qualifikationen"]
			feld.disabled = rolle == person["stammrolle"]
			feld.tooltip_text = "Die Stammrolle bleibt immer qualifiziert." if feld.disabled else "Diese Person darf Aufgaben als %s übernehmen." % rolle
			feld.toggled.connect(_qualifikation_geaendert.bind(id, rolle))
			qualifikationen.add_child(feld)
			qualifikations_felder[id][rolle] = feld
		var startrolle := Label.new()
		startrolle.text = String(person["einsatzrolle"])
		personen_tabelle.add_child(startrolle)
		var entfernen := Button.new()
		entfernen.text = "Entfernen"
		entfernen.disabled = VERWALTUNG.personen_zahlen(personen, "stammrolle")[person["stammrolle"]] <= 1
		entfernen.tooltip_text = "Mindestens eine Person je Stammrolle muss bleiben."
		entfernen.pressed.connect(_person_entfernen.bind(id))
		personen_tabelle.add_child(entfernen)
	_pruefen()

# Anzeigen nach Stammrolle aktualisieren, ohne erneut value_changed auszuloesen.
# So erzeugt ein Klick auf Hinzufuegen nicht versehentlich einen zweiten Neuaufbau.
func _zahlen_synchronisieren() -> void:
	var zahlen: Dictionary = VERWALTUNG.personen_zahlen(personen, "stammrolle")
	for rolle in VERWALTUNG.ROLLEN:
		felder[rolle].set_value_no_signal(zahlen[rolle])

# Zuerst gewaehlte Stammrolle verwenden, dann eine eindeutige ID A3/S4/R2 erzeugen.
# Eine neue individuelle Person beginnt nur mit der Stammqualifikation; weitere Checkboxen sind frei waehlbar.
func _person_hinzufuegen() -> void:
	var rolle: String = VERWALTUNG.ROLLEN[neue_stammrolle.selected]
	personen.append(VERWALTUNG.neue_person(rolle, personen, vorlagen))
	personen_fehler = ""
	_zahlen_synchronisieren()
	_tabelle_aufbauen()

# Entfernen betrifft nur den Entwurf. Die bestehende Schnittstelle verlangt
# mindestens eine Person je Stammrolle, deshalb kann die letzte nicht entfernt werden.
func _person_entfernen(id: String) -> void:
	for index in personen.size():
		if personen[index]["id"] != id:
			continue
		if VERWALTUNG.personen_zahlen(personen, "stammrolle")[personen[index]["stammrolle"]] <= 1:
			return
		personen.remove_at(index)
		personen_fehler = ""
		_zahlen_synchronisieren()
		_tabelle_aufbauen()
		return

# individuell markiert eine bewusste Benutzerentscheidung: Beim spaeteren Laden
# darf die zentrale Standardvorlage diese Faehigkeiten nicht ueberschreiben.
# Entfaellt die bisherige Startqualifikation, auf die weiterhin erlaubte Stammrolle zurueckfallen.
func _qualifikation_geaendert(aktiv: bool, id: String, rolle: String) -> void:
	for person in personen:
		if person["id"] != id or rolle == person["stammrolle"]:
			continue
		if aktiv and rolle not in person["qualifikationen"]:
			person["qualifikationen"].append(rolle)
		elif not aktiv:
			person["qualifikationen"].erase(rolle)
		person["individuell"] = true
		if person["einsatzrolle"] not in person["qualifikationen"]:
			person["einsatzrolle"] = person["stammrolle"]
			_tabelle_aufbauen()
		else:
			_pruefen()
		return

## Eine tiefe Kopie verhindert, dass Empfaenger versehentlich den Fensterentwurf veraendern.
func personen_eingaben() -> Array:
	return personen.duplicate(true)

## Liefert eingestellte Personen nach Stammrolle, noch keine Einsatzkapazitaeten fuer den Kern.
func eingaben() -> Dictionary:
	var zahlen := {}
	for rolle in VERWALTUNG.ROLLEN:
		zahlen[rolle] = int(felder[rolle].value)
	return zahlen

## Zeigt die resultierenden Einsatzzahlen und sperrt ungueltige Entwuerfe vor dem Uebernehmen.
# Vor dem Neustart ausreichende passende Startplaetze pruefen. Eine weitere
# Arztperson braucht weiterhin einen freien Arzt-Startplatz, auch wenn sie andere Rollen darf.
func _pruefen() -> bool:
	var plan: Dictionary = VERWALTUNG.personen_planen(personen, arbeitsplaetze)
	var fehlertext := personen_fehler if not personen_fehler.is_empty() else String(plan["fehler"])
	var zahlen: Dictionary = VERWALTUNG.personen_zahlen(personen)
	einsatz_label.text = "Neuer Lauf: %d Rezeption · %d Schwestern · %d Ärzte" % [zahlen["Rezeption"], zahlen["Schwester"], zahlen["Arzt"]]
	get_ok_button().disabled = not fehlertext.is_empty()
	if fehlertext.is_empty():
		meldung.text = "Die Startbesetzung passt zu den vorhandenen Arbeitsplätzen.\nWirksam erst mit Übernehmen & neu starten."
		meldung.add_theme_color_override("font_color", Color("#245f3e"))
	else:
		fehler_anzeigen(fehlertext)
	return fehlertext.is_empty()

func fehler_anzeigen(text: String) -> void:
	meldung.text = text.replace(", aber", ",\naber").replace(". Bitte", ".\nBitte")
	meldung.add_theme_color_override("font_color", Color("#a12626"))

# Zurueck zu 1/1/2 aus der Kernkonfiguration und zu den Faehigkeiten der Vorlagen.
# Dies aendert nur den Fensterentwurf; erst Uebernehmen startet den neuen Lauf.
func _standardwerte_laden(aktion: StringName) -> void:
	if aktion != &"standard":
		return
	for rolle in VERWALTUNG.ROLLEN:
		felder[rolle].set_value_no_signal(int(standardwerte[rolle]))
	# Standardrollen aus den Personalvorlagen des Kerns statt aus dem aktiven Lauf verwenden.
	personen = []
	_personen_aktualisieren()

## Auch beim Klick erneut pruefen. Erst Main.gd wendet die Zahlen an und startet neu.
func _uebernehmen() -> void:
	if _pruefen():
		uebernehmen.emit(eingaben(), personen_eingaben())
