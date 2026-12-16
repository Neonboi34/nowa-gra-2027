extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_failures += 1


func _run() -> void:
	_test_default()
	_test_levels()
	_test_coherence()
	await _test_drag()
	_test_clouds()
	_test_windsock()
	print("PASS test_wind" if _failures == 0 else "FAIL test_wind (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_default() -> void:
	WindField.reset_state()
	var v := WindField.velocity_at(Vector3(120.0, 3.0, -40.0))
	_check(v.is_finite() and v.length() > 0.1 and v.length() < 40.0, "velocity_at works without an instance (%s)" % v)
	_check(is_equal_approx(WindField.dir().length(), 1.0), "default direction is a unit vector")
	_check(WindField.level() == 1, "default level is breeze")
	var low := WindField.velocity_at(Vector3(0.0, 1.0, 0.0)).length()
	var high := WindField.velocity_at(Vector3(0.0, 150.0, 0.0)).length()
	_check(high > low * 1.3, "wind is stronger with height (%.2f vs %.2f)" % [low, high])
	_check(WindField.height_profile(150.0) <= WindField.MAX_PROFILE + 0.001, "height profile is capped")


func _test_levels() -> void:
	WindField.reset_state()
	var anchor := Node3D.new()
	root.add_child(anchor)
	var wind := WindField.new()
	root.add_child(wind)
	wind.setup(anchor, null, null)
	var seen := {}
	for i in 4:
		wind.cycle_level()
		for k in 40:
			wind._process(1.0)
		var band: Vector2 = WindField.BANDS[WindField.level()]
		var s := WindField.speed()
		seen[WindField.level()] = s
		_check(s >= band.x - 0.6 and s <= band.y + 0.6, "level %d speed %.1f in band %s" % [WindField.level(), s, band])
		_check(absf(WindField.dir().length() - 1.0) < 0.001, "direction stays unit at level %d" % WindField.level())
	_check(seen.size() == 4, "cycling visits all four levels")
	_check(float(seen[3]) > float(seen[2]) and float(seen[2]) > float(seen[1]) and float(seen[1]) > float(seen[0]), "speed rises with level")
	wind.free()
	anchor.free()


func _test_coherence() -> void:
	WindField.reset_state()
	var near := 0.0
	var far := 0.0
	var n := 200
	for i in n:
		var x := float(i) * 13.7
		var z := float(i) * 5.3 - 400.0
		var a := WindField.front_at(x, z)
		near += absf(a - WindField.front_at(x + 1.0, z))
		far += absf(a - WindField.front_at(x + 350.0, z + 190.0))
	near /= n
	far /= n
	_check(near < 0.03 and near < far * 0.2, "gust field is spatially coherent (near %.4f, far %.4f)" % [near, far])


func _test_drag() -> void:
	WindField.reset_state()
	var anchor := Node3D.new()
	root.add_child(anchor)
	var wind := WindField.new()
	root.add_child(wind)
	wind.setup(anchor, null, null)
	while WindField.level() != 3:
		wind.cycle_level()
	for k in 40:
		wind._process(1.0)
	var body := RigidBody3D.new()
	body.gravity_scale = 0.0
	body.mass = 1.0
	var cs := CollisionShape3D.new()
	cs.shape = SphereShape3D.new()
	body.add_child(cs)
	root.add_child(body)
	body.global_position = Vector3(0.0, 1.0, 0.0)
	WindField.register(body, 0.4)
	_check(WindField.loose_count() == 1, "body registered")
	for i in 90:
		await physics_frame
	var d := WindField.dir()
	var along := body.linear_velocity.x * d.x + body.linear_velocity.z * d.y
	_check(along > 1.0, "drag pushes a loose body downwind (%.2f m/s along wind)" % along)
	_check(body.linear_velocity.length() < WindField.speed() * 2.5, "drag speed stays bounded")
	body.free()
	wind.free()
	anchor.free()
	WindField.reset_state()


func _test_clouds() -> void:
	CloudLayer.reset_state()
	var lo := 1.0
	var hi := 0.0
	for i in 400:
		var d := CloudLayer.density_at(Vector2(float(i) * 37.0, float(i) * 11.0))
		lo = minf(lo, d)
		hi = maxf(hi, d)
	_check(lo >= 0.0 and hi <= 1.0 and hi > lo, "cloud density in range (%.2f..%.2f)" % [lo, hi])
	var clear := 0.0
	var over := 0.0
	for i in 400:
		var p := Vector2(float(i) * 37.0, float(i) * 11.0)
		clear += CloudLayer.density_at(p, 0.1)
		over += CloudLayer.density_at(p, 0.95)
	_check(over > clear * 3.0, "overcast covers more sky than clear (%.1f vs %.1f)" % [over, clear])
	_check(CloudLayer.cloud_base() > 150.0 and CloudLayer.coverage() >= 0.0, "cloud API available")


func _test_windsock() -> void:
	var sock := Windsock.make_windsock()
	_check(sock != null and sock.get_child_count() > 0, "windsock builds")
	sock.free()
