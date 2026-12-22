extends SceneTree

var failures := 0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL ", message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 11
	_heights()
	await _deform()
	await _bike_controls()
	await _bike_slide()
	await _passenger_entry()
	print("Vehicle fixes: %d failures" % failures)
	quit.call_deferred(1 if failures else 0)


func _heights() -> void:
	var char_h := 1.75 * CharLook.VIS
	var report := ""
	for id in VehicleModels.ids():
		var sp := VehicleModels.spec(id)
		var ratio: float = float(sp["roof"]) / char_h
		report += "%s=%.2f(%.2f) " % [id, sp["roof"], ratio]
		if sp["two_wheel"]:
			continue
		var min_ratio := 0.58 if sp["cat"] == "car" else (0.78 if sp["cat"] == "van" else 0.9)
		_check(ratio >= min_ratio, "%s roof %.2f too low for ratio %.2f" % [id, sp["roof"], min_ratio])
		_check(float(sp["body_h"]) >= float(sp["roof"]) - 0.001, id + " body height must cover the roof")
		var big := 0.0
		for ax: Dictionary in sp["axles"]:
			big = maxf(big, float(ax["r"]))
		_check(big >= float(sp["wr"]) * 0.99, id + " wheel visual must not be smaller than physics radius")
	print("roofs (ratio to character height %.2f): %s" % [char_h, report])


func _cracks(orig: PackedVector3Array, moved: PackedVector3Array) -> int:
	var seen := {}
	var bad := 0
	for i in orig.size():
		var o := orig[i]
		var key := Vector3i(roundi(o.x * 5000.0), roundi(o.y * 5000.0), roundi(o.z * 5000.0))
		if seen.has(key):
			if (seen[key] as Vector3).distance_to(moved[i]) > 0.001:
				bad += 1
		else:
			seen[key] = moved[i]
	return bad


func _deform() -> void:
	for id in ["sedan", "wagon", "van"]:
		var car := VehicleFactory.make(id, rng, "taxi_y" if id == "wagon" else "", Color.CORAL, 0)
		root.add_child(car)
		await physics_frame
		var body := car._body
		var before_mesh: ArrayMesh = body.mesh
		var base_arrays := before_mesh.surface_get_arrays(0)
		var base_tris: int = (base_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var t0 := Time.get_ticks_usec()
		var hit_x := car.width * 0.5
		car.deform.dent(Vector3(hit_x, 0.6, 0.3), 12.0, body)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		car.deform.dent(Vector3(hit_x, 0.6, -0.6), 14.0, body)
		var skins: Array = car.deform._skins
		_check(skins.size() >= 1, id + " skin captured")
		for s: Dictionary in skins:
			var orig: PackedVector3Array = s["orig"]
			var out: ArrayMesh = (s["mi"] as MeshInstance3D).mesh
			var arr := out.surface_get_arrays(0)
			var ov: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var on: PackedVector3Array = s["onrm"]
			_check(ov.size() == orig.size(), id + " dent keeps triangle count")
			var flipped := 0
			var moved := 0.0
			for t in range(0, ov.size() - 2, 3):
				var n := CarDeform._face_n(ov[t], ov[t + 1], ov[t + 2])
				if n.length_squared() > 1e-10 and n.dot(on[t / 3]) < 0.0:
					flipped += 1
			for i in orig.size():
				moved = maxf(moved, absf(orig[i].x) - absf(ov[i].x))
			_check(flipped == 0, id + " no culled triangles after dent (%d)" % flipped)
			_check(moved > 0.1 or s["mi"] != body, id + " dent must move the skin inwards (%.3f)" % moved)
			var cracks := _cracks(orig, s["verts"])
			_check(cracks == 0, id + " coincident vertices must stay together (%d split)" % cracks)
			print("%s skin tris %d (base %d), split vertices %d, first dent %.1f ms" % [id, ov.size() / 3, base_tris, cracks, ms])
		car.deform.reset()
		_check(body.mesh == before_mesh, id + " reset restores the mesh")
		car.queue_free()
		await physics_frame


func _spawn_bike(id: String, z: float) -> Vehicle:
	var bike := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
	root.add_child(bike)
	bike.position = Vector3(40.0, 0, z)
	var drv := Node.new()
	bike.add_child(drv)
	bike.driver = drv
	bike.freeze = false
	return bike


func _lose_wheel(bike: Vehicle, index: int) -> void:
	for p in bike.parts.parts:
		if p["kind"] == CarParts.WHEEL and int(p["index"]) == index and p.has("node"):
			bike.parts.detach(p, 2.0)
			return


func _run_bike(id: String, lost: int, steer: float, secs: float) -> Array:
	var bike := _spawn_bike(id, 0.0)
	await _frames(2)
	if lost >= 0:
		_lose_wheel(bike, lost)
	var yaw0 := bike.rotation.y
	var steer_max := 0.0
	for i in int(secs * 60.0):
		bike.set_controls(1.0, 0.0, steer, false)
		await physics_frame
		steer_max = maxf(steer_max, absf(bike.steer))
	var out := [absf(angle_difference(yaw0, bike.rotation.y)), bike.speed(), steer_max]
	bike.queue_free()
	await physics_frame
	return out


func _bike_controls() -> void:
	for id in ["moto_old", "moto_sport", "scooter"]:
		var intact := await _run_bike(id, -1, 1.0, 2.5)
		var no_front := await _run_bike(id, 0, 1.0, 2.5)
		var no_rear := await _run_bike(id, 2, 0.0, 2.5)
		var straight := await _run_bike(id, -1, 0.0, 2.5)
		var straight_nf := await _run_bike(id, 0, 0.0, 2.5)
		print("%s straight intact v %.1f no front v %.1f" % [id, straight[1], straight_nf[1]])
		print("%s intact yaw %.2f v %.1f | no front yaw %.2f v %.1f steer %.2f | no rear v %.2f" % [id, intact[0], intact[1], no_front[0], no_front[1], no_front[2], no_rear[1]])
		_check(intact[0] > 0.3, id + " steers when intact")
		_check(no_front[2] < 0.001 and no_front[0] < 0.25, id + " must not steer without the front wheel")
		_check(straight_nf[1] > straight[1] * 0.5, id + " must still drive without the front wheel")
		_check(no_rear[1] < 1.0, id + " must not drive without the rear wheel")


func _bike_slide() -> void:
	var car := VehicleFactory.make("sedan", rng, "", Color.CORAL, 0)
	root.add_child(car)
	car.position = Vector3(80.0, 0, 0.0)
	car.freeze = false
	car.handbrake = true
	var bike := VehicleFactory.make("moto_old", rng, "", Color.CORAL, 0)
	root.add_child(bike)
	bike.position = Vector3(80.0, 0, -car.length * 0.5 - 2.0)
	bike.freeze = false
	await _frames(2)
	_lose_wheel(bike, 0)
	bike.linear_velocity = Vector3(0, 0, 9.0)
	await _frames(240)
	var rel := car.to_local(bike.global_position)
	var gap_x := absf(rel.x) - (car.width + bike.width) * 0.5
	var gap_z := absf(rel.z) - (car.length + bike.length) * 0.5
	print("bike after head-on: rel=(%.2f, %.2f) gaps x %.2f z %.2f" % [rel.x, rel.z, gap_x, gap_z])
	_check(gap_x > -0.05 or gap_z > 0.1, "bike must not stay pinned on the bonnet")
	_check(bike.linear_velocity.length() < 3.0, "bike must come to rest")
	car.queue_free()
	bike.queue_free()
	await physics_frame


func _passenger_entry() -> void:
	var player := Player.new()
	root.add_child(player)
	var combat := Combat.new()
	root.add_child(combat)
	var peds := PedestrianManager.new()
	root.add_child(peds)
	peds.set_physics_process(false)
	combat.player = player
	combat.pedestrians = peds
	for id in ["sedan", "van", "suv"]:
		var car := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
		car.freeze = true
		root.add_child(car)
		car.position = Vector3(120.0, 0, 0.0)
		player.place_at(car.to_global(Vector3(car.width * 0.5 + 0.8, 0, 0.5)))
		await _frames(3)
		var event := InputEventAction.new()
		event.action = &"enter_vehicle"
		event.pressed = true
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		var side_ok := false
		for i in 6 * 60:
			await physics_frame
			if is_instance_valid(player._entry_car) and player._entry_side > 0.0:
				side_ok = true
			if player.vehicle == car:
				break
		_check(side_ok and player.vehicle == car and car.driver == player, id + " must be enterable from the passenger side")
		var p := player.global_position
		_check(p.is_finite(), "player position stays finite")
		player.vehicle = null
		car.driver = null
		player.visible = true
		player._set_collisions(true)
		car.queue_free()
		await _frames(3)
	for task in LookPool._tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	LookPool._tasks.clear()
	player.queue_free()
	peds.queue_free()
	combat.queue_free()
	await _frames(2)
