## Patienten weichen seitlich aus, damit sie sich weniger ueberlagern.
## Nur die Anzeige aendert sich; Simulationszeiten bleiben gleich.
## In engen Bereichen sind Ueberlagerungen weiterhin moeglich.
extends RefCounted

# Ziel: etwa 70 cm Abstand zwischen den Figurenmitten.
const MINDESTABSTAND := 0.7
# Hoechstens 65 cm seitlich vom vorgesehenen Weg abweichen.
const MAX_VERSATZ := 0.65
# Vereinfachter Koerperradius fuer den Abstand zu Waenden.
const KOERPERRADIUS := 0.23
# Die Darstellung schaut 0,8 Simulationssekunden voraus.
const VORAUSSCHAU_SEKUNDEN := 0.8
# Begrenzt das seitliche Tempo; bei Pause bleibt der Versatz gleich.
const SEITENTEMPO := 1.5

var waende: Array = []
var flaechen: Array[PackedVector2Array] = []
# Merkt sich den letzten Seitenversatz je Patient.
var versatz := {}
var letzte_minute := -INF

## Raumgrenzen und Waende einlesen; Tueroeffnungen bleiben frei.
func konfigurieren(layout: Dictionary) -> void:
	waende.clear()
	flaechen.clear()
	zuruecksetzen()
	for raum in layout.get("raeume", []):
		var polygon := PackedVector2Array()
		if raum.has("grundriss"):
			for punkt in raum["grundriss"]:
				polygon.append(_punkt(punkt))
		else:
			var mitte := Vector2(float(raum["position"][0]), float(raum["position"][2]))
			var halb := Vector2(float(raum["groesse"][0]), float(raum["groesse"][2])) / 2.0
			polygon = PackedVector2Array([mitte - halb, mitte + Vector2(halb.x, -halb.y), mitte + halb, mitte + Vector2(-halb.x, halb.y)])
		flaechen.append(polygon)
	# Waende an den Tueren in geschlossene Reststuecke aufteilen.
	for wand in layout.get("waende", []):
		var von := _punkt(wand["von"])
		var bis := _punkt(wand["bis"])
		var laenge := von.distance_to(bis)
		if laenge < 0.001:
			continue
		var achse := (bis - von) / laenge
		var oeffnungen: Array[Vector2] = []
		for tuer in layout.get("tueren", []):
			var mitte := _punkt(tuer["position"])
			if mitte.distance_to(Geometry2D.get_closest_point_to_segment(mitte, von, bis)) > 0.05:
				continue
			var ort := (mitte - von).dot(achse)
			var halb := float(tuer["breite"]) / 2.0
			oeffnungen.append(Vector2(clampf(ort - halb, 0, laenge), clampf(ort + halb, 0, laenge)))
		oeffnungen.sort_custom(func(a, b): return a.x < b.x)
		var anfang := 0.0
		for oeffnung in oeffnungen:
			if oeffnung.x > anfang:
				waende.append([von + achse * anfang, von + achse * oeffnung.x])
			anfang = maxf(anfang, oeffnung.y)
		if anfang < laenge:
			waende.append([von + achse * anfang, bis])

## Alte Ausweichpositionen loeschen; die Raumgeometrie bleibt erhalten.
func zuruecksetzen() -> void:
	versatz.clear()
	letzte_minute = -INF

## Aus Position, Richtung und Vorschau die Anzeigepositionen berechnen.
## spielraum (0..1) begrenzt das Ausweichen, zum Beispiel nahe am Ziel.
func positionen(zustaende: Dictionary, minute: float) -> Dictionary:
	var ids: Array = zustaende.keys()
	ids.sort()
	var punkte := {}
	var seiten := {}
	var grenzen := {}
	# Zeit in Minuten in Sekunden umrechnen. Ohne Zeitfortschritt kein Seitenschritt.
	var schritt := INF if not is_finite(letzte_minute) or minute < letzte_minute else maxf(0, minute - letzte_minute) * 60.0 * SEITENTEMPO
	for id in versatz.keys():
		if not zustaende.has(id):
			versatz.erase(id)
	for id in ids:
		var info: Dictionary = zustaende[id]
		var richtung: Vector2 = info["richtung"]
		# Seitliche Richtung quer zur Laufrichtung bestimmen.
		seiten[id] = Vector2(-richtung.y, richtung.x).normalized()
		# Stehende Patienten bleiben an ihrer festen Position.
		var maximum := MAX_VERSATZ * float(info.get("spielraum", 1.0)) if richtung.length_squared() > 0.001 else 0.0
		var alt := clampf(float(versatz.get(id, 0.0)), -maximum, maximum) if minute >= letzte_minute else 0.0
		grenzen[id] = Vector2(maxf(-maximum, alt - schritt), minf(maximum, alt + schritt))
		punkte[id] = info["position"] + seiten[id] * alt
	# Zweimal nachbessern: jeder Patient beruecksichtigt die anderen.
	for durchgang in 2:
		for id in ids:
			var info: Dictionary = zustaende[id]
			var basis: Vector2 = info["position"]
			var seite: Vector2 = seiten[id]
			if seite == Vector2.ZERO or float(info.get("spielraum", 1.0)) <= 0.0:
				punkte[id] = basis
				continue
			# Nur Patienten betrachten, die jetzt oder bald nahe kommen.
			var nachbarn: Array = []
			for andere_id in ids:
				if andere_id == id:
					continue
				if _naehe(basis - zustaende[andere_id]["position"], info["vorschau"] - zustaende[andere_id]["vorschau"]) < MINDESTABSTAND + 2.0 * MAX_VERSATZ:
					nachbarn.append(andere_id)
			var grenze: Vector2 = grenzen[id]
			var bester: Vector2 = punkte[id]
			if not _frei(basis, bester):
				bester = basis
			var kosten := _kosten(id, bester, nachbarn, zustaende, punkte, seite)
			# 21 seitliche Positionen pruefen und die guenstigste erlaubte waehlen.
			for index in range(-10, 11):
				var seitlich := clampf(MAX_VERSATZ * float(index) / 10.0, grenze.x, grenze.y)
				var kandidat := basis + seite * seitlich
				if not _frei(basis, kandidat):
					continue
				var wert := _kosten(id, kandidat, nachbarn, zustaende, punkte, seite)
				if wert < kosten:
					kosten = wert
					bester = kandidat
			punkte[id] = bester
	for id in ids:
		versatz[id] = (punkte[id] - zustaende[id]["position"]).dot(seiten[id])
	letzte_minute = minute
	return punkte

## Kleine Werte sind besser: Abstand halten und wenig vom Weg abweichen.
func _kosten(id: String, punkt: Vector2, nachbarn: Array, infos: Dictionary, punkte: Dictionary, seite: Vector2) -> float:
	var korrektur: Vector2 = punkt - infos[id]["position"]
	var wert := korrektur.length_squared() * 0.05
	# Bei Gegenverkehr leicht die eigene rechte Seite bevorzugen.
	wert -= korrektur.dot(seite) * 0.003
	for andere_id in nachbarn:
		var andere: Vector2 = punkte[andere_id]
		var andere_korrektur: Vector2 = andere - infos[andere_id]["position"]
		var abstand := punkt.distance_to(andere)
		# Fuer die Vorschau den aktuellen Seitenversatz beibehalten.
		var zukuenftig: Vector2 = infos[id]["vorschau"] + korrektur - infos[andere_id]["vorschau"] - andere_korrektur
		var naehe := _naehe(punkt - andere, zukuenftig)
		# Zu geringe Abstaende bestrafen; aktuelle Naehe wiegt staerker als die Vorschau.
		wert += 12.0 * pow(maxf(0, MINDESTABSTAND - abstand), 2)
		wert += 3.0 * pow(maxf(0, MINDESTABSTAND - naehe), 2)
	return wert

## Berechnet, wie nahe sich zwei Patienten bei geradliniger Bewegung kommen.
func _naehe(start: Vector2, ende: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(Vector2.ZERO, start, ende).length()

## Seitenschritt gegen Raumgrenzen und Waende pruefen, nicht gegen Moebel oder Personal.
func _frei(basis: Vector2, kandidat: Vector2) -> bool:
	# Der urspruengliche Timelinepunkt bleibt als Rueckfall erlaubt.
	if basis.is_equal_approx(kandidat):
		return true
	var innerhalb := false
	var gleicher_raum := false
	for polygon in flaechen:
		if Geometry2D.is_point_in_polygon(basis, polygon):
			innerhalb = true
			if Geometry2D.is_point_in_polygon(kandidat, polygon):
				var segment_innen := true
				# Zwischenpunkte pruefen, damit die Figur keine L-Ecke abschneidet.
				for index in range(1, 9):
					if not Geometry2D.is_point_in_polygon(basis.lerp(kandidat, float(index) / 8.0), polygon):
						segment_innen = false
						break
				gleicher_raum = gleicher_raum or segment_innen
	if innerhalb and not gleicher_raum:
		return false
	for wand in waende:
		if Geometry2D.segment_intersects_segment(basis, kandidat, wand[0], wand[1]) != null:
			return false
		var vorher := basis.distance_to(Geometry2D.get_closest_point_to_segment(basis, wand[0], wand[1]))
		var abstand := kandidat.distance_to(Geometry2D.get_closest_point_to_segment(kandidat, wand[0], wand[1]))
		abstand = minf(abstand, vorher)
		# Auch den Abstand des ganzen Seitenschritts zu Tuerrahmen pruefen.
		for ende in wand:
			abstand = minf(abstand, ende.distance_to(Geometry2D.get_closest_point_to_segment(ende, basis, kandidat)))
		if abstand < minf(KOERPERRADIUS, vorher) - 0.001:
			return false
	return true

## JSON-Koordinaten [x, z] in einen Grundrisspunkt umwandeln.
func _punkt(wert: Array) -> Vector2:
	return Vector2(float(wert[0]), float(wert[1]))
