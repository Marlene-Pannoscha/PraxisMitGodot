extends RefCounted

const KONFIGURATION = preload("res://Konfiguration/KonfigurationLader.gd")
var leuchten: Dictionary = {}
var _raumflaechen: Dictionary = {}
var _belegung: Dictionary = {}
var _frei := _material(Color("#28b463"))
var _belegt := _material(Color("#e53935"))

func aufbauen(welt: Node3D, layout) -> void:
	_raumflaechen.clear()
	for index in layout.raeume.size():
		var raum: Dictionary = layout.raeume[index]
		var typ := String(raum["typ"])
		if typ in ["Arzt", "Schwester"]:
			_raumflaechen.get_or_add(typ, []).append({"id": raum["id"], "polygon": layout._raum_polygon(index)})
	for daten in layout.daten.get("statusleuchten", []):
		var leuchte := Node3D.new()
		leuchte.name = "Statusleuchte_" + String(daten["id"])
		leuchte.position = KONFIGURATION.punkt3(daten["position"])
		var kugel := MeshInstance3D.new()
		kugel.name = "Licht"
		var mesh := SphereMesh.new()
		mesh.radius = 0.22
		mesh.height = 0.44
		kugel.mesh = mesh
		kugel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leuchte.add_child(kugel)
		var beschriftung := Label3D.new()
		beschriftung.name = "Status"
		beschriftung.position = Vector3(0, 0.4, 0)
		beschriftung.font_size = 32
		beschriftung.pixel_size = 0.012
		beschriftung.outline_size = 8
		beschriftung.outline_modulate = Color(0.02, 0.05, 0.04, 1.0)
		beschriftung.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		beschriftung.no_depth_test = true
		leuchte.add_child(beschriftung)
		welt.add_child(leuchte)
		leuchten[String(daten["id"])] = leuchte
		_setze_zimmerleuchte(String(daten["id"]), false)

func aktualisieren(patientenzustaende: Array[Dictionary]) -> void:
	var belegte_raeume := {}
	for info in patientenzustaende:
		for raum in _raumflaechen.get(info["station"], []):
			if Geometry2D.is_point_in_polygon(info["position"], raum["polygon"]):
				belegte_raeume[raum["id"]] = true
				break
	for id in leuchten:
		_setze_zimmerleuchte(id, belegte_raeume.has(id))

func _setze_zimmerleuchte(id: String, belegt: bool) -> void:
	if _belegung.get(id) == belegt:
		return
	_belegung[id] = belegt
	var leuchte: Node3D = leuchten[id]
	var material := _belegt if belegt else _frei
	var kugel := leuchte.get_node("Licht") as MeshInstance3D
	kugel.material_override = material
	var status := leuchte.get_node("Status") as Label3D
	status.text = "BELEGT" if belegt else "FREI"
	status.modulate = material.albedo_color

static func _material(farbe: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = farbe
	material.emission_enabled = true
	material.emission = farbe
	material.emission_energy_multiplier = 2.0
	return material
