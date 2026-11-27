extends SceneTree

var streamer: WorldStreamer
var tm: TrafficManager
var focus: Node3D
var frame := 0
var impacts := 0
var hooked := {}
var speed_sum := 0.0
var speed_n := 0
var stopped_long := {}
var wall0 := 0


func _init() -> void:
	streamer = WorldStreamer.new()
	root.add_child(streamer)
	streamer.load_region("res://data/worlds/normal/podlasie_south")
	focus = Node3D.new()
	root.add_child(focus)
	var net_tmp := RoadNetwork.new()
	net_tmp.setup(streamer.roads)
	var best := Vector2.ZERO
	var sp: Array = streamer.region["spawn"]
	var spawn := Vector2(sp[0], sp[1])
	var bd := INF
	for s in net_tmp.signals:
		var d: float = (s["pos"] as Vector2).distance_to(spawn)
		if d < bd:
			bd = d
			best = s["pos"]
	focus.position = Vector3(best.x, 0, best.y)
	tm = TrafficManager.new()
	root.add_child(tm)
	tm.setup(streamer, focus, null)
	tm.car_spawned.connect(func(v: Vehicle) -> void:
		v.impact.connect(func(_s: float) -> void:
			impacts += 1
			var d := v.driver as TrafficDriver
			print("IMPACT %s at %s spd=%.1f %s" % [v.name, v.global_position, v.speed(), d.debug_text() if d else ""])))
	print("focus at signal ", best, " signals ", tm.net.signals.size())


func _physics_process(delta: float) -> bool:
	frame += 1
	var t := frame * delta
	if frame % 30 == 0:
		for c in tm.cars:
			if is_instance_valid(c):
				var s: float = absf(c.speed())
				speed_sum += s
				speed_n += 1
				var key: String = c.name
				if s < 0.3:
					stopped_long[key] = stopped_long.get(key, 0.0) + 0.5
				else:
					stopped_long[key] = 0.0
	if frame % 900 == 0:
		var worst := 0.0
		for k in stopped_long:
			worst = maxf(worst, stopped_long[k])
		var now := Time.get_ticks_msec()
		print("wall %.1fs  physics_ms %.2f" % [(now - wall0) / 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		wall0 = now
		print("t=%d cars=%d avg_speed=%.1f km/h impacts=%d red_runs=%d stale_despawn=%d longest_stop=%.0fs" % [t, tm.cars.size(), speed_sum / maxf(speed_n, 1) * 3.6, impacts, tm.red_runs, tm.despawned_stale, worst])
	if t >= 120.0:
		var stuck := []
		for c in tm.cars:
			if is_instance_valid(c) and stopped_long.get(c.name, 0.0) > 20.0:
				stuck.append(c)
		for c in stuck.slice(0, 8):
			var d := c.driver as TrafficDriver
			print("STUCK %s %.0fs pos=%s %s" % [c.name, stopped_long[c.name], c.global_position, d.debug_text() if d else "no driver"])
		print("dead_picks=%d" % tm.net.dead_picks)
		print("DONE")
		quit(0)
	return false
