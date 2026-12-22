extends SceneTree

const REGION := "res://data/worlds/test/testbed"
const Threat := preload("res://scripts/traffic/threat_response.gd")
const CrashResponse := preload("res://scripts/traffic/crash_response.gd")

var failures := 0
var streamer: WorldStreamer
var tm: TrafficManager
var player: Player
var lane := -1
var lane_d0 := 0.0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _choices() -> void:
	var calm := CrashResponse.Temper.CALM
	var coward := CrashResponse.Temper.COWARD
	var angry := CrashResponse.Temper.AGGRESSIVE
	_check(Threat.choose(coward, 0.4, 0.9, true) == Threat.Act.FREEZE and Threat.choose(calm, 0.1, 0.9, true) == Threat.Act.FREEZE, "timid drivers freeze")
	_check(Threat.choose(angry, 0.5, 0.9, true) == Threat.Act.RAM and Threat.choose(calm, 0.9, 0.9, true) == Threat.Act.RAM, "bold drivers charge")
	_check(Threat.choose(calm, 0.5, 0.9, true) == Threat.Act.REVERSE and Threat.choose(calm, 0.5, 0.9, false) == Threat.Act.SWERVE, "others reverse, or swerve when boxed in")
	_check(Threat.choose(calm, 0.5, 0.0, true) == Threat.Act.SWERVE and Threat.choose(calm, 0.5, -0.9, true) == Threat.Act.ESCAPE, "beside swerves, behind drives off")


func _find_lane() -> void:
	for l in tm.net.edges.size() * 2:
		var pts := tm.net.lane_points(l)
		if not tm.net.lane_allowed(l) or pts.size() < 2:
			continue
		var d := 0.0
		for i in range(1, pts.size()):
			var seg := pts[i].distance_to(pts[i - 1])
			if seg > 140.0:
				lane = l
				lane_d0 = d + 60.0
				return
			d += seg


func _trial(label: String, seed_v: int, ahead: float, boldness: float, expect: Array, police := false) -> void:
	var sub := RoadNetwork.sub_line(tm.net.lane_points(lane), lane_d0, lane_d0 + 4.0)
	var p := sub[0]
	var dir := (sub[sub.size() - 1] - p).normalized()
	var car := VehicleFactory.make("sedan", rng)
	tm.add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
	car.surface_query = streamer.surface_at
	var drv: TrafficDriver = PoliceDriver.new() if police else TrafficDriver.new()
	car.add_child(drv)
	drv.setup(car, tm.net, tm, lane, lane_d0, seed_v)
	drv.boldness = boldness
	car.driver = drv
	tm.cars.append(car)
	tm.obstacles.append(car)
	car.linear_velocity = Vector3(dir.x, 0, dir.y) * 3.0
	var at := p + dir * ahead
	player.global_position = Terrain.at2(at)
	player.inventory.current = WeaponDefs.LEVER
	var seen: Array = []
	var far := 0.0
	var t := 0.0
	var first := -1.0
	while t < 14.0:
		player.aiming = t < 8.0
		if t > 8.0:
			player.global_position = Terrain.at2(p - dir * 60.0)
		player._aim_dir = (Vector2(car.global_position.x, car.global_position.z) - Vector2(player.global_position.x, player.global_position.z)).normalized()
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		tm.time += 1.0 / Engine.physics_ticks_per_second
		tm._obs_tick -= 1.0 / Engine.physics_ticks_per_second
		if tm._obs_tick <= 0.0:
			tm._obs_tick = 0.1
			tm.obstacles = [car, player]
			tm._index_obstacles()
		tm._scan_threats(1.0 / Engine.physics_ticks_per_second)
		if drv.threat != null and drv.threat.act != Threat.Act.NOTICE:
			if first < 0.0:
				first = t
			var act: int = drv.threat.act
			if seen.is_empty() or seen[seen.size() - 1] != act:
				seen.append(act)
		far = maxf(far, car.global_position.distance_to(player.global_position))
	var names := seen.map(func(a: int) -> String: return Threat.Act.keys()[a])
	print("%s: %s reacted after %.2f s, farthest %.0f m, speed %.1f" % [label, names, first, far, car.speed()])
	if police:
		_check(drv.threat == null, "police are not scared")
	else:
		var ok := first >= 0.3 and first <= 1.3 and not seen.is_empty() and expect.has(seen[0])
		if expect.has(Threat.Act.FREEZE):
			ok = ok and car.global_position.distance_to(Terrain.at2(p)) > 8.0 and car.speed() > 1.0
		else:
			ok = ok and far > 30.0
		_check(ok and (drv.threat.act == Threat.Act.DONE) and not drv.wants_despawn, label)
	drv.release()
	tm.cars.erase(car)
	tm.obstacles.erase(car)
	car.queue_free()
	for i in 3:
		await physics_frame


func _seed_for(mood: int) -> int:
	for s in 1000:
		if CrashResponse.personality(s) == mood:
			return s
	return 0


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 11
	_choices()
	LookPool.prime(LookPool.Mode.RANDOM)
	streamer = WorldStreamer.new()
	root.add_child(streamer)
	streamer.load_region(REGION)
	player = Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.phone_input_locked = true
	tm = TrafficManager.new()
	root.add_child(tm)
	tm.setup(streamer, player, null)
	tm.enabled = false
	_find_lane()
	_check(lane >= 0, "found a long straight lane %d" % lane)
	await _trial("aggressive driver charges", _seed_for(CrashResponse.Temper.AGGRESSIVE), 18.0, 0.8, [Threat.Act.RAM])
	await _trial("calm driver backs off", _seed_for(CrashResponse.Temper.CALM), 18.0, 0.5, [Threat.Act.REVERSE])
	await _trial("timid driver freezes", _seed_for(CrashResponse.Temper.COWARD), 18.0, 0.3, [Threat.Act.FREEZE])
	await _trial("police", 3, 18.0, 0.8, [], true)
	print("vehicle_round_threat ", "OK" if failures == 0 else "FAILED")
	quit(0 if failures == 0 else 1)
