extends SceneTree
## Einstiegspunkt für einen separaten Godot-Prozess ohne sichtbares Fenster.
## Die Vergleichsrechnung verändert statische C#-Simulationseinstellungen. Ein eigener
## Prozess hält diese Änderungen vom Hauptfenster und dessen Live-Simulation getrennt.
## Daher bleibt dieser Worker unabhängig von den beiden Control-Diagrammklassen.
const BRUECKE = preload("res://Anbindung/PersonalVergleichBridge.cs")

func _initialize() -> void:
	call_deferred("_berechnen")

func _berechnen() -> void:
	# Das Auswertungsfenster übergibt genau zwei Dateipfade: Eingabe- und Ergebnis-JSON.
	# Der Worker berechnet nur Daten; er erzeugt weder Diagramme noch Bildschirmbilder.
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		quit(1)
		return
	var eingabe := FileAccess.get_file_as_string(args[0])
	var ausgabe := BRUECKE.new().Berechnen(eingabe)
	var datei := FileAccess.open(args[1], FileAccess.WRITE)
	if datei == null:
		quit(1)
		return
	datei.store_string(ausgabe)
	datei.close()
	quit(0)
