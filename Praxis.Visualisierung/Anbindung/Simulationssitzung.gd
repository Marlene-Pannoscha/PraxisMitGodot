extends RefCounted
## Steuert die Bridge und leitet den Animationstakt aus ihrer Zeit ab.

const OFFLINE_BRIDGE = preload("res://Anbindung/OfflineSimulationBridge.cs")
const LIVE_BRIDGE = preload("res://Anbindung/SimulationBridge.cs")
const STANDARDDAUER := 480.0

var bridge: Node
var bereit := false
var offline := true
var laeuft := false
var lauf_begonnen := false
var abgeschlossen := false
var nur_simulation := false
var lauf := 0
var ereigniszahl := 0
var minute := 0.0
var geschwindigkeit := 1.0
var oeffnungsdauer := STANDARDDAUER
var laufdauer := STANDARDDAUER
var _minuten_pro_sekunde := 8.0

func modus_wechseln(lokal: bool, zustand_empfangen: Callable, ereignis_empfangen: Callable) -> void:
	if is_instance_valid(bridge):
		bridge.ZustandGeaendert.disconnect(zustand_empfangen)
		bridge.EreignisAufgetreten.disconnect(ereignis_empfangen)
		bridge.queue_free()
	nur_simulation = false
	lauf_begonnen = false
	lauf = 0
	minute = 0.0
	laeuft = false
	ereigniszahl = 0
	offline = lokal
	bereit = false
	bridge = OFFLINE_BRIDGE.new() if offline else LIVE_BRIDGE.new()
	bridge.ZustandGeaendert.connect(zustand_empfangen)
	bridge.EreignisAufgetreten.connect(ereignis_empfangen)

func zustand_uebernehmen(zustand: Dictionary) -> bool:
	var neuer_lauf := int(zustand["lauf"])
	var lauf_gewechselt := neuer_lauf != lauf
	lauf = neuer_lauf
	minute = float(zustand["zeit"])
	geschwindigkeit = float(zustand["geschwindigkeit"])
	laeuft = bool(zustand["laeuft"])
	lauf_begonnen = laeuft or (lauf_begonnen and not lauf_gewechselt)
	nur_simulation = bool(zustand.get("nurSimulation", false))
	abgeschlossen = bool(zustand["abgeschlossen"])
	ereigniszahl = int(zustand["ereigniszahl"])
	laufdauer = float(zustand["dauer"])
	oeffnungsdauer = float(zustand["oeffnungsdauer"])
	_minuten_pro_sekunde = float(zustand.get("minutenProSekunde", _minuten_pro_sekunde))
	return lauf_gewechselt

func fortschalten(delta: float) -> float:
	var vorher := minute
	if bereit:
		bridge.Fortschalten(delta)
	if offline:
		return maxf(0.0, minute - vorher) / _minuten_pro_sekunde
	return delta * geschwindigkeit if laeuft else 0.0

func braucht_oeffnungsdauer() -> bool:
	return offline and not laeuft and (not lauf_begonnen or abgeschlossen)

func wiedergabe_umschalten() -> void:
	if not bereit:
		return
	if laeuft:
		bridge.Pausieren()
	else:
		bridge.Starten()

func zuruecksetzen() -> void:
	if bereit:
		bridge.Zuruecksetzen()

func geschwindigkeit_setzen(faktor: float) -> void:
	if bereit:
		bridge.GeschwindigkeitSetzen(faktor)

func neuen_lauf_starten(stunden: float, schnell: bool) -> String:
	return bridge.NeuenLaufStarten(stunden, schnell)
