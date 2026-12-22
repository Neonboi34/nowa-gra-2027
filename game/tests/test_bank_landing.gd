extends SceneTree

var hits: Array[float] = []
var failures := 0
var model: String


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _spawn(offset: Vector2, yaw: float) -> Vehicle:
	hits.clear()
	var car := VehicleFactory.make(model, RandomNumberGenerator.new())
	root.add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), Terrain.at2(Terrain.track_center + offset))
	car.impact.connect(func(force: float) -> void: hits.append(force))
	Vehicle.focus = car.global_position
	car.freeze = false
	return car


func _run() -> void:
	Terrain.track_center = Terrain.Track.TEST_CENTER
	Terrain.w = 2
	Terrain.h = 2
	Terrain.data.resize(4)
	for id in ["sedan", "pickup", "brzdac", "sport", "zuk_a"]:
		model = id
		print("Testing ", model)
		await _test_model()
		await _fast_crest()
	quit(1 if failures else 0)


func _test_model() -> void:
	# F12, 21 December. Approach the 3 m bank from the gravel lane.
	var car := _spawn(Vector2(-32, 27), deg_to_rad(-24.6))
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(4, 0, -9)
	var peak := 0.0
	for tick in 100:
		await physics_frame
		peak = maxf(peak, car.global_position.y)
	print("bank ", hits, " peak ", peak, " velocity ", car.linear_velocity, " hp ", car.hp)
	# Detached parts can emit a separate small jolt.
	var strikes := hits.filter(func(dv: float) -> bool: return dv > 1.5)
	_check(strikes.size() == 1 and car.hp < car.max_hp, "one damaging bank strike")
	_check(peak < 0.15 and car.linear_velocity.z > -0.5, "no climbing or sliding up the bank")
	car.free()

	car = _spawn(Vector2(-31, 26), deg_to_rad(-24.6))
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(2.05, 0, -3.68)
	peak = 0.0
	for tick in 240:
		car.set_controls(0.65, 0, 0, false)
		await physics_frame
		peak = maxf(peak, car.global_position.y)
	print("slow approach ", hits, " peak ", peak, " velocity ", car.linear_velocity)
	_check(peak < 0.15 and car.linear_velocity.length() < 3.0, "throttle against the bank cannot lift or fling the car")
	car.free()

	# Run the highest jump backwards at the speed shown in the third capture.
	car = _spawn(Vector2(60, 11.5), PI / 2)
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(-13.1, 0, 0)
	var before := 0.0
	var after := 0.0
	for tick in 360:
		await physics_frame
		if car.track_airborne:
			before = car.linear_velocity.length()
		elif before > 0.0:
			after = car.linear_velocity.length()
			break
	print("jump ", hits, " speed ", before, " -> ", after)
	_check(hits.size() == 1 and before > 0 and after < before * 0.95, "landing gives one jolt and scrubs speed")
	await physics_frame
	_check(car.hp < car.max_hp, "hard landing damages the chassis")
	car.free()
	car = _spawn(Vector2(-64, 4.5), -PI / 2)
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(10, 0, 0)
	for tick in 330:
		await physics_frame
		if car.global_position.x > Terrain.track_center.x - 42:
			break
	_check(car.global_position.x > Terrain.track_center.x - 42 and car.hp == car.max_hp,
			"ordinary 12 and 22 cm bumps cause no damage")
	car.free()


func _fast_crest() -> void:
	var car := _spawn(Vector2(-74, 18.5), -PI / 2)
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(25, 0, 0)
	var peak := 0.0
	var settled := false
	for tick in 650:
		await physics_frame
		var p := car.global_position
		peak = maxf(peak, p.y)
		if p.x - Terrain.track_center.x > 0.0:
			settled = not car.track_airborne and absf(p.y) < 0.1 and car.roll.wheels_down == 2
			break
	print(model, " crest peak ", peak, " end ", car.global_position - Terrain.at2(Terrain.track_center))
	_check(peak >= 2.95 and settled, model + " clears the 3 m crest at 90 km/h and settles")
	car.free()
