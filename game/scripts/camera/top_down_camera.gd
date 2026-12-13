class_name TopDownCamera
extends Camera3D

signal zoom_changed(z: float)

@export var base_height := 34.0
@export var vehicle_height := 46.0
@export var speed_height := 0.9
@export var max_height := 95.0
@export var follow_sharpness := 7.0
@export var height_sharpness := 1.6
@export var lead := 0.55
@export var zoom_min := 0.45
@export var zoom_max := 2.6

var target: Node3D
var zoom := 1.0
var _zoom_s := 1.0
var _height := 34.0
var _lead := Vector3.ZERO
var _shake := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	rotation_degrees = Vector3(-90, 0, 0)
	fov = 55.0
	near = 0.5
	far = 900.0
	current = true
	cull_mask &= ~Hud.LABEL_LAYER


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		zoom = clampf(zoom / 1.12, zoom_min, zoom_max)
		zoom_changed.emit(zoom)
	elif event.is_action_pressed("zoom_out"):
		zoom = clampf(zoom * 1.12, zoom_min, zoom_max)
		zoom_changed.emit(zoom)


func add_shake(amount: float) -> void:
	_shake = clampf(_shake + amount, 0.0, 1.5)


var _ground := 0.0


func focus_height() -> float:
	return _ground


func snap() -> void:
	if target:
		_ground = target.global_position.y
		global_position = Vector3(target.global_position.x, _ground + _height * _zoom_s, target.global_position.z)


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_camera_step(delta)
	Prof.add(&"camera", t0)


func _camera_step(delta: float) -> void:
	if target == null:
		return
	if Input.is_action_pressed("zoom_in") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_WHEEL_UP):
		zoom = clampf(zoom - delta * 0.8, zoom_min, zoom_max)
	elif Input.is_action_pressed("zoom_out") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_WHEEL_DOWN):
		zoom = clampf(zoom + delta * 0.8, zoom_min, zoom_max)
	_zoom_s = lerpf(_zoom_s, zoom, 1.0 - exp(-8.0 * delta))
	var vel := Vector3.ZERO
	var want_h := base_height
	var v: Vehicle = null
	if target is Player and (target as Player).vehicle:
		v = (target as Player).vehicle
	elif target is Player and (target as Player).riding:
		v = (target as Player).riding
	elif target is Vehicle:
		v = target as Vehicle
	if v:
		vel = v.linear_velocity
		want_h = vehicle_height + vel.length() * speed_height
	want_h = minf(want_h, max_height)
	_height = lerpf(_height, want_h, 1.0 - exp(-height_sharpness * delta))
	_lead = _lead.lerp(Vector3(vel.x, 0, vel.z) * lead, 1.0 - exp(-2.0 * delta))
	var goal := target.global_position + _lead
	var cur := global_position
	var k := 1.0 - exp(-follow_sharpness * delta)
	var shake_off := Vector3.ZERO
	if _shake > 0.01:
		shake_off = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * _shake * 0.6
		_shake = maxf(0.0, _shake - delta * 2.5)
	_ground = lerpf(_ground, target.global_position.y, 1.0 - exp(-3.0 * delta))
	global_position = Vector3(lerpf(cur.x, goal.x, k), _ground + _height * _zoom_s, lerpf(cur.z, goal.z, k)) + shake_off
