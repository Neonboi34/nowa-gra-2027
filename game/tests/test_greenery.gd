extends SceneTree

const DIR := "res://data/worlds/normal/podlasie_south"
const BLOCK_LAYERS := ["road", "sidewalk", "rail", "water", "plaza", "gravel"]
const CELL := 8.0

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _load_chunk(c: Array) -> Variant:
	var path := DIR.path_join("chunks/c_%d_%d.json.gz" % [int(c[0]), int(c[1])])
	if FileAccess.file_exists(path):
		var txt := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
		return JSON.parse_string(txt)
	return JSON.parse_string(FileAccess.get_file_as_string(path.trim_suffix(".gz")))


func _splat(data: Dictionary) -> Image:
	var img := Image.new()
	if img.load_png_from_buffer(Marshalls.base64_to_raw(data["splat"])) != OK:
		return null
	return img


func _fractions(img: Image) -> Vector3:
	var sd := img.get_data()
	var stride := 4 if img.get_format() == Image.FORMAT_RGBA8 else 3
	var n := img.get_width() * img.get_height()
	var r := 0
	var g := 0
	var b := 0
	for i in range(0, n, 7):
		var o := i * stride
		if sd[o + 2] > 128:
			b += 1
		elif sd[o + 1] > 128:
			g += 1
		elif sd[o] > 128:
			r += 1
	var m := float(n / 7)
	return Vector3(r / m, g / m, b / m)


func _water_tris(data: Dictionary) -> int:
	var layers: Dictionary = data.get("layers", {})
	return (layers.get("water", []) as Array).size() / 6


func _pick(region: Dictionary) -> Array:
	var list: Array = region["chunks"]
	var cands: Array = []
	for i in range(0, list.size(), 5):
		var data = _load_chunk(list[i])
		if not data is Dictionary or not data.has("splat"):
			continue
		var img := _splat(data)
		if img == null:
			continue
		var f := _fractions(img)
		cands.append({"c": list[i], "f": f, "w": _water_tris(data), "o": 1.0 - f.x - f.y - f.z})
	var picked: Array = []
	var used := {}
	for spec in [["o", 5], ["y", 4], ["z", 5], ["w", 3], ["x", 3]]:
		var key: String = spec[0]
		var sorted := cands.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _score(a, key) > _score(b, key))
		var got := 0
		for e: Dictionary in sorted:
			var ck := str(e["c"])
			if used.has(ck):
				continue
			used[ck] = true
			picked.append({"c": e["c"], "tag": key})
			got += 1
			if got >= int(spec[1]):
				break
	return picked


func _score(e: Dictionary, key: String) -> float:
	match key:
		"o":
			return e["o"]
		"x":
			return (e["f"] as Vector3).x
		"y":
			return (e["f"] as Vector3).y
		"z":
			return (e["f"] as Vector3).z
	return float(e["w"])


func _tri_set(data: Dictionary) -> Dictionary:
	var grid := {}
	var layers: Dictionary = data.get("layers", {})
	var lists: Array = []
	for name: String in BLOCK_LAYERS:
		lists.append(layers.get(name, []))
	for b: Dictionary in data.get("buildings", []):
		if b.has("t"):
			lists.append(b["t"])
	for flat: Array in lists:
		for i in range(0, flat.size() - 5, 6):
			var tri := PackedFloat32Array([flat[i], flat[i + 1], flat[i + 2], flat[i + 3], flat[i + 4], flat[i + 5]])
			var x0 := minf(tri[0], minf(tri[2], tri[4]))
			var x1 := maxf(tri[0], maxf(tri[2], tri[4]))
			var z0 := minf(tri[1], minf(tri[3], tri[5]))
			var z1 := maxf(tri[1], maxf(tri[3], tri[5]))
			for gx in range(int(floorf(x0 / CELL)), int(floorf(x1 / CELL)) + 1):
				for gz in range(int(floorf(z0 / CELL)), int(floorf(z1 / CELL)) + 1):
					var k := Vector2i(gx, gz)
					if not grid.has(k):
						grid[k] = []
					grid[k].append(tri)
	return grid


func _inside(tri: PackedFloat32Array, x: float, z: float) -> bool:
	var area := (tri[2] - tri[0]) * (tri[5] - tri[1]) - (tri[4] - tri[0]) * (tri[3] - tri[1])
	if absf(area) < 1.0e-6:
		return false
	var d1 := (x - tri[2]) * (tri[1] - tri[3]) - (tri[0] - tri[2]) * (z - tri[3])
	var d2 := (x - tri[4]) * (tri[3] - tri[5]) - (tri[2] - tri[4]) * (z - tri[5])
	var d3 := (x - tri[0]) * (tri[5] - tri[1]) - (tri[4] - tri[0]) * (z - tri[1])
	var neg := d1 < 0.0 or d2 < 0.0 or d3 < 0.0
	var pos := d1 > 0.0 or d2 > 0.0 or d3 > 0.0
	return not (neg and pos)


func _prop_hits(data: Dictionary, g: Dictionary) -> int:
	var blocks: Array = []
	for pr in data.get("props", []):
		var pk := int(pr[3])
		var r := 0.0
		if pk == 27:
			r = clampf((float(pr[4]) if pr.size() > 4 else 2.0) / 2.0, 0.3, 6.0) * 2.3 + 0.6
		elif GreeneryBuilder.BLOCK_PROPS.has(pk):
			r = float(GreeneryBuilder.BLOCK_PROPS[pk])
		if r > 0.0:
			blocks.append(Vector3(float(pr[0]), float(pr[1]), r))
	var bad := 0
	for tile: Dictionary in g["tiles"]:
		var buf: PackedFloat32Array = tile["buf"]
		for i in range(0, buf.size(), 20):
			for b: Vector3 in blocks:
				if absf(buf[i + 3] - b.x) < b.z and absf(buf[i + 11] - b.y) < b.z and Vector2(buf[i + 3] - b.x, buf[i + 11] - b.y).length() < b.z:
					bad += 1
					break
	return bad


func _violations(data: Dictionary, g: Dictionary) -> int:
	var grid := _tri_set(data)
	var bad := 0
	for tile: Dictionary in g["tiles"]:
		var buf: PackedFloat32Array = tile["buf"]
		for i in range(0, buf.size(), 20):
			var x := buf[i + 3]
			var z := buf[i + 11]
			var k := Vector2i(int(floorf(x / CELL)), int(floorf(z / CELL)))
			if not grid.has(k):
				continue
			for tri: PackedFloat32Array in grid[k]:
				if _inside(tri, x, z):
					bad += 1
					break
	return bad


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var region = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("region.json")))
	if not region is Dictionary:
		print("FAIL region.json")
		quit(1)
		return
	var picks := _pick(region)
	_check(picks.size() >= 12, "picked %d chunks" % picks.size())
	var sum_ms := 0.0
	var max_ms := 0.0
	var sum_n := 0
	var max_n := 0
	var worst_tag := ""
	var open_ms := 0.0
	var open_cnt := 0
	var bad_variant := 0
	var max_mm := 0
	var var_hist := {}
	for t in GreenMeshes.COUNT:
		var hh := PackedInt32Array()
		hh.resize(GreenMeshes.VARIANTS[t])
		var_hist[t] = hh
	for p: Dictionary in picks:
		var c: Array = p["c"]
		var data: Dictionary = _load_chunk(c)
		var img := _splat(data)
		var origin: Array = data["origin"]
		var g := GreeneryBuilder.build(data, img, origin)
		var ms := float(g["us"]) / 1000.0
		var cnt: PackedInt32Array = g["counts"]
		var bad := _violations(data, g)
		var pbad := _prop_hits(data, g)
		_check(pbad == 0, "chunk %d,%d has no instance inside blocking props (%d)" % [int(c[0]), int(c[1]), pbad])
		var f := _fractions(img)
		var parts := PackedStringArray()
		for t in GreenMeshes.COUNT:
			parts.append("%s %d" % [GreenMeshes.NAMES[t], cnt[t]])
		var per_tile := {}
		for tile: Dictionary in g["tiles"]:
			var tk := Vector2i(int(tile["tx"]), int(tile["tz"]))
			per_tile[tk] = int(per_tile.get(tk, 0)) + 1
			var tb: PackedFloat32Array = tile["buf"]
			var ty := int(tile["type"])
			for i in range(16, tb.size(), 20):
				var vi := int(tb[i])
				var nvv: int = GreenMeshes.VARIANTS[ty]
				if vi < 0 or vi >= nvv:
					bad_variant += 1
				else:
					var hv: PackedInt32Array = var_hist[ty]
					hv[vi] += 1
		var mmax := 0
		for tk in per_tile:
			mmax = maxi(mmax, int(per_tile[tk]))
		max_mm = maxi(max_mm, mmax)
		print("chunk %d,%d %-2s field %.2f forest %.2f urban %.2f  total %5d  %s  build %.1f ms (mask %.1f)  max MMI/tile %d  excluded hits %d" % [
			int(c[0]), int(c[1]), p["tag"], f.x, f.y, f.z, int(g["total"]), ", ".join(parts), ms, float(g["mask_us"]) / 1000.0, mmax, bad])
		_check(bad == 0, "chunk %d,%d has no instance inside excluded geometry" % [int(c[0]), int(c[1])])
		sum_ms += ms
		sum_n += int(g["total"])
		if ms > max_ms:
			max_ms = ms
			worst_tag = "%d,%d" % [int(c[0]), int(c[1])]
		max_n = maxi(max_n, int(g["total"]))
		if p["tag"] == "o":
			open_ms += ms
			open_cnt += 1
	var n := float(picks.size())
	print("build ms avg %.1f  max %.1f (%s)  instances avg %.0f  max %d" % [sum_ms / n, max_ms, worst_tag, float(sum_n) / n, max_n])
	for t in GreenMeshes.COUNT:
		print("variants %-8s (%d): %s" % [GreenMeshes.NAMES[t], GreenMeshes.VARIANTS[t], str(var_hist[t])])
	print("max MultiMeshes per tile %d" % max_mm)
	_check(bad_variant == 0, "variant ids are valid")
	_check(max_mm <= 16, "at most 16 MultiMeshes per tile")
	if open_cnt > 0:
		print("open-grass chunks build ms avg %.1f" % (open_ms / float(open_cnt)))

	var first: Array = picks[0]["c"]
	var data0: Dictionary = _load_chunk(first)
	var img0 := _splat(data0)
	var a := GreeneryBuilder.build(data0, img0, data0["origin"])
	var b := GreeneryBuilder.build(data0, img0, data0["origin"])
	var same := (a["tiles"] as Array).size() == (b["tiles"] as Array).size() and int(a["total"]) == int(b["total"])
	if same:
		for i in (a["tiles"] as Array).size():
			if a["tiles"][i]["buf"] != b["tiles"][i]["buf"]:
				same = false
				break
	_check(same, "build is deterministic")
	_check(int(a["total"]) > 0, "first open chunk has instances")
	for tile: Dictionary in a["tiles"]:
		var buf: PackedFloat32Array = tile["buf"]
		_check(buf.size() % 20 == 0 and buf.size() > 0, "tile buffer is a whole number of instances")
		break
	for t in GreenMeshes.COUNT:
		var m := GreenMeshes.mesh(t)
		var tris := m.get_faces().size() / 3
		_check(m.get_surface_count() == 1 and tris > 0 and tris <= 800, "green mesh %d builds with %d tris" % [t, tris])
	var sh := load("res://shaders/greenery.gdshader") as Shader
	_check(sh != null and sh.get_shader_uniform_list().size() > 0, "greenery shader parses")

	var saved := GreeneryBuilder.density
	GreeneryBuilder.density = 0.5
	var low := GreeneryBuilder.build(data0, img0, data0["origin"])
	GreeneryBuilder.density = 1.5
	var high := GreeneryBuilder.build(data0, img0, data0["origin"])
	GreeneryBuilder.density = saved
	print("density 0.5 -> %d (%.1f ms), 1.0 -> %d (%.1f ms), 1.5 -> %d (%.1f ms)" % [int(low["total"]), float(low["us"]) / 1000.0, int(a["total"]), float(a["us"]) / 1000.0, int(high["total"]), float(high["us"]) / 1000.0])
	_check(int(low["total"]) < int(a["total"]) and int(a["total"]) < int(high["total"]), "density scale changes instance count")

	var built := ChunkBuilder.build(data0)
	_check(built.has("greenery"), "chunk build carries greenery")
	var grass_props := {"cx": 0, "cz": 0, "origin": [0.0, 0.0], "size": 256.0, "layers": {}, "buildings": [], "props": [[10.0, 10.0, 0.0, 14]], "trees": [], "splat": data0["splat"]}
	var gb := ChunkBuilder.build(grass_props)
	WorldChunk.prepare(gb)
	_check(not (gb["props"] as Dictionary).has(PropMeshes.GRASS), "old grass props are replaced when greenery is on")
	var mm_ok := true
	for tile: Dictionary in gb["greenery"]["tiles"]:
		mm_ok = mm_ok and tile["mm"] is MultiMesh and (tile["mm"] as MultiMesh).instance_count > 0
	_check(mm_ok, "prepare turns tiles into multimeshes")
	var ab := ChunkBuilder.build(data0)
	var tp := Time.get_ticks_usec()
	WorldChunk.prepare(ab)
	var prep_ms := float(Time.get_ticks_usec() - tp) / 1000.0
	var achunk := WorldChunk.new()
	root.add_child(achunk)
	var worst_stage := 0.0
	var green_stage_sum := 0.0
	for st in WorldChunk.STAGES:
		var ts := Time.get_ticks_usec()
		achunk.apply_stage(ab, st)
		var dt := float(Time.get_ticks_usec() - ts) / 1000.0
		if st >= 5:
			green_stage_sum += dt
			worst_stage = maxf(worst_stage, dt)
	print("prepare %.1f ms  greenery apply stages %d  worst stage %.2f ms  total %.2f ms  nodes %d" % [prep_ms, WorldChunk.STAGES - 5, worst_stage, green_stage_sum, achunk.get_child_count()])
	achunk.free()
	var off := GreeneryBuilder.density
	GreeneryBuilder.density = 0.0
	var gb2 := ChunkBuilder.build(grass_props)
	GreeneryBuilder.density = off
	WorldChunk.prepare(gb2)
	_check(not gb2.has("greenery") and (gb2["props"] as Dictionary).has(PropMeshes.GRASS), "density 0 keeps the old grass")
	print("ALL OK" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
