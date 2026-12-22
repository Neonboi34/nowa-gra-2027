extends SceneTree

const FIELD := Vector2(900.0, 500.0)
const PHYSICS_HZ := 120

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: float) -> void:
	for i in int(seconds * PHYSICS_HZ):
		await physics_frame


func _planar(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _make_car(scene: Node, at: Vector2, heading: Vector2) -> Vehicle:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var car := VehicleFactory.make("sedan", rng, "", Color.CORAL, 0)
	car.rotation.y = atan2(-heading.x, -heading.y)
	scene.add_child(car)
	car.global_position = Terrain.at2(at, 0.6)
	return car


func _press(dir: Vector2, yaw: float, run: bool) -> void:
	var v := dir.rotated(yaw)
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("move_up")
	Input.action_release("move_down")
	if v.x > 0.0:
		Input.action_press("move_right", v.x)
	elif v.x < 0.0:
		Input.action_press("move_left", -v.x)
	if v.y > 0.0:
		Input.action_press("move_down", v.y)
	elif v.y < 0.0:
		Input.action_press("move_up", -v.y)
	if run:
		Input.action_press("run")
	else:
		Input.action_release("run")


func _release() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "run"]:
		Input.action_release(a)


func _ped_pass(scene: Node, player: Player, manager: PedestrianManager) -> void:
	var c := FIELD
	scene.call("_debug_teleport", c)
	await _settle(3.0)
	var ped := manager.spawn_loose(c + Vector2(-8.0, 0.0), c)
	ped.state = Pedestrian.State.WALK
	ped.start_lead(PackedVector2Array([c + Vector2(-8.0, 0.0), c + Vector2(8.0, 0.0)]), PedNetwork.SIDEWALK, -1)
	ped.keep = 0.0
	var closest := INF
	var stuck_t := 0.0
	var passed := false
	for i in 12 * PHYSICS_HZ:
		await physics_frame
		if not is_instance_valid(ped):
			break
		closest = minf(closest, ped.pos2().distance_to(_planar(player.global_position)))
		if ped.pos2().x > c.x + 1.0:
			passed = true
			break
		stuck_t += 1.0 / PHYSICS_HZ
	_check(closest >= 0.6, "pedestrian never overlaps the player capsule (closest %.2f m)" % closest)
	_check(passed, "pedestrian gets past the standing player (%.1f s)" % stuck_t)
	if is_instance_valid(ped):
		ped.queue_free()
		manager.peds.erase(ped)


func _side_contact(scene: Node, player: Player, kmh: float) -> void:
	var c := FIELD + Vector2(0.0, 40.0)
	scene.call("_debug_teleport", c)
	await _settle(2.0)
	var heading := Vector2(1.0, 0.0)
	var speed := kmh / 3.6
	var car := _make_car(scene, c + Vector2(-speed * 0.8, 0.0), heading)
	player.place_at(Vector3(c.x, 0.0, c.y + 5.0))
	await _settle(0.5)
	var hp0 := player.hp
	var yaw := player._view_yaw()
	var prev := _planar(player.global_position)
	var worst := 0.0
	var touched := false
	for i in 4 * PHYSICS_HZ:
		car.linear_velocity = Vector3(heading.x, 0.0, heading.y) * speed
		_press(Vector2(0.0, -1.0), yaw, true)
		await physics_frame
		var now := _planar(player.global_position)
		worst = maxf(worst, now.distance_to(prev))
		prev = now
		for index in player.get_slide_collision_count():
			var contact := player.get_slide_collision(index)
			if contact.get_collider() == car and absf(contact.get_normal().z) > 0.8:
				touched = true
	_release()
	_check(touched, "%.0f km/h: player reached the car side" % kmh)
	_check(worst < 0.2, "%.0f km/h side contact: largest per-frame jump %.3f m" % [kmh, worst])
	_check(player.hp >= hp0 - 0.01, "%.0f km/h side contact: no damage (hp %.1f -> %.1f)" % [kmh, hp0, player.hp])
	car.queue_free()
	await _settle(0.3)


func _hit_standing(scene: Node, player: Player) -> void:
	var c := FIELD + Vector2(0.0, 80.0)
	scene.call("_debug_teleport", c)
	await _settle(2.0)
	var heading := Vector2(1.0, 0.0)
	var car := _make_car(scene, c + Vector2(-14.0, 0.0), heading)
	player.place_at(Vector3(c.x, 0.0, c.y))
	await _settle(0.5)
	var hp0 := player.hp
	var down := false
	for i in 3 * PHYSICS_HZ:
		car.linear_velocity = Vector3(heading.x, 0.0, heading.y) * (40.0 / 3.6)
		await physics_frame
		if player.body.is_ragdoll() or player.hp < hp0:
			down = true
			break
	_check(player.hp < hp0, "40 km/h car damages the player (hp %.1f -> %.1f)" % [hp0, player.hp])
	_check(down, "40 km/h car knocks the player down")
	car.queue_free()


func _run() -> void:
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var manager: PedestrianManager = scene.get("pedestrians")
	var player: Player = scene.get("player")
	if manager == null or player == null:
		_check(false, "testmap boots with player and pedestrian manager")
		quit(1)
		return
	await _settle(2.0)
	await _ped_pass(scene, player, manager)
	await _side_contact(scene, player, 10.0)
	await _side_contact(scene, player, 20.0)
	await _hit_standing(scene, player)
	scene.queue_free()
	await process_frame
	print("PASS char_collisions" if failures == 0 else "FAIL char_collisions (%d)" % failures)
	quit(0 if failures == 0 else 1)
