extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	# A 30% descent onto a banked road, away from the test course.
	Terrain.w = 128
	Terrain.h = 32
	Terrain.cell = 1.0
	Terrain.data.resize(Terrain.w * Terrain.h)
	for z in Terrain.h:
		for x in Terrain.w:
			var bank := 0.12 * (z - 16) * smoothstep(25.0, 34.0, x)
			Terrain.data[z * Terrain.w + x] = clampf((45.0 - x) * 0.3, 0.0, 6.0) + bank
	var car := VehicleFactory.make("sedan", RandomNumberGenerator.new())
	root.add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Terrain.at2(Vector2(10, 16)))
	car.freeze = false
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(17, 0, 0)
	var suspension := car._suspension
	var peak := 0.0
	var landings := 0
	var was_flying := false
	var angle_step := 0.0
	var compression := 0.0
	var bank := 0.0
	var split := 0.0
	for tick in 650:
		var before := suspension.angles
		await physics_frame
		var p := car.global_position
		angle_step = maxf(angle_step, before.distance_to(suspension.angles))
		if car.track_airborne:
			peak = maxf(peak, p.y - Terrain.height(p.x, p.z))
		elif was_flying:
			landings += 1
		if landings > 0:
			compression = minf(compression, suspension.heave)
			bank = maxf(bank, absf(suspension.angles.y))
			split = maxf(split, absf(suspension.axle_grip.x - suspension.axle_grip.y))
		was_flying = car.track_airborne
		if p.x > 80:
			break
	print("peak ", peak, " landings ", landings, " compression ", compression, " angle step ", angle_step, " bank ", bank, " split ", split)
	_check(peak > 0.4 and landings == 1, "one flight over the downhill break")
	_check(angle_step < 0.04 and bank > 0.08, "smooth pitch and bank response")
	_check(split > 0.5 and compression < -0.02, "axles regain grip separately and suspension compresses")
	_check(car.global_position.x > 80 and absf(suspension.heave) < 0.01 and not car.track_airborne, "settles after the descent")
	car.free()
	await _climb()
	quit(1 if failures else 0)


func _climb() -> void:
	var car := VehicleFactory.make("pickup", RandomNumberGenerator.new())
	root.add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2), Terrain.at2(Vector2(56, 16)))
	car.freeze = false
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(-19, 0, 0)
	var max_pitch := 0.0
	var max_step := 0.0
	var early_launch := false
	var crest_jump := false
	for tick in 650:
		var before := car._suspension.angles
		await physics_frame
		var p := car.global_position
		max_pitch = maxf(max_pitch, car._suspension.angles.x)
		max_step = maxf(max_step, before.distance_to(car._suspension.angles))
		if car.track_airborne:
			if p.x > 26:
				early_launch = true
			else:
				crest_jump = true
		if p.x < 3:
			break
	print("uphill pitch ", max_pitch, " angle step ", max_step, " end ", car.global_position)
	_check(not early_launch and max_pitch > 0.25 and max_step < 0.04, "pickup follows the steep climb without launching at its foot")
	_check(crest_jump and car.global_position.x < 3 and not car.track_airborne, "pickup carries speed over the crest and lands")
	car.free()
