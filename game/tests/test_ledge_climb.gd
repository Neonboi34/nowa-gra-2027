extends SceneTree

const HZ := 60

var failures := 0
var scene: Node
var player: Player


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: float) -> void:
	for i in int(seconds * HZ):
		await physics_frame


func _release() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)


func _press(dir: Vector2) -> void:
	_release()
	if dir.x != 0.0:
		Input.action_press("move_right" if dir.x > 0.0 else "move_left", absf(dir.x))
	if dir.y != 0.0:
		Input.action_press("move_down" if dir.y > 0.0 else "move_up", absf(dir.y))


func _place(p: Vector2, face: Vector2) -> void:
	_release()
	player.place_at(Vector3(p.x, WorldChunk.ground_height(p.x, p.y), p.y))
	player.rotation.y = atan2(-face.x, -face.y)
	player._loco.snap(player.rotation.y)
	await _settle(0.5)


func _pick() -> Dictionary:
	var best := {}
	var best_d := INF
	for pf: Dictionary in RailNetwork.inst.platforms:
		if not bool(pf["rear"]):
			continue
		var mid: Vector2 = (pf["origin"] as Vector2) + (pf["t"] as Vector2) * float(pf["len"]) * 0.5
		var d := mid.distance_to(Vector2(316, 400))
		if d < best_d:
			best_d = d
			best = pf
	return best


func _at(pf: Dictionary, a: float, l: float) -> Vector2:
	return (pf["origin"] as Vector2) + (pf["t"] as Vector2) * a + (pf["o"] as Vector2) * l


func _climb_case(pf: Dictionary) -> void:
	var t: Vector2 = pf["t"]
	var len: float = pf["len"]
	var up := t if int(pf["ramp_end"]) > 0 else -t
	var end := 0.0 if int(pf["ramp_end"]) > 0 else len
	var l := float(pf["l0"]) + 1.6
	var edge := _at(pf, end, l)
	var start := edge - up * 1.6
	var top := WorldChunk.ground_height(edge.x + up.x, edge.y + up.y)
	await _place(start, up)
	var base := player.global_position.y
	_check(top - base > 0.8, "platform end is a vertical step of %.2f m" % (top - base))

	player._vault_wait = 100.0
	_press(up)
	var high := base
	for i in int(2.0 * HZ):
		await physics_frame
		high = maxf(high, player.global_position.y)
	var short := (edge - Vector2(player.global_position.x, player.global_position.z)).dot(up)
	_check(high < base + 0.05 and short > 0.2 and short < 0.65, "blocked at the edge without lift (rise %.3f, %.2f m short)" % [high - base, short])

	_release()
	player._vault_wait = 0.0
	await _place(start, up)
	_press(up)
	var prev := player.global_position
	var climbing := 0
	var step := 0.0
	var early := base
	var pushed := 0
	var facing := 0.0
	for i in int(4.0 * HZ):
		await physics_frame
		var cur := player.global_position
		if player._vault_t >= 0.0:
			climbing += 1
			step = maxf(step, cur.distance_to(prev))
			facing = Vector2(-sin(player.rotation.y), -cos(player.rotation.y)).dot(up)
		elif climbing == 0:
			early = maxf(early, cur.y)
			if Vector2(cur.x - prev.x, cur.z - prev.z).length() < 0.005 and i > 20:
				pushed += 1
		else:
			step = maxf(step, cur.distance_to(prev))
			break
		prev = cur
	_release()
	await _settle(0.4)
	var p := player.global_position
	var seconds := float(climbing) / HZ
	_check(early < base + 0.05 and pushed >= 5, "pushes for a moment before climbing (%d ticks)" % pushed)
	_check(seconds >= 0.68 and seconds <= 1.05, "climb lasts %.2f s" % seconds)
	_check(step < 0.15, "climb is continuous (largest step %.3f m)" % step)
	_check(absf(p.y - top) < 0.05 and (Vector2(p.x, p.z) - edge).dot(up) > 0.25, "stands on the platform (y %.2f, top %.2f)" % [p.y, top])
	_check(facing > 0.97, "faces the edge normal (%.3f)" % facing)
	_check(player.collision_mask == Player.BODY_MASK and player.body.ledge_u < 0.0, "state restored after the climb")

	_press(-up)
	prev = player.global_position
	var drop := 0.0
	var ticks := 0
	for i in int(2.0 * HZ):
		await physics_frame
		var y := player.global_position.y
		drop = maxf(drop, prev.y - y)
		if y < top - 0.05 and y > base + 0.05:
			ticks += 1
		prev = player.global_position
	_release()
	await _settle(0.4)
	_check(absf(player.global_position.y - base) < 0.1 and ticks >= 5 and drop < 0.3, "steps down with a short drop (%d ticks, largest %.3f m)" % [ticks, drop])

	await _place(start, up)
	_press(up)
	var hit := false
	step = 0.0
	prev = player.global_position
	for i in int(3.0 * HZ):
		await physics_frame
		step = maxf(step, player.global_position.distance_to(prev))
		prev = player.global_position
		if not hit and player._vault_t > 0.3:
			hit = true
			_release()
			player.take_damage(1.0, {})
			_check(player._vault_t < 0.0 and player.collision_mask == Player.BODY_MASK, "a hit cancels the climb")
		if hit and i > 150:
			break
	_release()
	await _settle(0.5)
	_check(hit and absf(player.global_position.y - base) < 0.1 and step < 0.4, "falls back to the ground (y %.2f, largest step %.3f m)" % [player.global_position.y, step])

	await _place(edge - up * 0.6, up)
	Input.action_press("dodge")
	await physics_frame
	await physics_frame
	Input.action_release("dodge")
	_check(player._vault_t >= 0.0, "the dodge key climbs at once")
	await _settle(1.3)


func _ramp_case(pf: Dictionary) -> void:
	var t: Vector2 = pf["t"]
	var len: float = pf["len"]
	var down := t if int(pf["ramp_end"]) > 0 else -t
	var end := len if int(pf["ramp_end"]) > 0 else 0.0
	var l := float(pf["l0"]) + 1.6
	var foot := _at(pf, end, l) + down * (RailNetwork.RAMP + 0.8)
	await _place(foot, -down)
	var base := player.global_position.y
	_press(-down)
	var climbed := false
	var grade := 0.0
	for i in int(4.5 * HZ):
		await physics_frame
		climbed = climbed or player._vault_t >= 0.0
		grade = maxf(grade, player.body._grade)
		var along := (Vector2(player.global_position.x, player.global_position.z) - _at(pf, end, l)).dot(-down)
		if along > 0.6:
			break
	_release()
	await _settle(0.5)
	_check(not climbed and player.global_position.y - base > 1.0, "walks up the ramp without climbing (+%.2f m)" % (player.global_position.y - base))
	_check(grade > 0.08, "body leans with the ramp slope (grade %.2f)" % grade)


func _shelter_case(pf: Dictionary) -> void:
	var len: float = pf["len"]
	var o: Vector2 = pf["o"]
	var t: Vector2 = pf["t"]
	var line := RailNetwork.inst.line
	var st := RailNetwork.inst.stations[int(pf["station"])]
	var mid := line.pos(float(st["s"]))
	var centre := Vector2(mid.x, mid.z) + o * (float(pf["l0"]) + 2.7) + t * (len * 0.2)
	var top := float(pf["y"]) + RailNetwork.FLOOR
	var side := Vector2(o.y, -o.x)
	var space := player.get_world_3d().direct_space_state
	var cases := [
		["front", centre - o * 1.0, o],
		["back", centre + o * 2.0, -o],
		["left", centre + o * 0.55 - side * 4.1, side],
		["right", centre + o * 0.55 + side * 4.1, -side],
	]
	for c: Array in cases:
		var from: Vector2 = c[1]
		var dir: Vector2 = c[2]
		await _place(from, dir)
		var start := player.global_position
		var floor_ok := absf(start.y - top) < 0.1
		var probe := VaultProbe.plan(space, start + Vector3(dir.x, 0, dir.y) * 0.4, Vector3(dir.x, 0, dir.y), false)
		_press(dir)
		var far := 0.0
		for i in int(2.5 * HZ):
			await physics_frame
			far = maxf(far, (Vector2(player.global_position.x, player.global_position.z) - from).dot(dir))
		_release()
		await _settle(0.8)
		var limit := 1.9 if c[0] != "back" else 0.8
		_check(probe.is_empty() and far < limit, "no vault through the shelter from the %s (moved %.2f m, platform %s)" % [c[0], far, floor_ok])


func _run() -> void:
	scene = load("res://scenes/testmap.tscn").instantiate()
	root.add_child(scene)
	await _settle(6.0)
	player = scene.get("player")
	player.camera = null
	Atmosphere.hour = 12.0
	scene.call("_debug_teleport", Vector2(316, 400))
	await _settle(5.0)
	var pf := _pick()
	_check(not pf.is_empty(), "town platform found")
	if not pf.is_empty():
		await _climb_case(pf)
		await _ramp_case(pf)
		await _shelter_case(pf)
	print("PASS ledge climb" if failures == 0 else "FAIL ledge climb (%d)" % failures)
	quit(0 if failures == 0 else 1)
