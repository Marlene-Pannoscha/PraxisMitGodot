extends RefCounted

const STATIONEN := ["Rezeption", "Schwester", "Arzt"]
const REGELN := {
	"betritt_rezeption_warteschlange": ["Rezeption", "wartebeginn"],
	"betritt_rezeption": ["Rezeption", "warteende"],
	"startet_rezeption": ["Rezeption", "servicebeginn"],
	"beendet_rezeption": ["Rezeption", "serviceende"],
	"bricht_ab_wegen_feierabend_rezeption": ["Rezeption", "warteabbruch"],
	"betritt_wartezimmer_schwester": ["Schwester", "wartebeginn"],
	"schwester_frei": ["Schwester", "direktzugang"],
	"betritt_schwester_warteschlange": ["Schwester", "wartebeginn"],
	"verlaesst_wartezimmer_schwester": ["Schwester", "warteende"],
	"betritt_schwesterzimmer": ["Schwester", "warteende"],
	"startet_schwester_prozess": ["Schwester", "servicebeginn"],
	"beendet_schwester_prozess": ["Schwester", "serviceende"],
	"bricht_ab_wegen_feierabend_schwester": ["Schwester", "warteabbruch"],
	"betritt_wartezimmer_fuer_arzt": ["Arzt", "wartebeginn"],
	"verlaesst_wartezimmer_fuer_arzt": ["Arzt", "warteende"],
	"betritt_arztzimmer": ["Arzt", "warteende"],
	"startet_arzt_behandlung": ["Arzt", "servicebeginn"],
	"beendet_arzt_behandlung": ["Arzt", "serviceende"],
	"bricht_ab_wegen_feierabend_arzt": ["Arzt", "warteabbruch"],
}

class Zeitreihe:
	var _offen: Dictionary = {}
	var _punkte := PackedVector2Array([Vector2.ZERO])
	var _letzte_minute := 0.0
	var _letzter_bestand := 0
	var _minuten := 0.0
	var _dauern := PackedFloat64Array()
	var _maximum := 0

	func beginnen(id: int, minute: float) -> void:
		if _offen.has(id):
			return
		_offen[id] = minute
		_bestand_erfassen(minute)

	func beenden(id: int, minute: float) -> void:
		if not _offen.has(id):
			return
		_dauern.append(minute - float(_offen[id]))
		_offen.erase(id)
		_bestand_erfassen(minute)

	func _bestand_erfassen(minute: float) -> void:
		_minuten += (minute - _letzte_minute) * _letzter_bestand
		var punkt := Vector2(minute, _offen.size())
		if minute == _letzte_minute:
			_punkte[-1] = punkt
		else:
			_maximum = maxi(_maximum, _letzter_bestand)
			_punkte.append(punkt)
		_letzte_minute = minute
		_letzter_bestand = _offen.size()

	func abschliessen(ende: float) -> Dictionary:
		_bestand_erfassen(ende)
		return {
			"punkte": _punkte,
			"maximal": maxi(_maximum, _letzter_bestand),
			"mittel_bestand": _minuten / ende if ende > 0.0 else 0.0,
			"dauern": _dauern,
			"offen": _offen.size(),
		}

class Station:
	var warten := Zeitreihe.new()
	var service := Zeitreihe.new()
	var _ankuenfte: Dictionary = {}
	var _bis_beginn := PackedFloat64Array()

	func ankommen(id: int, minute: float) -> void:
		if not _ankuenfte.has(id):
			_ankuenfte[id] = minute

	func bedienung_beginnen(id: int, minute: float) -> void:
		warten.beenden(id, minute)
		if _ankuenfte.has(id):
			_bis_beginn.append(minute - float(_ankuenfte[id]))
			_ankuenfte.erase(id)
		service.beginnen(id, minute)

	func warten_abbrechen(id: int, minute: float) -> void:
		warten.beenden(id, minute)
		_ankuenfte.erase(id)

	func abschliessen(ende: float) -> Dictionary:
		return {"warten": warten.abschliessen(ende), "service": service.abschliessen(ende), "bis_beginn": _bis_beginn}

static func berechnen(ereignisse: Array, ende: float) -> Dictionary:
	var stationen := {}
	for name in STATIONEN:
		stationen[name] = Station.new()
	var minute := 0.0
	for ereignis in ereignisse:
		var id := int(ereignis["patientId"])
		if id <= 0:
			continue
		minute = maxf(minute, float(ereignis["zeit"]))
		var typ := String(ereignis["eventTyp"])
		if typ in ["geht_zum_ausgang", "verlaesst_klinik"]:
			for station in stationen.values():
				station.warten_abbrechen(id, minute)
			continue
		if REGELN.has(typ):
			_verarbeite(stationen, REGELN[typ], id, minute)
	ende = maxf(ende, minute)
	var ergebnisse := {}
	for name in STATIONEN:
		ergebnisse[name] = stationen[name].abschliessen(ende)
	return {"dauer": ende, "stationen": ergebnisse}

static func _verarbeite(stationen: Dictionary, regel: Array, id: int, minute: float) -> void:
	var station: Station = stationen[regel[0]]
	match regel[1]:
		"wartebeginn":
			station.ankommen(id, minute)
			station.warten.beginnen(id, minute)
		"direktzugang": station.ankommen(id, minute)
		"warteende": station.warten.beenden(id, minute)
		"warteabbruch": station.warten_abbrechen(id, minute)
		"servicebeginn": station.bedienung_beginnen(id, minute)
		"serviceende": station.service.beenden(id, minute)
