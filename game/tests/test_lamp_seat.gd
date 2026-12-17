extends SceneTree

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _brute(tops: PackedVector3Array, x: float, z: float, y_ref: float) -> float:
	var best := -INF
	var gap := INF
	for t in range(0, tops.size() - 2, 3):
		var a := tops[t]
		var b := tops[t + 1]
		var c := tops[t + 2]
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-9:
			continue
		var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		var l3 := 1.0 - l1 - l2
		if l1 < -0.002 or l2 < -0.002 or l3 < -0.002:
			continue
		var y := l1 * a.y + l2 * b.y + l3 * c.y
		var g := absf(y - y_ref)
		if g < gap and g < LampSeat.REACH:
			gap = g
			best = y
	return best


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for id in ["sedan", "pickup", "tipper", "van"]:
		var geo := VehicleBody.entry_meshes(id, "", 0)
		var mesh: Mesh = geo["body"]
		var tops := LampSeat._tops(mesh)
		var grid: Dictionary = LampSeat._grids[mesh.get_instance_id()]
		var same := 0
		var total := 400
		for i in total:
			var x := rng.randf_range(-1.2, 1.2)
			var z := rng.randf_range(-3.0, 3.0)
			var y := rng.randf_range(0.2, 1.4)
			var a := LampSeat.top_at(tops, grid, x, z, y)
			var b := _brute(tops, x, z, y)
			if (is_inf(a) and is_inf(b)) or is_equal_approx(a, b):
				same += 1
		_check(same == total, "%s grid lookup matches brute force (%d of %d)" % [id, same, total])
		var t0 := Time.get_ticks_usec()
		var spec := VehicleModels.spec(id)
		for lp in spec["lamps"]["head"]:
			LampSeat.seat(mesh, Vector3(lp[0], lp[1], lp[2]) + Vector3(0.001, 0.0, 0.0), Vector2(0.1, 0.05))
		_check(float(Time.get_ticks_usec() - t0) / 1000.0 < 40.0, "%s head lamps seat quickly" % id)
	print("ALL OK" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
