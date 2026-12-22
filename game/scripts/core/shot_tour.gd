class_name ShotTour
extends Node

const DEFAULT_SPOTS := "res://../tools/shots/spots.json"
const MIN_WAIT := 2.5
const MAX_WAIT := 25.0
const SETTLE_FRAMES := 40
const LOW_PITCH := -18.0

var main: Node
var player: Player
var streamer: WorldStreamer
var cam: TopDownCamera
var atmosphere: Atmosphere
var hud: Hud
var out_dir := ""
var spots_path := ""
var only: PackedStringArray = PackedStringArray()
var style_arg := ""
var _dummy: Node3D
var _dts: Array[float] = []
var _saved := {}


static func wanted() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			return true
	return false


var _spawned: Array = []


func setup(m: Node, p: Player, s: WorldStreamer, c: TopDownCamera, a: Atmosphere, h: Hud) -> void:
	main = m
	player = p
	streamer = s
	cam = c
	atmosphere = a
	hud = h
	spots_path = DEFAULT_SPOTS
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			out_dir = arg.trim_prefix("--shots=")
		elif arg.begins_with("--spots="):
			spots_path = arg.trim_prefix("--spots=")
		elif arg == "--novsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		elif arg.begins_with("--style="):
			style_arg = arg.trim_prefix("--style=").to_lower()
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",", false)
	if spots_path.begins_with("res://"):
		spots_path = ProjectSettings.globalize_path(spots_path).simplify_path()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


var _gpus: Array[float] = []
var _cpus: Array[float] = []


func _process(delta: float) -> void:
	_dts.append(delta)
	_gpus.append(_gpu_now())
	_cpus.append(_cpu_now())
	if _dts.size() > 30:
		_dts.remove_at(0)
		_gpus.remove_at(0)
		_cpus.remove_at(0)


func _frame_ms() -> float:
	if _dts.is_empty():
		return 0.0
	var t := 0.0
	for d in _dts:
		t += d
	return t / _dts.size() * 1000.0


func _gpu_now() -> float:
	return RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())


func _cpu_now() -> float:
	return RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())


func _avg(a: Array[float]) -> float:
	if a.is_empty():
		return 0.0
	var t := 0.0
	for v in a:
		t += v
	return t / a.size()


func _gpu_ms() -> float:
	return _avg(_gpus)


func _cpu_ms() -> float:
	return _avg(_cpus)


func _fail(msg: String) -> void:
	push_error("SHOTS " + msg)
	print("SHOTS FAIL ", msg)
	get_tree().quit(1)


func _run() -> void:
	if out_dir.is_empty():
		_fail("no output dir")
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_apply_style_arg()
	var f := FileAccess.open(spots_path, FileAccess.READ)
	if f == null:
		_fail("cannot read " + spots_path)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	var spots: Array = []
	if parsed is Dictionary:
		spots = (parsed as Dictionary).get("spots", [])
	elif parsed is Array:
		spots = parsed
	if spots.is_empty():
		_fail("no spots in " + spots_path)
		return
	_saved = {"iso_auto_rotate": Settings.iso_auto_rotate, "iso_auto_tilt": Settings.iso_auto_tilt,
		"iso_tilt": Settings.iso_tilt, "iso_view": Settings.iso_view, "iso_pitch": cam.iso_pitch,
		"day_minutes": atmosphere.day_minutes}
	Settings.iso_auto_rotate = false
	Settings.iso_auto_tilt = false
	atmosphere.day_minutes = 1.0e7
	atmosphere._weather_t = 1.0e9
	_dummy = Node3D.new()
	add_child(_dummy)
	if hud:
		hud.visible = false
	var lines: PackedStringArray = PackedStringArray(["name\tx\tz\tmode\thour\tweather\tplayer\tframe_ms\tchunks\tdraws\tprims\tgpu_ms\tcpu_ms\tfile"])
	var failed := 0
	for s: Variant in spots:
		var spot: Dictionary = s
		var nm := String(spot.get("name", ""))
		if nm.is_empty() or (not only.is_empty() and not only.has(nm)):
			continue
		var line: String = await _shoot(nm, spot)
		if line.is_empty():
			failed += 1
		else:
			lines.append(line)
	var idx := FileAccess.open(out_dir.path_join("index.txt"), FileAccess.WRITE)
	if idx:
		idx.store_string("\n".join(lines) + "\n")
		idx.close()
	Settings.iso_auto_rotate = _saved["iso_auto_rotate"]
	Settings.iso_auto_tilt = _saved["iso_auto_tilt"]
	Settings.iso_tilt = _saved["iso_tilt"]
	Settings.iso_view = _saved["iso_view"]
	print("SHOTS done ", lines.size() - 1, " failed ", failed, " -> ", out_dir)
	get_tree().quit(1 if failed > 0 else 0)


func _action(nm: String, a: Dictionary) -> void:
	if a.has("hold"):
		var held: Array = a["hold"] if a["hold"] is Array else [a["hold"]]
		for h: Variant in held:
			Input.action_press(String(h))
		for i in int(a.get("frames", 30)):
			await get_tree().physics_frame
		for h: Variant in held:
			Input.action_release(String(h))
	elif a.has("wait"):
		for i in int(a["wait"]):
			await get_tree().physics_frame
	elif a.has("press"):
		for pressed in [true, false]:
			var ev := InputEventAction.new()
			ev.action = String(a["press"])
			ev.pressed = pressed
			Input.parse_input_event(ev)
			await get_tree().physics_frame
	elif a.has("stage"):
		await _stage_train(a["stage"])
	elif a.has("depart"):
		var tsd: Variant = main.get("trains")
		if tsd is TrainSystem:
			var tt := (tsd as TrainSystem).sim.trains[int(a["depart"])]
			tt.depart_at = (tsd as TrainSystem).sim.clock + 1.0
	elif a.has("teleport"):
		var at: Array = a["teleport"]
		player.place_at(Terrain.at2(Vector2(float(at[0]), float(at[1]))))
	elif a.has("print"):
		var ts: Variant = main.get("trains")
		var info := "SHOTS pos %s riding %s" % [str(player.global_position), str(player.in_train())]
		if ts is TrainSystem:
			var t0 := (ts as TrainSystem).sim.trains[0]
			info += " train0 head %.1f door %.2f phase %d" % [t0.head, t0.door, t0.phase]
			var cvs: Dictionary = (ts as TrainSystem).consists
			if cvs.has(0):
				for car: TrainCar in (cvs[0] as TrainVisual).cars:
					var zones := ""
					for dz: Dictionary in car.door_zones():
						var w := car.global_transform * Vector3(float(dz["side"]) * 1.66, 1.15, float(dz["z"]))
						zones += " (%.2f,%.2f)s%d" % [w.x, w.z, int(dz["side"])]
					var dis := 0
					for b: Dictionary in car.blockers:
						if (b["shape"] as CollisionShape3D).disabled:
							dis += 1
					info += "\n  car%d at %s doors%s open_state %s blockers_disabled %d" % [car.index, str(car.global_position), zones, str(car.door_state), dis]
		for k in player.get_slide_collision_count():
			var col := player.get_slide_collision(k)
			var who := col.get_collider()
			info += "\n  hit %s at %s n %s" % [str(who), str(col.get_position()), str(col.get_normal())]
		print(info)
	elif a.has("spawn"):
		_spawn_vehicle(a)
	elif a.has("hurt"):
		var hv := _spawned[int(a["hurt"])] as Vehicle
		if is_instance_valid(hv) and hv.deform != null:
			hv.deform.dent(Vector3(float(a.get("hx", 0.0)), 0.6, float(a.get("hz", -1.0))), float(a.get("dv", 9.0)), hv.body_node())
			if bool(a.get("scrape", true)):
				hv._bike_scrape(1.0, 8.0, 1.0)
	elif a.has("explode"):
		(_spawned[int(a["explode"])] as Vehicle).explode()
	elif a.has("damage"):
		var dv := _spawned[int(a["damage"])] as Vehicle
		dv.take_damage(dv.max_hp * float(a.get("part", 0.8)), {})
	elif a.has("fx"):
		var at2: Array = a["at"]
		var at3 := Terrain.at2(Vector2(float(at2[0]), float(at2[1]))) + Vector3(0.0, float(a.get("up", 1.0)), 0.0)
		ParticleKit.burst(String(a["fx"]), at3, Vector3.UP, float(a.get("k", 1.0)))
	elif a.has("clear_spawned"):
		for sv in _spawned:
			if is_instance_valid(sv):
				sv.queue_free()
		_spawned.clear()
	elif a.has("hud"):
		hud.visible = bool(a["hud"])
	elif a.has("down") or a.has("up"):
		for h: Variant in (a.get("down", a.get("up", [])) as Array):
			if a.has("down"):
				Input.action_press(String(h))
			else:
				Input.action_release(String(h))
	elif a.has("enter"):
		var cfg: Dictionary = a["enter"]
		await _enter_interior(cfg, float(cfg["x"]), float(cfg["z"]), float(cfg.get("yaw", 45.0)))
	elif a.has("exit"):
		(main.get("interiors") as InteriorManager).exit(true)
		for i in 4:
			await get_tree().process_frame
	elif a.has("lights_off"):
		var sc := (main.get("interiors") as InteriorManager).scene
		for room in sc.lit.size():
			sc.set_lit(room, false)
		for i in 30:
			await get_tree().process_frame
	elif a.has("fire"):
		var fx: Node3D = (main.get("combat") as Combat).shot_fx()
		Input.action_press("fire")
		for i in 40:
			await get_tree().process_frame
			if fx.lights.any(func(l: OmniLight3D) -> bool: return l.visible):
				break
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join(nm + "_" + String(a["fire"]) + ".png"))
		Input.action_release("fire")
	elif a.has("snap"):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			img.save_png(out_dir.path_join(nm + "_" + String(a["snap"]) + ".png"))


func _spawn_vehicle(a: Dictionary) -> void:
	var v := VehicleFactory.make(String(a["spawn"]), RandomNumberGenerator.new())
	main.add_child(v)
	var at: Array = a["at"]
	var yaw := deg_to_rad(float(a.get("yaw", 0.0)))
	v.global_transform = Transform3D(Basis(Vector3.UP, yaw), Terrain.at2(Vector2(float(at[0]), float(at[1]))))
	v.surface_query = streamer.surface_at
	v.freeze = false
	if bool(a.get("driven", false)):
		var dummy := Node.new()
		v.add_child(dummy)
		v.driver = dummy
	v.linear_velocity = -v.global_transform.basis.z * float(a.get("speed", 0.0))
	_spawned.append(v)


func _stage_train(stage: Dictionary) -> void:
	var ts: Variant = main.get("trains")
	if not (ts is TrainSystem):
		return
	var system := ts as TrainSystem
	if player.rider != null and player.rider.active:
		player.rider.force_exit()
	var id := int(stage.get("id", 0))
	if stage.has("station"):
		system.debug_stage(id, int(stage["station"]), float(stage.get("dir", 1.0)), bool(stage.get("open", true)), float(stage.get("depart", 1.0e6)))
	else:
		system.debug_run(id, float(stage["s"]), float(stage.get("dir", 1.0)), float(stage.get("speed", 12.0)))
	for i in 6:
		await get_tree().physics_frame
	if stage.has("ride"):
		system.debug_ride(id, int(stage["ride"]))
		for i in 4:
			await get_tree().physics_frame


func _apply_style_arg() -> void:
	if style_arg.is_empty():
		return
	var id := LookStyle.IDS.find(style_arg)
	if id < 0 and style_arg.is_valid_int():
		id = clampi(int(style_arg), 0, LookStyle.COUNT - 1)
	var pf: Variant = main.get("pixel")
	if id < 0 or not (pf is PixelFilter):
		push_error("SHOTS bad style " + style_arg)
		return
	Settings.style = id
	(pf as PixelFilter).set_style(id)
	print("SHOTS style ", LookStyle.NAMES[id])


func _shoot(nm: String, spot: Dictionary) -> String:
	var x := float(spot.get("x", 0.0))
	var z := float(spot.get("z", 0.0))
	var mode := String(spot.get("mode", "top"))
	var hour := float(spot.get("hour", 12.0))
	var weather := String(spot.get("weather", "clear"))
	var mood: Variant = spot.get("mood", 0)
	DayMood.forced = DayMood.NAMES.find(mood) if mood is String else int(mood)
	var with_player := bool(spot.get("player", true))
	var zoom := float(spot.get("zoom", 1.0))
	var yaw := float(spot.get("yaw", 45.0))
	var tilt := float(spot.get("tilt", 0.0))
	if bool(spot.get("door_search", false)):
		for r: Dictionary in streamer.buildings_near(Vector2(x, z), 220.0):
			if (r["door"] as Vector2) != Vector2.INF and InteriorManager.polygon_area(r["ring"]) > 60.0:
				var dd := InteriorManager.door_for(r, Callable())
				var sp: Vector2 = (dd["pos"] as Vector2) + (dd["out"] as Vector2) * float(spot.get("door_dist", 6.0))
				x = sp.x
				z = sp.y
				break
	_set_time_weather(hour, weather)
	var pos := Terrain.at2(Vector2(x, z))
	player.place_at(pos)
	player.visible = with_player
	cam.target = player if with_player else _dummy
	_dummy.global_position = pos
	cam.iso_pitch = _saved["iso_pitch"]
	Settings.iso_tilt = tilt
	Settings.iso_auto_tilt = bool(spot.get("auto_steep", false))
	cam.zoom = clampf(zoom, cam.zoom_min, cam.zoom_max)
	cam._zoom_s = cam.zoom
	cam._yaw = yaw
	cam._yaw_from = yaw
	cam._yaw_goal = yaw
	cam._yaw_p = 1.0
	if mode == "top":
		cam.set_iso(false, true)
	elif mode == "chase":
		cam.set_mode(Settings.CamMode.CHASE, true)
		cam._yaw = yaw
		cam._yaw_from = yaw
		cam._yaw_goal = yaw
		cam._chase_goal = yaw
	else:
		if mode == "low":
			cam.iso_pitch = LOW_PITCH
			Settings.iso_tilt = 0.0
		cam.set_iso(true, true)
	streamer.update_focus(pos)
	cam._fxz = Vector2(pos.x, pos.z)
	cam._ground = pos.y
	cam.snap()
	var car: Vehicle = null
	if spot.has("car"):
		car = _spawn_car(spot["car"], pos)
	var rail_stage: Variant = spot.get("train", {})
	if rail_stage is Array:
		for one: Variant in rail_stage:
			await _stage_train(one)
	elif not (rail_stage as Dictionary).is_empty():
		await _stage_train(rail_stage)
	var t0 := Time.get_ticks_msec()
	var settled := 0
	while true:
		await get_tree().process_frame
		streamer.update_focus(pos)
		cam._fxz = Vector2(pos.x, pos.z)
		cam.snap()
		var waited := (Time.get_ticks_msec() - t0) / 1000.0
		var idle := streamer.pending_count() == 0 and streamer.ready_count() == 0 and streamer.loaded_count() > 0
		if idle and waited >= MIN_WAIT:
			settled += 1
		else:
			settled = 0
		if settled >= SETTLE_FRAMES or waited > MAX_WAIT:
			break
	_set_time_weather(hour, weather)
	atmosphere.snap_pollution()
	for i in int(spot.get("steep_frames", 0)):
		await get_tree().process_frame
		if car == null:
			cam.snap()
	var indoors := bool(spot.get("interior", false))
	if indoors:
		await _enter_interior(spot, x, z, yaw)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		push_error("SHOTS empty image " + nm)
		return ""
	var path := out_dir.path_join(nm + ".png")
	if indoors:
		var mgr: InteriorManager = main.get("interiors")
		mgr.exit(true)
		await get_tree().process_frame
	if img.save_png(path) != OK:
		push_error("SHOTS cannot save " + path)
		return ""
	for act: Variant in spot.get("actions", []):
		await _action(nm, act)
	if car != null:
		player.place_at(car.global_position + Vector3(0.0, 1.0, 0.0))
		player.vehicle = null
		player.visible = true
		car.queue_free()
		await get_tree().physics_frame
	for i in int(spot.get("perf_frames", 0)):
		await get_tree().process_frame
	print("SHOTS ", nm, " ", snappedf(_frame_ms(), 0.1), " ms")
	return "%s\t%.1f\t%.1f\t%s\t%.2f\t%s\t%s\t%.1f\t%d\t%d\t%d\t%.2f\t%.2f\t%s" % [nm, x, z, mode, hour, weather,
		str(with_player), _frame_ms(), streamer.loaded_count(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), _gpu_ms(), _cpu_ms(), path]


func _spawn_car(cfg: Dictionary, pos: Vector3) -> Vehicle:
	var rng := RandomNumberGenerator.new()
	var v := VehicleFactory.make(String(cfg.get("model", "sedan")), rng, "", Color.CORAL, 0)
	main.add_child(v)
	v.global_position = pos + Vector3(0.0, 0.8, 0.0)
	v.surface_query = streamer.surface_at
	v.rotation.y = deg_to_rad(float(cfg.get("heading", 0.0)))
	player._finish_enter(v)
	player.visible = false
	cam.target = player
	return v


func _enter_interior(spot: Dictionary, x: float, z: float, yaw: float) -> void:
	var mgr: InteriorManager = main.get("interiors")
	var half := 6.0
	var ring := PackedVector2Array([Vector2(x - half, z - half), Vector2(x + half, z - half), Vector2(x + half, z + half), Vector2(x - half, z + half)])
	var rec := {"ring": ring, "hs": int(spot.get("ihs", 1)), "k": String(spot.get("ikind", "house")), "h": float(spot.get("ih", 6.0)),
		"box": Rect2(x - half, z - half, half * 2.0, half * 2.0), "door": Vector2.INF}
	mgr.enter(rec, {"pos": Vector2(x, z + half), "out": Vector2(0, 1)}, true)
	if int(spot.get("ifloor", 0)) > 0:
		mgr.change_floor(int(spot["ifloor"]))
	var local: Array = spot.get("ilocal", [])
	if local.size() == 2 and mgr.scene != null:
		player.place_at(mgr.scene.world_at(Vector2(float(local[0]), float(local[1])), 0.0))
	cam.zoom = clampf(float(spot.get("zoom", 1.0)), cam.zoom_min, cam.zoom_max)
	cam._yaw = yaw
	cam._yaw_from = yaw
	cam._yaw_goal = yaw
	cam._yaw_p = 1.0
	for i in 40:
		await get_tree().process_frame
		cam.snap()
		cam.settle_interior()


func _set_time_weather(hour: float, weather: String) -> void:
	Atmosphere.hour = hour
	var amount := 1.0 if weather == "rain" else (0.4 if weather == "drizzle" else 0.0)
	atmosphere.raining = amount > 0.0
	atmosphere.gloomy = weather == "overcast"
	Atmosphere.gloom = 1.0 if weather == "overcast" else 0.0
	Atmosphere.rain = amount
	Atmosphere.wetness = minf(1.0, amount * 1.5)
	atmosphere._apply(0.0)
