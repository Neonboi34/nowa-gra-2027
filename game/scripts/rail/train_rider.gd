class_name TrainRider
extends RefCounted

const FLOOR := TrainMeshes.FLOOR
const AISLE := 0.52
const DOOR_ZONE := 0.78
const EXIT_X := 1.3
const SEAT_REACH := 1.7
const SEAT_DROP := 0.2

var player: Player
var system: TrainSystem
var cam: TopDownCamera
var active := false
var car: TrainCar
var train: Train
var local := Vector3.ZERO
var seated := false
var seat_i := -1
var face_local := 0.0
var prev_iso := 1
var near_seat := -1


func in_train() -> bool:
	return active


func enter(c: TrainCar, t: Train) -> void:
	if active:
		return
	car = c
	train = t
	active = true
	seated = false
	seat_i = -1
	var inv := c.global_transform.affine_inverse()
	local = inv * player.global_position
	local.y = FLOOR
	local.x = clampf(local.x, -1.4, 1.4)
	var yaw_car := _car_yaw()
	face_local = wrapf(player.rotation.y - yaw_car, -PI, PI)
	player._set_collisions(false)
	player.velocity = Vector3.ZERO
	player.body.motion_frame = c
	if cam != null:
		prev_iso = cam.mode()
		cam.set_iso(true)
	system.set_cutaway(t.id, true)


func _car_yaw() -> float:
	var f := -car.global_transform.basis.z
	return atan2(-f.x, -f.z)


func leave(world_pos: Vector3) -> void:
	if not active:
		return
	active = false
	if seated:
		player.body.stop_gesture(CharBody.Gesture.SIT)
		if train != null and seat_i >= 0:
			system.sim.free_seat(train, car.index, seat_i)
	seated = false
	player.body.motion_frame = null
	player._set_collisions(true)
	player._place_on_surface(world_pos)
	player._loco.snap(player.rotation.y)
	if cam != null and prev_iso != Settings.CamMode.ISO:
		cam.set_mode(prev_iso)
	system.set_cutaway(train.id, false)
	car = null
	train = null


func force_exit() -> void:
	if not active:
		return
	var pos := player.global_position
	if is_instance_valid(car):
		pos = car.global_transform * Vector3(local.x, FLOOR, local.z)
	leave(pos)


func _door_zone_at(z: float) -> Dictionary:
	for dz: Dictionary in car.door_zones():
		if absf(z - float(dz["z"])) <= DOOR_ZONE:
			return dz
	return {}


func _inside_limit() -> float:
	var box: AABB = car.spec["interior_box"]
	return box.end.z - 0.25


func _allowed(p: Vector3) -> bool:
	var lim := _inside_limit()
	if absf(p.z) > lim:
		return false
	if absf(p.x) <= AISLE:
		return true
	if absf(p.x) <= 1.5:
		return not _door_zone_at(p.z).is_empty()
	return false


func _constrain(from: Vector3, to: Vector3) -> Vector3:
	if _allowed(to):
		return to
	var tx := Vector3(to.x, to.y, from.z)
	if _allowed(tx):
		return tx
	var tz := Vector3(from.x, to.y, to.z)
	if _allowed(tz):
		return tz
	return from


func step(delta: float) -> void:
	if not active:
		return
	if player.dead or not is_instance_valid(car) or not is_instance_valid(player.body):
		force_exit()
		return
	var xf := car.global_transform
	var raw := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir: Vector2 = Vector2.ZERO if player.phone_input_locked else player._move_latch.map(raw, player._view_yaw())
	if seated:
		if dir.length() > 0.45:
			stand()
		else:
			_apply(xf, delta)
			return
	var running := Input.is_action_pressed("run") and dir.length() > 0.1
	var spd := (player.run_speed if running else player.walk_speed) * 0.9
	var frame := Engine.get_physics_frames()
	if frame - player._loco_frame > 2:
		player._loco.snap(player.rotation.y)
	player._loco_frame = frame
	player._loco.heading = player.rotation.y
	var flow: Vector2 = player._loco.step(dir.normalized() if dir.length() > 0.02 else Vector2.ZERO, spd * minf(dir.length(), 1.0), delta)
	var lv := xf.basis.inverse() * Vector3(flow.x, 0.0, flow.y)
	var want := local + Vector3(lv.x, 0.0, lv.z) * delta
	_move_to(want, xf)
	if not active:
		return
	if dir.length() > 0.1:
		player.rotation.y = player._loco.heading
		face_local = wrapf(player.rotation.y - _car_yaw(), -PI, PI)
	_apply(xf, delta)
	_scan_seats()


func _move_to(want: Vector3, xf: Transform3D) -> void:
	var lim := _inside_limit()
	var zone := _door_zone_at(want.z)
	if not zone.is_empty():
		var side := float(zone["side"])
		if want.x * side > EXIT_X and car.door_open_side(side) > 0.8:
			var out := xf * Vector3(side * (TrainMeshes.HALF_WIDTH + 0.55), FLOOR, want.z)
			leave(out)
			return
	if absf(want.z) > lim and absf(want.x) <= AISLE:
		var sign_z := signf(want.z)
		var next := system.neighbour_car(train, car, sign_z)
		if next != null:
			var probe := xf * Vector3(want.x, FLOOR, sign_z * (car.half + 1.5))
			var nl := next.global_transform.affine_inverse() * probe
			var nlim := float((next.spec["interior_box"] as AABB).end.z - 0.35)
			car = next
			local = Vector3(clampf(nl.x, -AISLE, AISLE), FLOOR, clampf(nl.z, -nlim, nlim))
			player.body.motion_frame = next
			return
	local = _constrain(local, want)


func _apply(xf: Transform3D, delta: float) -> void:
	var xf2 := car.global_transform
	var y := local.y + (SEAT_DROP if seated else 0.0)
	player.global_position = xf2 * Vector3(local.x, y, local.z)
	player.rotation.y = _car_yaw() + face_local
	player.velocity = Vector3.ZERO


func _scan_seats() -> void:
	near_seat = -1
	if seated:
		return
	var best := SEAT_REACH * SEAT_REACH
	var seats: Array = car.spec["seats"]
	var occ: PackedByteArray = train.car_seats[car.index]
	for i in seats.size():
		if occ[i] != 0 or car.folk.has(i):
			continue
		var sp: Vector3 = (seats[i] as Dictionary)["position"]
		var d := Vector2(sp.x - local.x, sp.z - local.z).length_squared()
		if d < best:
			best = d
			near_seat = i


func eject() -> void:
	if not active or train == null:
		return
	for dz: Dictionary in car.door_zones():
		var side := float(dz["side"])
		if car.door_open_side(side) > 0.8:
			var out := car.global_transform * Vector3(side * (TrainMeshes.HALF_WIDTH + 0.55), FLOOR, float(dz["z"]))
			system.eject_done()
			leave(out)
			return


func use() -> void:
	if system.asking:
		system.answer_fine()
		return
	if seated:
		stand()
	elif near_seat >= 0:
		sit(near_seat)


func sit(i: int) -> void:
	if system.sim.claim_seat(train, car.index, i, 2):
		var seat: Dictionary = (car.spec["seats"] as Array)[i]
		var sp: Vector3 = seat["position"]
		var f: Vector3 = seat["facing"]
		local = Vector3(sp.x, FLOOR, sp.z)
		face_local = atan2(-f.x, -f.z)
		seated = true
		seat_i = i
		player._loco.vel = Vector2.ZERO
		player.body.hold(CharBody.Gesture.SIT)


func stand() -> void:
	if not seated:
		return
	seated = false
	player.body.stop_gesture(CharBody.Gesture.SIT)
	system.sim.free_seat(train, car.index, seat_i)
	var at := (car.spec["seats"] as Array)[seat_i] as Dictionary
	local = Vector3(0.0, FLOOR, (at["position"] as Vector3).z)
	seat_i = -1
	player._loco.snap(player.rotation.y)


func prompt() -> String:
	var parts: PackedStringArray = []
	if system.asking:
		parts.append("Ticket check: [F] Pay fine (%d zł)  [Space] Refuse" % TrainSystem.FINE)
	if seated:
		parts.append("[F] Stand up")
	elif near_seat >= 0:
		parts.append("[F] Sit")
	if train != null:
		parts.append(system.ride_status(train, car))
	return "   ".join(parts)
