class_name TopDownCamera
extends Camera3D

@export var base_height := 34.0
@export var vehicle_height := 46.0
@export var speed_height := 1.0
@export var max_height := 95.0
@export var follow_sharpness := 7.0
@export var height_sharpness := 1.6
@export var lead := 0.55

var target: Node3D
var _height := 34.0
var _lead := Vector3.ZERO
var zoom := 1.0


func _ready() -> void:
	rotation_degrees = Vector3(-90, 0, 0)
	fov = 55.0
	near = 0.5
	far = 600.0
	current = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		zoom = clampf(zoom - 0.1, 0.6, 1.8)
	elif event.is_action_pressed("zoom_out"):
		zoom = clampf(zoom + 0.1, 0.6, 1.8)


func snap() -> void:
	if target:
		global_position = Vector3(target.global_position.x, _height, target.global_position.z)


func _process(delta: float) -> void:
	if target == null:
		return
	var vel := Vector3.ZERO
	var want_h := base_height
	if target is Player and (target as Player).vehicle:
		var v := (target as Player).vehicle
		vel = v.linear_velocity
		want_h = vehicle_height + vel.length() * speed_height
	elif target is Vehicle:
		vel = (target as Vehicle).linear_velocity
		want_h = vehicle_height + vel.length() * speed_height
	want_h = minf(want_h, max_height) * zoom
	_height = lerpf(_height, want_h, 1.0 - exp(-height_sharpness * delta))
	_lead = _lead.lerp(Vector3(vel.x, 0, vel.z) * lead, 1.0 - exp(-2.0 * delta))
	var goal := target.global_position + _lead
	var cur := global_position
	var k := 1.0 - exp(-follow_sharpness * delta)
	global_position = Vector3(lerpf(cur.x, goal.x, k), _height, lerpf(cur.z, goal.z, k))
