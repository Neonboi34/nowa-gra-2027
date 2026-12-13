extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := "res://data/worlds/normal/podlasie_south"
	if args.size() > 0:
		dir = args[0]
	var info = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("region.json")))
	if not info is Dictionary:
		print("FAIL region.json")
		quit(1)
		return
	Terrain.load_region(dir, info["terrain"])
	var fails := 0
	var chunks := 0
	var tris := 0
	var wet := 0
	var meshes := 0
	var bad_vertex := 0
	var stones := 0
	for c in info["chunks"]:
		var path := dir.path_join("chunks/c_%d_%d.json.gz" % [int(c[0]), int(c[1])])
		var raw := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		var data = JSON.parse_string(raw.get_string_from_utf8())
		if not data is Dictionary:
			fails += 1
			continue
		chunks += 1
		for p in data.get("wprops", []):
			if int(p[3]) == 3:
				stones += 1
		var out := WaterBuilder.build(data, data["origin"])
		for m: Dictionary in out["meshes"]:
			meshes += 1
			var verts: PackedVector3Array = m["arrays"][Mesh.ARRAY_VERTEX]
			if m["mat"] == "water" or m["mat"] == "water_flat":
				tris += verts.size() / 3
				for v in verts:
					if not is_finite(v.x) or not is_finite(v.y) or not is_finite(v.z):
						bad_vertex += 1
						continue
					var ox: float = data["origin"][0]
					var oz: float = data["origin"][1]
					if v.y < Terrain.height(v.x + ox, v.z + oz) - 4.0:
						wet += 1
	print("chunks %d  water meshes %d  water tris %d  stones %d  vertices far below terrain %d  non-finite %d  failed %d" % [chunks, meshes, tris, stones, wet, bad_vertex, fails])
	quit(1 if (fails > 0 or bad_vertex > 0) else 0)
