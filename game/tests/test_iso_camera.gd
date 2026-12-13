extends SceneTree

const BOOT_FRAMES := 300
const MAX_WAIT_FRAMES := 6000
const TWEEN_FRAMES := 90

var failures := 0
var logger: ErrorLogger


class ErrorLogger extends Logger:
	var errors: PackedStringArray = PackedStringArray()
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type == 1:
			return
		mutex.lock()
		errors.append("%s (%s:%d %s)" % [rationale if not rationale.is_empty() else code, file, line, function])
		mutex.unlock()


func _initialize() -> void:
	logger = ErrorLogger.new()
	OS.add_logger(logger)
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ground_hit(cam: TopDownCamera, y: float) -> Vector3:
	var c := cam.get_viewport().get_visible_rect().size * 0.5
	var o := cam.project_ray_origin(c)
	var n := cam.project_ray_normal(c)
	var t := (y - o.y) / n.y
	return o + n * t


func _run() -> void:
	await _test_boot()
	OS.remove_logger(logger)
	print("PASS iso camera" if failures == 0 else "FAIL iso camera (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _test_boot() -> void:
	Settings.iso_view = false
	var packed := load("res://scenes/testmap.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	var cam: TopDownCamera = main.get("cam")
	for i in BOOT_FRAMES:
		await physics_frame
	var waited := 0
	while waited < MAX_WAIT_FRAMES and not streamer.ready_at(Vector2(player.global_position.x, player.global_position.z)):
		await physics_frame
		waited += 1
	cam.set_iso(false, true)
	await _frames(60)
	_check(InputMap.has_action("toggle_view"), "toggle_view action exists")
	_check(cam != null and not cam.is_iso(), "starts top-down")
	_check(absf(cam.rotation_degrees.x + 90.0) < 0.01 and absf(cam.rotation_degrees.y) < 0.01, "top-down pitch is -90")
	_check(absf(cam.fov - TopDownCamera.TOP_FOV) < 0.01, "top-down fov unchanged")
	var egg: Vector4 = cam.egg_values[0]
	_check(egg.w == 0.0, "egg is off in top-down")
	var hit := _ground_hit(cam, player.global_position.y)
	var pp := player.global_position
	_check(Vector2(hit.x - pp.x, hit.z - pp.z).length() < 3.0, "top-down centre ray hits ground at the player (%.2f)" % Vector2(hit.x - pp.x, hit.z - pp.z).length())

	var top_h := cam.global_position.y - cam.focus_height()
	cam.set_iso(true)
	await _frames(20)
	var mid := cam.iso_blend()
	_check(mid > 0.05 and mid < 0.95, "tween is in progress after 20 frames (%.2f)" % mid)
	await _frames(TWEEN_FRAMES)
	_check(cam.is_iso() and is_equal_approx(cam.iso_blend(), 1.0), "tween reaches iso")
	_check(absf(cam.rotation_degrees.x - cam.iso_pitch) < 0.05 and absf(cam.rotation_degrees.y - cam.iso_yaw) < 0.05, "iso pitch and yaw reached (%s)" % str(cam.rotation_degrees))
	_check(absf(cam.fov - cam.iso_fov) < 0.05, "iso fov reached")
	_check(absf(cam.input_yaw() - deg_to_rad(cam.iso_yaw)) < 0.001, "input yaw follows the camera")
	var f := cam.focus_point()
	_check(Vector2(f.x - pp.x, f.z - pp.z).length() < 3.0, "camera focus stays on the player")
	hit = _ground_hit(cam, cam.focus_height())
	var dd := Vector2(hit.x - f.x, hit.z - f.z).length()
	_check(dd < 1.0, "iso centre ray hits ground at the focus (%.2f)" % dd)
	_check(cam.global_position.y - cam.focus_height() < top_h, "iso camera is lower than the top-down one")
	var rect := cam.ground_rect(cam.focus_height())
	_check(rect.has_point(Vector2(pp.x, pp.z)) and rect.size.x > 5.0 and rect.size.y > 5.0, "ground rect covers the player (%s)" % str(rect.size))
	_check(cam.view_height() > 10.0, "view height positive in iso")

	egg = cam.egg_values[0]
	var egg_p: Vector4 = cam.egg_values[4]
	var egg_r: Vector4 = cam.egg_values[1]
	var egg_f: Vector4 = cam.egg_values[3]
	_check(is_equal_approx(egg.w, 1.0), "egg is fully on in iso")
	_check(egg_p.z > 5.0 and absf(egg_p.x) < 3.0 and absf(egg_p.y) < 3.0, "player is near the view axis (%s)" % str(egg_p))
	_check(egg_r.w >= 3.0 and egg_r.w <= 28.0, "egg radius is sane (%.2f)" % egg_r.w)
	_check(Vector3(egg_f.x, egg_f.y, egg_f.z).dot(-cam.global_basis.z) > 0.999, "egg forward matches the camera")
	_check(is_equal_approx(egg_p.z, (pp + Vector3(0, 0.9, 0) - cam.global_position).dot(-cam.global_basis.z)), "egg player depth matches")

	var p := player.global_position
	_check(streamer.ready_at(Vector2(p.x, p.z)), "chunk under the player is still loaded in iso")
	cam.zoom = cam.zoom_max
	await _frames(240)
	rect = cam.ground_rect(cam.focus_height())
	var far := 0.0
	for c in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
		far = maxf(far, Vector2(c.x - p.x, c.y - p.z).length())
	_check(far < streamer.load_radius, "max zoom iso view stays inside the load radius (%.0f of %.0f)" % [far, streamer.load_radius])
	_check(streamer.ready_at(Vector2(p.x, p.z)), "chunk under the player is loaded at max zoom")
	cam.zoom = 1.0

	cam.set_iso(false)
	await _frames(TWEEN_FRAMES + 120)
	_check(not cam.is_iso() and cam.iso_blend() == 0.0, "tween returns to top-down")
	_check(absf(cam.rotation_degrees.x + 90.0) < 0.01 and absf(cam.rotation_degrees.y) < 0.01 and absf(cam.fov - TopDownCamera.TOP_FOV) < 0.01, "top-down pose restored")
	egg = cam.egg_values[0]
	_check(egg.w == 0.0, "egg is off again")

	var walls := Mats.walls() as ShaderMaterial
	var roofs := Mats.roofs() as ShaderMaterial
	var canopy := TreeMeshes.material(TreeMeshes.BLOB) as ShaderMaterial
	_check(walls != null and roofs != null and canopy != null, "wall, roof and canopy materials are shaders")
	for m: ShaderMaterial in [walls, roofs, canopy]:
		m.shader.get_shader_uniform_list()
	await _frames(5)
	_check(logger.errors.is_empty(), "no errors (%d)" % logger.errors.size())
	for line in logger.errors:
		print("  ERR " + line)
	main.queue_free()
	await process_frame
