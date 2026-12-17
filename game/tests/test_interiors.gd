extends SceneTree

const BOOT_FRAMES := 300
const MAX_WAIT_FRAMES := 6000
const KINDS := ["house", "farm", "barn", "shop", "kamienica", "blok", "hall", "industrial", "landmark", "res"]

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait_s(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame


func _run() -> void:
	_test_layouts()
	_test_builder()
	_test_doors()
	await _test_round_trip()
	print("PASS interiors" if failures == 0 else "FAIL interiors (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _same(a: InteriorLayout, b: InteriorLayout) -> bool:
	if a.rooms.size() != b.rooms.size() or a.furniture.size() != b.furniture.size() or a.doors.size() != b.doors.size():
		return false
	for i in a.furniture.size():
		if a.furniture[i]["pos"] != b.furniture[i]["pos"] or a.furniture[i]["type"] != b.furniture[i]["type"] or a.furniture[i]["yaw"] != b.furniture[i]["yaw"]:
			return false
	for i in a.rooms.size():
		if a.rooms[i]["rect"] != b.rooms[i]["rect"]:
			return false
	return a.title == b.title and a.entrance["pos"] == b.entrance["pos"]


func _reachable(l: InteriorLayout) -> bool:
	var seen := {int(l.entrance["room"]): true}
	var queue: Array[int] = [int(l.entrance["room"])]
	while not queue.is_empty():
		var r: int = queue.pop_front()
		for d in l.doors:
			var o := -1
			if d["a"] == r:
				o = d["b"]
			elif d["b"] == r:
				o = d["a"]
			if o >= 0 and not seen.has(o):
				seen[o] = true
				queue.append(o)
	return seen.size() == l.rooms.size()


func _door_ok(l: InteriorLayout, d: Dictionary) -> bool:
	var p: Vector2 = d["pos"]
	var half := InteriorLayout.DOOR_W * 0.5 + 0.4
	for idx: int in [d["a"], d["b"]]:
		var r: Rect2 = l.rooms[idx]["rect"]
		var along := p.y if d["axis"] == 0 else p.x
		var lo := r.position.y if d["axis"] == 0 else r.position.x
		var hi := r.end.y if d["axis"] == 0 else r.end.x
		if along - half < lo or along + half > hi:
			return false
	return true


func _test_layouts() -> void:
	var det := true
	var reach := true
	var doors_ok := true
	var sizes_ok := true
	var inside_ok := true
	var clear_ok := true
	var overlap_ok := true
	var ent_ok := true
	var count := 0
	var titles := {}
	for kind: String in KINDS:
		for hs in 120:
			var fp := Vector2(8.0 + float(hs % 9) * 2.0, 8.0 + float(hs % 7) * 2.0)
			var a := InteriorLayout.generate(hs * 7919 + 13, kind, fp)
			var b := InteriorLayout.generate(hs * 7919 + 13, kind, fp)
			count += 1
			titles[a.title] = true
			det = det and _same(a, b)
			reach = reach and _reachable(a)
			for d in a.doors:
				doors_ok = doors_ok and _door_ok(a, d)
			var er := a.entrance
			var rr: Rect2 = a.rooms[er["room"]]["rect"]
			var ex: float = (er["pos"] as Vector2).x
			ent_ok = ent_ok and ex - InteriorLayout.DOOR_W * 0.5 - 0.4 > rr.position.x and ex + InteriorLayout.DOOR_W * 0.5 + 0.4 < rr.end.x and absf((er["pos"] as Vector2).y - a.bounds.end.y) < 0.01
			for i in a.rooms.size():
				var r: Rect2 = a.rooms[i]["rect"]
				sizes_ok = sizes_ok and r.size.x >= 4.39 and r.size.y >= 4.39
				for j in range(i + 1, a.rooms.size()):
					var o: Rect2 = a.rooms[j]["rect"]
					overlap_ok = overlap_ok and not r.grow(-0.05).intersects(o.grow(-0.05))
			for f in a.furniture:
				var fp2 := a.footprint_of(f["type"], f["yaw"], f["pos"])
				inside_ok = inside_ok and a.inner_rect(f["room"]).grow(0.003).encloses(fp2)
				for z in a.door_zones(f["room"]):
					clear_ok = clear_ok and not z.intersects(fp2)
	_check(count == KINDS.size() * 120, "layouts generated (%d)" % count)
	_check(det, "layout is deterministic from hash, kind and footprint")
	_check(reach, "every room reachable from the entrance")
	_check(doors_ok, "doorways fit inside both rooms")
	_check(ent_ok, "entrance sits on the south wall inside its room")
	_check(sizes_ok, "rooms are at least 4.4 x 4.4 m")
	_check(overlap_ok, "rooms do not overlap")
	_check(inside_ok, "furniture stays inside the room walls")
	_check(clear_ok, "furniture never blocks a doorway or the entrance")
	_check(titles.size() >= 8, "varied building titles (%d)" % titles.size())
	_check(InteriorLayout.DOOR_W >= 2.2 and InteriorLayout.DOOR_H > 1.75 * CharLook.VIS, "door fits a 1.6x character")
	var tall := InteriorLayout.generate(77, "house", Vector2(12, 12))
	var types := {}
	for f in tall.furniture:
		types[f["type"]] = true
	_check(types.has("bed") or types.has("sofa") or types.has("table"), "house has furniture (%d pieces)" % tall.furniture.size())
	var shop := InteriorLayout.generate(5, "shop", Vector2(30, 18))
	var stypes := {}
	for f in shop.furniture:
		stypes[f["type"]] = true
	_check(stypes.has("shop_counter") and stypes.has("shelf"), "shop has counter and shelves")
	_check(InteriorLayout.generate(9, "blok").rooms.size() == 6, "apartment block has stairwell and flat")


func _aabb_hits(scene: InteriorScene, local: Vector2, y: float) -> bool:
	var p := scene.world_at(local, y)
	for b in scene.collision_bodies():
		if String(b.get_meta("part", "")) != "W":
			continue
		var bs := (b.get_child(0) as CollisionShape3D).shape as BoxShape3D
		var q := b.global_transform.affine_inverse() * p
		if absf(q.x) < bs.size.x * 0.5 and absf(q.y) < bs.size.y * 0.5 and absf(q.z) < bs.size.z * 0.5:
			return true
	return false


func _test_builder() -> void:
	var ok_col := true
	var ok_doors := true
	var ok_rooms := true
	var ok_walls := true
	for kind: String in KINDS:
		var l := InteriorLayout.generate(31337, kind, Vector2(14, 12))
		var s := InteriorBuilder.build(l)
		root.add_child(s)
		ok_col = ok_col and s.collider_count > l.rooms.size() * 2
		ok_rooms = ok_rooms and s.rooms.size() == l.rooms.size()
		for d in l.doors:
			ok_doors = ok_doors and not _aabb_hits(s, d["pos"], 1.0) and not _aabb_hits(s, d["pos"] + Vector2(0.8, 0.0), 1.0) and not _aabb_hits(s, d["pos"] - Vector2(0.8, 0.0), 1.0) if d["axis"] == 1 else ok_doors and not _aabb_hits(s, d["pos"], 1.0) and not _aabb_hits(s, d["pos"] + Vector2(0.0, 0.8), 1.0) and not _aabb_hits(s, d["pos"] - Vector2(0.0, 0.8), 1.0)
		var ep: Vector2 = l.entrance["pos"]
		ok_doors = ok_doors and not _aabb_hits(s, ep, 1.0)
		var wall_hit := _aabb_hits(s, Vector2(ep.x + 2.0, ep.y - 0.15), 1.0)
		ok_walls = ok_walls and wall_hit
		s.update(1000.0, ep + Vector2(0, -2.0), Vector2(0.7, 0.7))
		var vis := 0
		for r in s.rooms:
			if (r["node"] as Node3D).visible:
				vis += 1
		ok_rooms = ok_rooms and vis >= 1 and vis <= 2 and s.current == int(l.entrance["room"])
		s.free()
	_check(ok_col, "builder creates colliders for walls, floor and furniture")
	_check(ok_rooms, "builder makes one node per room and only the current room (plus doorway peek) is visible")
	_check(ok_doors, "no wall collider blocks a doorway or the entrance")
	_check(ok_walls, "outer wall next to the entrance is solid")
	var l2 := InteriorLayout.generate(31337, "house")
	var s2 := InteriorBuilder.build(l2)
	root.add_child(s2)
	var cur := s2.room_at((l2.rooms[0]["rect"] as Rect2).get_center())
	s2.update(1000.0, (l2.rooms[0]["rect"] as Rect2).get_center(), Vector2(0.0, 1.0))
	var south_low := false
	var north_full := false
	for w: Dictionary in s2.rooms[cur]["walls"]:
		var n: Vector2 = w["normal"]
		if n == Vector2(0, 1) and not w["lintel"] and (w["node"] as Node3D).scale.y < 0.2:
			south_low = true
		if n == Vector2(0, -1) and not w["lintel"] and is_equal_approx((w["node"] as Node3D).scale.y, 1.0):
			north_full = true
	_check(south_low and north_full, "camera-side walls are cut down, far walls stay full")
	s2.update(1000.0, (l2.rooms[0]["rect"] as Rect2).get_center(), Vector2(0.0, -1.0))
	var north_low := false
	for w: Dictionary in s2.rooms[cur]["walls"]:
		if (w["normal"] as Vector2) == Vector2(0, -1) and not w["lintel"] and (w["node"] as Node3D).scale.y < 0.2:
			north_low = true
	_check(north_low, "cut-away follows the camera direction")
	s2.free()


func _square(c: Vector2, half: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(-half, -half), c + Vector2(half, -half), c + Vector2(half, half), c + Vector2(-half, half)])


func _test_doors() -> void:
	var ring := _square(Vector2(100, 100), 6.0)
	var far := func(p: Vector2) -> float: return absf(p.x - 130.0)
	var rec := {"ring": ring, "hs": 5, "k": "house", "door": Vector2.INF}
	var d1 := InteriorManager.door_for(rec, far)
	var d2 := InteriorManager.door_for(rec, far)
	_check(not d1.is_empty() and d1["pos"] == d2["pos"] and d1["out"] == d2["out"], "generated door is deterministic")
	_check((d1["out"] as Vector2).x > 0.9, "generated door faces the nearest road (%s)" % str(d1["out"]))
	_check(absf((d1["pos"] as Vector2).x - 106.0) < 0.01, "generated door lies on the footprint edge")
	var given := {"ring": ring, "hs": 6, "k": "house", "door": Vector2(100, 94)}
	var dg := InteriorManager.door_for(given, far)
	_check(dg["pos"] == Vector2(100, 94) and (dg["out"] as Vector2).y < -0.9, "recorded door is kept and faces out")
	var tiny := {"ring": _square(Vector2(0, 0), 1.5), "hs": 7, "k": "house", "door": Vector2.INF}
	var mgr := InteriorManager.new()
	_check(not mgr.enterable(tiny) and mgr.enterable(rec), "tiny buildings are not enterable")
	mgr.free()


func _find_record(streamer: WorldStreamer, p: Vector2, want_door: bool) -> Dictionary:
	for rec: Dictionary in streamer.buildings_near(p, 220.0):
		var has: bool = (rec["door"] as Vector2) != Vector2.INF
		if has == want_door and InteriorManager.polygon_area(rec["ring"]) > 60.0 and rec["k"] in ["house", "shop", "blok", "hall"]:
			return rec
	return {}


func _test_round_trip() -> void:
	Settings.iso_view = false
	Settings.iso_auto_rotate = false
	Settings.sight = true
	var packed := load("res://scenes/testmap.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	var cam: TopDownCamera = main.get("cam")
	var mgr: InteriorManager = main.get("interiors")
	var sight: SightSystem = main.get("sight")
	for i in BOOT_FRAMES:
		await physics_frame
	var waited := 0
	while waited < MAX_WAIT_FRAMES and not streamer.ready_at(Vector2(player.global_position.x, player.global_position.z)):
		await physics_frame
		waited += 1
	_check(mgr != null and main.get("player").interact.interiors == mgr, "main wires the interior manager")
	await _frames(30)
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var rec := _find_record(streamer, pp, true)
	_check(not rec.is_empty(), "test map building with a door record found")
	if rec.is_empty():
		main.queue_free()
		return
	var door := InteriorManager.door_for(rec, Callable())
	var out_pos: Vector2 = (door["pos"] as Vector2) + (door["out"] as Vector2) * 1.2
	player.place_at(Terrain.at2(out_pos))
	streamer.update_focus(player.global_position)
	await _frames(40)
	await _wait_s(0.5)
	mgr._scan()
	_check(mgr.prompt_text.begins_with("[F] Enter "), "prompt near a door: '%s'" % mgr.prompt_text)
	var iso_before := cam.is_iso()
	var sight_before := Settings.sight
	var rain_visible := (main.get("atmosphere") as Atmosphere).sun.visible
	var ground_y := player.global_position.y
	_check(mgr.use(), "interact key handler accepts the entrance")
	await _wait_s(0.2)
	_check(mgr.busy() and not mgr.inside, "fade to black is in progress before the switch")
	await _wait_s(1.0)
	_check(mgr.inside and InteriorState.active, "inside after the fade")
	_check(player.global_position.y < ground_y - 900.0, "player is far below the street (%.1f)" % player.global_position.y)
	_check(cam.is_iso() and cam.interior, "camera forced to isometric")
	_check(not streamer.visible, "outside world hidden")
	_check(sight.suspended, "sight system suspended")
	_check(not (main.get("atmosphere") as Atmosphere).sun.visible and rain_visible, "sun off inside")
	_check(cam.environment != null, "interior environment overrides the sky")
	_check((cam.egg_values[0] as Vector4).w == 0.0, "egg see-through off inside")
	var local := mgr.scene.to_local_xz(player.global_position)
	var vis_rooms := 0
	for r in mgr.scene.rooms:
		if (r["node"] as Node3D).visible:
			vis_rooms += 1
	_check(vis_rooms >= 1 and vis_rooms <= 2, "only the current room is visible (%d)" % vis_rooms)
	_check(mgr.scene.layout.rooms[mgr.scene.room_at(local)]["rect"].has_point(local), "player stands inside a room")
	_check(absf(player.global_position.y - InteriorState.floor_y) < 0.05, "player keeps the interior floor height")
	var moved := player.global_position
	Input.action_press("move_up")
	await _wait_s(0.8)
	Input.action_release("move_up")
	_check(Vector2(player.global_position.x - moved.x, player.global_position.z - moved.z).length() > 0.5, "player can walk inside")
	_check(absf(player.global_position.y - InteriorState.floor_y) < 0.05, "player still on the interior floor after walking")
	main.call("_quick_save")
	var data := SaveGame.read(1)
	var spos: Array = (data.get("player", {}) as Dictionary).get("pos", [0, 0])
	var sp := Vector2(float(spos[0]), float(spos[1]))
	_check(sp.distance_to(mgr.exit_xz()) < 0.5, "save while inside stores the spot outside the door")
	var ds := mgr.debug()
	_check(bool(ds.get("inside", false)) and ds.has("layout") and ds.has("current_room"), "interior debug state is reported")
	var ex: Vector2 = mgr.layout.entrance["pos"]
	player.place_at(mgr.scene.world_at(ex + Vector2(InteriorLayout.DOOR_W * 0.5 + 1.2, -1.0), 0.0))
	await _frames(3)
	var contained := true
	for act in ["move_down", "move_right", "move_up", "move_left"]:
		Input.action_press(act)
		await _wait_s(1.3)
		Input.action_release(act)
		var pushed := mgr.scene.to_local_xz(player.global_position)
		contained = contained and mgr.layout.bounds.grow(-InteriorLayout.WALL_T * 0.5).has_point(pushed) and mgr.scene.room_at(pushed) >= 0
		if pushed.y > ex.y - InteriorLayout.WALL_T + 0.02 and absf(pushed.x - ex.x) > InteriorLayout.DOOR_W * 0.5:
			contained = false
	_check(contained, "walls keep the player inside the building")
	player.place_at(mgr.scene.world_at(ex + Vector2(0, -1.2), 0.0))
	await _frames(5)
	player.global_position = mgr.scene.world_at(ex + Vector2(0, 0.0), 0.0)
	await _wait_s(1.2)
	_check(not mgr.inside and not InteriorState.active, "walking into the entrance leaves the building")
	var after := Vector2(player.global_position.x, player.global_position.z)
	_check(after.distance_to(mgr.exit_xz()) < 0.6, "player placed outside the door")
	var to_door := (door["pos"] as Vector2) - after
	_check(to_door.normalized().dot(door["out"]) < -0.9, "player is on the street side of the door")
	_check(absf(player.global_position.y - Terrain.at2(after).y) < 1.5, "player back at street height")
	_check(cam.is_iso() == iso_before and not cam.interior and cam.environment == null, "camera mode restored")
	_check(streamer.visible, "outside world visible again")
	_check(not sight.suspended and Settings.sight == sight_before, "sight state restored")
	_check((main.get("atmosphere") as Atmosphere).sun.visible, "sun back on")
	_check(mgr.scene == null and mgr.get_parent().get_node_or_null("Interior") == null, "interior scene freed")
	await _wait_s(0.8)
	var rec2 := _find_record(streamer, Vector2(player.global_position.x, player.global_position.z), false)
	if not rec2.is_empty():
		var door2 := InteriorManager.door_for(rec2, Callable())
		player.place_at(Terrain.at2((door2["pos"] as Vector2) + (door2["out"] as Vector2) * 1.2))
		streamer.update_focus(player.global_position)
		await _wait_s(0.6)
		_check(mgr.enter(rec2, {}, true), "building without a door record can be entered")
		_check(mgr.inside, "inside the doorless building")
		mgr.exit(true)
		_check(not mgr.inside, "left the doorless building")
	else:
		_check(true, "no doorless building near, skipped")
	main.queue_free()
	await _frames(3)
