extends SceneTree

var fails := 0
var DT := 1.0 / float(Engine.physics_ticks_per_second)
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	LookPool.prime(LookPool.Mode.RANDOM)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		fails += 1


func _make(id: String, driven: bool) -> Vehicle:
	var v := VehicleFactory.make(id, rng)
	root.add_child(v)
	v.position = Vector3(0, 0, 0)
	v.freeze = false
	if driven:
		var d := Node.new()
		root.add_child(d)
		v.driver = d
	return v


func _drop(v: Vehicle) -> void:
	var d := v.driver
	v.driver = null
	if d != null:
		d.queue_free()


func _run() -> void:
	var waited := 0
	while not LookPool.available(LookPool.Mode.RANDOM) and waited < 2400:
		await physics_frame
		waited += 1
	await _acceleration()
	await _test_spin()
	await _test_fall("bicycle", 0.0)
	await _test_fall("moto_old", 0.0)
	await _test_fall("moto_sport", 8.0)
	await _test_pickup()
	await _test_sprint()
	await _test_damage()
	print("bike_feel ", "OK" if fails == 0 else "FAILED")
	quit(0 if fails == 0 else 1)


func _acceleration() -> void:
	var bicycle := _make("bicycle", true)
	for i in 3 * Engine.physics_ticks_per_second:
		bicycle.set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
	_check(bicycle.speed() > 5.0, "normal pedalling reaches 18 km/h within 3 s, got %.2f km/h" % (bicycle.speed() * 3.6))
	_drop(bicycle)
	bicycle.queue_free()
	await physics_frame
	var best := Vector2.ZERO
	for id: String in ["moto_sport", "moto_old", "scooter", "bicycle"]:
		var v := _make(id, true)
		var t30 := INF
		var t50 := INF
		for i in 12 * Engine.physics_ticks_per_second:
			v.sprint_want = true
			v.set_controls(1.0, 0.0, 0.0, false)
			await physics_frame
			if v.speed() * 3.6 >= 30.0 and is_inf(t30):
				t30 = (i + 1) * DT
			if v.speed() * 3.6 >= 50.0:
				t50 = (i + 1) * DT
				break
		print("%s 0-30 %.2f s, 0-50 %s" % [id, t30, "unreached in 12 s" if is_inf(t50) else "%.2f s" % t50])
		if id == "moto_sport":
			best = Vector2(t30, t50)
			_check(t50 < 4.0, "sport launch")
		else:
			_check(t30 > best.x and t50 > best.y, "sport quicker than " + id)
			_check(t30 < (4.5 if id == "bicycle" else 3.0) and (id != "moto_old" or t50 < 5.0), id + " launch")
		_drop(v)
		v.queue_free()
		await physics_frame


func _test_spin() -> void:
	for id in ["bicycle", "moto_old"]:
		var v := _make(id, true)
		for i in 480:
			v.set_controls(1.0, 0.0, 0.0, false)
			await physics_frame
		var p: CarParts = v.parts
		var radius := 0.0
		for part in p.parts:
			if part["kind"] == CarParts.WHEEL and part.has("node"):
				radius = part["r"]
				break
		v.set_process(false)
		var s0: float = p._spin[1]
		var travelled := 0.0
		for i in 120:
			v.set_controls(1.0, 0.0, 0.0, false)
			await physics_frame
			v._vehicle_visuals(DT)
			travelled += v.linear_velocity.dot(v.forward()) * DT
		var turned := fposmod(s0 - float(p._spin[1]), TAU)
		var expect := fposmod(travelled / radius, TAU)
		_check(v.speed() > 3.0 and absf(turned - expect) < 0.25 * maxf(expect, 0.2), "%s wheel spin matches ground speed (turned %.2f expected %.2f)" % [id, turned, expect])
		v.queue_free()
		_drop(v)
		await physics_frame


func _test_fall(id: String, speed: float) -> void:
	var v := _make(id, false)
	v.linear_velocity = Vector3(0, 0, -speed)
	var prev_omega := 0.0
	var spike := 0.0
	var max_om := 0.0
	var dips := 0
	var reached := false
	var t := 0.0
	for i in 2400:
		await physics_frame
		t += DT
		var om := v.roll.omega
		spike = maxf(spike, absf(om - prev_omega))
		max_om = maxf(max_om, absf(om))
		prev_omega = om
		if absf(v.roll.phi) > 1.4:
			reached = true
		elif reached and absf(v.roll.phi) < 1.2:
			dips += 1
	print("%s fall: reached %s spike %.2f max omega %.2f dips %d phi %.2f v %.2f" % [id, str(reached), spike, max_om, dips, v.roll.phi, v.linear_velocity.length()])
	_check(reached, id + " tips over and lies down")
	_check(dips == 0, id + " does not bounce back up")
	_check(spike < 1.2 and max_om < 7.0, id + " falls without angular velocity spikes")
	_check(absf(v.roll.omega) < 0.05 and v.linear_velocity.length() < 0.3, id + " comes to rest lying")
	v.queue_free()
	await physics_frame


func _test_pickup() -> void:
	var v := _make("moto_old", false)
	for i in 1200:
		await physics_frame
	_check(absf(v.roll.phi) > 1.4, "pickup: bike lies before pickup")
	var d := Node.new()
	root.add_child(d)
	v.entry_user = d
	var prev := v.roll.phi
	var worst := 0.0
	var min_phi := 9.0
	for i in 480:
		await physics_frame
		worst = maxf(worst, absf(v.roll.phi - prev))
		prev = v.roll.phi
		min_phi = minf(min_phi, absf(v.roll.phi))
	print("pickup: phi %.3f max step %.4f" % [v.roll.phi, worst])
	_check(absf(v.roll.phi + 0.1) < 0.06 or absf(v.roll.phi - 0.1) < 0.06 or absf(v.roll.phi) < 0.2, "pickup: bike stands up when mounted")
	_check(worst / DT < 3.6, "pickup: lift is smooth (max rate %.2f rad per s)" % (worst / DT))
	v.entry_user = null
	d.queue_free()
	v.queue_free()
	await physics_frame


func _test_sprint() -> void:
	var v := _make("bicycle", true)
	var reach_t := -1.0
	for i in 120 * 40:
		v.set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
		if reach_t < 0.0 and v.speed() > 7.0:
			reach_t = float(i) * DT
	var normal := v.speed()
	var steer_normal := v.steer_cap
	for i in 120 * 25:
		v.sprint_want = true
		v.set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
	var fast := v.speed()
	print("bicycle normal %.2f (7 m/s at %.1f s) sprint %.2f steer cap %.2f -> %.2f" % [normal, reach_t, fast, steer_normal, v.steer_cap])
	_check(reach_t > 0.0 and reach_t < 8.0, "a bicycle reaches 7 m/s within 8 s")
	_check(normal > 8.0, "normal pedalling reaches city speed")
	_check(fast > normal * 1.25, "sprint pedalling has a clearly higher top speed")
	_check(v.steer_cap < steer_normal * 0.8, "sprint reduces steering range")
	v.sprint_want = false
	for i in 120 * 6:
		v.set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
	_check(v.sprint < 0.01, "sprint ends when released")
	v.queue_free()
	await physics_frame


func _test_damage() -> void:
	var v := _make("moto_old", true)
	for i in 60:
		await physics_frame
	var bar0: float = v.parts.bar_bend
	v.deform.dent(Vector3(0.0, 0.6, -1.0), 8.0, v.body_node())
	_check(not v.deform._skins.is_empty(), "motorbike body gets dented")
	_check(absf(v.parts.bar_bend - bar0) > 0.01, "front hit bends the handlebars")
	v.deform.reset()
	v.repair()
	var hp0 := v.hp
	_drop(v)
	v.linear_velocity = Vector3(0, 0, -6.0)
	for i in 2400:
		await physics_frame
	print("moto fall damage: hp %.1f -> %.1f skins %d" % [hp0, v.hp, v.deform._skins.size()])
	_check(v.hp < hp0, "a fall damages the motorbike")
	_check(not v.deform._skins.is_empty(), "a fall scratches the paint")
	v.queue_free()
