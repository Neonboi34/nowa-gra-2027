extends SceneTree

var failures := 0
var rng := RandomNumberGenerator.new()
var results := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL ", message)


func _secs(tick0: int) -> float:
	return float(Engine.get_physics_frames() - tick0) / 60.0


func _cruise(car: Vehicle, v0: float) -> float:
	return clampf((v0 - car.linear_velocity.length()) * 0.15 + 0.12, 0.0, 1.0)


func _spawn(id: String, player: Node, x: float) -> Vehicle:
	var car := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
	root.add_child(car)
	car.position = Vector3(x, 0, 0)
	car.driver = player
	car.freeze = false
	return car


func _turn(id: String, v0: float, wet: float) -> Dictionary:
	Atmosphere.wetness = wet
	var player := Player.new()
	root.add_child(player)
	var car := _spawn(id, player, 0.0)
	for i in 3:
		await physics_frame
	var guard := 0
	while car.linear_velocity.length() < v0 and guard < 2400:
		car.set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
		guard += 1
	for i in 20:
		car.set_controls(_cruise(car, v0), 0.0, 0.0, false)
		await physics_frame
	var v_in := car.linear_velocity.length()
	var yaw0 := car.rotation.y
	var yaw_prev := yaw0
	var turned := 0.0
	var t := 0.0
	var dist := 0.0
	var v_at := v_in
	var fell := false
	var tick0 := Engine.get_physics_frames()
	var last_tick := tick0
	while t < 12.0:
		car.set_controls(_cruise(car, v0), 0.0, 1.0, false)
		await physics_frame
		var now := Engine.get_physics_frames()
		t = _secs(tick0)
		dist += car.linear_velocity.length() * float(now - last_tick) / 60.0
		last_tick = now
		var yaw := car.rotation.y
		turned += absf(angle_difference(yaw_prev, yaw))
		yaw_prev = yaw
		if car.roll.wheels_down < 2 or absf(car.roll.phi) > 0.9:
			fell = true
		if turned >= PI * 0.5:
			v_at = car.linear_velocity.length()
			break
	var finished := turned >= PI * 0.5
	var radius := dist / maxf(turned, 0.01)
	var vel := car.linear_velocity
	var fwd := -car.global_transform.basis.z
	var beta := absf(atan2(vel.dot(fwd.cross(Vector3.UP)), maxf(vel.dot(fwd), 0.01))) if vel.length() > 2.0 else 0.0
	var radius_ss := v_in * v_in / maxf(car.linear_velocity.length() * absf(car.angular_velocity.y), 0.01)
	var out := {"radius": radius_ss, "path_radius": radius, "lost": v_in - v_at, "fell": fell, "spin": (not finished) or beta > 0.7, "t": t, "v_in": v_in}
	print("%-10s v0=%2.0f wet=%.0f radius=%6.1f path=%6.1f lost=%5.1f fell=%s spin=%s beta=%.2f t=%.1f" % [id, v0, wet, radius_ss, radius, v_in - v_at, fell, out["spin"], beta, t])
	car.queue_free()
	player.queue_free()
	await physics_frame
	Atmosphere.wetness = 0.0
	return out


func _coast(id: String) -> Dictionary:
	Atmosphere.wetness = 0.0
	var car := _spawn(id, null, 0.0)
	var drv := Node.new()
	car.add_child(drv)
	car.driver = drv
	for i in 3:
		await physics_frame
	var tick0 := Engine.get_physics_frames()
	var t100 := 90.0
	var top := 0.0
	while _secs(tick0) < 90.0:
		car.set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
		var kmh := car.linear_velocity.length() * 3.6
		top = maxf(top, kmh)
		if t100 >= 90.0 and kmh >= 100.0:
			t100 = _secs(tick0)
		if _secs(tick0) > t100 + 25.0:
			break
	var coast_low: Array = await _coast_time(car, 100.0, 50.0)
	var out := {"t100": t100, "top": top, "coast": coast_low[0], "coast_low": coast_low[1]}
	print("%-10s 0-100 %5.1f s  top %5.1f km/h  coast 100-50 %5.1f s  coast 60-30 %5.1f s" % [id, t100, top, coast_low[0], coast_low[1]])
	car.queue_free()
	await physics_frame
	return out


func _coast_time(car: Vehicle, from_kmh: float, to_kmh: float) -> Array:
	var res := []
	for pair in [[from_kmh, to_kmh], [60.0, 30.0]]:
		car.linear_velocity = (-car.global_transform.basis.z) * float(pair[0]) / 3.6
		for i in 5:
			car.set_controls(0.0, 0.0, 0.0, false)
			await physics_frame
		var tick0 := Engine.get_physics_frames()
		var t := 120.0
		while _secs(tick0) < 120.0:
			car.set_controls(0.0, 0.0, 0.0, false)
			await physics_frame
			if car.linear_velocity.length() * 3.6 <= float(pair[1]):
				t = _secs(tick0)
				break
		res.append(t)
	return res


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 11
	var turns := {}
	var plan := {"moto_sport": [15.0, 25.0], "moto_old": [15.0, 20.0], "scooter": [6.0, 7.5], "sedan": [6.0, 7.5, 15.0, 20.0, 25.0]}
	var only := OS.get_cmdline_user_args()
	if only.has("--coachwork"):
		for id: String in VehicleBody.COACHWORK:
			for wet in [0.0, 1.0]:
				var result: Dictionary = await _turn(id, 15.0, wet)
				_check(not result.fell and not result.spin, "%s wet=%.0f unstable" % [id, wet])
		print("Coachwork handling: %d failures" % failures)
		quit.call_deferred(1 if failures else 0)
		return
	for id: String in plan:
		if not only.is_empty() and not only.has(id):
			continue
		for v0: float in plan[id]:
			for wet in [0.0, 1.0]:
				turns["%s_%d_%d" % [id, int(v0), int(wet)]] = await _turn(id, v0, wet)
	for id: String in ["moto_sport", "moto_old", "scooter"]:
		if not plan.has(id) or not turns.has("%s_%d_0" % [id, int(plan[id][0])]):
			continue
		var speeds: Array = plan[id]
		for v0: float in speeds:
			var d: Dictionary = turns["%s_%d_0" % [id, int(v0)]]
			var w: Dictionary = turns["%s_%d_1" % [id, int(v0)]]
			var s: Dictionary = turns.get("sedan_%d_0" % int(v0), d)
			_check(not w["fell"] and not d["fell"], "%s %d must not fall" % [id, int(v0)])
			_check(not w["spin"] and not d["spin"], "%s %d must not spin out" % [id, int(v0)])
			_check(w["radius"] <= d["radius"] * 1.25, "%s %d wet radius %.1f vs dry %.1f" % [id, int(v0), w["radius"], d["radius"]])
			_check(d["radius"] <= s["radius"], "%s %d radius %.1f vs sedan %.1f" % [id, int(v0), d["radius"], s["radius"]])
			_check(id == "scooter" or d["lost"] <= s["lost"] + 0.5, "%s %d speed lost %.1f vs sedan %.1f" % [id, int(v0), d["lost"], s["lost"]])
	for id in ["sedan", "hatch", "van", "old_sedan"]:
		if only.is_empty() and VehicleModels.ids().has(id):
			await _coast(id)
	print("Handling feel: %d failures" % failures)
	quit.call_deferred(1 if failures else 0)
