extends SceneTree

var failures := 0
var rng := RandomNumberGenerator.new()
var hits: Array[float] = []


func _initialize() -> void:
	rng.seed = 5
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _spawn(id: String, pos: Vector2, yaw: float) -> Vehicle:
	hits.clear()
	var car := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
	root.add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), Terrain.at2(Terrain.track_center + pos))
	car.impact.connect(func(force: float) -> void: hits.append(force))
	car.freeze = false
	Vehicle.focus = car.global_position
	return car


func _wait(count: int) -> void:
	for i in count:
		await physics_frame


func _wall(speed: float) -> void:
	var car := _spawn("sedan", Vector2(-29, 27), 0.0)
	await _wait(3)
	car.linear_velocity = Vector3(0, 0, -speed)
	var peak := 0.0
	var tilt := 0.0
	for i in 180:
		await physics_frame
		peak = maxf(peak, car.global_position.y)
		tilt = maxf(tilt, acos(clampf(car._tilt.global_basis.y.y, -1.0, 1.0)))
	var left := car.linear_velocity.length()
	print("wall %.0f m/s: peak y %.2f tilt %.1f deg speed left %.2f hp %.0f/%.0f" % [speed, peak, rad_to_deg(tilt), left, car.hp, car.max_hp])
	_check(peak < 0.15 and rad_to_deg(tilt) < 12.0, "steep face does not lift or tip the car at %.0f" % speed)
	_check(left < speed * 0.4, "steep face stops the car at %.0f" % speed)
	car.queue_free()
	await physics_frame


func _air_side() -> void:
	var car := _spawn("sedan", Vector2(-29, 25), 0.0)
	await _wait(3)
	car.track_airborne = true
	car._suspension.airborne = true
	car._suspension.vy = 1.0
	car.global_position.y = 1.2
	car._suspension._last = car.global_position
	car.linear_velocity = Vector3(4, 0, -9)
	var low_after := -1
	var start := car.global_position
	for i in 150:
		await physics_frame
		if low_after < 0 and car.global_position.y < 0.05:
			low_after = i
	var end := car.global_position
	print("air side hit: down after %d ticks, moved %.1f m along, y %.2f, vz %.2f" % [low_after, end.x - start.x, end.y, car.linear_velocity.z])
	_check(low_after >= 0 and low_after < 80 and not car.track_airborne, "airborne side hit slides down and does not stick")
	_check(car.linear_velocity.z > -0.5 and end.x - start.x > 1.0, "scrapes along the face")
	car.queue_free()
	await physics_frame


func _landing() -> void:
	var car := _spawn("sedan", Vector2(60, 11.5), PI / 2)
	await _wait(3)
	car.linear_velocity = Vector3(-15, 0, 0)
	var flew := false
	var down := -1
	var lowest := 0.0
	var rebound := 0.0
	var before := 0.0
	var after := 0.0
	var peak := 0.0
	for i in 420:
		await physics_frame
		if car.track_airborne:
			flew = true
			before = car.linear_velocity.length()
			peak = maxf(peak, car.global_position.y - Terrain.height(car.global_position.x, car.global_position.z))
		elif flew:
			if down < 0:
				down = i
				after = car.linear_velocity.length()
			lowest = minf(lowest, car._suspension.heave)
			if lowest < -0.05:
				rebound = maxf(rebound, car._suspension.heave)
			if i > down + 90:
				break
	print("landing: air %.2f m, speed %.1f -> %.1f, compression %.3f, rebound %.3f, heave end %.4f, hp %.0f/%.0f" % [peak, before, after, lowest, rebound, car._suspension.heave, car.hp, car.max_hp])
	_check(lowest < -0.09, "landing compresses the springs deeply")
	_check(rebound > 0.01 and absf(car._suspension.heave) < 0.015, "bounces once and settles")
	_check(after < before * 0.96 and hits.size() >= 1, "landing scrubs speed and thuds")
	car.queue_free()
	await physics_frame


func _wheel_off() -> void:
	var car := _spawn("box_truck", Vector2(0, -20), 0.0)
	await _wait(5)
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var ring := car.to_global(Vector3(car.width * 0.5, 0, -car.cg_to_front))
	var lost: Dictionary
	for p: Dictionary in car.parts.parts:
		if p["kind"] == CarParts.WHEEL and int(p["index"]) == 1:
			lost = p
	car.parts.detach(lost, 30.0)
	var wheel: Debris
	for child in scene.get_children():
		if child is Debris and (child as Debris).radius > 0.0:
			wheel = child
	var flat := Vector2(wheel.vel.x, wheel.vel.z)
	var forward := car.forward()
	var ahead := absf(flat.dot(Vector2(forward.x, forward.z)))
	_check(flat.length() < 2.0 and ahead < 0.3, "wheel off a parked truck does not shoot forward (%.2f m/s, ahead %.2f)" % [flat.length(), ahead])
	await _wait(600)
	var travel := Vector2(wheel.global_position.x - ring.x, wheel.global_position.z - ring.z).length()
	var up := absf((wheel.global_basis * Vector3.UP).normalized().y)
	_check(travel < 6.0 and up > 0.9, "parked wheel topples nearby, moved %.2f m, axle up %.2f" % [travel, up])
	await _wait(60)
	var corner := car._tilt.to_global(Vector3(car.width * 0.5, car.bottom, -car.cg_to_front)).y
	var other := car._tilt.to_global(Vector3(-car.width * 0.5, car.bottom, car.cg_to_rear)).y
	print("sag: missing corner %.3f m, opposite %.3f m, level %.3f" % [corner, other, car.bottom])
	_check(corner < car.bottom - 0.1 and corner > 0.0 and other > car.bottom, "body sags onto the missing corner")
	car.queue_free()
	car = _spawn("sedan", Vector2(-20, -20), PI / 2)
	await _wait(5)
	car.linear_velocity = Vector3(-15, 0, 0)
	await _wait(3)
	for p: Dictionary in car.parts.parts:
		if p["kind"] == CarParts.WHEEL and int(p["index"]) == 0:
			lost = p
	car.parts.detach(lost, 4.0)
	for child in scene.get_children():
		if child is Debris and (child as Debris).radius > 0.0 and child != wheel:
			wheel = child
	var at := wheel.global_position
	print("loose ", wheel.vel, " from car ", car.linear_velocity, " yaw ", wheel._yaw, " lean ", wheel._lean)
	await _wait(120)
	print("rolling wheel travelled %.1f m in 2 s" % Vector2(wheel.global_position.x - at.x, wheel.global_position.z - at.z).length())
	_check(wheel.global_position.x < at.x - 6.0, "wheel off a moving car rolls on")
	current_scene = null
	scene.queue_free()
	car.queue_free()
	await physics_frame


func _shown_steer() -> void:
	var car := _spawn("sedan", Vector2(0, -20), 0.0)
	await _wait(3)
	car.parts.bend_wheel(0, -0.4)
	car.parts.bend_wheel(2, 0.4)
	car.parts.steer_wheels(car.steer_max)
	var worst := 0.0
	var rear := 0.0
	for p: Dictionary in car.parts.parts:
		if p["kind"] != CarParts.WHEEL or not p.has("node"):
			continue
		var axle := (p["node"] as Node3D).basis.y
		var yaw := atan2(absf(axle.z), absf(axle.x))
		worst = maxf(worst, yaw)
		if int(p["index"]) >= 2:
			rear = maxf(rear, yaw)
	print("shown wheel angles: worst %.1f deg, rear %.1f deg" % [rad_to_deg(worst), rad_to_deg(rear)])
	_check(worst < 0.6 and rear < 0.2, "bent and locked wheels stay believable")
	car.queue_free()
	await physics_frame


func _bike_hull() -> void:
	for id in ["moto_sport", "moto_old", "scooter", "bicycle"]:
		var bike := _spawn(id, Vector2(0, -20), 0.0)
		await _wait(3)
		var space := bike.get_world_3d().direct_space_state
		var found := func(x: float, z: float) -> bool:
			var from := bike.to_global(Vector3(x, 0.5, z))
			var query := PhysicsPointQueryParameters3D.new()
			query.position = from
			query.collision_mask = 2
			return not space.intersect_point(query).is_empty()
		var nose: float = -bike.length * 0.45
		_check(found.call(0.0, 0.0) and found.call(0.0, nose), id + " frame and wheels are solid")
		_check(not found.call(bike.width * 0.42, nose), id + " no box corners beside the front wheel")
		bike.queue_free()
		await physics_frame


func _wreck_arches() -> void:
	for id in ["sedan", "brzdac", "morawa", "pickup"]:
		var car := _spawn(id, Vector2(0, -20), 0.0)
		await _wait(3)
		for side: float in [-1.0, 1.0]:
			for z: float in [-0.35, 0.0, 0.35]:
				car.deform.dent(Vector3(side * car.width * 0.5, 0.6, z * car.length), 16.0, car._body)
		for z: float in [-0.5, 0.5]:
			car.deform.dent(Vector3(0.0, 0.6, z * car.length), 16.0, car._body)
		var bad := _arch_intrusions(car)
		print("%s wreck: body vertices pushed into wheels %d" % [id, bad])
		_check(bad == 0, id + " wreck keeps out of the wheels")
		car.queue_free()
		await physics_frame


func _arch_intrusions(car: Vehicle) -> int:
	var count := 0
	var skin: Dictionary = car.deform._skins[0]
	var rest: PackedVector3Array = skin["orig"]
	var verts: PackedVector3Array = skin["verts"]
	for p: Dictionary in car.parts.parts:
		if p["kind"] != CarParts.WHEEL or not p.has("node"):
			continue
		var at: Vector3 = p["pos"]
		var r := float(p["r"])
		var half := float(p["half_width"]) * 0.8
		for i in verts.size():
			var v := verts[i]
			var inside := v.x * at.x > 0.0 and absf(v.x - at.x) < half and Vector2(v.z - at.z, v.y - at.y).length() < r * 0.9
			if inside and Vector2(rest[i].z - at.z, rest[i].y - at.y).length() >= r:
				count += 1
	return count


func _wall_throw() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 4, 1)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = Terrain.at2(Terrain.track_center + Vector2(0, -28), 2.0)
	var bike := _spawn("moto_old", Vector2(0, -25.6), 0.6)
	await _wait(3)
	var push: Vector3 = bike._clear_of_walls(Vector3(-6, 2, -8))
	_check(push.z >= -0.01 and push.x < -3.0, "rider is not thrown into a wall %s" % push)
	bike.queue_free()
	wall.queue_free()
	await physics_frame


func _run() -> void:
	Terrain.track_center = Terrain.Track.TEST_CENTER
	Terrain.w = 2
	Terrain.h = 2
	Terrain.data.resize(4)
	await _wall(6.0)
	await _wall(20.0)
	if not OS.get_cmdline_user_args().has("--measure"):
		await _wall_throw()
		await _shown_steer()
		await _bike_hull()
		await _wreck_arches()
		await _wheel_off()
	await _air_side()
	await _landing()
	print("vehicle weight: %d failures" % failures)
	quit(1 if failures else 0)
