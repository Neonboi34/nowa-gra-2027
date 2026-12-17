extends SceneTree

const REGION := "res://data/worlds/test/testbed/"
const PAVED := ["parking_concrete", "parking_asphalt", "plaza"]

var failures := 0


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run()


func _load(x: int, z: int) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_bytes(
		REGION + "chunks/c_%d_%d.json.gz" % [x, z]).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())


func _inside(p: Vector2, flat: Array) -> bool:
	for i in range(0, flat.size(), 6):
		var a := Vector2(flat[i], flat[i + 1])
		var b := Vector2(flat[i + 2], flat[i + 3])
		var c := Vector2(flat[i + 4], flat[i + 5])
		var d0 := (b - a).cross(p - a)
		var d1 := (c - b).cross(p - b)
		var d2 := (a - c).cross(p - c)
		if (d0 >= 0.0 and d1 >= 0.0 and d2 >= 0.0) or (d0 <= 0.0 and d1 <= 0.0 and d2 <= 0.0):
			return true
	return false


func _instances(built: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var green: Dictionary = built.get("greenery", {})
	for tile: Dictionary in green.get("tiles", []):
		var buf: PackedFloat32Array = tile["buf"]
		for o in range(0, buf.size(), GreeneryBuilder.FLOATS):
			out.append(Vector2(buf[o + 3], buf[o + 11]))
	return out


func _run() -> void:
	var kinds := {}
	var seeds := {}
	var total := 0
	var drive_kinds := {}
	var garden_kinds := {}
	var bad_rows := 0
	for x in 6:
		for z in 6:
			var data := _load(x, z)
			for row: Array in data.get("paths", []):
				total += 1
				if row.size() < 7 or not row[3] is Array or (row[3] as Array).size() < 4:
					bad_rows += 1
					continue
				var kind := int(row[0])
				kinds[kind] = true
				seeds[int(row[1])] = true
				if kind <= PathBuilder.D_TRYLINKA:
					drive_kinds[kind] = true
				elif kind <= PathBuilder.G_BRICK:
					garden_kinds[kind] = true
	_check(total > 40 and bad_rows == 0, "test world emits %d path records with kind, seed, width and points" % total)
	_check(seeds.size() > total / 2, "records carry varied seeds (%d distinct)" % seeds.size())
	_check(drive_kinds.size() >= 6, "%d driveway kinds among test world records" % drive_kinds.size())
	_check(garden_kinds.size() >= 4, "%d garden path kinds among test world records" % garden_kinds.size())
	_check(kinds.size() >= 17, "%d path kinds in total" % kinds.size())

	var leaks := 0
	var checked := 0
	for cell: Vector2i in [Vector2i(4, 1), Vector2i(3, 1), Vector2i(2, 3), Vector2i(0, 0), Vector2i(1, 2)]:
		var data := _load(cell.x, cell.y)
		var built := ChunkBuilder.build(data, false)
		var polys: Array = []
		var layers: Dictionary = data["layers"]
		for name: String in PAVED:
			polys.append_array(layers.get(name, []))
		var ribbons := PathBuilder.build(PathBuilder.parse(data.get("paths", [])), data["origin"], {})
		if ribbons.has("block"):
			polys.append_array(Array(ribbons["block"]))
		if not data.get("sites", []).is_empty():
			var site := SiteChunk.build(data, data["origin"])
			polys.append_array(Array(site.get("pads", PackedFloat32Array())))
		for p in _instances(built):
			checked += 1
			if _inside(p, polys):
				leaks += 1
	_check(checked > 100 and leaks == 0, "no plant instances inside paved layers, path ribbons or site pads (%d leaks of %d)" % [leaks, checked])

	var old := _load(1, 1)
	old.erase("paths")
	var built_old := ChunkBuilder.build(old, false)
	_check(built_old.has("ground") and not built_old.has("paths"), "chunk data without path records still builds")
	var legacy := _load(4, 1)
	var with_paths := ChunkBuilder.build(legacy, false)
	_check(with_paths.has("paths"), "chunk with path records adds a path mesh")
	var arrays: Array = with_paths["paths"]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	_check(verts.size() > 0 and verts.size() % PathBuilder.COLS == 0, "path mesh has whole cross-sections (%d vertices)" % verts.size())

	var rec_a := PathBuilder.record(PathBuilder.D_KOSTKA, 3, 3.0, PackedVector2Array([Vector2(0, 0), Vector2(0, 12)]), 5.2, 3.0, 2)
	var built_a := PathBuilder.build([rec_a], [0.0, 0.0], {})
	var uv2: PackedVector2Array = (built_a["arrays"] as Array)[Mesh.ARRAY_TEX_UV2]
	_check(uv2[0].x > uv2[uv2.size() / 2].x + 0.4, "driveway flares wider at the street end (%.2f vs %.2f half width)" % [uv2[0].x, uv2[uv2.size() / 2].x])
	var built_b := PathBuilder.build([rec_a], [0.0, 0.0], {})
	_check((built_a["arrays"] as Array)[Mesh.ARRAY_VERTEX] == (built_b["arrays"] as Array)[Mesh.ARRAY_VERTEX], "path geometry is deterministic")

	var doors: Array = [[Vector2(10.0, 10.0), Vector2(0.0, 1.0)], [Vector2(40.0, 10.0), Vector2(0.0, 1.0)]]
	var runtime := PathBuilder.door_records(doors, [], [] as Array[Dictionary])
	_check(runtime.size() == 2 and PathBuilder.GARDEN_KINDS.has(runtime[0]["k"]), "runtime door paths use garden kinds")
	var covered := PathBuilder.door_records(doors, [], runtime)
	_check(covered.is_empty(), "runtime door paths skip doors already joined by a path record")

	var strip := _load(4, 1)
	var full := _load(4, 1)
	strip.erase("paths")
	var t0 := Time.get_ticks_usec()
	for i in 3:
		ChunkBuilder.build(strip, false)
	var base_us := (Time.get_ticks_usec() - t0) / 3
	t0 = Time.get_ticks_usec()
	for i in 3:
		ChunkBuilder.build(full, false)
	var path_us := (Time.get_ticks_usec() - t0) / 3
	var recs := PathBuilder.parse(full.get("paths", []))
	t0 = Time.get_ticks_usec()
	for i in 3:
		PathBuilder.build(recs, full["origin"], {})
	var mesh_us := (Time.get_ticks_usec() - t0) / 3
	print("INFO PathBuilder.build %.1f ms" % [mesh_us / 1000.0])
	print("INFO chunk 4_1 build %.1f ms without paths, %.1f ms with paths (%d records)" % [base_us / 1000.0, path_us / 1000.0, (full.get("paths", []) as Array).size()])
	quit(0 if failures == 0 else 1)
