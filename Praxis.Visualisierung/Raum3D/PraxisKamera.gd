extends Camera3D

const STANDARD_WINKEL := 45.0
const STANDARD_NEIGUNG := 48.0
const STANDARD_ZOOM := 22.0
const MIN_ZOOM := 14.0
const MAX_ZOOM := 34.0
const UMLAUF_RADIUS := 35.0
const DREHGESCHWINDIGKEIT := 0.35
const NEIGUNGSGESCHWINDIGKEIT := 0.2

var winkel := STANDARD_WINKEL
var neigung := STANDARD_NEIGUNG
var zoom := STANDARD_ZOOM
var _drehen := false

func _ready() -> void:
	_aktualisieren()

func zuruecksetzen() -> void:
	winkel = STANDARD_WINKEL
	neigung = STANDARD_NEIGUNG
	zoom = STANDARD_ZOOM
	_aktualisieren()

func maustaste(event: InputEventMouseButton, innerhalb_ansicht: bool) -> void:
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_drehen = event.pressed and innerhalb_ansicht
	if not event.pressed or not innerhalb_ansicht:
		return
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(MIN_ZOOM, zoom - 1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(MAX_ZOOM, zoom + 1.0)
	_aktualisieren()

func mausbewegung(versatz: Vector2) -> void:
	if not _drehen:
		return
	winkel -= versatz.x * DREHGESCHWINDIGKEIT
	neigung = clampf(neigung + versatz.y * NEIGUNGSGESCHWINDIGKEIT, 25.0, 80.0)
	_aktualisieren()

func bodenpunkt(lokal: Vector2) -> Vector2:
	var start := project_ray_origin(lokal)
	var richtung := project_ray_normal(lokal)
	if is_zero_approx(richtung.y):
		return Vector2.ZERO
	var treffer := start + richtung * (-start.y / richtung.y)
	return Vector2(treffer.x, treffer.z)

func _aktualisieren() -> void:
	var yaw := deg_to_rad(winkel)
	var pitch := deg_to_rad(neigung)
	position = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * UMLAUF_RADIUS
	look_at(Vector3.ZERO)
	size = zoom
