class_name VehicleExit
extends Node

signal finished(mode: int)

enum Mode { STEP, DIVE, TELEPORT }

const STEP_MAX_SPEED := 2.5
const STEP_TIME_DOOR := 0.95
const STEP_TIME_OPEN := 0.65
const SLIDE_TIME := 0.3
const DIVE_DOOR_TIME := 0.16
const DIVE_MOMENTUM := 0.55
const DIVE_SIDE_SPEED := 3.4
const DIVE_LIFT := 1.0
const DIVE_GETUP_DELAY := 1.4
const DIVE_CLOSE_DELAY := 1.2
const DIVE_CLOSE_TIME := 0.4
const CLEAR_RADIUS := 0.4
const MAX_WATER_DEPTH := 0.7
const SETTLE_FRAMES := 2

var body: CharBody
var host: Node3D
var vehicle: Vehicle
var urgent := false
var mode := Mode.STEP
var side := -1.0
var done := false
var dive_handler := Callable()
var dive_speed := 0.0

var _t := 0.0
var _te := 0.0
var _te_max := 0.0
var _duration := 1.0
var _slide := 0.0
var _dived := false
var _settle := 0
var _tail := -1.0
var _yaw_out := 0.0
var _door_side := -1.0
var _has_door := false
var _started := false


static func is_urgent(v: Vehicle) -> bool:
	return is_instance_valid(v) and v.linear_velocity.length() > STEP_MAX_SPEED


static func exit_vehicle(char_body: CharBody, v: Vehicle, urgent_exit := false, rig: Node3D = null) -> VehicleExit:
	var e := create(char_body, v, urgent_exit, rig)
	e.start()
	return e


static func create(char_body: CharBody, v: Vehicle, urgent_exit := false, rig: Node3D = null) -> VehicleExit:
	var e := VehicleExit.new()
	e.name = "VehicleExit"
	e.body = char_body
	e.vehicle = v
	e.urgent = urgent_exit
	e.host = rig if rig != null else (char_body.rig_owner if char_body.rig_owner != null else char_body.get_parent() as Node3D)
	return e


static func door_side(v: Vehicle) -> float:
	return -1.0 if v.has_entry_door(-1.0) or not v.has_entry_door(1.0) else 1.0


static func spot_blocked(rig: Node3D, p: Vector3) -> bool:
	if Terrain.water_depth(p.x, p.z) > MAX_WATER_DEPTH:
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = CLEAR_RADIUS
	query.shape = sphere
	query.transform = Transform3D(Basis(), RailNetwork.deck_at(p, 0.9))
	query.collision_mask = 1 | 2
	var shell := rig as CollisionObject3D
	if shell != null:
		query.exclude = [shell.get_rid()]
	return not rig.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


static func door_clear(v: Vehicle, door_side_sign: float, exclude: Array[RID]) -> bool:
	if not v.has_entry_door(door_side_sign):
		return true
	var space := v.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.exclude = exclude
	query.collision_mask = 1 | 2
	var hinge := v.to_global(v.entry_sill(door_side_sign)) + Vector3.UP * v.deck
	for height: float in [0.20, 0.65]:
		for angle: float in [0.3, 0.6, 0.9, Player.DOOR_SWING]:
			query.from = Vector3(hinge.x, hinge.y + height, hinge.z)
			var edge := v.entry_grip(angle, door_side_sign) + v.global_basis.x * door_side_sign * 0.13
			query.to = Vector3(edge.x, query.from.y, edge.z)
			if not space.intersect_ray(query).is_empty():
				return false
	return true


static func side_free(rig: Node3D, v: Vehicle, s: float, urgent_exit: bool) -> bool:
	var spot := v.exit_point(int(s)) if urgent_exit else v.to_global(v.entry_stand(s))
	if spot_blocked(rig, spot):
		return false
	var exclude: Array[RID] = [v.get_rid()]
	var shell := rig as CollisionObject3D
	if shell != null:
		exclude.append(shell.get_rid())
	return door_clear(v, s, exclude)


static func choose_side(rig: Node3D, v: Vehicle, urgent_exit: bool) -> float:
	var first := door_side(v)
	if v.two_wheel and not urgent_exit and v.roll != null:
		first = -1.0 if v.roll.phi > 0.005 else 1.0
	for s: float in [first, -first]:
		if side_free(rig, v, s, urgent_exit):
			return s
	return 0.0


static func fallback_spot(rig: Node3D, v: Vehicle) -> Vector3:
	var right := v.global_basis.x
	var along := v.global_basis.z
	for gap: float in [0.9, 1.7, 2.6, 3.6]:
		var lateral := v.width * 0.5 + gap
		var longitudinal := v.length * 0.5 + gap
		for offset: Vector3 in [right * lateral, -right * lateral, along * longitudinal, -along * longitudinal]:
			var p := v.global_position + offset
			if not spot_blocked(rig, p):
				return RailNetwork.deck_at(p)
	return RailNetwork.deck_at(v.exit_point(int(door_side(v))))


func start() -> void:
	if _started:
		return
	_started = true
	if host == null or not is_instance_valid(vehicle) or body == null:
		mode = Mode.TELEPORT
		_finish()
		return
	if get_parent() == null:
		host.add_child(self)
	_door_side = door_side(vehicle)
	_has_door = false
	if vehicle.is_tipped():
		side = 0.0
	else:
		side = choose_side(host, vehicle, urgent)
	if side == 0.0:
		mode = Mode.TELEPORT
		_teleport()
		return
	mode = Mode.DIVE if urgent else Mode.STEP
	_has_door = vehicle.has_entry_door(side)
	var outward := vehicle.global_basis.x * side
	_yaw_out = atan2(-outward.x, -outward.z)
	if mode == Mode.STEP:
		_begin_step()
	else:
		vehicle.clear_controls()
		vehicle.handbrake = false
		_place_seat()
		_stay_seated()


func _stay_seated() -> void:
	body.visible = CarOccupants.ride_in(vehicle, body, 1.0)
	CarOccupants.clear(vehicle)


func _begin_step() -> void:
	var door := _has_door
	var mount_end := (0.78 if door else 0.23) + (1.02 if door else 0.72)
	_te_max = mount_end + (0.24 if door else 0.0)
	_te = _te_max
	_duration = STEP_TIME_DOOR if door else STEP_TIME_OPEN
	vehicle.entry_user = host
	vehicle.clear_controls()
	if vehicle.has_entry_door() and not door and not vehicle.two_wheel:
		_slide = SLIDE_TIME
	_place_seat()
	_stay_seated()


func _seat_point(s: float) -> Vector3:
	var sill := vehicle.to_global(vehicle.entry_sill(s)) + Vector3.UP * vehicle.deck
	var ground := RailNetwork.deck_at(vehicle.to_global(vehicle.entry_stand(s)))
	var seat := sill - vehicle.global_basis.x * (s * (0.36 if vehicle.has_entry_door(s) else 0.0))
	seat.y = ground.y + (maxf(sill.y - ground.y, 0.0) * 0.22 if vehicle.has_entry_door(s) else 0.0)
	if vehicle.two_wheel:
		seat.y += vehicle.mount_height(body)
	return seat


func _place_seat() -> void:
	var from_side := _door_side if vehicle.has_entry_door() else side
	host.global_position = _seat_point(from_side)
	host.global_rotation.y = vehicle.global_rotation.y


func _teleport() -> void:
	host.global_position = fallback_spot(host, vehicle)
	body.visible = true
	body.clear_entry_pose()
	CarOccupants.ride_out(body)
	_release_vehicle()
	_finish()


func _physics_process(delta: float) -> void:
	if done and _tail < 0.0:
		queue_free()
		return
	if not is_instance_valid(vehicle) or not is_instance_valid(host):
		_abort()
		return
	if mode != Mode.TELEPORT and host.get("dead") == true and not done:
		_abort()
		return
	if mode == Mode.STEP:
		_step(delta)
	elif mode == Mode.DIVE:
		_dive(delta)


func _step(delta: float) -> void:
	if _slide > 0.0:
		_slide = maxf(_slide - delta, 0.0)
		var k := smoothstep(0.0, 1.0, 1.0 - _slide / SLIDE_TIME)
		host.global_position = _seat_point(_door_side).lerp(_seat_point(side), k)
		host.global_rotation.y = vehicle.global_rotation.y
		_stay_seated()
		return
	var previous := _te
	_te = maxf(_te - delta * _te_max / _duration, 0.0)
	_pose(_te)
	if _has_door and previous >= 0.31 and _te < 0.31:
		Sfx.play_at("door_close", vehicle.to_global(vehicle.entry_stand(side)), -7.0)
	if _te <= 0.0:
		_end_step()


func _pose(t: float) -> void:
	var v := vehicle
	var door := _has_door
	var mount_start := 0.78 if door else 0.23
	var mount_end := mount_start + (1.02 if door else 0.72)
	var crouch := smoothstep(mount_start, mount_start + 0.30, t) if door else 0.0
	var mount := smoothstep(mount_start + (0.39 if door else 0.0), mount_end, t)
	var shut := smoothstep(mount_end - 0.04, mount_end + 0.24, t)
	var open := smoothstep(0.31, 0.77, t)
	var angle := Player.DOOR_SWING * open * (1.0 - shut) if door else 0.0
	v.set_entry_door(angle, side)
	var stand := v.to_global(v.entry_stand(side))
	var sill := v.to_global(v.entry_sill(side)) + Vector3.UP * v.deck
	var ground := RailNetwork.deck_at(stand)
	var seat := sill - v.global_basis.x * (side * (0.36 if door else 0.0))
	seat.y = ground.y + (maxf(sill.y - ground.y, 0.0) * 0.22 if door else sin(mount * PI) * 0.16)
	if v.two_wheel:
		seat.y += v.mount_height(body) * mount
	var clearance_step := Vector3.ZERO
	if door:
		clearance_step = v.door_step(side, t, crouch, mount)
	host.global_position = ground.lerp(seat, mount) + clearance_step
	var face := (sill - stand).normalized()
	var face_yaw := atan2(-face.x, -face.z)
	var grip := v.entry_grip(angle, side)
	if door:
		var hand_dir := grip - host.global_position
		var hand_yaw := atan2(-hand_dir.x, -hand_dir.z)
		var track_handle := open * (1.0 - crouch) * (1.0 - smoothstep(0.74, 0.96, t))
		face_yaw += clampf(angle_difference(face_yaw, hand_yaw), -1.12, 1.12) * track_handle
		var inward := -v.global_basis.x * side
		face_yaw = lerp_angle(face_yaw, atan2(-inward.x, -inward.z), crouch)
	var turn_to_seat := smoothstep(0.25, 0.94, mount) if door else smoothstep(0.58, 0.97, mount)
	host.global_rotation.y = lerp_angle(lerp_angle(_yaw_out, face_yaw, smoothstep(0.0, 0.24, t)),
		v.global_rotation.y, turn_to_seat)
	var reach := smoothstep(0.02, 0.29 if door else 0.21, t) * (1.0 - (crouch if door else smoothstep(0.32, 0.95, mount)))
	if door:
		var limit := v.entry_roof_height(side) - 0.055
		body.entry_pose(grip, reach, mount, side, false, 0.0, crouch, limit, maxf(sill.y - host.global_position.y, 0.0))
		var outward := v.global_basis.x * side
		body.set_entry_clip(outward if crouch > 0.30 else Vector3.ZERO, v.global_position - outward * v.width * 0.5)
	else:
		body.entry_pose(grip, reach, mount, side, true, 0.0)
	body.visible = true
	CarOccupants.ride_in(v, body, mount)


func _end_step() -> void:
	vehicle.set_entry_door(0.0)
	host.global_position = RailNetwork.deck_at(vehicle.to_global(vehicle.entry_stand(side)))
	host.global_rotation.y = _yaw_out
	body.visible = true
	body.clear_entry_pose()
	CarOccupants.ride_out(body)
	_release_vehicle()
	if vehicle.roll != null:
		vehicle.roll.rider = false
		vehicle.roll.rest_on_stand()
	_finish()


func _dive(delta: float) -> void:
	_t += delta
	if not _dived:
		var p := clampf(_t / DIVE_DOOR_TIME, 0.0, 1.0) if _has_door else 1.0
		if _has_door:
			vehicle.set_entry_door(Player.DOOR_SWING * smoothstep(0.0, 1.0, p), side)
		_place_seat()
		if p >= 1.0:
			_launch()
		return
	if _settle > 0:
		_settle -= 1
		if _settle == 0:
			_finish()
	if _tail >= 0.0:
		_tail += delta
		if _has_door:
			var closing := clampf((_tail - DIVE_CLOSE_DELAY) / DIVE_CLOSE_TIME, 0.0, 1.0)
			vehicle.set_entry_door(Player.DOOR_SWING * (1.0 - smoothstep(0.0, 1.0, closing)), side)
			if closing >= 1.0:
				Sfx.play_at("door_close", vehicle.global_position, -7.0)
				_tail = -1.0
		else:
			_tail = -1.0


func _launch() -> void:
	_dived = true
	var v := vehicle
	var outward := v.global_basis.x * side
	var lin := Vector3(v.linear_velocity.x, 0.0, v.linear_velocity.z)
	dive_speed = lin.length()
	var sill := v.to_global(v.entry_sill(side)) + Vector3.UP * v.deck
	var spot := sill + outward * 0.25
	host.global_position = Vector3(spot.x, maxf(Terrain.height(spot.x, spot.z), sill.y - 0.5), spot.z)
	host.global_rotation.y = _yaw_out
	body.visible = true
	body.clear_entry_pose()
	CarOccupants.ride_out(body)
	var push := lin * DIVE_MOMENTUM + outward * DIVE_SIDE_SPEED
	if dive_handler.is_valid():
		dive_handler.call(push, v)
	else:
		body.ragdoll(push, 0.6, DIVE_LIFT, false, DIVE_GETUP_DELAY, v)
		Sfx.play_at("punch", host.global_position, -4.0, 0.7)
	_settle = SETTLE_FRAMES
	_tail = 0.0


func _release_vehicle() -> void:
	if not is_instance_valid(vehicle):
		return
	if vehicle.entry_user == host:
		vehicle.entry_user = null
	vehicle.set_entry_door(0.0)
	vehicle.clear_controls()
	CarOccupants.clear(vehicle)


func cancel() -> void:
	_abort()


func _abort() -> void:
	if done:
		queue_free()
		return
	if is_instance_valid(body):
		body.visible = true
		body.clear_entry_pose()
		CarOccupants.ride_out(body)
	_release_vehicle()
	_finish()


func _finish() -> void:
	if done:
		return
	done = true
	finished.emit(mode)
	if _tail < 0.0:
		queue_free()
