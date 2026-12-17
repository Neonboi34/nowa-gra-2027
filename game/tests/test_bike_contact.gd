extends SceneTree

var failures := 0
var rng := RandomNumberGenerator.new()
var chunk := WorldChunk.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _player() -> Player:
	var player := Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.phone_input_locked = true
	return player


func _error(v: Vehicle) -> float:
	var error := 0.0
	var count := 0
	for part: Dictionary in v.parts.parts:
		if part["kind"] != CarParts.WHEEL:
			continue
		var wheel := part["node"] as MeshInstance3D
		var bottom := INF
		var pose := wheel.global_transform
		var vertices: PackedVector3Array = wheel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for point in vertices:
			bottom = minf(bottom, (pose * point).y)
		error = maxf(error, absf(bottom - float(Mats.LAYER_HEIGHT["road"])))
		count += 1
	return error if count == 2 else INF


func _ride(id: String, traffic: bool) -> void:
	var v := VehicleFactory.make(id, rng)
	v.position = Vector3(150 if traffic else 20, 0, 100)
	root.add_child(v)
	var player: Player
	if traffic:
		var driver := TrafficDriver.new()
		driver.vehicle = v
		v.add_child(driver)
		driver.set_physics_process(false)
		v.driver = driver
	else:
		player = _player()
		player._finish_enter(v)
	v.freeze = false
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var rest := _error(v)
	var moving := 0.0
	for i in Engine.physics_ticks_per_second * 3:
		v.set_controls(0.7, 0.0, 0.25 if i > Engine.physics_ticks_per_second else 0.0, false)
		await physics_frame
		if i % 6 == 0:
			moving = maxf(moving, _error(v))
	_check(rest <= 0.02 and moving <= 0.02 and absf(v.speed()) > 1.0, "%s traffic=%s lod=%d rest=%.4f moving=%.4f speed=%.2f" % [id, traffic, v.lod(), rest, moving, v.speed()])
	if player:
		player.queue_free()
	v.queue_free()
	await physics_frame


func _escape(side: bool) -> void:
	var v := VehicleFactory.make("bicycle", rng)
	v.freeze = true
	var half := (v.width if side else v.length) * 0.5
	v.position = Vector3(10, 0, 10 + half + (0.075 if side else -0.08))
	v.rotation.y = PI * 0.5 if side else 0.0
	root.add_child(v)
	var player := _player()
	await physics_frame
	player._finish_enter(v)
	var start := v.position
	var yaw := v.rotation.y
	for i in Engine.physics_ticks_per_second * 3:
		v.set_controls(0.0, 1.0, -0.55 if side else 0.55, false)
		await physics_frame
	var turned := absf(angle_difference(yaw, v.rotation.y))
	_check(start.z > 10.09 + half and v.position.z > start.z + 0.5 and v.position.distance_to(start) > 1.0 and turned > 0.1,
		"side=%s mount=%s reverse=%s yaw=%.3f" % [side, start, v.position, turned])
	player.queue_free()
	v.queue_free()
	await physics_frame


func _throw() -> void:
	var v := VehicleFactory.make("bicycle", rng)
	root.add_child(v)
	var body := CharBody.new()
	body.setup(CharLook.hero())
	var owner := Node3D.new()
	owner.position = Vector3(10, 1.2, 9.6)
	root.add_child(owner)
	owner.add_child(body)
	await physics_frame
	body.ragdoll(Vector3.BACK * 1.8, 0.8, 0.4, false, 1.0, v)
	var rag := body._rag
	for part in rag.parts:
		part.angular_velocity = Vector3.ZERO
	var pelvis := rag.pelvis_pos()
	var lowest := INF
	var rail := get_first_node_in_group(&"thin_rails") as StaticBody3D
	_check(rail != null and rag.parts[0].get_collision_exceptions().has(rail), "rider ignores rail during flight")
	for i in Engine.physics_ticks_per_second * 6:
		await physics_frame
		if not is_instance_valid(rag) or rag.done:
			break
		pelvis = rag.pelvis_pos()
		if rag.age >= 1.25 and rail != null:
			_check(not rag.parts[0].get_collision_exceptions().has(rail), "temporary rider exception cleared")
			rail = null
		lowest = INF
		for part in rag.parts:
			lowest = minf(lowest, part.global_position.y)
	_check(lowest < 0.3 and pelvis.y < 0.8 and pelvis.z > 10.075, "rider landed at %s lowest=%.3f" % [pelvis, lowest])
	for i in Engine.physics_ticks_per_second * 6:
		if not body.is_down():
			break
		await physics_frame
	_check(not body.is_down() and absf(owner.position.y) <= 0.02, "rider got up at %s" % owner.position)
	owner.queue_free()
	v.queue_free()


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 7
	root.add_child(chunk)
	var road := [0, 0, 255, 0, 255, 255, 0, 0, 255, 255, 0, 255]
	var contact := ChunkBuilder._index_ground({"road": [road, Mats.LAYER_HEIGHT["road"]]}, 256.0)
	chunk.apply_stage({"ground": {}, "ground_contact": contact}, 0)
	var built := ChunkBuilder.build({"origin": [0, 0], "bridges": [[0.0, 6.1, 22.0, 6.1, 8.0, 0, 1, -0.05]],
		"props": [[30.0, 10.0, 0.0, 36], [35.0, 10.0, 0.0, 1]]})
	WorldChunk.prepare(built)
	chunk._apply_faces(built)
	Breakables.attach(chunk, built)
	await physics_frame
	for x: float in [10.0, 30.0, 35.0]:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 5, 10), Vector3(x, -1, 10), 1)
		var hit := root.world_3d.direct_space_state.intersect_ray(ray)
		var collider := hit.get("collider") as StaticBody3D
		_check(collider != null and collider.is_in_group(&"thin_rails") == (x < 35.0), "rail collision group at x=%.1f" % x)
	for id in ["bicycle", "scooter", "moto_old", "moto_sport"]:
		await _ride(id, false)
		await _ride(id, true)
	await _escape(false)
	await _escape(true)
	await _throw()
	print("bike_contact ", "OK" if failures == 0 else "FAILED")
	quit(0 if failures == 0 else 1)
