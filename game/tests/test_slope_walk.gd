extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _hill(grade: float) -> void:
	var n := 201
	var data := PackedFloat32Array()
	data.resize(n * n)
	for z in n:
		for x in n:
			data[z * n + x] = float(x - 100) * grade
	Terrain.track_center = Vector2.INF
	Terrain._pieces.clear()
	Terrain.water = PackedFloat32Array()
	Terrain.data = data
	Terrain.w = n
	Terrain.h = n
	Terrain.cell = 1.0
	Terrain.ox = -100.0
	Terrain.oz = -100.0


func _soles(p: Player) -> float:
	var sk := p.body.skel
	var lowest := INF
	for foot: int in [CharMesh.FOOT_L, CharMesh.FOOT_R]:
		var pose := sk.global_transform * sk.get_bone_global_pose(foot)
		var sole := pose.origin - Vector3.UP * 0.075 * p.body.look.body_scale()
		lowest = minf(lowest, sole.y - WorldChunk.ground_height(sole.x, sole.z))
	return lowest


func _walk(p: Player, degrees: float, action: String) -> Dictionary:
	_hill(tan(deg_to_rad(degrees)))
	p._loco.vel = Vector2.ZERO
	p.velocity = Vector3.ZERO
	p._slope = Vector2.ZERO
	p._sliding = false
	p.body.reset()
	p.place_at(Terrain.at2(Vector2.ZERO))
	Input.action_press(action)
	var rate := Engine.physics_ticks_per_second
	var start := Vector3.ZERO
	var sink := 0.0
	var deep := 0.0
	var jitter := 0.0
	var prev := NAN
	var prev_step := NAN
	var from := 0
	for f in rate * 3:
		await physics_frame
		await process_frame
		if f == rate:
			start = p.global_position
			from = Engine.get_physics_frames()
		if f < rate:
			continue
		var g := p.global_position
		var off := g.y - Terrain.height(g.x, g.z)
		sink = maxf(sink, absf(off))
		deep = minf(deep, _soles(p))
		if not is_nan(prev):
			if not is_nan(prev_step):
				jitter = maxf(jitter, absf((g.y - prev) - prev_step))
			prev_step = g.y - prev
		prev = g.y
	Input.action_release(action)
	var moved := p.global_position - start
	moved.y = 0.0
	var seconds := float(Engine.get_physics_frames() - from) / rate
	return {"speed": moved.length() / seconds, "dx": moved.x, "sink": sink, "deep": deep, "jitter": jitter}


func _run() -> void:
	InputSetup.ensure()
	var p := Player.new()
	root.add_child(p)
	await process_frame
	var flat := 0.0
	var up_prev := INF
	for degrees: float in [0.0, 10.0, 20.0, 30.0, 45.0]:
		for action: String in ["move_right", "move_left", "move_down"]:
			var r: Dictionary = await _walk(p, degrees, action)
			var way := "up" if action == "move_right" else ("down" if action == "move_left" else "across")
			print("%2d %-6s speed %.2f sink %.3f sole %.3f jitter %.4f" % [int(degrees), way, r["speed"], r["sink"], r["deep"], r["jitter"]])
			_check(r["sink"] < 0.02, "%d %s floats or sinks" % [int(degrees), way])
			_check(r["jitter"] < 0.05, "%d %s vertical jitter" % [int(degrees), way])
			_check(r["deep"] > -0.2, "%d %s foot through ground" % [int(degrees), way])
			if degrees == 0.0 and way == "up":
				flat = r["speed"]
			if way == "up" and degrees < 40.0:
				_check(r["speed"] < up_prev and r["speed"] > flat * 0.3, "%d uphill curve" % int(degrees))
				up_prev = r["speed"]
			if way == "down" and degrees == 30.0:
				_check(r["speed"] < flat * 0.85, "steep downhill is careful")
			if degrees == 45.0:
				_check(r["dx"] < -2.0 or way == "across", "45 %s slides downhill" % way)
				_check(p.body.slide > 0.9, "45 %s slide pose" % way)
	p.free()
	print("Slope failures: ", failures)
	quit(1 if failures else 0)
