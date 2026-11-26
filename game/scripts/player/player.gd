class_name Player
extends CharacterBody3D

signal vehicle_changed(v: Vehicle)

@export var walk_speed := 4.2
@export var run_speed := 7.5
@export var enter_range := 4.0

var vehicle: Vehicle = null
var riding: Vehicle = null
var _sprite: Sprite3D
var _audio: EngineAudio
var _busy := false
var _shape: CollisionShape3D
var _facing := Vector2(0, -1)


func _ready() -> void:
	add_to_group("traffic_obstacles")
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
	if event.is_action_pressed("board_bus") and not _busy and vehicle == null:
		if riding:
			_alight()
		else:
			_try_board()
		return
	if event.is_action_pressed("enter_vehicle") and not _busy and riding == null:
		if vehicle:
			_exit_vehicle()
		else:
			_try_enter()


func _physics_process(_delta: float) -> void:
	if _busy:
		return
	if riding:
		if not is_instance_valid(riding):
			riding = null
			visible = true
			_set_collisions(true)
			return
		global_position = riding.global_position
		return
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
	if best.driver and best.driver.has_method("release"):
		best.driver.release()
	best.driver = self
	best.auto_reverse = true
	best.freeze = false
	best.handbrake = false
	vehicle = best
	visible = false
	_set_collisions(false)
	_audio = EngineAudio.new()
	_audio.vehicle = best
	if best.kind == "bus":
		_audio.cylinders = 6
	best.add_child(_audio)
	vehicle_changed.emit(vehicle)


func boardable_bus() -> Vehicle:
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		if veh.kind != "bus" or not (veh.driver is RouteDriver):
			continue
		if absf(veh.speed()) < 1.2 and _dist_to_vehicle(veh) < 5.0:
			return veh
	return null


func _try_board() -> void:
	var bus := boardable_bus()
	if bus == null:
		return
	riding = bus
	visible = false
	_set_collisions(false)
	vehicle_changed.emit(null)


func can_alight() -> bool:
	return riding != null and absf(riding.speed()) < 1.0


func _alight() -> void:
	if not can_alight():
		return
	var spot := riding.exit_point(1)
	if _blocked(spot):
		spot = riding.exit_point(-1)
		if _blocked(spot):
			return
	riding = null
	global_position = Vector3(spot.x, 0, spot.z)
	visible = true
	_busy = true
	await get_tree().physics_frame
	_set_collisions(true)
	_busy = false


func _set_collisions(on: bool) -> void:
	_shape.disabled = not on
	collision_layer = 4 if on else 0
	collision_mask = (1 | 2) if on else 0


func _dist_to_vehicle(v: Vehicle) -> float:
	var local := v.global_transform.affine_inverse() * global_position
	var dx := maxf(absf(local.x) - v.width * 0.5, 0.0)
	var dz := maxf(absf(local.z) - v.length * 0.5, 0.0)
	return Vector2(dx, dz).length()


func _exit_vehicle() -> void:
	if absf(vehicle.speed()) > 6.0:
		return
	var spot := vehicle.exit_point(-1)
	if _blocked(spot):
		spot = vehicle.exit_point(1)
		if _blocked(spot):
			return
	_busy = true
	var v := vehicle
	v.clear_controls()
	v.handbrake = true
	v.driver = null
	vehicle = null
	if _audio:
		_audio.queue_free()
		_audio = null
	velocity = Vector3.ZERO
	global_position = Vector3(spot.x, 0, spot.z)
	visible = true
	vehicle_changed.emit(null)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_set_collisions(true)
	v.handbrake = false
	_busy = false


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
	if riding:
		return riding.speed()
	return velocity.length()
