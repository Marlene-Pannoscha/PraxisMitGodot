extends RefCounted

const GRUPPEN_MINDESTGROESSE := 6
const GRUPPEN_ABSTAND := 2.2
var blasen: Array[Node3D] = []

func aktualisieren(patienten_figuren: Dictionary, welt: Node3D) -> void:
	var figuren: Array[Node3D] = []
	for figur in patienten_figuren.values():
		if is_instance_valid(figur) and figur.visible:
			figuren.append(figur)
	var eltern: Array[int] = []
	var positionen: PackedVector2Array = []
	for figur in figuren:
		eltern.append(eltern.size())
		positionen.append(Vector2(figur.position.x, figur.position.z))
	var abstand_quadrat := GRUPPEN_ABSTAND * GRUPPEN_ABSTAND
	for links in positionen.size():
		for rechts in range(links + 1, positionen.size()):
			if positionen[links].distance_squared_to(positionen[rechts]) <= abstand_quadrat:
				_gruppen_vereinigen(eltern, links, rechts)
	var gruppen := {}
	for index in figuren.size():
		var wurzel := _gruppen_wurzel(eltern, index)
		if not gruppen.has(wurzel):
			gruppen[wurzel] = []
		gruppen[wurzel].append(index)
	var sichtbare_gruppen: Array[Dictionary] = []
	for gruppe in gruppen.values():
		if gruppe.size() < GRUPPEN_MINDESTGROESSE:
			continue
		var mitte := Vector3.ZERO
		for index in gruppe:
			mitte += figuren[index].position
		mitte /= float(gruppe.size())
		sichtbare_gruppen.append({"anzahl": gruppe.size(), "position": mitte})
	sichtbare_gruppen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["position"].z < b["position"].z)
	for index in sichtbare_gruppen.size():
		var daten: Dictionary = sichtbare_gruppen[index]
		var position: Vector3 = daten["position"] + Vector3(0, 3.2, 0)
		for vorher in index:
			var andere: Vector3 = sichtbare_gruppen[vorher]["position"] + Vector3(0, 3.2, 0)
			if Vector2(position.x, position.z).distance_to(Vector2(andere.x, andere.z)) < 3.2:
				position.y += 0.8
		var blase := _gruppenblase(index, welt)
		blase.position = position
		blase.visible = true
		var label := blase.get_node("Anzahl") as Label3D
		label.text = "%d Personen" % int(daten["anzahl"])
	for index in range(sichtbare_gruppen.size(), blasen.size()):
		blasen[index].visible = false

func _gruppen_wurzel(eltern: Array[int], index: int) -> int:
	while eltern[index] != index:
		eltern[index] = eltern[eltern[index]]
		index = eltern[index]
	return index

func _gruppen_vereinigen(eltern: Array[int], links: int, rechts: int) -> void:
	var links_wurzel := _gruppen_wurzel(eltern, links)
	var rechts_wurzel := _gruppen_wurzel(eltern, rechts)
	if links_wurzel != rechts_wurzel:
		eltern[rechts_wurzel] = links_wurzel

func _gruppenblase(index: int, welt: Node3D) -> Node3D:
	if index < blasen.size():
		return blasen[index]
	var blase := Node3D.new()
	blase.name = "Personengruppe%d" % index
	var hintergrund := MeshInstance3D.new()
	var flaeche := QuadMesh.new()
	flaeche.size = Vector2(3.4, 1.0)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.no_depth_test = true
	material.albedo_color = Color(0.05, 0.25, 0.43, 0.82)
	material.render_priority = 0
	flaeche.material = material
	hintergrund.mesh = flaeche
	hintergrund.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blase.add_child(hintergrund)
	var label := Label3D.new()
	label.name = "Anzahl"
	label.position = Vector3(0, 0, 0.06)
	label.font_size = 52
	label.pixel_size = 0.013
	label.modulate = Color.WHITE
	label.outline_modulate = Color(0.02, 0.08, 0.13, 1.0)
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	blase.add_child(label)
	welt.add_child(blase)
	blasen.append(blase)
	return blase
