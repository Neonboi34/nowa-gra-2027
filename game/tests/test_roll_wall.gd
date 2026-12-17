extends SceneTree

const PHYSICS_HZ := 60

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: float) -> void:
	for i in int(seconds * PHYSICS_HZ):
		await physics_frame


func _press(v: Vector2) -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	if v.x > 0.0:
		Input.action_press("move_right", v.x)
	elif v.x < 0.0:
		Input.action_press("move_left", -v.x)
	if v.y > 0.0:
		Input.action_press("move_down", v.y)
	elif v.y < 0.0:
		Input.action_press("move_up", -v.y)


func _release() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "dodge"]:
		Input.action_release(a)


func _inside(box: Transform3D, size: Vector3, p: Vector3) -> bool:
	var l := box.affine_inverse() * p
	return absf(l.x) < size.x * 0.5 and absf(l.z) < size.z * 0.5


func _roll_at(player: Player, box: Transform3D, size: Vector3, face: Vector3, start_gap: float, label: String) -> void:
	var local_start := Vector3(0.0, 0.0, 0.0) + face * (absf(face.z) * size.z * 0.5 + absf(face.x) * size.x * 0.5 + start_gap)
	var start := box * Vector3(local_start.x, -2.4, local_start.z)
	player.place_at(start)
	await _settle(0.4)
	var toward := -(box.basis * face)
	var yaw := player._view_yaw()
	var v := Vector2(toward.x, toward.z).rotated(yaw)
	var worst := 0.0
	_press(v)
	await physics_frame
	Input.action_press("dodge")
	await physics_frame
	Input.action_release("dodge")
	for i in PHYSICS_HZ:
		await physics_frame
		worst = maxf(worst, player.global_position.distance_to(start))
		if _inside(box, size, player.global_position):
			break
	_release()
	var p := player.global_position
	print("  start local ", (box.affine_inverse() * start), " end local ", (box.affine_inverse() * p))
	_check(not _inside(box, size, p), "%s: roll never ends inside the wall (%.2f, %.2f)" % [label, p.x, p.z])
	_check(worst > 0.0, "%s: player moved (%.2f m)" % [label, worst])


func _run() -> void:
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var player: Player = scene.get("player")
	await _settle(3.0)
	var rv: RailVisuals = null
	for n in scene.find_children("*", "RailVisuals", true, false):
		rv = n
	if rv == null:
		_check(false, "rail visuals present")
		quit(1)
		return
	var st := RailNetwork.inst.stations[0]
	var pf0: Dictionary = (st["platforms"] as Array)[0]
	var o0: Vector2 = pf0["o"]
	var t0: Vector2 = pf0["t"]
	var line := RailNetwork.inst.line
	var base_s := Vector2(line.pos(float(st["s"])).x, line.pos(float(st["s"])).z)
	var bp := base_s + o0 * (float(pf0["l1"]) + 4.2) - t0 * 4.0
	var top_y := float(pf0["y"]) + RailNetwork.FLOOR
	var out3 := Vector3(o0.x, 0.0, o0.y)
	var bf := RailVisuals.frame(Vector3(bp.x, top_y - 0.12, bp.y), out3)
	scene.call("_debug_teleport", bp)
	await _settle(3.0)
	var size := Vector3(13.8, 5.0, 7.0)
	var box := Transform3D(bf.basis, bf.origin + Vector3.UP * 2.4)
	var box_flat := Transform3D(bf.basis, bf.origin)
	await _roll_at(player, box_flat, size, Vector3(0, 0, -1), 2.0, "track side")
	await _roll_at(player, box_flat, size, Vector3(0, 0, -1), 1.0, "track side close")
	await _roll_at(player, box_flat, size, Vector3(1, 0, 0), 1.5, "end side")
	scene.queue_free()
	await process_frame
	print("PASS roll_wall" if failures == 0 else "FAIL roll_wall (%d)" % failures)
	quit(0 if failures == 0 else 1)
