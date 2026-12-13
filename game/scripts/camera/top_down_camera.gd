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
@export var iso_pitch := -38.0
@export var iso_yaw := 45.0
@export var iso_fov := 32.0
@export var iso_dist := 1.1
@export var iso_time := 0.6
@export var egg_size := 0.12

const TOP_FOV := 55.0
const MIN_RAY_Y := -0.14

var target: Node3D
var zoom := 1.0
var _zoom_s := 1.0
var _height := 34.0
var _lead := Vector3.ZERO
var _shake := 0.0
var _fxz := Vector2.ZERO
var _iso_goal := 0.0
var _iso_p := 0.0
var _e := 0.0
var _dist := 34.0
var egg_values: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	rotation_degrees = Vector3(-90, 0, 0)
	fov = TOP_FOV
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


func focus_point() -> Vector3:
	return Vector3(_fxz.x, _ground, _fxz.y)


func iso_blend() -> float:
	return _e


func is_iso() -> bool:
	return _iso_goal > 0.5


func input_yaw() -> float:
	return deg_to_rad(iso_yaw) * _e


func set_iso(on: bool, instant := false) -> void:
	_iso_goal = 1.0 if on else 0.0
	if instant:
		_iso_p = _iso_goal
		_e = _iso_goal
		_place(Vector2.ZERO)


func toggle_iso() -> bool:
	set_iso(not is_iso())
	return is_iso()


func view_height() -> float:
	var top := global_position.y - Terrain.height(global_position.x, global_position.z)
	if _e <= 0.0:
		return top
	return lerpf(top, _dist * 1.05, _e)


static func view_height_of(cam: Camera3D) -> float:
	if cam is TopDownCamera:
		return (cam as TopDownCamera).view_height()
	return cam.global_position.y - Terrain.height(cam.global_position.x, cam.global_position.z)


func ground_rect(ground_y: float) -> Rect2:
	var vs := get_viewport().get_visible_rect().size
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c: Vector2 in [Vector2.ZERO, Vector2(vs.x, 0.0), Vector2(0.0, vs.y), vs]:
		var o := project_ray_origin(c)
		var n := project_ray_normal(c)
		if n.y > MIN_RAY_Y:
			n = Vector3(n.x, MIN_RAY_Y, n.z).normalized()
		var t := (ground_y - o.y) / n.y
		var q := Vector2(o.x + n.x * t, o.z + n.z * t)
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	return Rect2(lo, hi - lo)


func snap() -> void:
	if target:
		_ground = target.global_position.y
		_fxz = Vector2(target.global_position.x, target.global_position.z)
		_place(Vector2.ZERO)


func _place(shake_off: Vector2) -> void:
	var e := _e
	var pitch := lerpf(-90.0, iso_pitch, e)
	var yaw := lerpf(0.0, iso_yaw, e)
	rotation_degrees = Vector3(pitch, yaw, 0.0)
	fov = lerpf(TOP_FOV, iso_fov, e)
	_dist = _height * _zoom_s * lerpf(1.0, iso_dist, e)
	var f := Vector3(_fxz.x + shake_off.x, _ground, _fxz.y + shake_off.y)
	global_position = f + global_basis.z * _dist


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_camera_step(delta)
	_update_egg()
	Prof.add(&"camera", t0)


func _update_egg() -> void:
	var en := _e if target != null else 0.0
	var b := global_basis
	var p := global_position
	var rel := Vector3.ZERO
	var foot := 0.0
	if target != null:
		var tp := target.global_position
		rel = tp + Vector3(0.0, 0.9, 0.0) - p
		foot = tp.y
	var right := b.x
	var up := b.y
	var fwd := -b.z
	egg_values = [Vector4(p.x, p.y, p.z, en), Vector4(right.x, right.y, right.z, clampf(_dist * egg_size, 3.0, 28.0)),
		Vector4(up.x, up.y, up.z, foot), Vector4(fwd.x, fwd.y, fwd.z, 0.0),
		Vector4(rel.dot(right), rel.dot(up), maxf(rel.dot(fwd), 1.0), 0.0)]
	var names := [&"egg_cam", &"egg_r", &"egg_u", &"egg_f", &"egg_p"]
	for i in 5:
		RenderingServer.global_shader_parameter_set(names[i], egg_values[i])


func _camera_step(delta: float) -> void:
	if target == null:
		return
	if Input.is_action_pressed("zoom_in") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_WHEEL_UP):
		zoom = clampf(zoom - delta * 0.8, zoom_min, zoom_max)
	elif Input.is_action_pressed("zoom_out") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_WHEEL_DOWN):
		zoom = clampf(zoom + delta * 0.8, zoom_min, zoom_max)
	_zoom_s = lerpf(_zoom_s, zoom, 1.0 - exp(-8.0 * delta))
	_iso_p = move_toward(_iso_p, _iso_goal, delta / maxf(iso_time, 0.01))
	_e = smoothstep(0.0, 1.0, _iso_p)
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
	var k := 1.0 - exp(-follow_sharpness * delta)
	var shake_off := Vector2.ZERO
	if _shake > 0.01:
		shake_off = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake * 0.6
		_shake = maxf(0.0, _shake - delta * 2.5)
	_ground = lerpf(_ground, target.global_position.y, 1.0 - exp(-3.0 * delta))
	_fxz = Vector2(lerpf(_fxz.x, goal.x, k), lerpf(_fxz.y, goal.z, k))
	_place(shake_off)
	_fxz += shake_off
