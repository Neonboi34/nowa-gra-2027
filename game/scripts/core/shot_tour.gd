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


func _process(delta: float) -> void:
	_dts.append(delta)
	if _dts.size() > 30:
		_dts.remove_at(0)


func _frame_ms() -> float:
	if _dts.is_empty():
		return 0.0
	var t := 0.0
	for d in _dts:
		t += d
	return t / _dts.size() * 1000.0


func _fail(msg: String) -> void:
	push_error("SHOTS " + msg)
	print("SHOTS FAIL ", msg)
	get_tree().quit(1)


func _run() -> void:
	if out_dir.is_empty():
		_fail("no output dir")
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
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
	var lines: PackedStringArray = PackedStringArray(["name\tx\tz\tmode\thour\tweather\tplayer\tframe_ms\tchunks\tfile"])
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
	var with_player := bool(spot.get("player", true))
	var zoom := float(spot.get("zoom", 1.0))
	var yaw := float(spot.get("yaw", 45.0))
	var tilt := float(spot.get("tilt", 0.0))
	_set_time_weather(hour, weather)
	var pos := Terrain.at2(Vector2(x, z))
	player.place_at(pos)
	player.visible = with_player
	cam.target = player if with_player else _dummy
	_dummy.global_position = pos
	cam.iso_pitch = _saved["iso_pitch"]
	Settings.iso_tilt = tilt
	cam.zoom = clampf(zoom, cam.zoom_min, cam.zoom_max)
	cam._zoom_s = cam.zoom
	cam._yaw = yaw
	cam._yaw_from = yaw
	cam._yaw_goal = yaw
	cam._yaw_p = 1.0
	if mode == "top":
		cam.set_iso(false, true)
	else:
		if mode == "low":
			cam.iso_pitch = LOW_PITCH
			Settings.iso_tilt = 0.0
		cam.set_iso(true, true)
	streamer.update_focus(pos)
	cam._fxz = Vector2(pos.x, pos.z)
	cam._ground = pos.y
	cam.snap()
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
	print("SHOTS ", nm, " ", snappedf(_frame_ms(), 0.1), " ms")
	return "%s\t%.1f\t%.1f\t%s\t%.2f\t%s\t%s\t%.1f\t%d\t%s" % [nm, x, z, mode, hour, weather,
		str(with_player), _frame_ms(), streamer.loaded_count(), path]


func _enter_interior(spot: Dictionary, x: float, z: float, yaw: float) -> void:
	var mgr: InteriorManager = main.get("interiors")
	var half := 6.0
	var ring := PackedVector2Array([Vector2(x - half, z - half), Vector2(x + half, z - half), Vector2(x + half, z + half), Vector2(x - half, z + half)])
	var rec := {"ring": ring, "hs": int(spot.get("ihs", 1)), "k": String(spot.get("ikind", "house")), "h": 6.0,
		"box": Rect2(x - half, z - half, half * 2.0, half * 2.0), "door": Vector2.INF}
	mgr.enter(rec, {"pos": Vector2(x, z + half), "out": Vector2(0, 1)}, true)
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
