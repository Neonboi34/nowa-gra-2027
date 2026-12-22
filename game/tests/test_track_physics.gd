extends SceneTree

const Track = preload("res://scripts/world/test_track.gd")

var streamer := WorldStreamer.new()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.add_child(streamer)
	for world in ["normal", "test"]:
		assert(streamer.load_world("res://data/worlds/" + world))
		var c := streamer.track_center
		assert(c == Terrain.track_center)
		for p in [Vector3(-48,0.6,11.5), Vector3(0,1.2,11.5), Vector3(48,2,11.5), Vector3(-30,3,18.5), Vector3(0,0,-38)]:
			var x: float = c.x + p.x
			var z: float = c.y + p.z
			assert(is_equal_approx(Terrain.height(x,z) - Terrain.base_height(x,z), p.y))
		assert(streamer.surface_at(Terrain.at2(c+Vector2(0,25.5))).grip < 0.7)
		assert(streamer.surface_at(Terrain.at2(c+Vector2(55,25.5))).grip == 1.0)
		if not await _drive(c, "sedan"):
			quit(1)
			return
	var center := streamer.track_center
	if not await _drive(center, "pickup"):
		quit(1)
		return
	for lane in [0,2,3]:
		if not await _drive(center, "sedan", lane):
			quit(1)
			return
	print("PASS track physics")
	quit()

func _drive(c: Vector2, model: String, lane := 1) -> bool:
	var car := VehicleFactory.make(model, RandomNumberGenerator.new())
	root.add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, -PI/2), Terrain.at2(c + Vector2(-72,Track.LANES[lane])))
	car.surface_query = streamer.surface_at
	car.freeze = false
	await physics_frame
	await physics_frame
	car.linear_velocity = Vector3(18,0,0)
	var peaks := [0.0,0.0,0.0]
	var landings := 0
	var flying := false
	var max_height := 0.0
	var saw_gravel := false
	for i in 1300:
		car.set_controls(clampf((18.0-car.linear_velocity.x)*0.3,0,1),0,0,false)
		await physics_frame
		var p := car.global_position
		var x := p.x-c.x
		max_height = maxf(max_height,p.y)
		saw_gravel = saw_gravel or car.surface_name == "gravel"
		if car.track_airborne:
			var ramp := clampi(1+roundi(x/48.0),0,2)
			peaks[ramp] = maxf(peaks[ramp], p.y-Terrain.height(p.x,p.z))
		elif flying:
			landings += 1
		flying = car.track_airborne
		if x > 86:
			break
	print(model, " ", c, " clearance ", peaks, " landings ", landings, " end ", car.global_position.x-c.x)
	var finished := car.global_position.x-c.x > 85 and not flying
	car.free()
	match lane:
		0: return finished and landings >= 3
		1: return finished and landings == 3 and peaks[0] > 0.25 and peaks[1] > peaks[0] and peaks[2] > peaks[1]
		2: return finished and max_height >= 2.99
		3: return finished and saw_gravel and landings == 0
	return false