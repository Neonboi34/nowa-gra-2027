extends SceneTree

const GW := 160
const GH := 40
const RIVER_FROM := 60
const RIVER_TO := 100

var failures := 0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if ok:
		print("ok   ", message)
	else:
		failures += 1
		print("FAIL ", message)


func _setup_terrain() -> void:
	Terrain.w = GW
	Terrain.h = GH
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = 4.0
	Terrain.data = PackedFloat32Array()
	Terrain.water = PackedFloat32Array()
	Terrain.data.resize(GW * GH)
	Terrain.water.resize(GW * GH)
	Terrain.data.fill(10.0)
	Terrain.water.fill(Terrain.NO_WATER)
	for iz in GH:
		for ix in range(RIVER_FROM, RIVER_TO + 1):
			Terrain.data[iz * GW + ix] = 7.0
			Terrain.water[iz * GW + ix] = 10.0


func _run_case(model: String, speed: float, skip_allowed: bool) -> Dictionary:
	var car := VehicleFactory.make(model, rng, "", Color.CORAL, 0)
	root.add_child(car)
	car.heavy = not skip_allowed
	car.position = Vector3(120.0, 10.0, 80.0)
	car.rotation.y = -PI * 0.5
	car.freeze = false
	if car.two_wheel:
		var drv := Node.new()
		car.add_child(drv)
		car.driver = drv
	car.linear_velocity = Vector3(speed, 0.0, 0.0)
	var res := {"rise": 0.0, "hops": 0, "max_x": 0.0, "end_x": 0.0, "flooded": false, "air_wet": false, "was_air": false, "max_soak": 0.0, "hp_lost": 0.0}
	var hp0 := car.hp
	for i in 1500:
		Vehicle.focus = car.global_position
		car.set_controls(0.0, 0.0, 0.0, false)
		await physics_frame
		var air := car.is_skipping()
		res["hops"] = car.skip_hops
		if air:
			res["rise"] = maxf(res["rise"], car.skip_air_y() - 10.0)
			if car.flooded or car._wet_drag > 0.0:
				res["air_wet"] = true
		res["max_x"] = maxf(res["max_x"], car.global_position.x)
		res["max_soak"] = maxf(res["max_soak"], car._soak_t)
		if car.global_position.x > 400.0 or car.flooded:
			break
	res["end_x"] = car.global_position.x
	res["flooded"] = car.flooded
	res["hp_lost"] = hp0 - car.hp
	car.queue_free()
	await physics_frame
	return res


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 3
	var saved_data := Terrain.data
	var saved_water := Terrain.water
	_setup_terrain()
	_check(Terrain.has_water(), "synthetic river loads")
	var base := await _run_case("sedan", 30.0, false)
	print("baseline: ", base)
	var fast := await _run_case("sedan", 30.0, true)
	print("sedan 30: ", fast)
	_check(fast["hops"] >= 2, "sedan at 30 m/s skips more than once (%d)" % fast["hops"])
	_check(fast["rise"] >= 1.0, "sedan rises at least 1 m above the water (%.2f)" % fast["rise"])
	_check(not fast["air_wet"], "no water drag or flood during hops")
	_check(fast["max_x"] > base["max_x"] + 5.0, "skipping travels further than sinking (%.1f vs %.1f)" % [fast["max_x"], base["max_x"]])
	_check(fast["hp_lost"] < 40.0, "skipping does not wreck the car (%.1f hp)" % fast["hp_lost"])
	var slow := await _run_case("sedan", 10.0, true)
	print("sedan 10: ", slow)
	_check(slow["hops"] == 0 and slow["rise"] == 0.0, "sedan at 10 m/s does not hop")
	var moto := await _run_case("moto_sport", 30.0, true)
	print("moto 30: ", moto)
	_check(moto["hops"] >= 1 and moto["rise"] >= 1.0, "motorcycle at 30 m/s hops")
	var truck := await _run_case("box_truck", 30.0, true)
	print("truck 30: ", truck)
	_check(truck["hops"] == 0, "heavy truck does not hop")
	Terrain.data = saved_data
	Terrain.water = saved_water
	print("Water skip: %d failures" % failures)
	quit.call_deferred(1 if failures else 0)
