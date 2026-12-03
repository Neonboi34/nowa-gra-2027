extends SceneTree

const REGION := "res://data/worlds/normal/podlasie_south/"
const CHUNKS := ["c_42_-1", "c_60_0", "c_60_2", "c_48_-12", "c_54_-6", "c_56_-5"]


func _init() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "region.json"))
	Terrain.load_region(REGION, info["terrain"])
	var fails := 0
	for name: String in CHUNKS:
		var path := REGION + "chunks/" + name + ".json.gz"
		var raw := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		var data: Dictionary = JSON.parse_string(raw.get_string_from_utf8())
		var t0 := Time.get_ticks_usec()
		var ground := {}
		var layers: Dictionary = data["layers"]
		for layer: String in ChunkBuilder.GROUND_LAYERS:
			if not (layers.get(layer, []) as Array).is_empty():
				ground[layer] = ChunkBuilder._ground_arrays(layers[layer], Mats.LAYER_HEIGHT[layer], Mats.LAYER_UV[layer], data["origin"])
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		var tris := 0
		var area := 0.0
		var bad := 0.0
		for layer: String in ground:
			var v: PackedVector3Array = ground[layer][Mesh.ARRAY_VERTEX]
			tris += v.size() / 3
			for i in range(0, v.size(), 3):
				var a := v[i]
				var b := v[i + 1]
				var c := v[i + 2]
				var s := (b - a).cross(c - a).length() * 0.5
				area += s
				var worst := 0.0
				for k: Vector3 in [Vector3(1, 1, 1) / 3.0, Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2), Vector3(0.2, 0.2, 0.6), Vector3(0.48, 0.48, 0.04), Vector3(0.04, 0.48, 0.48), Vector3(0.48, 0.04, 0.48)]:
					var p := a * k.x + b * k.y + c * k.z
					worst = maxf(worst, Terrain.height(p.x + float(data["origin"][0]), p.z + float(data["origin"][1])) - p.y)
				if worst > 0.0:
					bad += s
		var share := 100.0 * bad / maxf(area, 1.0)
		print("%s tris %d, ground build %.0f ms, pierced %.2f m2 (%.3f %%)" % [name, tris, ms, bad, share])
		if share > 0.2:
			fails += 1
	print("ALL OK" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)
