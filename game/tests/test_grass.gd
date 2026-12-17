extends SceneTree

const ORIGIN := [512.0, 256.0]
const SIZE := 256
const ROAD := Rect2(100, 0, 20, 256)
const SIDEWALK := Rect2(120, 0, 4, 256)
const WATER := Rect2(160, 40, 40, 80)
const CROP := Rect2(20, 200, 150, 50)
const MARSH := Rect2(150, 30, 60, 100)
const URBAN := Rect2(0, 0, 60, 120)
const FIELD := Rect2(0, 190, 256, 66)
const FOREST := Rect2(210, 150, 46, 100)

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _tris(r: Rect2) -> Array:
	var a := r.position
	var b := r.end
	return [a.x, a.y, b.x, a.y, b.x, b.y, a.x, a.y, b.x, b.y, a.x, b.y]


func _data() -> Dictionary:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	img.fill(Color.BLACK)
	img.fill_rect(Rect2i(URBAN), Color(0, 0, 1))
	img.fill_rect(Rect2i(FIELD), Color(1, 0, 0))
	img.fill_rect(Rect2i(FOREST), Color(0, 1, 0))
	return {
		"cx": 2, "cz": 1, "size": float(SIZE), "origin": ORIGIN,
		"layers": {"road": _tris(ROAD), "sidewalk": _tris(SIDEWALK), "water": _tris(WATER), "marsh": _tris(MARSH)},
		"crops": [[0, 0.0] + _tris(CROP)],
		"buildings": [], "props": [], "trees": [],
		"splat_image": img,
	}


func _terrain() -> void:
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = 4.0
	Terrain.w = 400
	Terrain.h = 400
	Terrain.data.resize(400 * 400)
	for z in 400:
		for x in 400:
			Terrain.data[z * 400 + x] = 4.0 * sin(float(x) * 0.08) * cos(float(z) * 0.06) + 0.01 * float(x)


func _inside(r: Rect2, x: float, z: float) -> bool:
	return r.has_point(Vector2(x, z))


func _run() -> void:
	_terrain()
	var data := _data()
	var img: Image = data["splat_image"]
	var out := {}
	var t0 := Time.get_ticks_usec()
	GreeneryBuilder.build_into(data, img, ORIGIN, out)
	var pack_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_check(out.has("grass"), "greenery build carries the grass field")
	var field: Dictionary = out["grass"]
	var side := GrassBuilder.cells_per_side(field)
	_check(side == 16, "16 cells per chunk side")

	var bad_blocked := 0
	var bad_y := 0
	var worst_y := 0.0
	var total := 0
	var lawn := 0
	var reeds := 0
	var near_reeds_outside := 0
	for ci in side:
		for cj in side:
			var res := GrassBuilder.generate(field, ci, cj, 3, 2)
			var buf: PackedFloat32Array = res["buf"]
			var count: int = res["count"]
			total += count
			for i in count:
				var o := i * GrassBuilder.FLOATS
				var lx := float(ci) * GrassBuilder.CELL + buf[o + 3]
				var lz := float(cj) * GrassBuilder.CELL + buf[o + 11]
				if _inside(ROAD, lx, lz) or _inside(SIDEWALK, lx, lz) or _inside(WATER, lx, lz) or _inside(CROP, lx, lz):
					bad_blocked += 1
				var want := Terrain.height(float(ORIGIN[0]) + lx, float(ORIGIN[1]) + lz) - 0.03
				var dy := absf(buf[o + 7] - want)
				worst_y = maxf(worst_y, dy)
				if dy > 0.002:
					bad_y += 1
				if buf[o + 19] == GrassBuilder.KIND_LAWN:
					lawn += 1
					if not _inside(URBAN, lx, lz):
						bad_blocked += 1
				if buf[o + 19] == GrassBuilder.KIND_REED:
					reeds += 1
					if not _inside(MARSH.grow(1.5), lx, lz):
						near_reeds_outside += 1
	_check(total > 0, "chunk produces instances (%d)" % total)
	_check(bad_blocked == 0, "no grass on road, sidewalk, water, crops or lawn outside urban (%d bad)" % bad_blocked)
	_check(bad_y == 0, "every instance y equals terrain height (worst %.5f)" % worst_y)
	_check(lawn > 0 and reeds > 0, "lawn (%d) and reed (%d) instances exist" % [lawn, reeds])
	_check(near_reeds_outside == 0, "reeds only in marsh")

	var ci := 5
	var cj := 12
	var t0r := GrassBuilder.generate(field, ci, cj, 3, 0)
	var t1r := GrassBuilder.generate(field, ci, cj, 3, 1)
	var t2r := GrassBuilder.generate(field, ci, cj, 3, 2)
	_check(int(t0r["count"]) < int(t1r["count"]) and int(t1r["count"]) < int(t2r["count"]), "tiers add instances (%d, %d, %d)" % [t0r["count"], t1r["count"], t2r["count"]])
	var p0: PackedFloat32Array = t0r["buf"]
	var p2: PackedFloat32Array = t2r["buf"]
	_check(p0 == p2.slice(0, p0.size()), "low tier is a prefix of the full tier")
	var low := GrassBuilder.generate(field, ci, cj, 1, 2)
	var mid := GrassBuilder.generate(field, ci, cj, 2, 2)
	_check(int(low["count"]) < int(mid["count"]) and int(mid["count"]) < int(t2r["count"]), "quality scales density (%d, %d, %d)" % [low["count"], mid["count"], t2r["count"]])
	_check(int(GrassBuilder.generate(field, ci, cj, 0, 2)["count"]) == 0, "quality off builds nothing")

	var ranks: PackedFloat32Array = t2r["ranks"]
	var last := 1 << 30
	var decreasing := true
	var line := ""
	for d in [0.0, 15.0, 30.0, 45.0, 60.0, 75.0]:
		var n := GrassBuilder.visible_count(ranks, GrassBuilder.thin_at(d, 3))
		line += "%d m: %d  " % [int(d), n]
		if n > last:
			decreasing = false
		last = n
	print(line)
	_check(decreasing and GrassBuilder.visible_count(ranks, GrassBuilder.thin_at(0.0, 3)) > GrassBuilder.visible_count(ranks, GrassBuilder.thin_at(45.0, 3)), "visible count decreases with distance")
	_check(GrassBuilder.visible_count(ranks, GrassBuilder.thin_at(70.0, 3)) == 0, "nothing beyond the radius")
	var wide := GrassBuilder.reach_scale_for(GrassBuilder.ZOOM_TO)
	_check(GrassBuilder.reach_scale_for(0.5) == 1.0 and wide > 1.2, "zoomed out widens the grass reach (%.2f)" % wide)
	_check(GrassBuilder.thin_at(70.0, 3, wide) > 0.0 and GrassBuilder.thin_at(70.0, 3) == 0.0, "wider reach keeps grass beyond the base radius")
	_check(is_equal_approx(GrassBuilder.thin_at(10.0, 3, wide), 1.0), "near density is unchanged by the wider reach")

	await _manager(field)
	_settings()
	var tp := Time.get_ticks_usec()
	GrassBuilder.pack(data, {"mn": SIZE, "blk": field["blk"], "cls": field["cls"], "splat": field["splat"], "sw": SIZE, "sh": SIZE, "stride": 3}, ORIGIN)
	print("BENCH GrassBuilder.pack alone: %.2f ms" % (float(Time.get_ticks_usec() - tp) / 1000.0))
	_bench(field, pack_ms)
	print("grass tests ", "FAILED" if _fails > 0 else "passed")
	quit(1 if _fails > 0 else 0)


func _manager(field: Dictionary) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	Settings.grass_quality = 2
	GrassField.register(Vector2i(2, 1), holder.get_instance_id(), field)
	var grass := GrassField.new()
	root.add_child(grass)
	var focus := Vector3(float(ORIGIN[0]) + 60.0, 0.0, float(ORIGIN[1]) + 60.0)
	for i in 600:
		grass.update(focus, null, 0.05)
		await process_frame
		if i > 20 and grass._jobs.is_empty() and grass.cell_count > 10:
			break
	_check(grass.cell_count > 10, "manager builds cells around the focus (%d)" % grass.cell_count)
	var budget := int(PI * 48.0 * 48.0 * 4.6)
	_check(grass.instance_total > 0 and grass.instance_total < budget, "visible instances bounded (%d < %d)" % [grass.instance_total, budget])
	var far_focus := focus + Vector3(500.0, 0.0, 0.0)
	for i in 30:
		grass.update(far_focus, null, 0.3)
		await process_frame
	_check(grass.cell_count == 0, "cells are released when the focus leaves")
	grass.update(focus, null, 0.05)
	grass.stamp(Vector2(focus.x, focus.z), 1.0, 10.0, 2.0)
	var pushed := grass.trail_value(Vector2(focus.x + 0.5, focus.z), 10.5)
	_check(pushed.x > 0.0, "trail pushes away from the stamp")
	_check(grass.trail_value(Vector2(focus.x + 0.5, focus.z), 13.0) == Vector2.ZERO, "trail expires")
	var q := Settings.grass_quality
	Settings.grass_quality = 0
	grass.update(focus, null, 0.05)
	_check(grass.cell_count == 0, "quality off removes the grass")
	Settings.grass_quality = q
	GrassField.unregister(Vector2i(2, 1), holder.get_instance_id())
	grass.queue_free()
	holder.queue_free()


func _settings() -> void:
	var path := Settings.PATH
	var backup := PackedByteArray()
	if FileAccess.file_exists(path):
		backup = FileAccess.get_file_as_bytes(path)
	var saved := Settings.grass_quality
	Settings.grass_quality = 3
	Settings.save_all()
	Settings.grass_quality = 0
	Settings.load_all()
	_check(Settings.grass_quality == 3, "grass quality persists")
	Settings.grass_quality = saved
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	else:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()


func _bench(field: Dictionary, pack_ms: float) -> void:
	print("BENCH greenery+grass pack for one chunk: %.2f ms" % pack_ms)
	var mem := 0
	var splat: PackedByteArray = field["splat"]
	mem += splat.size() + (field["blk"] as PackedByteArray).size() + (field["cls"] as PackedByteArray).size() + (field["crop"] as PackedByteArray).size()
	print("BENCH per-chunk field memory: %d KB" % (mem / 1024))
	var center := Vector2(128.0, 128.0)
	for q in [1, 2, 3]:
		var cells := 0
		var instances := 0
		var visible := 0
		var us := 0
		var worst := 0
		var reach: float = GrassBuilder.RADIUS[q]
		for ci in 16:
			for cj in 16:
				var rect := Rect2(float(ci) * 16.0, float(cj) * 16.0, 16.0, 16.0)
				var dx := maxf(maxf(rect.position.x - center.x, center.x - rect.end.x), 0.0)
				var dz := maxf(maxf(rect.position.y - center.y, center.y - rect.end.y), 0.0)
				var d := sqrt(dx * dx + dz * dz)
				if d > reach:
					continue
				var tier := GrassBuilder.tier_for(GrassBuilder.thin_at(maxf(d - 10.0, 0.0), q))
				var t := Time.get_ticks_usec()
				var res := GrassBuilder.generate(field, ci, cj, q, tier)
				var e := Time.get_ticks_usec() - t
				us += e
				worst = maxi(worst, e)
				cells += 1
				instances += int(res["count"])
				visible += GrassBuilder.visible_count(res["ranks"], GrassBuilder.thin_at(d, q))
		print("BENCH %s: %d cells, %d built, %d drawn, %.1f ms total, %.2f ms avg, %.2f ms worst, %.2f MB instance data" % [
			Settings.grass_label(q), cells, instances, visible, float(us) / 1000.0, float(us) / 1000.0 / float(maxi(cells, 1)),
			float(worst) / 1000.0, float(instances * GrassBuilder.FLOATS * 4) / 1048576.0])
