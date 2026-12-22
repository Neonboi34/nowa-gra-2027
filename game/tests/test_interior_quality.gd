extends SceneTree

const KINDS := ["house", "farm", "barn", "shop", "kamienica", "blok", "hall", "industrial", "landmark", "res"]
const HASHES := 70
const STEP := 0.2
const LANE := 1.2

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _run() -> void:
	_test_layouts()
	_test_loot()
	_test_builder()
	print("PASS interior quality" if failures == 0 else "FAIL interior quality (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _door_spots(l: InteriorLayout, room: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var c := (l.rooms[room]["rect"] as Rect2).get_center()
	var ends: Array = []
	for d in l.doors:
		if d["a"] == room or d["b"] == room:
			ends.append([d["pos"], d["axis"]])
	if not l.entrance.is_empty() and l.entrance["room"] == room:
		ends.append([l.entrance["pos"], 1])
	for e: Array in ends:
		var p: Vector2 = e[0]
		if int(e[1]) == 0:
			p.x += 1.2 * signf(c.x - p.x)
		else:
			p.y += 1.2 * signf(c.y - p.y)
		out.append(p)
	return out


func _lanes(l: InteriorLayout, room: int) -> bool:
	var area := l.inner_rect(room).grow(-LANE * 0.5 + 0.05)
	var ends := _door_spots(l, room)
	if ends.size() < 2:
		return true
	var blocks: Array[Rect2] = []
	for f in l.furniture:
		if f["room"] == room and not InteriorLayout.FLAT.has(f["type"]):
			blocks.append(l.footprint_of(f["type"], f["yaw"], f["pos"]).grow(LANE * 0.5 - 0.08))
	var cell := func(p: Vector2) -> Vector2i: return Vector2i(roundi((p.x - area.position.x) / STEP), roundi((p.y - area.position.y) / STEP))
	var limit := Vector2i(int(area.size.x / STEP), int(area.size.y / STEP))
	var seen := {}
	var queue: Array[Vector2i] = [(cell.call(ends[0]) as Vector2i).clamp(Vector2i.ZERO, limit)]
	seen[queue[0]] = true
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + o
			if n.x < 0 or n.y < 0 or n.x > limit.x or n.y > limit.y or seen.has(n):
				continue
			var p := area.position + Vector2(n) * STEP
			var free := true
			for b in blocks:
				if b.has_point(p):
					free = false
			if free:
				seen[n] = true
				queue.append(n)
	for e in ends:
		if not seen.has((cell.call(e) as Vector2i).clamp(Vector2i.ZERO, limit)):
			return false
	return true


func _test_layouts() -> void:
	var overlap := 0
	var doors := 0
	var windows := 0
	var lanes := 0
	var styles := {}
	var types := {}
	var rooms := 0
	var windowed := 0
	var stairs_missing := 0
	var usable := {"living": [0, 0], "kitchen": [0, 0], "bedroom": [0, 0], "bath": [0, 0]}
	var need := {"living": "sofa", "kitchen": "table", "bedroom": "bed", "bath": "toilet"}
	var t_max := 0.0
	for kind: String in KINDS:
		for h in HASHES:
			var hs := h * 7919 + 13
			var t0 := Time.get_ticks_usec()
			var l := InteriorLayout.generate(hs, kind, Vector2(14, 12), 0, 9.0)
			t_max = maxf(t_max, float(Time.get_ticks_usec() - t0) / 1000.0)
			if l.floors > 1 and l.stairs_up.is_empty():
				stairs_missing += 1
			for i in l.rooms.size():
				rooms += 1
				styles[l.rooms[i]["style"]] = true
				if not _lanes(l, i):
					lanes += 1
				var rtype: String = l.rooms[i]["type"]
				var mine := {}
				for f in l.furniture:
					if f["room"] == i:
						mine[f["type"]] = true
				if usable.has(rtype):
					usable[rtype][1] += 1
					if mine.has(need[rtype]):
						usable[rtype][0] += 1
			for w in l.windows:
				windowed += 1
				var wr := l.window_rect(w)
				for f in l.furniture:
					if f["room"] == w["room"] and f["type"] != "stairs" and (f["size"] as Vector3).y > InteriorLayout.SILL_H + 0.15 and l.footprint_of(f["type"], f["yaw"], f["pos"]).intersects(wr):
						windows += 1
			for a in l.furniture.size():
				var f: Dictionary = l.furniture[a]
				types[f["type"]] = true
				if InteriorLayout.FLAT.has(f["type"]):
					continue
				var ra := l.footprint_of(f["type"], f["yaw"], f["pos"])
				for z in l.door_zones(f["room"]):
					if z.intersects(ra):
						doors += 1
				for b in range(a + 1, l.furniture.size()):
					var g: Dictionary = l.furniture[b]
					if g["room"] == f["room"] and not InteriorLayout.FLAT.has(g["type"]) and l.footprint_of(g["type"], g["yaw"], g["pos"]).grow(-0.02).intersects(ra):
						overlap += 1
	_check(overlap == 0, "furniture does not overlap (%d over %d rooms)" % [overlap, rooms])
	_check(doors == 0, "furniture never blocks a door (%d)" % doors)
	_check(windows == 0 and windowed > 500, "tall furniture keeps windows clear (%d of %d)" % [windows, windowed])
	_check(lanes == 0, "a 1.2 m lane joins the doors of every room (%d broken)" % lanes)
	_check(stairs_missing == 0, "every multi floor building has stairs (%d missing)" % stairs_missing)
	_check(styles.size() == InteriorStyle.IDS.size(), "all styles appear (%d)" % styles.size())
	_check(types.size() >= 30, "furniture variety (%d types)" % types.size())
	for key: String in usable:
		var u: Array = usable[key]
		_check(float(u[0]) >= float(u[1]) * 0.9, "%s has a %s (%d/%d)" % [key, need[key], u[0], u[1]])
	var same := InteriorLayout.generate(4242, "house", Vector2(14, 12))
	var again := InteriorLayout.generate(4242, "house", Vector2(14, 12))
	var det := same.furniture.size() == again.furniture.size() and same.windows == again.windows
	for i in same.rooms.size():
		det = det and same.rooms[i]["style"] == again.rooms[i]["style"] and same.rooms[i]["wall"] == again.rooms[i]["wall"]
	_check(det, "style and windows are deterministic")
	var flats := {}
	for h in 30:
		for f in 4:
			var l := InteriorLayout.generate(h * 977 + 5, "blok", Vector2(20, 20), f, 14.0)
			for r in l.rooms:
				if r["type"] == "living":
					flats[r["style"]] = true
	_check(flats.size() >= 5, "flats in blocks differ (%d styles)" % flats.size())
	print("INFO slowest layout %.1f ms" % t_max)


func _test_loot() -> void:
	InteriorLoot.reset()
	var first := {}
	var found := 0
	var total := 0
	for i in 400:
		var id := "%d:0:%d" % [i * 31, i % 9]
		first[id] = InteriorLoot.take(id)
		if not first[id].is_empty():
			found += 1
			total += int(first[id]["money"])
	var twice := true
	for id: String in first:
		twice = twice and InteriorLoot.take(id).is_empty() and InteriorLoot.searched(id)
	_check(twice, "a searched container stays empty")
	InteriorLoot.reset()
	var det := true
	for id: String in first:
		det = det and InteriorLoot.take(id) == first[id]
	_check(det, "loot is deterministic per container")
	_check(found > 100 and found < 220 and total / maxi(found, 1) < 60, "loot is modest (%d of 400, average %d)" % [found, total / maxi(found, 1)])
	InteriorLoot.reset()


func _test_builder() -> void:
	var lights_ok := true
	var shadow_ok := true
	var draws_max := 0
	var t_sum := 0.0
	var t_max := 0.0
	var n := 0
	var containers := 0
	for kind: String in KINDS:
		for h in 4:
			var l := InteriorLayout.generate(h * 7919 + 13, kind, Vector2(14, 12), 0, 9.0)
			var t0 := Time.get_ticks_usec()
			var s := InteriorBuilder.build(l)
			var dt := float(Time.get_ticks_usec() - t0) / 1000.0
			t_sum += dt
			t_max = maxf(t_max, dt)
			n += 1
			root.add_child(s)
			containers += s.containers.size()
			var p: Vector2 = (l.entrance["pos"] as Vector2) + Vector2(0, -2.0)
			s.update(1000.0, p, Vector2(0.7, 0.7))
			var shadows := 0
			for i in s.rooms.size():
				var node: Node3D = s.rooms[i]["node"]
				var lights := node.find_children("*", "OmniLight3D", true, false).size()
				lights_ok = lights_ok and lights <= 3
				if (s.rooms[i]["light"] as OmniLight3D).shadow_enabled and node.visible:
					shadows += 1
				var meshes := node.find_children("*", "MeshInstance3D", true, false).size()
				draws_max = maxi(draws_max, meshes)
			shadow_ok = shadow_ok and shadows == 1
			s.free()
	_check(lights_ok, "at most 3 lights per room")
	_check(shadow_ok, "exactly one shadow casting room light")
	_check(draws_max <= 45, "meshes per room bounded (%d)" % draws_max)
	_check(containers > 40, "containers can be opened (%d)" % containers)
	_check(InteriorProps.ITEMS.size() + InteriorProps.WALL_ITEMS.size() >= 45, "prop catalogue (%d)" % (InteriorProps.ITEMS.size() + InteriorProps.WALL_ITEMS.size()))
	var rng := RandomNumberGenerator.new()
	var empty: Array[String] = []
	for id in InteriorProps.ITEMS:
		var m := InteriorMesh.new()
		InteriorProps.place(m, id, Vector3.ZERO, 0.0, rng)
		if m.is_empty():
			empty.append(id)
	for id in InteriorProps.WALL_ITEMS:
		var m := InteriorMesh.new()
		InteriorProps.wall_item(m, id, rng, InteriorStyle.get_style("prl"))
		if m.is_empty():
			empty.append(id)
	_check(empty.is_empty(), "every prop draws something %s" % str(empty))
	var sc := InteriorBuilder.build(InteriorLayout.generate(31337, "house", Vector2(14, 12)))
	root.add_child(sc)
	var key: int = sc.containers.keys()[0]
	sc.open_container(key)
	for i in 30:
		sc.tick_containers(0.05)
	var opened: float = sc.containers[key]["open"]
	for i in 120:
		sc.tick_containers(0.05)
	_check(opened > 0.95 and float(sc.containers[key]["open"]) < 0.02, "containers swing open and close again")
	var d: Dictionary = sc.doors[0]
	d["held"] = true
	var near: Array[Vector2] = [(d["pos"] as Vector2) + Vector2(0.5, 0.5)]
	for i in 40:
		sc.tick_doors(0.05, near, Vector2(0.7, 0.7))
	_check(float(d["open"]) < 0.02, "a door closed by the player stays closed")
	sc.free()
	print("INFO build ms avg %.1f max %.1f" % [t_sum / n, t_max])
