extends SceneTree


func _load_chunk(dir: String, c: Array) -> Variant:
	var path := dir.path_join("chunks/c_%d_%d.json.gz" % [int(c[0]), int(c[1])])
	if FileAccess.file_exists(path):
		var txt := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
		return JSON.parse_string(txt)
	return JSON.parse_string(FileAccess.get_file_as_string(path.trim_suffix(".gz")))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := "res://data/worlds/normal/podlasie_south"
	var region = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("region.json")))
	if not region is Dictionary:
		print("FAIL region.json")
		quit(1)
		return
	var t0 := Time.get_ticks_msec()
	var verts := 0
	var faces := 0
	var trees := 0
	var worst := 0
	for c in region["chunks"]:
		var t1 := Time.get_ticks_msec()
		var data = _load_chunk(dir, c)
		if not data is Dictionary:
			print("FAIL chunk %d,%d" % [int(c[0]), int(c[1])])
			quit(1)
			return
		var built := ChunkBuilder.build(data)
		for g in built["ground"].values():
			verts += (g[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		faces += (built["faces"] as PackedVector3Array).size() / 3
		trees += (built["trees"]["cols"] as PackedVector3Array).size()
		WorldChunk.prepare(built)
		var chunk := WorldChunk.new()
		root.add_child(chunk)
		chunk.apply(built)
		worst = maxi(worst, Time.get_ticks_msec() - t1)
		chunk.free()
	print("chunks %d  ground verts %d  wall tris %d  trees %d  total %d ms  worst chunk %d ms" % [region["chunks"].size(), verts, faces, trees, Time.get_ticks_msec() - t0, worst])
	print("routes %d  stops %d  places %d" % [region["bus_routes"].size(), region["bus_stops"].size(), region["places"].size()])
	WorldChunk.free_shared()
	quit(0)
