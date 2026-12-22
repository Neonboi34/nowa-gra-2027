extends SceneTree

const GATE := Vector2(382.04, 633.7)
const SAMPLE := 1.0 / 60.0
const MAX_POS_RMS := 8.0
const MAX_HEAD_RMS := 12.0
const MAX_FLIPS := 5

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _press_world(player: Player, w: Vector2) -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "run"]:
		Input.action_release(a)
	if w == Vector2.ZERO:
		return
	var yaw: float = player.call("_view_yaw")
	var v := w.normalized().rotated(yaw)
	if v.x > 0.0:
		Input.action_press("move_right", v.x)
	elif v.x < 0.0:
		Input.action_press("move_left", -v.x)
	if v.y > 0.0:
		Input.action_press("move_down", v.y)
	elif v.y < 0.0:
		Input.action_press("move_up", -v.y)


func _rms(a: Array) -> float:
	var s := 0.0
	var n := 0
	for i in range(2, a.size()):
		var d: Vector3 = a[i] - 2.0 * a[i - 1] + a[i - 2]
		s += d.length_squared()
		n += 1
	return sqrt(s / maxf(n, 1)) * 1000.0


func _flips(a: Array) -> int:
	var best := 0
	var run := 0
	var last := 0
	for i in range(2, a.size()):
		var d: Vector3 = a[i] - 2.0 * a[i - 1] + a[i - 2]
		var sg := 0
		if d.length() > 0.002:
			sg = 1 if d.dot(a[i - 1] - a[i - 2]) > 0.0 else -1
		if sg != 0 and sg == -last:
			run += 1
		elif sg != 0:
			run = 1
		else:
			run = 0
		if sg != 0:
			last = sg
		best = maxi(best, run)
	return best


func _scenario(scene: Node, player: Player, start: Vector2, w: Vector2, label: String) -> void:
	scene.call("_debug_teleport", start)
	_press_world(player, Vector2.ZERO)
	var hz := Engine.physics_ticks_per_second
	var every := maxi(roundi(hz * SAMPLE), 1)
	for i in hz:
		await physics_frame
	var sk := player.body.skel
	var pos := []
	var head := []
	var last_frame := -1
	var first_tick := 0
	var last_tick := 0
	for i in hz * 2:
		_press_world(player, w)
		await physics_frame
		if i % every == 0:
			pos.append(player.global_position)
		var frame := Engine.get_process_frames()
		if frame != last_frame:
			if head.is_empty():
				first_tick = i
			last_tick = i
			last_frame = frame
			head.append(sk.global_transform * sk.get_bone_global_pose(CharMesh.HEAD).origin)
	var pr := _rms(pos)
	var ticks_per_pose := float(last_tick - first_tick) / maxf(head.size() - 1, 1)
	var span := ticks_per_pose / (hz * SAMPLE)
	var hr := _rms(head) / maxf(span * span, 1.0)
	_check(head.size() >= 3, label + ": enough animation samples")
	var fl := _flips(pos)
	_check(pr < MAX_POS_RMS and hr < MAX_HEAD_RMS and fl < MAX_FLIPS,
		"%s: position jerk %.2f mm, head jerk %.2f mm, alternating run %d" % [label, pr, hr, fl])


func _run() -> void:
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var player: Player = scene.get("player")
	for i in 300:
		await physics_frame
	await _scenario(scene, player, Vector2(383.3, 635.5), Vector2.ZERO, "standing at the kerb by the gate")
	await _scenario(scene, player, Vector2(283.7, 600.6), Vector2.ZERO, "standing at the fence")
	await _scenario(scene, player, Vector2(284.0, 600.6), Vector2(1, 0.3), "walking along a fence pressing into it")
	await _scenario(scene, player, GATE + Vector2(-3.0, 3.0), Vector2(0, -1), "walking into the gate")
	await _scenario(scene, player, GATE + Vector2(-8.0, 2.2), Vector2(1, -0.3), "walking along the gate row pressing into it")
	await _scenario(scene, player, GATE + Vector2(8.0, 2.2), Vector2(-1, -0.3), "walking back along the gate row")
	_press_world(player, Vector2.ZERO)
	scene.queue_free()
	await process_frame
	print("PASS player steadiness" if failures == 0 else "FAIL player steadiness (%d)" % failures)
	quit(0 if failures == 0 else 1)
