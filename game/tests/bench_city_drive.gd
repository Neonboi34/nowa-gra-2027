extends SceneTree

const START := Vector2(400, 331)
const SPEED := 15.0
const SETTLE := 6.0

var scene: Node
var traffic: TrafficManager
var player: Player
var car: Vehicle
var line := PackedVector2Array()
var at := 0.0
var lane := -1
var visited: Dictionary = {}
var secs := 25.0
var deep := false
var prof := false
var deep_t: Dictionary = {}
var deep_n: Dictionary = {}
var owned: Dictionary = {}
var off: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _pick_lane(p: Vector2) -> int:
	var best := -1
	var bd := INF
	for ei: int in scene.get("streamer").edges_near(p, 80.0):
		if not traffic.net.is_drivable(ei):
			continue
		for l in [ei * 2, ei * 2 + 1]:
			if not traffic.net.lane_allowed(l) or traffic.net.trapped.has(l):
				continue
			var d := traffic.net.lane_points(l)[0].distance_to(p)
			if d < bd:
				bd = d
				best = l
	return best


func _extend() -> void:
	while RoadNetwork.line_length(line) - at < 60.0:
		var opts: Array = traffic.net.continuations(lane)
		if opts.is_empty():
			return
		var pick: int = opts[0]
		var score := INF
		for o: int in opts:
			var pts := traffic.net.lane_points(o)
			var s := float(visited.get(o >> 1, 0)) * 1000.0 + pts[pts.size() - 1].distance_to(START)
			if s < score:
				score = s
				pick = o
		visited[pick >> 1] = int(visited.get(pick >> 1, 0)) + 1
		lane = pick
		line.append_array(traffic.net.lane_points(lane))


func _adopt(n: Node) -> void:
	var sc: Script = n.get_script()
	if sc != null and not owned.has(n.get_instance_id()):
		var flags := 0
		if n.is_processing() and n.has_method("_process"):
			flags |= 1
			n.set_process(false)
		if n.is_physics_processing() and n.has_method("_physics_process"):
			flags |= 2
			n.set_physics_process(false)
		if flags != 0:
			owned[n.get_instance_id()] = [n, flags, sc.resource_path.get_file()]
	for c in n.get_children(true):
		_adopt(c)


func _deep_tick(bit: int, dt: float) -> void:
	for id: int in owned.keys():
		var o: Array = owned[id]
		if not is_instance_valid(o[0]):
			owned.erase(id)
			continue
		if int(o[1]) & bit == 0 or not (o[0] as Node).can_process():
			continue
		var t := Time.get_ticks_usec()
		if bit == 1:
			o[0]._process(dt)
		else:
			o[0]._physics_process(dt)
		var key := String(o[2]) + (" proc" if bit == 1 else " phys")
		deep_t[key] = int(deep_t.get(key, 0)) + Time.get_ticks_usec() - t
		deep_n[key] = int(deep_n.get(key, 0)) + 1


func _drive(dt: float) -> void:
	at += SPEED * dt
	_extend()
	var pts := RoadNetwork.sub_line(line, at, at + 3.0)
	if pts.size() < 2:
		return
	var here := Vector2(car.global_position.x, car.global_position.z)
	var want := (pts[0] - here) * 6.0
	want = want.limit_length(SPEED * 2.0)
	var dir := pts[pts.size() - 1] - pts[0]
	if dir.length_squared() > 0.01:
		var fwd := car.forward()
		var turn := Vector2(fwd.x, fwd.z).angle_to(dir)
		car.angular_velocity = Vector3(0, clampf(-turn * 6.0, -5.0, 5.0), 0)
	car.linear_velocity = Vector3(want.x, 0, want.y)
	car.hp = car.max_hp


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--secs="):
			secs = float(a.substr(7))
		elif a.begins_with("--off="):
			off = a.substr(6).split(",")
		elif a == "--deep":
			deep = true
		elif a == "--prof":
			prof = EngineDebugger.is_active()
		elif a.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(a.substr(5))
	seed(5)
	scene = load("res://scenes/testmap.tscn").instantiate()
	root.add_child(scene)
	traffic = scene.get("traffic")
	player = scene.get("player")
	for c in scene.get_children():
		if c is PerfTracker:
			c.queue_free()
	for i in 60:
		await process_frame
	scene.call("_debug_teleport", START)
	lane = _pick_lane(START)
	line = traffic.net.lane_points(lane).duplicate()
	car = VehicleFactory.make("morawa", RandomNumberGenerator.new(), "")
	scene.add_child(car)
	var dir := (line[1] - line[0]).normalized()
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(line[0]))
	car.surface_query = scene.get("streamer").surface_at
	car.driver = player
	player.vehicle = car
	player.visible = false
	for i in int(SETTLE * 60):
		await process_frame
	for n in off:
		var node: Node = scene.get(n)
		if node:
			node.process_mode = Node.PROCESS_MODE_DISABLED
	Prof.on = true
	Prof.take_frame()
	Prof.take_async()
	if deep:
		root.child_entered_tree.connect(func(_n: Node) -> void: pass)
		node_added.connect(func(n: Node) -> void: _adopt.call_deferred(n))
		_adopt(root)
		physics_frame.connect(func() -> void: _deep_tick(2, 1.0 / Engine.physics_ticks_per_second))
		process_frame.connect(func() -> void: _deep_tick(1, 1.0 / 60.0))
	if prof:
		Prof.on = false
		EngineDebugger.profiler_enable(&"scripts", true)
	var walls: Array[float] = []
	var bodies := 0.0
	var veh := 0.0
	var awake := 0.0
	var peds := 0.0
	var last := Time.get_ticks_usec()
	var start := last
	var frames := int(secs * 60.0)
	var worst: Array = []
	var known: Dictionary = {}
	var total_acc: Dictionary = {}
	var total_calls: Dictionary = {}
	for v in Vehicle.all:
		known[v.get_instance_id()] = true
	for i in frames:
		await physics_frame
		_drive(1.0 / 60.0)
		await process_frame
		var now := Time.get_ticks_usec()
		var looks: Dictionary = Prof.take_async()[0]
		walls.append((now - last - int(looks.get(&"look_build", 0))) / 1000.0)
		var part := Prof.take_frame()
		for k in part[0]:
			total_acc[k] = int(total_acc.get(k, 0)) + int(part[0][k])
			total_calls[k] = int(total_calls.get(k, 0)) + int(part[1][k])
		if walls[-1] > 45.0:
			var fresh: Array[String] = []
			for v in Vehicle.all:
				if not known.has(v.get_instance_id()):
					fresh.append(v.name + ":" + v.model)
			var ks: Array = part[0].keys()
			ks.sort_custom(func(a, b): return part[0][a] > part[0][b])
			var txt := ""
			for k in ks.slice(0, 3):
				txt += " %s %.1f" % [k, part[0][k] / 1000.0]
			worst.append("  spike f%d %.0f ms |%s | new %s | %s" % [i, walls[-1], txt, ",".join(fresh), " ".join(part[2])])
		for v in Vehicle.all:
			known[v.get_instance_id()] = true
		veh += Vehicle.all.size()
		for v in Vehicle.all:
			awake += 0.0 if v.freeze else 1.0
		peds += scene.get("pedestrians").peds.size()
		bodies += Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
		last = Time.get_ticks_usec()
		if last - start > 100000000:
			frames = i + 1
			break
	if prof:
		EngineDebugger.profiler_enable(&"scripts", false)
	var total := 0.0
	for w in walls:
		total += w
	var sorted := walls.duplicate()
	sorted.sort()
	print("RESULT frames %d mean %.2f p50 %.2f p90 %.2f p99 %.2f max %.1f ms  over33 %d  vehicles %.1f awake %.1f peds %.1f active %.1f  at %.0f,%.0f" % [frames, total / frames,
		sorted[frames / 2], sorted[frames * 9 / 10], sorted[frames * 99 / 100], sorted[-1], walls.filter(func(w: float) -> bool: return w > 33.0).size(),
		veh / frames, awake / frames, peds / frames, bodies / frames, car.global_position.x, car.global_position.z])
	var acc: Dictionary = total_acc
	var calls: Dictionary = total_calls
	var keys := acc.keys()
	keys.sort_custom(func(a, b): return acc[a] > acc[b])
	var tracked := 0.0
	for k in keys:
		tracked += acc[k] / 1000.0 / frames
	print("tracked %.2f ms/frame" % tracked)
	for k in keys.slice(0, 26):
		print("  %-16s %6.3f ms/f  %6.1f calls/f  %7.1f us" % [k, acc[k] / 1000.0 / frames, float(calls[k]) / frames, float(acc[k]) / calls[k]])
	print("nodes %d  jolt pairs %d islands %d" % [get_node_count(), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	if deep:
		var dk := deep_t.keys()
		dk.sort_custom(func(a, b): return deep_t[a] > deep_t[b])
		var ds := 0.0
		for k in dk:
			ds += deep_t[k] / 1000.0 / frames
		print("deep callbacks %.2f ms/frame" % ds)
		for k in dk.slice(0, 40):
			print("  D %-30s %6.3f ms/f  %6.1f calls/f" % [k, deep_t[k] / 1000.0 / frames, float(deep_n[k]) / frames])
	for w in worst.slice(0, 25):
		print(w)
	quit(0)
