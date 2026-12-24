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


func _sim_msec() -> int:
	return roundi(Engine.get_physics_frames() * 1000.0 / Engine.physics_ticks_per_second)


func _wait_s(sec: float) -> void:
	var t0 := _sim_msec()
	while _sim_msec() - t0 < int(sec * 1000.0):
		await process_frame


func _wall(main: Node, player: Player, yaw_deg: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(90.0, 60.0, 2.0)
	cs.shape = box
	body.add_child(cs)
	main.add_child(body)
	var d := Vector3(sin(deg_to_rad(yaw_deg)), 0.0, cos(deg_to_rad(yaw_deg)))
	body.global_position = player.global_position + d * 9.0 + Vector3(0.0, 25.0, 0.0)
	body.rotation.y = deg_to_rad(yaw_deg)
	return body


func _drop(w: StaticBody3D) -> void:
	w.collision_layer = 0
	w.global_position = Vector3(0.0, -2000.0, 0.0)


func _wait_change(cam: TopDownCamera, from: float, limit: float) -> float:
	var t0 := _sim_msec()
	while _sim_msec() - t0 < int(limit * 1000.0) and absf(cam.yaw_goal_deg() - from) < 0.01:
		await process_frame
	return cam.yaw_goal_deg()


func _yaw_ok(cam: TopDownCamera) -> bool:
	return absf(angle_difference(deg_to_rad(cam.yaw_deg()), deg_to_rad(cam.rotation_degrees.y))) < 0.02 \
			and absf(angle_difference(cam.input_yaw(), deg_to_rad(cam.yaw_deg()))) < 0.001


func _box(main: Node, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	main.add_child(body)
	body.global_position = center
	return body


func _egg_w(cam: TopDownCamera) -> float:
	return (cam.egg_values[0] as Vector4).w


func _test_egg_gate(main: Node, player: Player, cam: TopDownCamera) -> void:
	Settings.iso_auto_rotate = false
	cam.rotate_view(1)
	await _wait_s(1.0)
	var pp := player.global_position
	var d := cam.global_position - pp
	d = Vector3(d.x, 0.0, d.z).normalized()
	var side := Vector3(-d.z, 0.0, d.x)
	var wall_yaw := atan2(d.x, d.z)
	await _wait_s(0.6)
	_check(_egg_w(cam) == 0.0, "gate: nothing around keeps the egg off (%.2f)" % _egg_w(cam))
	var tall := _box(main, pp - d * 4.0 + Vector3(0.0, 20.0, 0.0), Vector3(14.0, 40.0, 6.0))
	tall.rotation.y = wall_yaw
	await _wait_s(0.8)
	_check(_egg_w(cam) == 0.0, "gate: tall building behind the player is not cut (%.2f)" % _egg_w(cam))
	tall.queue_free()
	await _frames(2)
	var tree_id := 987654321
	TreeCrowns.register(tree_id, Vector2.ZERO, PackedFloat32Array([pp.x + side.x * 6.0, pp.z + side.z * 6.0, pp.y + 4.0, 2.5, 2.2]))
	await _wait_s(0.8)
	_check(_egg_w(cam) == 0.0, "gate: crown beside the player is not cut (%.2f)" % _egg_w(cam))
	TreeCrowns.unregister(tree_id)
	TreeCrowns.register(tree_id, Vector2.ZERO, PackedFloat32Array([pp.x + d.x * 8.0, pp.z + d.z * 8.0, pp.y + 7.0, 3.0, 3.0]))
	await _wait_s(0.8)
	_check(_egg_w(cam) > 0.99, "gate: crown between camera and player is cut (%.2f)" % _egg_w(cam))
	TreeCrowns.unregister(tree_id)
	await _wait_s(1.0)
	_check(_egg_w(cam) == 0.0, "gate: egg fades out when the crown goes (%.2f)" % _egg_w(cam))
	var wall := _box(main, pp + d * 5.0 + Vector3(0.0, 15.0, 0.0), Vector3(20.0, 30.0, 1.0))
	wall.rotation.y = wall_yaw
	await _wait_s(0.8)
	_check(_egg_w(cam) > 0.99, "gate: building between camera and player is cut (%.2f)" % _egg_w(cam))
	wall.queue_free()
	await _wait_s(1.0)
	_check(_egg_w(cam) == 0.0, "gate: egg off again after the building goes (%.2f)" % _egg_w(cam))


func _test_rotation(main: Node, player: Player, cam: TopDownCamera) -> void:
	Settings.iso_auto_rotate = false
	_check(InputMap.has_action("rotate_view_left") and InputMap.has_action("rotate_view_right"), "rotate actions exist")
	var base := cam.yaw_deg()
	_check(cam.rotate_view(1), "rotate right accepted in iso")
	await _frames(12)
	var mid := cam.yaw_deg()
	_check(mid > base + 1.0 and mid < base + 89.0 and cam.is_rotating(), "yaw is mid-tween (%.1f)" % mid)
	_check(_yaw_ok(cam), "input yaw and camera follow the live yaw mid-tween")
	await _wait_s(0.8)
	_check(absf(cam.yaw_deg() - (base + 90.0)) < 0.01 and not cam.is_rotating(), "yaw reaches +90 (%.2f)" % cam.yaw_deg())
	_check(_yaw_ok(cam), "input yaw matches after the tween")
	var prev := cam.yaw_deg()
	var mono := true
	for i in 3:
		cam.rotate_view(1)
		for f in 70:
			await process_frame
			mono = mono and cam.yaw_deg() >= prev - 0.0001
			prev = cam.yaw_deg()
		await _wait_s(0.2)
		var egg_p: Vector4 = cam.egg_values[4]
		_check(absf(egg_p.x) < 3.0 and absf(egg_p.y) < 3.0 and egg_p.z > 5.0, "egg centred at yaw %.0f (%s)" % [cam.yaw_deg(), str(egg_p)])
		var rect := cam.ground_rect(cam.focus_height())
		_check(rect.has_point(Vector2(player.global_position.x, player.global_position.z)), "ground rect covers the player at yaw %.0f" % cam.yaw_deg())
	_check(mono and absf(cam.yaw_deg() - (base + 360.0)) < 0.01, "four right steps go one way round (%.1f)" % cam.yaw_deg())
	prev = cam.yaw_deg()
	mono = true
	for i in 4:
		cam.rotate_view(-1)
		await _wait_s(0.65)
		mono = mono and cam.yaw_deg() <= prev + 0.0001
		prev = cam.yaw_deg()
	_check(mono and absf(cam.yaw_deg() - base) < 0.01, "four left steps return to the start (%.1f)" % cam.yaw_deg())
	cam.rotate_view(1)
	cam.rotate_view(1)
	await _wait_s(1.0)
	_check(absf(cam.yaw_deg() - (base + 180.0)) < 0.01, "two quick presses give 180 (%.1f)" % cam.yaw_deg())
	cam.rotate_view(-1)
	cam.rotate_view(-1)
	await _wait_s(1.0)
	_check(absf(cam.yaw_deg() - base) < 0.01, "back to the start")

	Settings.iso_auto_rotate = false
	var w := _wall(main, player, base)
	await _wait_s(2.0)
	_check(absf(cam.yaw_goal_deg() - base) < 0.01, "no auto rotation when the toggle is off")
	Settings.iso_auto_rotate = true
	cam._suppress = 0.0
	cam._cooldown = 0.0
	var t0 := _sim_msec()
	await _wait_s(0.4)
	_check(absf(cam.yaw_goal_deg() - base) < 0.01, "no immediate rotation before the block delay")
	var g1 := await _wait_change(cam, base, 4.0)
	var t1 := _sim_msec()
	_check(absf(g1 - base) > 1.0, "auto rotation leaves the blocked yaw (goal %.0f after %d ms)" % [g1, t1 - t0])
	_drop(w)
	var w2 := _wall(main, player, g1)
	await _wait_s(1.8)
	_check(absf(cam.yaw_goal_deg() - g1) < 0.01, "cooldown holds the next auto rotation")
	var g2 := await _wait_change(cam, g1, 4.0)
	var t2 := _sim_msec()
	_check(absf(g2 - g1) > 1.0 and t2 - t1 >= 2900, "auto rotation resumes after the cooldown (goal %.0f, %d ms)" % [g2, t2 - t1])
	await _wait_s(0.8)
	_check(_yaw_ok(cam) and not cam.is_rotating(), "input yaw matches after auto rotation")
	_drop(w2)
	var w3 := _wall(main, player, g2)
	cam.rotate_view(1)
	cam.rotate_view(-1)
	await _wait_s(0.2)
	var gm := cam.yaw_goal_deg()
	await _wait_s(3.0)
	_check(absf(cam.yaw_goal_deg() - gm) < 0.01, "manual rotation suppresses auto rotation")
	_drop(w3)
	Settings.iso_auto_rotate = false
	var back := wrapf(cam.yaw_goal_deg() - base, -180.0, 180.0)
	cam.rotate_view(1 if back < 0.0 else -1)
	if absf(back) > 90.5:
		cam.rotate_view(1 if back < 0.0 else -1)
	await _wait_s(1.2)
	_check(absf(angle_difference(deg_to_rad(cam.yaw_deg()), deg_to_rad(base))) < 0.01, "yaw restored to the base (%.1f)" % cam.yaw_deg())


func _block_index(player: Player, cam: TopDownCamera, height: float) -> Dictionary:
	var key := Vector2i(floori(player.global_position.x / Sight.CHUNK), floori(player.global_position.z / Sight.CHUNK))
	var org := Vector2(key.x, key.y) * Sight.CHUNK
	var yaw := deg_to_rad(cam.yaw_goal_deg())
	var back := Vector2(sin(yaw), cos(yaw))
	var side := Vector2(back.y, -back.x)
	var c := Vector2(player.global_position.x, player.global_position.z) + back * 9.0 - org
	var pts := [c - side * 20.0, c + side * 20.0, c + side * 20.0 + back * 10.0, c - side * 20.0 + back * 10.0]
	var flat: Array = []
	for q: Vector2 in pts:
		flat.append(q.x)
		flat.append(q.y)
	var idx := Sight.build_index([{"r": flat, "h": height, "k": ""}], [org.x, org.y])
	return {"key": key, "index": idx}


func _test_steepen(main: Node, player: Player, cam: TopDownCamera) -> void:
	var old_rot := Settings.iso_auto_rotate
	var old_auto := Settings.iso_auto_tilt
	var old_tilt := Settings.iso_tilt
	Settings.iso_auto_rotate = false
	Settings.iso_auto_tilt = true
	Settings.iso_tilt = 0.0
	await _wait_s(1.5)
	var base := cam.yaw_goal_deg()
	var open_tilt := cam.tilt()
	_check(open_tilt < 0.05, "open ground keeps normal iso tilt (%.2f)" % open_tilt)
	var blk := _block_index(player, cam, 45.0)
	var key: Vector2i = blk["key"]
	var saved: Dictionary = Sight.chunks.get(key, {})
	Sight.chunks.erase(key)
	Sight.register(key, 987654, blk["index"])
	var last := cam.tilt()
	var flips := 0
	var dir := 0
	var t0 := _sim_msec()
	while _sim_msec() - t0 < 5000:
		await process_frame
		var d := cam.tilt() - last
		if absf(d) > 0.002:
			var nd := 1 if d > 0.0 else -1
			if dir != 0 and nd != dir:
				flips += 1
			dir = nd
			last = cam.tilt()
	var steep_tilt := cam.tilt()
	_check(steep_tilt > 0.6 and steep_tilt < 0.95, "view steepens next to a tall block (tilt %.2f, pitch %.0f)" % [steep_tilt, cam.rotation_degrees.x])
	_check(absf(cam.yaw_goal_deg() - base) < 0.01 and absf(cam.yaw_deg() - base) < 0.01, "no yaw change next to a tall block")
	_check(flips == 0, "steepening does not oscillate (%d reversals)" % flips)
	Settings.iso_tilt = 0.3
	cam._steep_t = 0.0
	await _wait_s(0.5)
	_check(cam.tilt() >= steep_tilt - 0.02, "manual tilt below the auto value does not lower it")
	Settings.iso_tilt = 0.0
	Sight.unregister(key, 987654)
	if not saved.is_empty():
		Sight.chunks[key] = saved
		Sight.by_uid[saved["uid"]] = saved
	last = cam.tilt()
	flips = 0
	dir = 0
	t0 = _sim_msec()
	while _sim_msec() - t0 < 7000:
		await process_frame
		var d2 := cam.tilt() - last
		if absf(d2) > 0.002:
			var nd2 := 1 if d2 > 0.0 else -1
			if dir != 0 and nd2 != dir:
				flips += 1
			dir = nd2
			last = cam.tilt()
	_check(cam.tilt() < 0.1, "view returns to normal iso in the open (tilt %.2f)" % cam.tilt())
	_check(flips == 0 and absf(cam.yaw_goal_deg() - base) < 0.01, "return is monotone and keeps the yaw (%d)" % flips)
	Settings.iso_auto_rotate = old_rot
	Settings.iso_auto_tilt = old_auto
	Settings.iso_tilt = old_tilt


func _test_topdown_keys(main: Node, player: Player, cam: TopDownCamera) -> void:
	Settings.iso_auto_rotate = true
	var goal := cam.yaw_goal_deg()
	_check(cam.rotate_view(1) and absf(cam.yaw_goal_deg() - goal - 90.0) < 0.01, "the player can rotate the top-down view")
	cam.rotate_view(-1)
	await _wait_s(0.8)
	var w := _wall(main, player, goal)
	await _wait_s(2.5)
	_check(absf(cam.yaw_goal_deg() - goal) < 0.01 and _yaw_ok(cam), "no auto rotation in top-down")
	_drop(w)
	Settings.iso_auto_rotate = true


func _test_fixed_movement(player: Player, cam: TopDownCamera) -> void:
	cam._yaw = 0.0
	cam._yaw_from = 0.0
	cam._yaw_goal = 0.0
	await physics_frame
	Input.action_press("move_up")
	Input.action_press("move_right")
	for i in 12:
		await physics_frame
	var diagonal := player.velocity
	_check(diagonal.x > 0 and diagonal.z < 0 and diagonal.length() <= player.walk_speed + 0.01, "diagonal walk respects speed cap")
	Input.action_release("move_right")
	await physics_frame
	_check(player.velocity.x > 0 and player.velocity.x < diagonal.x, "lateral movement fades after release")
	for i in ceili(Engine.physics_ticks_per_second * player.walk_speed / player._loco.accel) + 2:
		await physics_frame
	_check(absf(player.velocity.x) < 0.01 and player.velocity.z < 0, "walk straight with only up held")
	_check(is_zero_approx(cam.input_yaw()) and cam.focus_point().z < player.global_position.z, "fixed camera looks ahead without turning")
	Input.action_release("move_up")
	for i in ceili(Engine.physics_ticks_per_second * player.walk_speed / player._loco.brake) + 2:
		await physics_frame
	_check(player.velocity.is_zero_approx(), "stop after releasing all keys")


func _test_boot() -> void:
	Settings.cam_mode = Settings.CamMode.TOP
	Settings.iso_auto_rotate = false
	var packed := load("res://scenes/testmap.tscn") as PackedScene
	var main := packed.instantiate()
	main.set("start_at_track", false)
	root.add_child(main)
	Settings.iso_tilt = 0.0
	Settings.iso_auto_rotate = false
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	var cam: TopDownCamera = main.get("cam")
	for i in BOOT_FRAMES:
		await physics_frame
	var waited := 0
	while waited < MAX_WAIT_FRAMES and not streamer.ready_at(Vector2(player.global_position.x, player.global_position.z)):
		await physics_frame
		waited += 1
	cam.set_mode(Settings.CamMode.TOP, true)
	cam._yaw = cam.iso_yaw
	cam._yaw_from = cam.iso_yaw
	cam._yaw_goal = cam.iso_yaw
	await _frames(60)
	_check(InputMap.has_action("toggle_view"), "toggle_view action exists")
	_check(cam != null and not cam.is_iso(), "starts top-down")
	_check(absf(cam.rotation_degrees.x + 90.0) < 0.01 and _yaw_ok(cam), "top-down looks straight down and shares the yaw")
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
	_check(egg.w == 0.0, "egg stays off in iso while nothing hides the player (%.2f)" % egg.w)
	_check(egg_p.z > 5.0 and absf(egg_p.x) < 3.0 and absf(egg_p.y) < 3.0, "player is near the view axis (%s)" % str(egg_p))
	_check(egg_r.w >= 1.5 and egg_r.w <= 5.0, "egg radius is sane (%.2f)" % egg_r.w)
	_check(Vector3(egg_f.x, egg_f.y, egg_f.z).dot(-cam.global_basis.z) > 0.999, "egg forward matches the camera")
	_check(absf(egg_p.z - (pp + Vector3(0, 0.9, 0) - cam.global_position).dot(-cam.global_basis.z)) < 0.05, "egg player depth matches")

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
	await _frames(120)
	await _test_rotation(main, player, cam)
	await _test_egg_gate(main, player, cam)
	await _test_steepen(main, player, cam)

	cam.set_iso(false)
	await _frames(TWEEN_FRAMES + 120)
	_check(not cam.is_iso() and cam.iso_blend() == 0.0, "tween returns to top-down")
	_check(absf(cam.rotation_degrees.x + 90.0) < 0.01 and _yaw_ok(cam) and absf(cam.fov - TopDownCamera.TOP_FOV) < 0.01, "top-down pose restored with the same yaw")
	egg = cam.egg_values[0]
	_check(egg.w == 0.0, "egg is off again")
	await _test_topdown_keys(main, player, cam)
	await _test_fixed_movement(player, cam)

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
