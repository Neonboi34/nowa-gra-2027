extends SceneTree


func _init() -> void:
	var dir := "res://data/worlds/normal/podlasie_south"
	var region: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("region.json")))
	var gdir := ProjectSettings.globalize_path(dir)
	Terrain.load_region(gdir, region["terrain"])
	var names: Array = []
	var da := DirAccess.open(dir.path_join("chunks"))
	for f in da.get_files():
		if f.ends_with(".json.gz"):
			names.append(f)
	names.sort()
	var tested := 0
	var t_water := 0
	var t_total := 0
	var shore_verts := 0
	var layer_water := 0
	for f: String in names:
		var raw := FileAccess.open(dir.path_join("chunks").path_join(f), FileAccess.READ)
		var bytes := raw.get_buffer(raw.get_length())
		var data: Dictionary = JSON.parse_string(bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
		var layers: Dictionary = data.get("layers", {})
		var w: Array = layers.get("water", [])
		if w.size() < 60:
			continue
		var t0 := Time.get_ticks_usec()
		var wb := WaterBuilder.build(data, data["origin"])
		t_water += Time.get_ticks_usec() - t0
		for m: Dictionary in wb["meshes"]:
			if m["mat"] == "water_shore":
				shore_verts += (m["arrays"][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		layer_water += w.size() / 6
		var t1 := Time.get_ticks_usec()
		ChunkBuilder.build(data, false)
		t_total += Time.get_ticks_usec() - t1
		tested += 1
		if tested >= 40:
			break
	print("chunks ", tested, " water tris ", layer_water, " shore verts ", shore_verts)
	print("water builder ms/chunk ", t_water / 1000.0 / maxf(tested, 1))
	print("full chunk build ms/chunk ", t_total / 1000.0 / maxf(tested, 1))
	quit()
