extends SceneTree

const HZ := 60

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: float) -> void:
	for i in int(seconds * HZ):
		await physics_frame


func _test_wind() -> void:
	var worst := 0.0
	for level in 3:
		var band: Vector2 = WindField.BANDS[level]
		for spd: float in [band.x, band.y]:
			WindField._speed = spd
			WindField._level = level
			for k in 40:
				worst = maxf(worst, WindField.walk_push(Vector3(k * 37.0, 0.0, k * 11.0)).length())
	_check(worst < 0.05, "normal wind never pushes the player (worst %.3f m/s)" % worst)
	WindField._level = 3
	WindField._speed = 21.0
	var storm := 0.0
	for k in 40:
		storm = maxf(storm, WindField.walk_push(Vector3(k * 37.0, 0.0, k * 11.0)).length())
	_check(storm > 0.1 and storm <= 0.91, "storm gusts nudge the player (%.2f m/s)" % storm)
	WindField.reset_state()


func _test_roll_open(player: Player, scene: Node) -> void:
	var c := Vector2(900.0, 560.0)
	scene.call("_debug_teleport", c)
	await _settle(2.0)
	player.place_at(Vector3(c.x, 0.0, c.y))
	await _settle(0.3)
	var start := player.global_position
	var yaw := player._view_yaw()
	var v := Vector2(1.0, 0.0).rotated(yaw)
	Input.action_press("move_right", absf(v.x)) if v.x > 0.0 else Input.action_press("move_left", absf(v.x))
	if v.y > 0.0:
		Input.action_press("move_down", v.y)
	elif v.y < 0.0:
		Input.action_press("move_up", -v.y)
	await physics_frame
	Input.action_press("dodge")
	await physics_frame
	Input.action_release("dodge")
	await _settle(0.6)
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	var moved := start.distance_to(player.global_position)
	_check(moved > 2.5, "roll on open ground travels (%.2f m)" % moved)


func _alight_test(scene: Node, player: Player) -> void:
	var ts: TrainSystem = scene.get("trains")
	var peds: PedestrianManager = scene.get("pedestrians")
	if ts == null or peds == null:
		_check(false, "testmap has trains and pedestrians")
		return
	var net := ts.net
	var st: Dictionary = net.stations[0]
	var p := net.line.pos(float(st["s"]))
	scene.call("_debug_teleport", Vector2(p.x, p.z))
	await _settle(2.0)
	ts.debug_stage(0, 0, 1.0, true)
	await _settle(6.0)
	var cv: TrainVisual = ts.consists.get(0)
	if cv == null:
		_check(false, "staged train has a visual")
		return
	var seat_rng := RandomNumberGenerator.new()
	for k in 5:
		cv.spawn_seated(cv.cars[0], k, seat_rng)
	var count := 0
	for ci in cv.cars.size():
		var car: TrainCar = cv.cars[ci]
		for seat: int in car.folk.keys():
			if count < 6:
				ts._alight_folk(cv, ci, seat)
				count += 1
	_check(count > 0, "seated passengers exist (%d)" % count)
	var found: Array[Pedestrian] = []
	var min_gap := INF
	for i in 25 * HZ:
		await physics_frame
		found.clear()
		for n in get_nodes_in_group("pedestrians"):
			var ped := n as Pedestrian
			if ped != null and ped.exit_on_arrive:
				found.append(ped)
		for a in found.size():
			for b in range(a + 1, found.size()):
				if found[a].state == Pedestrian.State.WALK and found[b].state == Pedestrian.State.WALK:
					min_gap = minf(min_gap, found[a].pos2().distance_to(found[b].pos2()))
		if found.size() >= 3 and i > 4 * HZ:
			break
	_check(found.size() > 0, "disembarked passengers become pedestrians (%d)" % found.size())
	_check(min_gap > 0.35, "disembarked passengers keep apart (min %.2f m)" % min_gap)
	if found.is_empty():
		return
	var target := found[0]
	_check(target.is_in_group("traffic_obstacles") and target.is_in_group("pedestrians"), "passenger is a normal pedestrian")
	var hp0 := target.hp
	target.take_damage(12.0, {"kind": "melee", "from": target.global_position + Vector3(1, 0, 0), "push": Vector3(-3, 0, 0), "source": player})
	_check(target.hp < hp0, "passenger takes a hit (hp %.1f -> %.1f)" % [hp0, target.hp])
	target.take_damage(500.0, {"kind": "melee", "from": target.global_position + Vector3(1, 0, 0), "push": Vector3(-3, 0, 0), "source": player})
	await _settle(0.5)
	_check(target.state == Pedestrian.State.DOWN or target.state == Pedestrian.State.KNOCKED, "passenger goes down")


func _walk_toward(scene: Node) -> void:
	var peds: PedestrianManager = scene.get("pedestrians")
	var c := Vector2(900.0, 520.0)
	scene.call("_debug_teleport", c)
	await _settle(2.0)
	var a := peds.spawn_loose(c + Vector2(-6.0, 0.0), c)
	var b := peds.spawn_loose(c + Vector2(6.0, 0.0), c)
	for ped: Pedestrian in [a, b]:
		ped.state = Pedestrian.State.WALK
		ped.keep = 0.0
	a.start_lead(PackedVector2Array([c + Vector2(-6.0, 0.0), c + Vector2(6.0, 0.0)]), PedNetwork.SIDEWALK, -1)
	b.start_lead(PackedVector2Array([c + Vector2(6.0, 0.0), c + Vector2(-6.0, 0.0)]), PedNetwork.SIDEWALK, -1)
	var closest := INF
	for i in 14 * HZ:
		await physics_frame
		if not is_instance_valid(a) or not is_instance_valid(b):
			break
		closest = minf(closest, a.pos2().distance_to(b.pos2()))
		if a.pos2().x > c.x + 3.0 and b.pos2().x < c.x - 3.0:
			break
	_check(closest >= 0.45, "peds walking toward each other keep apart (closest %.2f m)" % closest)
	var d1 := peds.spawn_loose(c + Vector2(-4.0, 8.0), c)
	var d2 := peds.spawn_loose(c + Vector2(-3.9, 8.05), c)
	for ped: Pedestrian in [d1, d2]:
		ped.state = Pedestrian.State.WALK
		ped.keep = 0.0
		ped.start_lead(PackedVector2Array([c + Vector2(-4.0, 8.0), c + Vector2(8.0, 8.0)]), PedNetwork.SIDEWALK, -1)
	d2.path_d = 0.0
	await _settle(2.0)
	var tight := d1.pos2().distance_to(d2.pos2())
	_check(tight >= 0.45, "overlapping peds are pushed apart (%.2f m)" % tight)
	for ped: Pedestrian in [d1, d2]:
		peds.release_ped(ped)
	for ped: Pedestrian in [a, b]:
		if is_instance_valid(ped):
			peds.release_ped(ped)


func _run() -> void:
	_test_wind()
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var player: Player = scene.get("player")
	await _settle(3.0)
	await _test_roll_open(player, scene)
	await _walk_toward(scene)
	await _alight_test(scene, player)
	scene.queue_free()
	await process_frame
	print("PASS peds5" if failures == 0 else "FAIL peds5 (%d)" % failures)
	quit(0 if failures == 0 else 1)
