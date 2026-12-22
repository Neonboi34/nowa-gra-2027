extends SceneTree

const SECONDS := 70.0

var streamer: WorldStreamer
var tm: TrafficManager
var focus: Node3D
var points: Array = []
var names: Array[String] = []
var index := -1
var clock := 0.0
var tick := 0
var impacts := 0
var speed_sum := 0.0
var speed_n := 0
var count_sum := 0
var count_n := 0
var peak := 0.0
var models := {}
var by_zone := {}


func _init() -> void:
	streamer = WorldStreamer.new()
	root.add_child(streamer)
	streamer.load_region("res://data/worlds/normal/podlasie_south")
	focus = Node3D.new()
	root.add_child(focus)
	var mix := TrafficMix.new()
	mix.setup(streamer.region)
	var roads: Dictionary = streamer.roads
	var want := {"CITY": [TrafficMix.CITY, ["primary", "secondary", "tertiary", "residential"]],
		"TOWN": [TrafficMix.TOWN, ["primary", "secondary", "tertiary"]],
		"VILLAGE": [TrafficMix.VILLAGE, ["secondary", "tertiary", "residential"]],
		"RURAL": [TrafficMix.RURAL, ["trunk", "primary", "secondary"]],
		"WILD": [TrafficMix.RURAL, ["unclassified"]]}
	var only := OS.get_cmdline_user_args()
	for zone: String in want:
		if not only.is_empty() and not only.has(zone):
			continue
		var best := Vector2.INF
		var best_len := 0.0
		var seen := 0
		for e: Dictionary in roads["edges"]:
			if not (want[zone][1] as Array).has(e["cls"]):
				continue
			var pts: Array = e["pts"]
			var p: Array = pts[pts.size() / 2]
			var at := Vector2(p[0], p[1])
			if mix.area_at(at) != int(want[zone][0]):
				continue
			seen += 1
			if seen % 7 != 0 and best != Vector2.INF:
				continue
			var length := 0.0
			for other: Dictionary in roads["edges"]:
				var q: Array = other["pts"][0]
				if Vector2(q[0], q[1]).distance_to(at) < 170.0 and (zone != "WILD" or other["cls"] != "trunk"):
					length += Vector2(q[0], q[1]).distance_to(Vector2(other["pts"][other["pts"].size() - 1][0], other["pts"][other["pts"].size() - 1][1]))
			if length > best_len:
				best_len = length
				best = at
		if best != Vector2.INF:
			names.append(zone)
			points.append(best)


func _zone(name_s: String) -> Dictionary:
	if not by_zone.has(name_s):
		by_zone[name_s] = {"sum": 0.0, "n": 0, "free_sum": 0.0, "free_n": 0, "models": {}}
	return by_zone[name_s]


func _next() -> void:
	if index >= 0:
		var ranked: Array = models.keys()
		ranked.sort_custom(func(a: String, b: String) -> bool: return models[a] > models[b])
		var top := ""
		for id: String in ranked.slice(0, 6):
			top += " %s:%d" % [id, models[id]]
		print("ZONE %-7s cars %.1f mean %.0f km/h peak %.0f impacts %d seen %d top%s" % [names[index], float(count_sum) / maxf(count_n, 1),
			speed_sum / maxf(speed_n, 1) * 3.6, peak * 3.6, impacts, models.values().reduce(func(a: int, b: int) -> int: return a + b, 0), top])
	index += 1
	if index >= points.size():
		for zone: String in by_zone:
			var z: Dictionary = by_zone[zone]
			var ranked: Array = z["models"].keys()
			ranked.sort_custom(func(a: String, b: String) -> bool: return z["models"][a] > z["models"][b])
			var top := ""
			for id: String in ranked.slice(0, 8):
				top += " %s:%d" % [id, z["models"][id]]
			print("PROFILE %-7s mean %.0f km/h free %.0f km/h samples %d spawned %d top%s" % [zone,
				z["sum"] / maxf(z["n"], 1) * 3.6, z["free_sum"] / maxf(z["free_n"], 1) * 3.6, z["n"],
				z["models"].values().reduce(func(a: int, b: int) -> int: return a + b, 0), top])
		print("DONE")
		quit(0)
		return
	if tm:
		tm.queue_free()
	tm = TrafficManager.new()
	root.add_child(tm)
	focus.position = Vector3(points[index].x, 0, points[index].y)
	tm.setup(streamer, focus, null)
	tm.car_spawned.connect(func(v: Vehicle) -> void:
		models[v.model] = int(models.get(v.model, 0)) + 1
		if tm.has_method("profile_at"):
			var at := Vector2(v.global_position.x, v.global_position.z)
			var found: Dictionary = _zone(tm.call("profile_at", at, tm.call("road_class_at", at)).name)
			found["models"][v.model] = int(found["models"].get(v.model, 0)) + 1
		v.impact.connect(func(_s: float) -> void: impacts += 1))
	clock = 0.0
	impacts = 0
	speed_sum = 0.0
	speed_n = 0
	count_sum = 0
	count_n = 0
	peak = 0.0
	models = {}


func _physics_process(delta: float) -> bool:
	if index < 0 or clock > SECONDS:
		_next()
		return false
	clock += delta
	tick += 1
	if tick % 60 == 0 and clock > 8.0:
		var alive := 0
		for c in tm.cars:
			if is_instance_valid(c):
				alive += 1
				var s: float = absf(c.speed())
				peak = maxf(peak, s)
				if s > 0.5:
					speed_sum += s
					speed_n += 1
				if tm.has_method("profile_at") and s > 0.5:
					var at := Vector2(c.global_position.x, c.global_position.z)
					var z: Dictionary = _zone(tm.call("profile_at", at, tm.call("road_class_at", at)).name)
					z["sum"] += s
					z["n"] += 1
					if c.driver is TrafficDriver and (c.driver as TrafficDriver).reason == "free":
						z["free_sum"] += s
						z["free_n"] += 1
		count_sum += alive
		count_n += 1
	return false
