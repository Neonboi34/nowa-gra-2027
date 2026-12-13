extends SceneTree

var _failures := 0
var _player: Player
var _wanted: Wanted
var _combat: Combat
var _traffic: TrafficManager


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	_failures += int(not ok)


func _run() -> void:
	_test_director()
	await _test_cover()
	await _test_escalation()
	var roads := _traffic.net
	_traffic.queue_free()
	await process_frame
	await process_frame
	roads.turns = null
	print("PASS police escalation" if _failures == 0 else "FAIL police escalation (%d)" % _failures)
	quit(int(_failures > 0))


func _test_director() -> void:
	var director := DifficultyDirector.new()
	var previous_adaptive := Settings.adaptive_difficulty
	var previous_difficulty := Settings.difficulty
	Settings.adaptive_difficulty = true
	Settings.difficulty = Settings.Difficulty.NORMAL
	_check(is_equal_approx(director.spawn_rate(), 1.0), "director starts neutral")
	for i in 12:
		director.on_fail(true)
	director.tick(0.1, 0.19, 0.0)
	_check(director.deaths == 12 and is_equal_approx(director.spawn_rate(), 0.75)
			and is_equal_approx(director.accuracy(), 0.8), "losses and low health reduce pressure within bounds")
	for i in 24:
		director.on_mission_start()
		director.tick(1.0, 1.0, 0.0)
		director.on_complete()
	_check(is_equal_approx(director.spawn_rate(), 1.25) and is_equal_approx(director.aggression(), 1.2),
			"successful runs increase pressure within bounds")
	var restored := DifficultyDirector.new()
	restored.from_dict(director.to_dict())
	_check(restored.deaths == director.deaths and is_equal_approx(restored.skill, director.skill),
			"director preserves long-term progress in save data")
	var momentum := DifficultyDirector.new()
	momentum.on_kill()
	momentum.tick(3.0, 1.0, 0.0)
	_check(momentum.accuracy() > 1.0 and momentum.since_damage >= 3.0, "recent kill and time without damage raise accuracy")
	momentum.tick(0.1, 0.8, 0.0)
	_check(momentum.since_damage == 0.0 and momentum.accuracy() < 1.0, "damage resets the timer and lowers accuracy")
	_test_presets(director, true)
	_test_presets(director, false)
	Settings.adaptive_difficulty = previous_adaptive
	Settings.difficulty = previous_difficulty


func _test_presets(director: DifficultyDirector, adaptive: bool) -> void:
	Settings.adaptive_difficulty = adaptive
	var presets: Array[Settings.Difficulty] = [Settings.Difficulty.EASY, Settings.Difficulty.NORMAL, Settings.Difficulty.HARD]
	var base_values: Array[float] = [0.75, 1.0, 1.25]
	var mode := "adaptive on" if adaptive else "adaptive off"
	var accuracy: Array[float] = []
	var damage: Array[float] = []
	var spawn_rate: Array[float] = []
	var spawn_count: Array[int] = []
	for i in presets.size():
		Settings.difficulty = presets[i]
		accuracy.append(director.accuracy())
		damage.append(director.dmg_mult())
		spawn_rate.append(director.spawn_rate())
		spawn_count.append(director.count(100))
		var base := base_values[i]
		var preset_label := str(Settings.Difficulty.keys()[presets[i]])
		if adaptive:
			_check(is_equal_approx(accuracy[i], base * 1.2) and is_equal_approx(damage[i], base * 1.3)
					and is_equal_approx(spawn_rate[i], base * 1.25), "%s scales the preset with %s" % [mode, preset_label])
		else:
			_check(accuracy[i] == base and damage[i] == base and spawn_rate[i] == base
					and spawn_count[i] == int(base * 100.0), "%s matches the %s preset exactly" % [mode, preset_label])
	_check(accuracy[0] < accuracy[1] and accuracy[1] < accuracy[2], "accuracy increases across presets with " + mode)
	_check(damage[0] < damage[1] and damage[1] < damage[2], "damage increases across presets with " + mode)
	_check(spawn_rate[0] < spawn_rate[1] and spawn_rate[1] < spawn_rate[2]
			and spawn_count[0] < spawn_count[1] and spawn_count[1] < spawn_count[2],
			"spawn rate and count increase across presets with " + mode)


func _box(at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)
	return body


func _test_cover() -> void:
	var wall := _box(Vector3(0, 1.1, 0), Vector3(3.0, 2.2, 0.5), 1)
	var car := _box(Vector3(-5, 0.8, 1.5), Vector3(2.0, 1.6, 4.0), 2)
	await physics_frame
	await physics_frame
	var origin := Vector3(3.0, 0.0, 2.0)
	var threat := Vector3(0.0, 0.0, -6.0)
	var finder := CoverFinder.new()
	finder.start(origin, threat)
	var space := wall.get_world_3d().direct_space_state
	for i in 120:
		if not finder.searching:
			break
		finder.step(space)
		await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(origin + CoverFinder.EYE, threat + CoverFinder.EYE, CoverFinder.MASK)
	_check(space.intersect_ray(ray).is_empty(), "cover scene starts exposed")
	ray.from = finder.cover + CoverFinder.EYE if finder.cover.is_finite() else origin + CoverFinder.EYE
	_check(finder.cover.is_finite() and not space.intersect_ray(ray).is_empty(), "cover breaks line of sight")
	ray.from = finder.peek + CoverFinder.EYE if finder.peek.is_finite() else finder.cover
	_check(finder.peek.is_finite() and space.intersect_ray(ray).is_empty(), "peek has line of sight")
	if finder.cover.is_finite():
		await process_frame
		finder.recheck(space, finder.cover + Vector3(0, 0, 1))
	_check(not finder.cover.is_finite(), "flanking invalidates cached cover")
	wall.queue_free()
	car.queue_free()
	await physics_frame


func _test_escalation() -> void:
	_player = Player.new()
	root.add_child(_player)
	_player.set_physics_process(false)
	var streamer := WorldStreamer.new()
	streamer.roads = {"nodes": [[-85, 0], [-55, -65], [55, -65], [85, 0], [55, 65], [-55, 65]], "edges": []}
	var points: Array = streamer.roads["nodes"]
	var edges: Array = streamer.roads["edges"]
	for a in points.size():
		var b := (a + 1) % points.size()
		edges.append({"a": a, "b": b, "cls": "residential", "w": 8.0, "pts": [points[a], points[b]]})
	root.add_child(streamer)
	streamer.set_process(false)
	_traffic = TrafficManager.new()
	root.add_child(_traffic)
	_traffic.set_physics_process(false)
	_traffic.set_process(false)
	_traffic.focus = _player
	_traffic.streamer = streamer
	_traffic.net.setup(streamer.roads)
	_traffic._near = [0, 1, 2, 3, 4, 5]
	_traffic._rng.seed = 7027
	_combat = Combat.new()
	root.add_child(_combat)
	_combat.setup(_player, streamer, _traffic, null, null)
	_combat.set_physics_process(false)
	_wanted = Wanted.new()
	root.add_child(_wanted)
	_wanted.setup(_player, _combat, _traffic, streamer, null, null)
	_wanted.set_physics_process(false)
	_wanted._primed = true
	_wanted.level = 5.0
	_wanted._wanted_step(0.016)
	var heli := _wanted.helicopter
	var tank := _wanted.heavy_vehicle
	_check(is_instance_valid(heli), "five stars dispatches one helicopter")
	_check(is_instance_valid(tank) and tank.driver is HeavyUnit and tank.max_hp == 3000.0,
			"five stars dispatches a tank through road traffic")
	_wanted._wanted_step(0.016)
	_check(_wanted.helicopter == heli and _wanted.heavy_vehicle == tank, "five-star units stay capped")
	_wanted.level = 4.0
	_wanted._wanted_step(0.016)
	await process_frame
	await physics_frame
	_check(not is_instance_valid(heli) and not is_instance_valid(tank), "both units despawn below five stars")
	_wanted.level = 5.0
	_wanted._wanted_step(0.016)
	heli = _wanted.helicopter
	_check(is_instance_valid(heli), "returning to five stars dispatches a helicopter")
	if not is_instance_valid(heli):
		return
	heli.global_position = Vector3(5, 3, 0)
	heli.set_physics_process(false)
	var roof := _box(Vector3(1, 2, 0), Vector3(6, 0.2, 6), 1)
	await physics_frame
	await physics_frame
	heli._observe(heli.global_position, _player.global_position + Vector3.UP)
	_check(not heli.visible_target, "a roof blocks the helicopter's sightline")
	roof.queue_free()
	await process_frame
	await physics_frame
	heli._observe(heli.global_position, _player.global_position + Vector3.UP)
	_check(heli.visible_target, "the helicopter tracks the player when exposed")
	var muzzle := Vector3(0.5, 1.3, 0)
	_combat.fire(_player, muzzle, Vector2.RIGHT, WeaponDefs.RIFLE, 1.0, "player", muzzle, heli.global_position)
	_check(heli.hp < PoliceHelicopter.MAX_HP, "player gunfire reaches the helicopter collider")
	heli.take_damage(PoliceHelicopter.MAX_HP, {})
	_check(heli.destroyed and heli.hp == 0.0 and heli._smoke != null and not heli.visible_target,
			"lethal damage disables the helicopter and starts smoke")
	var before := _player.hp
	heli.set_physics_process(true)
	for i in 240:
		if not is_instance_valid(heli):
			break
		await physics_frame
	_check(not is_instance_valid(heli) and _player.hp < before, "crash explodes, damages nearby player, and removes helicopter")
