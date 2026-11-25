class_name Player
extends CharacterBody3D

signal vehicle_changed(v: Vehicle)

@export var walk_speed := 4.2
@export var run_speed := 7.5
@export var enter_range := 4.0

var vehicle: Vehicle = null
var _sprite: Sprite3D
var _shape: CollisionShape3D
var _facing := Vector2(0, -1)


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 4
	collision_mask = 1 | 2
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	_shape.shape = cap
	_shape.position = Vector3(0, 0.9, 0)
	add_child(_shape)
	_sprite = Sprite3D.new()
	_sprite.texture = ProcTex.person(Color(0.22, 0.26, 0.32))
	_sprite.pixel_size = 0.03
	_sprite.rotation_degrees = Vector3(-90, 0, 0)
	_sprite.position = Vector3(0, 1.75, 0)
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	add_child(_sprite)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("enter_vehicle"):
		if vehicle:
			_exit_vehicle()
		else:
			_try_enter()


func _physics_process(_delta: float) -> void:
	if vehicle:
		global_position = vehicle.global_position
		var t := Input.get_action_strength("move_up")
		var b := Input.get_action_strength("move_down")
		var s := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		vehicle.set_controls(t, b, s, Input.is_action_pressed("handbrake"))
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var spd := run_speed if Input.is_action_pressed("run") else walk_speed
	velocity = Vector3(dir.x, 0, dir.y) * spd
	move_and_slide()
	global_position.y = 0.0
	if dir.length() > 0.1:
		_facing = dir.normalized()
		rotation.y = atan2(-_facing.x, -_facing.y)


func _try_enter() -> void:
	var best: Vehicle = null
	var best_d := enter_range
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		var d := _dist_to_vehicle(veh)
		if d < best_d:
			best_d = d
			best = veh
	if best == null:
		return
	if best.driver is RouteDriver:
		(best.driver as RouteDriver).enabled = false
	best.driver = self
	vehicle = best
	visible = false
	_shape.disabled = true
	vehicle_changed.emit(vehicle)


func _dist_to_vehicle(v: Vehicle) -> float:
	var local := v.global_transform.affine_inverse() * global_position
	var dx := maxf(absf(local.x) - v.width * 0.5, 0.0)
	var dz := maxf(absf(local.z) - v.length * 0.5, 0.0)
	return Vector2(dx, dz).length()


func _exit_vehicle() -> void:
	if absf(vehicle.speed()) > 6.0:
		return
	var v := vehicle
	v.clear_controls()
	v.driver = null
	vehicle = null
	var spot := v.exit_point(-1)
	if _blocked(spot):
		spot = v.exit_point(1)
	global_position = Vector3(spot.x, 0, spot.z)
	visible = true
	_shape.disabled = false
	vehicle_changed.emit(null)


func _blocked(p: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.4
	q.shape = sph
	q.transform = Transform3D(Basis(), p + Vector3(0, 0.9, 0))
	q.collision_mask = 1 | 2
	return not space.intersect_shape(q, 1).is_empty()


func current_speed() -> float:
	if vehicle:
		return vehicle.speed()
	return velocity.length()
