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
	var frames := int(sec * 60.0)
	while frames > 0 or Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		frames -= 1
		await process_frame


func _run() -> void:
	_test_layouts()
	_test_builder()
	_test_doors()
	_test_population()
	_test_leaves()
	_test_floors()
	var main := await _test_round_trip()
	if main != null:
		await _test_inside_life(main)
		await _test_round3(main)
		main.queue_free()
		await _frames(3)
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
	_check(InteriorLayout.DOOR_W >= 2.2 and InteriorLayout.DOOR_H > 1.75 * CharLook.VIS, "door fits the scaled character")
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


func _test_population() -> void:
	var det := true
	var inside := true
	var count_ok := true
	var closed_ok := true
	var keeper_ok := true
	var day_sum := 0
	var night_sum := 0
	var total := 0
	for hs in 150:
		var h := hs * 7919 + 13
		var l := InteriorLayout.generate(h, "house", Vector2(14, 12))
		var a := InteriorPopulation.plan(l, 14.0)
		var b := InteriorPopulation.plan(l, 14.0)
		det = det and a.size() == b.size()
		for i in a.size():
			det = det and a[i]["pos"] == b[i]["pos"] and a[i]["room"] == b[i]["room"] and a[i]["role"] == b[i]["role"]
		var n := InteriorPopulation.plan(l, 23.5)
		day_sum += a.size()
		night_sum += n.size()
		total += 1
		for info in a + n:
			var p: Vector2 = info["pos"]
			inside = inside and l.room_of(p) == int(info["room"]) and l.inner_rect(info["room"]).grow(0.003).has_point(p)
		count_ok = count_ok and a.size() <= 3 and n.size() <= 3
		var sh := InteriorLayout.generate(h, "shop", Vector2(30, 18))
		closed_ok = closed_ok and InteriorPopulation.plan(sh, 2.0).is_empty() and InteriorPopulation.plan(sh, 22.5).is_empty() and InteriorPopulation.closed(sh, 3.0)
		var op := InteriorPopulation.plan(sh, 12.0)
		var ks := sh.keeper_spot()
		if not ks.is_empty():
			keeper_ok = keeper_ok and not op.is_empty() and op[0]["role"] == "keeper" and sh.room_of(op[0]["pos"]) >= 0
			for f in sh.furniture:
				if f["room"] == ks["room"] and not InteriorLayout.FLAT.has(f["type"]):
					keeper_ok = keeper_ok and not sh.footprint_of(f["type"], f["yaw"], f["pos"]).has_point(ks["pos"])
	_check(det, "resident plan is deterministic")
	_check(inside and count_ok, "residents stand inside their rooms, at most 3")
	_check(night_sum > day_sum, "houses hold more people at night (%d vs %d over %d)" % [night_sum, day_sum, total])
	_check(closed_ok, "closed shop at night has nobody")
	_check(keeper_ok, "open shop has a shopkeeper in a free spot")
	var sh2 := InteriorLayout.generate(5, "shop", Vector2(30, 18))
	_check(not InteriorPopulation.closed(sh2, 12.0) and InteriorPopulation.closed(sh2, 22.0), "shop opening hours 7-21")


func _test_leaves() -> void:
	var l := InteriorLayout.generate(31337, "house", Vector2(14, 12))
	var sc := InteriorBuilder.build(l)
	root.add_child(sc)
	_check(sc.doors.size() == l.doors.size() + 1, "every doorway and the entrance has a leaf (%d)" % sc.doors.size())
	var d: Dictionary = sc.doors[0]
	var near: Array[Vector2] = [(d["pos"] as Vector2) + Vector2(0.4, 0.4)]
	var far: Array[Vector2] = [(d["pos"] as Vector2) + Vector2(40, 40)]
	var closed_rot: float = (d["pivot"] as Node3D).rotation.y
	for i in 40:
		sc.tick_doors(0.05, near, Vector2(0.7, 0.7))
	_check(float(d["open"]) > 0.95 and absf((d["pivot"] as Node3D).rotation.y - closed_rot) > 0.8, "door leaf swings open near an actor")
	var body := d["body"] as StaticBody3D
	_check(absf(body.global_transform.basis.get_euler().y - closed_rot) > 0.5 or absf(body.global_transform.basis.get_euler().y) > 0.5, "leaf collider follows the swing")
	for i in 60:
		sc.tick_doors(0.05, far, Vector2(0.7, 0.7))
	_check(float(d["open"]) < 0.02 and absf((d["pivot"] as Node3D).rotation.y - closed_rot) < 0.05, "door leaf closes behind")
	sc.free()


func _square(c: Vector2, half: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(-half, -half), c + Vector2(half, -half), c + Vector2(half, half), c + Vector2(-half, half)])


func _test_doors() -> void:
	var ring := _square(Vector2(100, 100), 6.0)
	var far := func(p: Vector2) -> float: return absf(p.x - 130.0)
	var rec := {"ring": ring, "hs": 5, "k": "house", "door": Vector2.INF, "enter": true}
	var plain := {"ring": ring, "hs": 5, "k": "house", "door": Vector2.INF, "enter": false}
	var d1 := InteriorManager.door_for(rec, far)
	var d2 := InteriorManager.door_for(rec, far)
	_check(not d1.is_empty() and d1["pos"] == d2["pos"] and d1["out"] == d2["out"], "generated door is deterministic")
	_check((d1["out"] as Vector2).x > 0.9, "generated door faces the nearest road (%s)" % str(d1["out"]))
	_check(absf((d1["pos"] as Vector2).x - 106.0) < 0.01, "generated door lies on the footprint edge")
	var given := {"ring": ring, "hs": 6, "k": "house", "door": Vector2(100, 94)}
	var dg := InteriorManager.door_for(given, far)
	_check(dg["pos"] == Vector2(100, 94) and (dg["out"] as Vector2).y < -0.9, "recorded door is kept and faces out")
	var tiny := {"ring": _square(Vector2(0, 0), 1.5), "hs": 7, "k": "house", "door": Vector2.INF, "enter": true}
	var mgr := InteriorManager.new()
	_check(not mgr.enterable(tiny) and mgr.enterable(rec), "tiny buildings are not enterable")
	_check(not mgr.enterable(plain) and not mgr.enterable({"ring": ring, "hs": 5, "k": "house", "door": Vector2.INF}), "buildings are not enterable unless flagged")
	mgr.free()


func _find_record(streamer: WorldStreamer, p: Vector2, want_door: bool) -> Dictionary:
	for rec: Dictionary in streamer.buildings_near(p, 220.0):
		if want_door:
			if bool(rec["enter"]) and InteriorManager.polygon_area(rec["ring"]) > 60.0:
				return rec
		elif not bool(rec["enter"]) and (rec["door"] as Vector2) == Vector2.INF and InteriorManager.polygon_area(rec["ring"]) > 60.0 and rec["k"] in ["house", "shop", "blok", "hall"]:
			return rec
	return {}


func _test_round_trip() -> Node:
	Settings.cam_mode = Settings.CamMode.TOP
	Settings.iso_auto_rotate = false
	Settings.sight = true
	var packed := load("res://scenes/testmap.tscn") as PackedScene
	var main := packed.instantiate()
	main.set("start_at_track", false)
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
		return null
	var near_all := streamer.buildings_near(pp, 300.0)
	var flagged := 0
	var offered := 0
	for r: Dictionary in near_all:
		if bool(r["enter"]):
			flagged += 1
		if mgr.enterable(r):
			offered += 1
	_check(near_all.size() > 6 and flagged == 1 and offered == 1, "only the flagged building is enterable (%d of %d)" % [flagged, near_all.size()])
	_check(streamer.enterable_near(pp, 300.0).size() == 1, "enterable index holds just the flagged building")
	var door := InteriorManager.door_for(rec, Callable())
	var out_pos: Vector2 = (door["pos"] as Vector2) + (door["out"] as Vector2) * 1.2
	player.place_at(Terrain.at2(out_pos))
	streamer.update_focus(player.global_position)
	await _frames(40)
	await _wait_s(0.5)
	mgr._scan()
	_check(mgr.prompt_text == "[F] Enter", "prompt near a door: '%s'" % mgr.prompt_text)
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
	return main


func _fake_rec(hs: int, at: Vector2) -> Dictionary:
	return {"ring": _square(at, 7.0), "hs": hs, "k": "house", "box": Rect2(at - Vector2(7, 7), Vector2(14, 14)), "door": Vector2.INF}


func _lit_hs() -> int:
	for hs in 400:
		var l := InteriorLayout.generate(hs, "house", Vector2(14, 14))
		var types := {}
		for f in l.furniture:
			types[f["type"]] = true
		var seats := l.seats().filter(func(s: Dictionary) -> bool: return s["type"] == "bed")
		if types.has("bed") and types.has("fridge") and types.has("lamp") and types.has("sofa") and not seats.is_empty() and InteriorPopulation.plan(l, 23.5).size() >= 1:
			return hs
	return -1


func _test_inside_life(main: Node) -> void:
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	var mgr: InteriorManager = main.get("interiors")
	var peds: PedestrianManager = main.get("pedestrians")
	var hs := _lit_hs()
	_check(hs >= 0, "found a house layout with bed, fridge, lamp, sofa")
	if hs < 0:
		return
	var at := Vector2(player.global_position.x, player.global_position.z) + Vector2(30, 0)
	var rec := _fake_rec(hs, at)
	var door := {"pos": at + Vector2(0, 7), "out": Vector2(0, 1)}
	Atmosphere.hour = 23.5
	InteriorState.alarmed.clear()
	_check(mgr.enter(rec, door, true) and mgr.inside, "entered the fake house at night")
	var n_res := mgr.residents.size()
	_check(n_res >= 1 and n_res <= 3, "residents spawned (%d)" % n_res)
	await _wait_s(0.7)
	var l := mgr.layout
	var sc := mgr.scene
	var hide_ok := true
	for r in mgr.residents:
		hide_ok = hide_ok and is_instance_valid(r) and r.body != null and r.is_in_group("pedestrians")
	_check(hide_ok, "residents are pedestrians with bodies")
	var seat := {}
	for sd in l.seats():
		if sd["type"] == "sofa" and not mgr._seat_taken(sd["pos"]):
			seat = sd
	if not seat.is_empty():
		player.place_at(sc.world_at((seat["pos"] as Vector2) + l.front_of(l.furniture[seat["furn"]]) * 1.3, 0.0))
		await _frames(2)
		mgr._scan_inside(sc.to_local_xz(player.global_position))
		_check(mgr._act.get("kind", "") == "sit", "sofa offers sitting")
		mgr._act_t = 0.0
		mgr._cooldown = 0.0
		_check(mgr.use() and player.interact.holding(), "player sits on the sofa")
		player.interact.stand()
		_check(not player.interact.holding(), "player stands up again")
	for r in mgr.residents:
		r.r_seat_pos = Vector2(-99, -99)
	var bed := {}
	for sd in l.seats():
		if sd["type"] == "bed":
			bed = sd
	player.place_at(sc.world_at((bed["pos"] as Vector2) + l.front_of(l.furniture[bed["furn"]]) * 0.9, 0.0))
	await _frames(2)
	mgr._scan_inside(sc.to_local_xz(player.global_position))
	_check(mgr._act.get("kind", "") == "sleep", "bed offers sleep at night")
	mgr._cooldown = 0.0
	mgr.use()
	await _wait_s(2.4)
	_check(Atmosphere.hour > 6.5 and Atmosphere.hour < 8.0 and not mgr.busy(), "sleeping skips to morning (%.2f)" % Atmosphere.hour)
	var fr := {}
	for f in l.furniture:
		if f["type"] == "fridge":
			fr = f
	player.place_at(sc.world_at((fr["pos"] as Vector2) + l.front_of(fr) * 1.4, 0.0))
	await _frames(2)
	mgr._scan_inside(sc.to_local_xz(player.global_position))
	_check(mgr._act.get("kind", "") in ["fridge", "sit", "light", "search"], "something to use near the fridge (%s)" % str(mgr._act.get("kind", "")))
	var lamp := {}
	for f in l.furniture:
		if f["type"] == "lamp":
			lamp = f
	player.place_at(sc.world_at((lamp["pos"] as Vector2) + l.front_of(lamp) * 1.0, 0.0))
	await _frames(2)
	var rm := sc.room_at(sc.to_local_xz(player.global_position))
	mgr._act = {"kind": "light", "room": rm, "label": ""}
	var was: bool = sc.lit[rm]
	mgr._do_act()
	_check(sc.lit[rm] != was, "light switch toggles the room light")
	mgr._act = {"kind": "light", "room": rm, "label": ""}
	mgr._do_act()
	if n_res >= 1:
		var res: InteriorResident = mgr.residents[0]
		var room_mid := (l.rooms[res.r_room]["rect"] as Rect2).get_center()
		player.place_at(sc.world_at(res.r_l + Vector2(2.0 if room_mid.x >= res.r_l.x else -2.0, 0.0), 0.0))
		await _frames(2)
		player.inventory.give(WeaponDefs.LEVER, 12)
		player.inventory.select(WeaponDefs.LEVER)
		player.aiming = true
		for r in mgr.residents:
			r.r_scan = 0.0
			r._scan_threat()
		player.aiming = false
		var reacted := false
		for r in mgr.residents:
			if r.r_mode in [InteriorResident.RMode.FLEE, InteriorResident.RMode.COWER, InteriorResident.RMode.HANDS_UP]:
				reacted = true
		_check(reacted, "residents react when the player aims a gun")
		await _wait_s(1.0)
		res.take_damage(5.0, {"source": player, "kind": "bullet", "from": player.global_position})
		_check(InteriorState.alarmed.has(l.hs), "attack is remembered for this building")
		res.take_damage(500.0, {"source": player, "kind": "bullet", "from": player.global_position, "push": Vector3(1, 0, 0)})
		_check(res.state == Pedestrian.State.DOWN, "resident can be killed")
		await _wait_s(1.0)
		_check(absf(res.global_position.y - InteriorState.floor_y) < 1.0, "ragdoll stays on the interior floor (%.2f)" % (res.global_position.y - InteriorState.floor_y))
	mgr.exit(true)
	await _frames(3)
	Atmosphere.hour = 12.0
	player.inventory.select(WeaponDefs.FISTS)
	mgr.enter(rec, door, true)
	await _frames(3)
	var scared := 0
	for r in mgr.residents:
		if r.r_mode == InteriorResident.RMode.COWER:
			scared += 1
	_check(mgr.residents.is_empty() or scared >= mgr.residents.size() - 1, "residents remember the earlier attack (%d/%d)" % [scared, mgr.residents.size()])
	mgr.exit(true)
	await _frames(3)
	InteriorState.alarmed.clear()
	await _test_ped_doors(main, player, streamer, peds, mgr)


func _test_ped_doors(main: Node, player: Player, streamer: WorldStreamer, peds: PedestrianManager, mgr: InteriorManager) -> void:
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var rec := _find_record(streamer, pp, true)
	if rec.is_empty():
		_check(true, "no building near for pedestrian doors, skipped")
		return
	var d := InteriorManager.door_for(rec, Callable())
	var dpos: Vector2 = d["pos"]
	var out: Vector2 = d["out"]
	await _frames(5)
	var base := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var in0: int = InteriorState.stats["door_in"]
	var out0: int = InteriorState.stats["door_out"]
	player.place_at(Terrain.at2(dpos + out * 6.0))
	await _frames(3)
	var ped := peds.spawn_loose(dpos + out * 3.0, dpos + out * 20.0)
	ped.mode = Pedestrian.Mode.MOVE
	ped.state = Pedestrian.State.WALK
	ped.go_door(dpos)
	for i in 600:
		await physics_frame
		if not is_instance_valid(ped) or ped.is_queued_for_deletion():
			break
	_check(not is_instance_valid(ped) or ped.is_queued_for_deletion(), "street pedestrian walks into the door and disappears")
	_check(int(InteriorState.stats["door_in"]) == in0 + 1, "door entry counted")
	var made := peds._spawn_at_door(dpos, out)
	await _frames(3)
	_check(made or peds.net.nearest(dpos + out * 0.5, 30.0).is_empty() or peds.on_road(dpos + out * 0.5), "pedestrian can come out of a door")
	if made:
		_check(int(InteriorState.stats["door_out"]) >= out0 + 1, "door exit counted")
	peds.door_share = 1.0
	for i in 6:
		peds._door_t = 0.0
		peds._door_step(0.1)
	for p in peds.peds.duplicate():
		if is_instance_valid(p):
			(p as Node).queue_free()
	peds.peds.clear()
	peds._door_exits.clear()
	await _frames(10)
	var after := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	_check(absf(after - base) < 400.0, "door use does not leak nodes (%d -> %d)" % [base, after])


func _test_floors() -> void:
	var det := true
	var stairs_ok := true
	var locked_ok := true
	var arrive_ok := true
	var ent_ok := true
	var multi := 0
	for hs in 60:
		var h := hs * 977 + 5
		var base := InteriorLayout.generate(h, "blok", Vector2(20, 20), 0, 14.0)
		if base.floors < 2:
			continue
		multi += 1
		for f in base.floors:
			var a := InteriorLayout.generate(h, "blok", Vector2(20, 20), f, 14.0)
			var b := InteriorLayout.generate(h, "blok", Vector2(20, 20), f, 14.0)
			det = det and _same_floor(a, b)
			stairs_ok = stairs_ok and (a.stairs_up.is_empty() == (f == a.floors - 1)) and (a.stairs_down.is_empty() == (f == 0))
			ent_ok = ent_ok and (a.entrance.is_empty() == (f > 0))
			var doors := a.locked.size()
			for d in a.doors:
				if d["a"] == 0 and a.rooms[d["b"]]["type"] == "hall":
					doors += 1
			locked_ok = locked_ok and doors >= 2 and doors <= 4
			for st in [a.stairs_up, a.stairs_down]:
				if not st.is_empty():
					var ap: Vector2 = st["arrive"]
					arrive_ok = arrive_ok and a.walkable(ap, 0.3) and not (st["zone"] as Rect2).has_point(ap)
	_check(multi > 40, "blocks with height have several floors (%d)" % multi)
	_check(det, "each floor layout is deterministic")
	_check(stairs_ok, "stairs up on every floor but the top, down on every floor but the ground")
	_check(ent_ok, "only the ground floor has an entrance")
	_check(locked_ok, "2-4 flat doors on every landing")
	_check(arrive_ok, "stair arrival points are walkable and outside the trigger")
	var upper := 0
	var houses := 0
	for hs in 80:
		var g := InteriorLayout.generate(hs * 31 + 7, "house", Vector2(14, 14), 0, 9.0)
		houses += 1
		if g.floors > 1:
			upper += 1
			var u := InteriorLayout.generate(hs * 31 + 7, "house", Vector2(14, 14), 1, 9.0)
			if u.stairs_down.is_empty() or g.stairs_up.is_empty():
				upper = -1000
	_check(upper > houses / 2, "tall houses get an upper floor with stairs (%d/%d)" % [upper, houses])
	var low := InteriorLayout.generate(3, "house", Vector2(14, 14), 0, 5.0)
	_check(low.floors == 1, "low house stays single floor")
	var away_ok := true
	for hs in 80:
		var l := InteriorLayout.generate(hs * 13 + 1, "house", Vector2(14, 14))
		var day := InteriorPopulation.plan(l, 12.0)
		var all := InteriorPopulation.plan(l, 12.0, true)
		var gone := InteriorPopulation.away_now(l, 12.0)
		away_ok = away_ok and day.size() + gone.size() == all.size()
	_check(away_ok, "residents with a routine are away during working hours")


func _same_floor(a: InteriorLayout, b: InteriorLayout) -> bool:
	return _same_nodoor(a, b) and a.locked.size() == b.locked.size()


func _same_nodoor(a: InteriorLayout, b: InteriorLayout) -> bool:
	if a.rooms.size() != b.rooms.size() or a.furniture.size() != b.furniture.size():
		return false
	for i in a.furniture.size():
		if a.furniture[i]["pos"] != b.furniture[i]["pos"] or a.furniture[i]["type"] != b.furniture[i]["type"]:
			return false
	return true


func _test_round3(main: Node) -> void:
	var player: Player = main.get("player")
	var mgr: InteriorManager = main.get("interiors")
	var streamer: WorldStreamer = main.get("streamer")
	var at := Vector2(player.global_position.x, player.global_position.z) + Vector2(60, 0)
	var rec := {"ring": _square(at, 8.0), "hs": 4711, "k": "blok", "h": 14.0, "box": Rect2(at - Vector2(8, 8), Vector2(16, 16)), "door": Vector2.INF}
	var door := {"pos": at + Vector2(0, 8), "out": Vector2(0, 1)}
	Atmosphere.hour = 12.0
	_check(mgr.enter(rec, door, true) and mgr.inside, "entered a tall block")
	var floors := mgr.layout.floors
	_check(floors >= 2, "block has floors (%d)" % floors)
	var y0 := InteriorState.floor_y
	var up: Dictionary = mgr.layout.stairs_up
	player.place_at(mgr.scene.world_at((up["zone"] as Rect2).get_center(), 0.0))
	await _wait_s(0.5)
	_check(mgr.floor_now == 1 and absf(InteriorState.floor_y - y0 - InteriorLayout.STOREY) < 0.01, "walking into the stairs goes up a floor")
	_check(absf(player.global_position.y - InteriorState.floor_y) < 0.1, "player stands on the upper floor")
	var vis := 0
	for sc in mgr.floor_scenes:
		if sc != null and sc.visible:
			vis += 1
	_check(vis == 1 and mgr.scene.visible, "only the current floor is visible")
	var ground := mgr.floor_scenes[0] as InteriorScene
	_check(not ground.visible, "ground floor hidden upstairs")
	await _wait_s(1.2)
	var down: Dictionary = mgr.layout.stairs_down
	player.place_at(mgr.scene.world_at((down["zone"] as Rect2).get_center(), 0.0))
	await _wait_s(0.5)
	_check(mgr.floor_now == 0 and absf(InteriorState.floor_y - y0) < 0.01, "walking into the stairs goes down again")
	await _wait_s(1.2)
	if not mgr.layout.locked.is_empty():
		var lk: Dictionary = mgr.layout.locked[0]
		player.place_at(mgr.scene.world_at((lk["pos"] as Vector2) + Vector2(1.5, 0.0), 0.0))
		await _frames(2)
		mgr._scan_inside(mgr.scene.to_local_xz(player.global_position))
		_check(mgr._act.get("kind", "") == "locked", "flat door is locked")
	mgr.exit(true)
	await _frames(3)
	_check(mgr.floor_scenes.is_empty() and mgr.get_parent().get_node_or_null("Interior") == null, "all floors freed on exit")
	var hs := _lit_hs()
	var hrec := _fake_rec(hs, at + Vector2(0, 30))
	hrec["h"] = 9.0
	Atmosphere.hour = 12.0
	mgr.enter(hrec, {"pos": at + Vector2(0, 37), "out": Vector2(0, 1)}, true)
	await _frames(2)
	if mgr.layout.floors > 1:
		var hup: Dictionary = mgr.layout.stairs_up
		player.place_at(mgr.scene.world_at((hup["zone"] as Rect2).get_center(), 0.0))
		await _wait_s(0.5)
		_check(mgr.floor_now == 1 and mgr.layout.floor_i == 1, "house stairs lead to the upper floor")
	else:
		_check(true, "house has one floor here")
	mgr.exit(true)
	await _frames(3)
	Atmosphere.hour = 12.0
	mgr.enter(_fake_rec(hs, at + Vector2(0, 30)), {"pos": at + Vector2(0, 37), "out": Vector2(0, 1)}, true)
	await _frames(2)
	var sc := mgr.scene
	var tv := -1
	for i in sc.fx.size():
		if sc.fx[i]["type"] == "tv":
			tv = i
	if tv >= 0:
		sc.toggle_fx(tv)
		sc.tick_fx(0.1)
		_check(sc.fx[tv]["on"] and sc.fx[tv]["light"] != null, "TV turns on")
		sc.toggle_fx(tv)
		sc.tick_fx(0.1)
		_check((sc.fx[tv]["light"] as OmniLight3D).light_energy == 0.0, "TV turns off")
	else:
		_check(true, "no TV in this house")
	for i in sc.fx.size():
		if sc.fx[i]["type"] == "radio":
			sc.toggle_fx(i)
			_check((sc.fx[i]["audio"] as AudioStreamPlayer3D).stream != null, "radio has a procedural stream")
			sc.toggle_fx(i)
			break
	mgr.exit(true)
	await _frames(3)
	await _test_routine_and_outside(main, player, streamer, mgr)


func _test_routine_and_outside(main: Node, player: Player, streamer: WorldStreamer, mgr: InteriorManager) -> void:
	var at := Vector2(player.global_position.x, player.global_position.z) + Vector2(80, 0)
	var shs := -1
	for h in 300:
		var l := InteriorLayout.generate(h, "shop", Vector2(30, 18))
		if not l.keeper_spot().is_empty():
			shs = h
			break
	var rec := {"ring": _square(at, 8.0), "hs": shs, "k": "shop", "h": 5.0, "box": Rect2(at - Vector2(15, 9), Vector2(30, 18)), "door": Vector2.INF}
	Atmosphere.hour = 20.9
	mgr.enter(rec, {"pos": at + Vector2(0, 8), "out": Vector2(0, 1)}, true)
	await _frames(3)
	var keeper := false
	for r in mgr.residents:
		if r.r_role == InteriorResident.Role.KEEPER:
			keeper = true
	_check(keeper, "shopkeeper present before closing")
	var out0: int = InteriorState.stats["res_out"]
	Atmosphere.hour = 21.2
	var t0 := Time.get_ticks_msec()
	while int(InteriorState.stats["res_out"]) == out0 and Time.get_ticks_msec() - t0 < 40000:
		Atmosphere.hour = 21.2
		await _frames(10)
	_check(int(InteriorState.stats["res_out"]) > out0, "shopkeeper leaves through the entrance at closing time")
	mgr.exit(true)
	await _frames(3)
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var drec := _find_record(streamer, pp, true)
	if drec.is_empty():
		_check(true, "no building near for outside door leaf, skipped")
		return
	var d := InteriorManager.door_for(drec, Callable())
	Atmosphere.hour = 12.0
	player.place_at(Terrain.at2((d["pos"] as Vector2) + (d["out"] as Vector2) * 6.0))
	streamer.update_focus(player.global_position)
	await _wait_s(1.0)
	var od: OutsideDoors = main.get("outside_doors")
	_check(od != null and od.leaves.size() > 0, "outside door leaves exist near the player (%d)" % od.leaves.size())
	var key := int(drec["hs"])
	if od.leaves.has(key):
		_check(float(od.leaves[key]["open"]) < 0.05, "leaf closed when nobody is near")
		player.place_at(Terrain.at2((d["pos"] as Vector2) + (d["out"] as Vector2) * 1.0))
		await _wait_s(1.0)
		_check(float(od.leaves[key]["open"]) > 0.9, "leaf opens when someone steps up")
