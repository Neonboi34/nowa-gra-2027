extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	for id: String in VehicleBody.COACHWORK:
		var car := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
		root.add_child(car)
		car.freeze = true
		var wheels := 0
		var first: Dictionary
		for p in car.parts.parts:
			if p.kind != CarParts.WHEEL:
				continue
			wheels += 1
			var pos: Vector3 = p.node.position
			_check(absf(pos.y - p.r) < 0.02, id + " tyre height " + str(pos))
			if first.is_empty():
				first = p
		_check(wheels == 4, id + " four wheels")
		if not first.is_empty():
			car.parts.detach(first, 15.0)
			_check(not first.has("node") and car.parts.axle_missing(true) + car.parts.axle_missing(false) == 1, id + " one detached wheel")
		for side in [-1.0, 1.0]:
			car.roll.reset()
			car.roll.phi = side * (PI - 0.18)
			for tick in 360:
				car.roll.step(1.0 / 120.0, 0, 0, 0)
			_check(car.roll.flipped and car.roll.wheels_down == 0 and car.roll.grip_k == 0.0 and absf(car.roll.omega) < 0.1, id + " rests on roof")
		car.repair()
		_check(car.roll.resting_upright() and not car.roll.flipped and car.parts.axle_missing(true) + car.parts.axle_missing(false) == 0, id + " repair")
		car.free()
		await process_frame
	print("Rollover and wheels: %d models, %d failures" % [VehicleBody.COACHWORK.size(), failures])
	quit(1 if failures else 0)
