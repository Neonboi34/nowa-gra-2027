extends SceneTree

var failures := 0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _player() -> Player:
	var player := Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.phone_input_locked = true
	return player


func _frames(seconds: float) -> int:
	return int(seconds * Engine.physics_ticks_per_second)


func _bike(id: String, at: Vector3) -> Vehicle:
	var v := VehicleFactory.make(id, rng)
	v.position = at
	root.add_child(v)
	v.freeze = false
	return v


func _camera() -> void:
	var bike := TopDownCamera.drive_zoom_floor(true, 0.0)
	var car := TopDownCamera.drive_zoom_floor(false, 0.0)
	var fast := TopDownCamera.drive_zoom_floor(true, 25.0)
	var last := 0.0
	var smooth := true
	for i in 61:
		var z := TopDownCamera.drive_zoom_floor(true, i * 0.5)
		smooth = smooth and z >= last and (i == 0 or z - last < 0.04)
		last = z
	_check(bike <= 0.5 and car > bike and car < 0.7 and absf(fast - 0.88) < 0.001 and absf(TopDownCamera.drive_zoom_floor(false, 25.0) - 0.88) < 0.001 and smooth,
		"zoom floor bike %.2f car %.2f fast %.2f" % [bike, car, fast])


func _ride(id: String, steer: float, brake_hand: float, seconds: float, label: String, should_fall: bool) -> void:
	var v := _bike(id, Vector3(0, 0, 0))
	var player := _player()
	player._finish_enter(v)
	v.set_surface(0.68, 2.0, "grass")
	v.linear_velocity = Vector3.FORWARD * 15.0
	for i in _frames(0.5):
		v.set_controls(0.6, 0.0, 0.0, false)
		await physics_frame
	var entry := v.linear_velocity.length()
	var worst := 0.0
	for i in _frames(seconds):
		if player.vehicle != v:
			break
		var hand := float(i) / Engine.physics_ticks_per_second < brake_hand
		v.set_controls(0.0 if hand else 0.6, 0.0, steer, hand)
		await physics_frame
		var vel := v.linear_velocity
		if vel.length() > 6.5:
			worst = maxf(worst, rad_to_deg(absf(vel.signed_angle_to(v.forward(), Vector3.UP))))
	var fell := player.vehicle != v
	if fell:
		for i in _frames(1.5):
			await physics_frame
		fell = v.roll.wheels_down == 0 and v.driver == null
	_check(fell == should_fall, "%s %s entry %.1f worst slip %.0f deg fell=%s hp=%.0f" % [id, label, entry, worst, fell, player.hp])
	player.queue_free()
	v.queue_free()
	for i in 3:
		await physics_frame


func _still(label: String, v: Vehicle) -> void:
	for i in _frames(4.0):
		await physics_frame
	var at := v.global_position
	var yaw := v.rotation.y
	for i in _frames(2.0):
		await physics_frame
	_check(v.global_position.distance_to(at) < 0.001 and absf(angle_difference(yaw, v.rotation.y)) < 0.001 and v.linear_velocity.length() < 0.001 and v.sleeping,
		"%s: drift %.4f m yaw %.4f vel %.4f sleeping %s" % [label, v.global_position.distance_to(at), angle_difference(yaw, v.rotation.y), v.linear_velocity.length(), v.sleeping])


func _fallen() -> void:
	var v := _bike("moto_old", Vector3(40, 0, 40))
	v.roll.phi = CarRoll.REST_ANGLE
	v.linear_velocity = Vector3(5, 0, -4)
	v.angular_velocity = Vector3(0, 3, 0)
	await _still("fallen bike", v)
	var start := Vector3(40, 0, 40).distance_to(v.global_position)
	_check(start > 0.5 and start < 6.0, "fallen bike scraped %.1f m before stopping" % start)
	var car := VehicleFactory.make("sedan", rng)
	car.position = v.global_position + Vector3(0, 0, 5)
	root.add_child(car)
	car.freeze = false
	car.linear_velocity = Vector3.FORWARD * 7.0
	var was := v.global_position
	for i in _frames(1.5):
		await physics_frame
	_check(v.global_position.distance_to(was) > 0.3, "sleeping bike reacts to a hit, moved %.2f m" % v.global_position.distance_to(was))
	car.queue_free()
	v.queue_free()
	var truck := VehicleFactory.make("box_truck", rng)
	truck.position = Vector3(80, 0, 40)
	root.add_child(truck)
	truck.freeze = true
	var lean := _bike("moto_old", Vector3(80.0 - truck.width * 0.5 - 0.75, 0, 40))
	lean.roll.phi = CarRoll.REST_ANGLE
	await _still("bike lying against a truck", lean)
	truck.queue_free()
	lean.queue_free()
	await physics_frame


func _barrier(id: String, speed: float, throttle: float) -> void:
	var arm := RailVisuals.Barrier.new()
	arm.position = Vector3(100, 0.9, 100)
	root.add_child(arm)
	var mesh := MeshInstance3D.new()
	mesh.mesh = RailMeshes.barrier_arm()
	arm.add_child(mesh)
	arm.pose(Basis(Vector3.UP, PI * 0.5), 0.0)
	var car := VehicleFactory.make(id, rng)
	car.position = Vector3(102, 0, 100.25 + car.length * 0.5)
	root.add_child(car)
	car.freeze = false
	var drv := Node3D.new()
	root.add_child(drv)
	car.driver = drv
	car.linear_velocity = Vector3.FORWARD * speed
	var hp := car.hp
	var before := speed
	var after := -1.0
	for i in _frames(4.0):
		if not arm.broken:
			before = car.linear_velocity.length()
		car.set_controls(throttle, 0.0, 0.0, false)
		await physics_frame
		if arm.broken and after < 0.0:
			for k in 3:
				await physics_frame
			after = car.linear_velocity.length()
			break
	var kept := after / maxf(before, 0.1)
	var ok := arm.broken and hp - car.hp < 1.0
	if throttle == 0.0 and speed > 5.0:
		ok = ok and kept > 0.95
	_check(ok, "%s breaks arm at %.1f m/s throttle %.1f: kept %.3f hp lost %.1f" % [id, speed, throttle, kept, hp - car.hp])
	if ok and speed > 5.0:
		for i in _frames(1.0):
			await physics_frame
		_check(car.position.z < 99.0, "%s drives through, z %.1f" % [id, car.position.z])
	car.queue_free()
	drv.queue_free()
	arm.queue_free()
	for i in 3:
		await physics_frame


func _parking() -> void:
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/test/testbed/roads.json"))
	var manager := ParkingManager.new()
	var spots: Array = roads["parking"]
	for i in spots.size():
		manager._spots.append(spots[i])
		var k := Vector2i(int(floor(float(spots[i][0]) / ParkingManager.CELL)), int(floor(float(spots[i][1]) / ParkingManager.CELL)))
		if not manager._grid.has(k):
			manager._grid[k] = []
		manager._grid[k].append(i)
	var boxes: Array = []
	var yaws := 0
	var worst_yaw := 0.0
	var worst_shift := 0.0
	var straight := 0
	for i in spots.size():
		var p := Vector2(spots[i][0], spots[i][1])
		var dir := Vector2(spots[i][2], spots[i][3]).normalized()
		var off := ParkingManager.park_offset(i, 5.15, 2.0, manager._neighbours(i, p, dir))
		_same(off == ParkingManager.park_offset(i, 5.15, 2.0, manager._neighbours(i, p, dir)))
		var at := p + Vector2(-dir.y, dir.x) * off.y + dir * off.z
		var face := dir.rotated(-off.x)
		var side := Vector2(-face.y, face.x)
		boxes.append(PackedVector2Array([at + face * 2.575 + side, at + face * 2.575 - side, at - face * 2.575 - side, at - face * 2.575 + side]))
		worst_yaw = maxf(worst_yaw, absf(rad_to_deg(off.x)))
		worst_shift = maxf(worst_shift, p.distance_to(at))
		if absf(rad_to_deg(off.x)) <= 2.55:
			yaws += 1
		if absf(rad_to_deg(off.x)) < 0.5:
			straight += 1
	var overlaps := 0
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if (boxes[i][0] as Vector2).distance_to(boxes[j][0]) < 12.0 and not Geometry2D.intersect_polygons(boxes[i], boxes[j]).is_empty():
				overlaps += 1
	_check(overlaps == 0, "parked footprints overlap %d of %d" % [overlaps, boxes.size()])
	_check(worst_yaw <= 5.0 and worst_shift < 0.3 and yaws > spots.size() * 0.8 and straight < spots.size() * 0.4,
		"parked yaw max %.1f deg, usual %d/%d, nearly straight %d, shift max %.2f" % [worst_yaw, yaws, spots.size(), straight, worst_shift])
	manager.free()


func _same(ok: bool) -> void:
	if not ok:
		_check(false, "parking offset is not deterministic")


func _sounds() -> void:
	var picks := [Sfx.crash_name(0.5, Sfx.Hit.SOLID), Sfx.crash_name(2.0, Sfx.Hit.SOLID), Sfx.crash_name(5.0, Sfx.Hit.SOLID), Sfx.crash_name(12.0, Sfx.Hit.SOLID),
		Sfx.crash_name(6.0, Sfx.Hit.WOOD), Sfx.crash_name(3.0, Sfx.Hit.PERSON), Sfx.crash_name(4.0, Sfx.Hit.SCRAPE)]
	_check(picks == ["", "crash_knock", "crash_crunch", "crash_smash", "crash_wood", "crash_body", "crash_scrape"], "crash streams chosen %s" % [picks])
	var maker := Sfx.new()
	var t0 := Time.get_ticks_usec()
	var streams := maker._build_crashes()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check(streams.size() == 6 and ms < 150.0, "%d crash streams built in %.0f ms" % [streams.size(), ms])
	maker.free()
	var sfx := Sfx.new()
	root.add_child(sfx)
	var v := VehicleFactory.make("sedan", rng)
	v.position = Vector3(140, 0, 140)
	root.add_child(v)
	v.freeze = false
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 2, 0.5)
	shape.shape = box
	shape.position.y = 1.0
	wall.add_child(shape)
	wall.position = Vector3(140, 0, 134)
	root.add_child(wall)
	v.linear_velocity = Vector3.FORWARD * 12.0
	var heard := ""
	for i in _frames(1.0):
		await physics_frame
		for p: AudioStreamPlayer in sfx._players:
			if p.stream != null:
				for name_s: String in streams:
					if p.stream == sfx._streams[name_s]:
						heard = name_s
	_check(heard in ["crash_crunch", "crash_smash"], "a wall crash plays '%s'" % heard)
	wall.queue_free()
	v.queue_free()
	sfx.queue_free()
	await physics_frame


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 7
	_camera()
	_parking()
	await _sounds()
	await _fallen()
	for id in ["bicycle", "moto_old", "moto_sport"]:
		await _barrier(id, 11.1, 0.0)
	for id in ["sedan", "box_truck"]:
		await _barrier(id, 11.1, 0.0)
	await _barrier("sedan", 1.8, 0.0)
	await _barrier("sedan", 0.6, 0.5)
	for id in ["moto_old", "moto_sport", "scooter"]:
		await _ride(id, 1.0, 0.0, 3.0, "hard corner", false)
		await _ride(id, -1.0, 0.0, 3.0, "hard corner left", false)
		await _ride(id, 1.0, 0.15, 2.0, "handbrake dab", false)
		await _ride(id, 1.0, 2.0, 2.0, "violent turn", true)
	print("vehicle_round ", "OK" if failures == 0 else "FAILED")
	quit(0 if failures == 0 else 1)
