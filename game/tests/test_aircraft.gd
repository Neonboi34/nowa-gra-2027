extends SceneTree

const DT := 1.0 / 120.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures += 1


func _fresh() -> AircraftFlight:
	var f := AircraftFlight.new()
	f.pos = Vector3(0.0, 1.5, 0.0)
	return f


func _takeoff(wind: Vector3) -> Dictionary:
	var f := _fresh()
	f.wind = wind
	f.throttle = 1.0
	var t := 0.0
	var roll := -1.0
	var rotated := false
	var dist30 := -1.0
	while t < 60.0:
		if f.airspeed >= AircraftFlight.V_ROTATE:
			rotated = true
		if rotated:
			f.pitch_in = move_toward(f.pitch_in, 0.55 if f.agl() < 10.0 else 0.2, 1.5 * DT)
		if roll < 0.0 and f.agl() > 0.5 and rotated:
			roll = -f.pos.z
		if dist30 < 0.0 and f.agl() > 30.0:
			dist30 = -f.pos.z
			break
		f.step(DT)
		t += DT
	return {"roll": roll, "dist30": dist30, "t": t, "speed": f.airspeed, "stalled": f.stalled}


func _run() -> void:
	InputSetup.ensure()
	_test_inputs()
	_test_mesh()
	_test_takeoff()
	_test_stall()
	_test_turn_and_cruise()
	_test_landing_model()
	await _test_node()
	await _test_crashes()
	await _test_player_flow()
	await _test_ambient()
	await _test_ambient_clearance()
	print("Aircraft: %d failures" % failures)
	quit.call_deferred(1 if failures else 0)


func _test_inputs() -> void:
	for a in ["plane_pitch_up", "plane_pitch_down"]:
		_check(InputMap.has_action(a), "action %s exists" % a)
	_check(is_equal_approx(AircraftFlight.stall_speed_1g(), AircraftFlight.V_STALL), "stall speed matches constant")


func _test_mesh() -> void:
	var parts := AircraftMesh.plane_parts({})
	for key in ["hull", "elevator", "rudder", "aileron", "blades", "nose"]:
		var m: ArrayMesh = parts[key]
		_check(m.get_surface_count() == 1, "plane part %s has a surface" % key)
	var hull: ArrayMesh = parts["hull"]
	var bb := hull.get_aabb()
	_check(bb.size.x > 14.0 and bb.size.x < 20.0, "wingspan %.1f m" % bb.size.x)
	_check(bb.size.z > 9.0 and bb.size.z < 14.0, "length %.1f m" % bb.size.z)
	var heli := AircraftMesh.heli_parts({})
	_check((heli["hull"] as ArrayMesh).get_surface_count() == 1 and (heli["rotor"] as ArrayMesh).get_surface_count() == 1, "heli parts build")
	_check(AircraftMesh.plane_shadow().get_surface_count() == 1 and AircraftMesh.heli_shadow().get_surface_count() == 1, "shadow meshes build")


func _test_takeoff() -> void:
	var calm := _takeoff(Vector3.ZERO)
	print("calm takeoff ", calm)
	_check(float(calm["roll"]) > 20.0 and float(calm["roll"]) < 330.0, "full throttle takes off after %.0f m" % float(calm["roll"]))
	_check(float(calm["dist30"]) > 0.0 and float(calm["dist30"]) < 900.0, "passes 30 m after %.0f m" % float(calm["dist30"]))
	var head := _takeoff(Vector3(0.0, 0.0, 9.0))
	var tail := _takeoff(Vector3(0.0, 0.0, -9.0))
	print("headwind ", head, " tailwind ", tail)
	_check(float(head["roll"]) > 0.0 and float(tail["roll"]) > 0.0, "both wind cases leave the ground")
	_check(float(head["roll"]) < float(calm["roll"]) and float(calm["roll"]) < float(tail["roll"]), "headwind %.0f < calm %.0f < tailwind %.0f roll" % [float(head["roll"]), float(calm["roll"]), float(tail["roll"])])
	var idle := _fresh()
	idle.throttle = 0.0
	for i in 600:
		idle.step(DT)
	_check(idle.ground_speed() < 0.5, "no throttle: stays put")
	var run := _fresh()
	run.throttle = 1.0
	for i in 240:
		run.step(DT)
	_check(run.ground_speed() > 5.0 and run.agl() < 0.3, "accelerates on the ground (%.1f m/s)" % run.ground_speed())
	var braked := _fresh()
	braked.throttle = 0.0
	braked.vel = Vector3(0.0, 0.0, -20.0)
	braked.brake_in = 1.0
	for i in 120 * 6:
		braked.step(DT)
	_check(braked.ground_speed() < 1.0, "wheel brakes stop the roll (%.2f m/s)" % braked.ground_speed())
	var coast := _fresh()
	coast.throttle = 0.0
	coast.vel = Vector3(0.0, 0.0, -20.0)
	for i in 120 * 6:
		coast.step(DT)
	_check(coast.ground_speed() > braked.ground_speed() + 2.0, "brakes decelerate harder than rolling resistance")


func _test_stall() -> void:
	var f := _fresh()
	f.pos = Vector3(0.0, 300.0, 0.0)
	f.vel = Vector3(0.0, 0.0, -45.0)
	f.throttle = 0.0
	f.pitch_in = 1.0
	var peak := 300.0
	var low := 300.0
	var was_stalled := false
	var warned := false
	for i in 120 * 40:
		f.step(DT)
		peak = maxf(peak, f.pos.y)
		low = minf(low, f.pos.y)
		was_stalled = was_stalled or f.stalled
		warned = warned or f.stall_warn
	print("stall run peak ", peak, " low ", low)
	_check(was_stalled and warned, "nose up with no power stalls and warns")
	_check(peak - f.pos.y > 100.0, "stall loses altitude (%.0f m from the peak)" % (peak - f.pos.y))
	var g := _fresh()
	g.pos = Vector3(0.0, 300.0, 0.0)
	g.vel = Vector3(0.0, 0.0, -45.0)
	g.throttle = 0.0
	for i in 120 * 30:
		g.step(DT)
	_check(not g.stalled and g.airspeed > 25.0, "neutral stick glide does not stall (%.1f m/s)" % g.airspeed)
	var stable := _fresh()
	stable.pos = Vector3(0.0, 300.0, 0.0)
	stable.vel = Vector3(0.0, 0.0, -45.0)
	stable.throttle = 0.7
	for i in 120 * 60:
		stable.step(DT)
	_check(absf(stable.pos.y - 300.0) < 120.0 and stable.airspeed > 38.0, "powered cruise stays stable (y %.0f, %.1f m/s)" % [stable.pos.y, stable.airspeed])


func _test_turn_and_cruise() -> void:
	var f := _fresh()
	f.pos = Vector3(0.0, 300.0, 0.0)
	f.vel = Vector3(0.0, 0.0, -45.0)
	f.throttle = 0.7
	f.roll_in = 1.0
	var h0 := atan2(-f.basis.z.x, -f.basis.z.z)
	for i in 120 * 6:
		f.step(DT)
	var h1 := atan2(-f.basis.z.x, -f.basis.z.z)
	_check(f.bank > 0.5 and absf(angle_difference(h0, h1)) > 0.5, "banking turns the nose (bank %.0f deg, turned %.0f deg)" % [rad_to_deg(f.bank), rad_to_deg(angle_difference(h0, h1))])
	_check(f.pos.y > 230.0, "level-ish turn does not drop out of the sky (%.0f m)" % f.pos.y)
	var drift := _fresh()
	drift.pos = Vector3(0.0, 300.0, 0.0)
	drift.vel = Vector3(10.0, 0.0, -40.0)
	drift.wind = Vector3(10.0, 0.0, 0.0)
	drift.throttle = 0.6
	for i in 120 * 30:
		drift.step(DT)
	_check(drift.pos.x > 150.0, "crosswind drifts the plane downwind (%.0f m)" % drift.pos.x)
	var capped := _fresh()
	capped.pos = Vector3(0.0, 590.0, 0.0)
	capped.vel = Vector3(0.0, 4.0, -45.0)
	capped.throttle = 1.0
	capped.pitch_in = 0.5
	var top := 0.0
	for i in 120 * 60:
		capped.step(DT)
		top = maxf(top, capped.agl())
	_check(top < 680.0, "ceiling holds near 600 m (peak %.0f)" % top)


func _land(vs: float, speed: float) -> AircraftFlight:
	var f := _fresh()
	f.pos = Vector3(0.0, 61.5, 0.0)
	f.vel = Vector3(0.0, -vs, -speed)
	for i in 120 * 60:
		var alt := f.agl()
		f.throttle = clampf(0.35 + (38.0 - f.airspeed) * 0.05, 0.0, 1.0) if alt > 8.0 else 0.0
		var target := -clampf(alt * 0.22, 0.35, 3.5)
		var want := clampf((target - f.vel.y) * 0.5, -0.4, 0.8)
		f.pitch_in = move_toward(f.pitch_in, want, 2.5 * DT)
		f.step(DT)
		if f.impact_wheel > 0.0 or f.impact_hull > 0.0:
			return f
	return f


func _test_landing_model() -> void:
	for start in [[2.0, 34.0], [4.0, 40.0]]:
		var soft := _land(start[0], start[1])
		_check(soft.impact_wheel > 0.0 and soft.impact_wheel < 3.0 and soft.impact_hull == 0.0, "flared landing touches down gently (%.2f m/s)" % soft.impact_wheel)
	var slam := _fresh()
	slam.pos = Vector3(0.0, 40.0, 0.0)
	slam.vel = Vector3(0.0, -10.0, -30.0)
	for i in 120 * 6:
		slam.step(DT)
		if slam.impact_wheel > 0.0:
			break
	_check(slam.impact_wheel > 6.0, "unflared dive slams the gear (%.1f m/s)" % slam.impact_wheel)
	var f := _fresh()
	f.pos = Vector3(0.0, 40.0, 0.0)
	f.basis = Basis(Vector3.RIGHT, deg_to_rad(-50.0))
	f.vel = f.basis * Vector3(0.0, 0.0, -30.0)
	f.throttle = 0.0
	for i in 120 * 6:
		f.step(DT)
		if f.impact_hull > 0.0 or f.impact_wheel > 0.0:
			break
	_check(f.impact_hull > 9.0, "nose-first dive hits the hull hard (%.1f m/s)" % f.impact_hull)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _plane(at: Vector3) -> Aircraft:
	var a := Aircraft.new()
	a.scripted = true
	a.wind_override = Vector3.ZERO
	root.add_child(a)
	a.global_position = at
	return a


func _test_node() -> void:
	var a := _plane(Vector3(0.0, 1.5, 0.0))
	await _frames(4)
	_check(a.is_in_group("vehicles") and a.hp == a.max_hp and not a.wrecked, "aircraft is a vehicle and starts intact")
	_check(a.get_child_count() > 8 and a._hull.mesh.get_surface_count() == 1, "aircraft visuals built (%d nodes)" % a.get_child_count())
	_check(a.can_exit() and not a.has_entry_door(1.0) and a.entry_stand(1.0).x > 1.0, "parked aircraft can be left and entered")
	a.fly(1.0, 0.0, 0.0, 0.0)
	var t := 0
	var best_y := 0.0
	while t < 120 * 40 and a.altitude < 12.0:
		await physics_frame
		t += 1
		if a.airspeed > 31.0:
			a.fly(1.0, 0.5, 0.0, 0.0)
		best_y = maxf(best_y, a.altitude)
	print("node takeoff after ", t / 120.0, " s, pos ", a.global_position, " speed ", a.airspeed)
	_check(a.altitude >= 12.0 and not a.wrecked, "node plane takes off and climbs (%.0f m after %.1f s)" % [a.altitude, t / 120.0])
	_check(a.airborne and not a.can_exit(), "cannot exit while airborne")
	_check(a.hp == a.max_hp, "takeoff does not damage the plane")
	a.queue_free()
	await _frames(2)


func _test_crashes() -> void:
	var soft := _plane(Vector3(0.0, 16.0, 0.0))
	await _frames(2)
	soft.linear_velocity = Vector3(0.0, -2.0, -34.0)
	var t := 0
	var landed := false
	while t < 120 * 30:
		soft.fly(0.1, 0.45 if (soft.altitude < 8.0 and soft.climb < -1.4) else 0.0, 0.0, 0.0)
		await physics_frame
		t += 1
		if soft.flight.is_grounded() and soft.altitude < 0.5:
			landed = true
			break
	print("soft landing: t ", t / 120.0, " hp ", soft.hp, " speed ", soft.ground_speed())
	_check(landed and soft.hp == soft.max_hp and not soft.wrecked, "gentle landing leaves the plane intact (hp %.0f)" % soft.hp)
	soft.fly(0.0, 0.0, 0.0, 1.0)
	await _frames(120 * 14)
	_check(soft.ground_speed() < 1.0 and soft.can_exit(), "braked plane stops and can be left (%.1f m/s)" % soft.ground_speed())
	soft.queue_free()
	var hard := _plane(Vector3(300.0, 10.0, 0.0))
	await _frames(2)
	hard.linear_velocity = Vector3(0.0, -11.0, -25.0)
	hard.fly(0.0, 0.0, 0.0, 0.0)
	await _frames(120 * 4)
	print("hard landing hp ", hard.hp, " wrecked ", hard.wrecked)
	_check(hard.wrecked or hard.hp < hard.max_hp * 0.6, "hard impact damages or wrecks the plane (hp %.0f)" % hard.hp)
	hard.queue_free()
	var nose := _plane(Vector3(600.0, 60.0, 0.0))
	await _frames(2)
	nose.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-50.0)), Vector3(600.0, 60.0, 0.0))
	nose.linear_velocity = nose.global_transform.basis * Vector3(0.0, 0.0, -30.0)
	nose.fly(0.0, 0.0, 0.0, 0.0)
	await _frames(120 * 5)
	_check(nose.wrecked, "nose-first impact wrecks the plane")
	nose.queue_free()
	await _frames(2)


func _test_ambient() -> void:
	var focus := Node3D.new()
	root.add_child(focus)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0.0, 120.0, 0.0)
	var mgr := AircraftManager.new()
	mgr.silent = true
	root.add_child(mgr)
	mgr.setup(focus, null, cam)
	var plane := mgr.spawn(AmbientAircraft.Kind.PLANE)
	var heli := mgr.spawn(AmbientAircraft.Kind.HELI)
	var duster := mgr.spawn(AmbientAircraft.Kind.DUSTER)
	_check(plane != null and heli != null and duster == null, "ambient spawn works (no farmland for the duster without a streamer)")
	_check(mgr.active.size() == 2, "two ambient aircraft active")
	mgr._timer = 0.0
	mgr.step(0.1)
	_check(mgr.active.size() <= AircraftManager.MAX_ACTIVE, "never more than %d at once" % AircraftManager.MAX_ACTIVE)
	var d0 := plane.position.distance_to(focus.global_position)
	for i in 8:
		plane.step(1.0)
	var d1 := plane.position.distance_to(focus.global_position)
	_check(d1 < d0 - 150.0, "flyover closes in on the player (%.0f -> %.0f m)" % [d0, d1])
	var low_y := plane.position.y
	cam.global_position = Vector3(0.0, low_y + 100.0, 0.0)
	plane.step(0.1)
	_check(plane._root.visible, "mesh drawn when below the camera")
	cam.global_position = Vector3(0.0, low_y - 50.0, 0.0)
	plane.step(0.1)
	_check(not plane._root.visible and plane._shadow != null, "mesh hidden above the camera, shadow stays")
	_check(heli.agl <= 40.0, "ambient helicopter flies low enough to be seen (%.0f m)" % heli.agl)
	var near := 0
	var worst := INF
	for i in 3000:
		heli.step(0.1)
		var hd := Vector2(heli.position.x, heli.position.z).distance_to(Vector2(focus.global_position.x, focus.global_position.z))
		if heli.age > 30.0 and heli.age < heli._orbit_end - 2.0 and heli._orbiting:
			near += 1
			worst = minf(worst, hd)
			if hd > heli.orbit_r * 2.2:
				near -= 1000
		if heli.age > 120.0:
			break
	_check(near > 100, "helicopter circles the player (%d samples near, closest %.0f m, radius %.0f m)" % [near, worst, heli.orbit_r])
	for i in 200:
		mgr._timer = 100000.0
		for a in mgr.active:
			a.step(2.0)
		mgr.step(2.0)
	_check(mgr.active.is_empty(), "flyovers clean up after passing")
	mgr.queue_free()
	focus.queue_free()
	cam.queue_free()
	await _frames(2)


func _test_ambient_clearance() -> void:
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 70.0, 60.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = Vector3(0.0, 35.0, 0.0)
	await _frames(3)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0.0, 300.0, 0.0)
	var heli := AmbientAircraft.new()
	heli.silent = true
	heli.turn_amp = 0.0
	root.add_child(heli)
	heli.start(AmbientAircraft.Kind.HELI, Vector3(-260.0, 26.0, 0.0), -PI * 0.5, 30.0, 26.0, cam, wall)
	var lowest := INF
	for i in 1200:
		heli.step(0.05)
		if absf(heli.position.x) < 30.0:
			lowest = minf(lowest, heli.position.y)
		if i % 5 == 0:
			await physics_frame
	_check(lowest > 70.0, "ambient helicopter climbs over a tall building (lowest %.1f m over it)" % lowest)
	heli.queue_free()
	cam.queue_free()
	wall.queue_free()
	await _frames(2)


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _test_player_flow() -> void:
	var player := Player.new()
	root.add_child(player)
	var combat := Combat.new()
	root.add_child(combat)
	var peds := PedestrianManager.new()
	root.add_child(peds)
	peds.set_physics_process(false)
	combat.player = player
	combat.pedestrians = peds
	var plane := Aircraft.new()
	plane.freeze = true
	plane.wind_override = Vector3.ZERO
	root.add_child(plane)
	plane.global_position = Vector3(120.0, 1.5, 0.0)
	await _frames(3)
	player.place_at(plane.to_global(Vector3(plane.entry_stand(1.0).x + 0.3, 0.0, plane.entry_stand(1.0).z)))
	await _frames(3)
	_check(player.vehicle_in_reach(), "player beside the plane has it in reach")
	_press(&"enter_vehicle")
	for i in 8 * 120:
		await physics_frame
		if player.vehicle == plane:
			break
	_check(player.vehicle == plane and plane.driver == player and not plane.freeze, "player boards the plane")
	await _frames(60)
	plane.flight.pos = plane.global_position
	plane.global_position = Vector3(120.0, 80.0, 0.0)
	plane.linear_velocity = Vector3(0.0, 0.0, -40.0)
	await _frames(10)
	_check(plane.airborne and not plane.can_exit(), "airborne plane refuses the exit")
	player._seat_time = 5.0
	player._exit_vehicle()
	await _frames(5)
	_check(player.vehicle == plane, "exit key does nothing in the air")
	plane.linear_velocity = Vector3(0.0, -12.0, -20.0)
	plane.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-45.0)), Vector3(120.0, 25.0, 0.0))
	var hp0 := player.hp
	for i in 6 * 120:
		await physics_frame
		if plane.wrecked:
			break
	await _frames(10)
	_check(plane.wrecked and player.vehicle == null and plane.driver == null, "wreck throws the pilot out")
	_check(player.hp < hp0 or player.dead, "crash hurts the pilot (hp %.0f -> %.0f)" % [hp0, player.hp])
	for task in LookPool._tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	LookPool._tasks.clear()
	plane.queue_free()
	player.queue_free()
	peds.queue_free()
	combat.queue_free()
	await _frames(2)
