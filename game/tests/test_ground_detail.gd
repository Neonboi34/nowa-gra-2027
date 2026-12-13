extends SceneTree

const DIR := "res://data/worlds/test/testbed"

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _chunk(key: Vector2i) -> Dictionary:
	var path := DIR + "/chunks/c_%d_%d.json.gz" % [key.x, key.y]
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	return JSON.parse_string(txt)


func _run() -> void:
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/roads.json"))
	RoadDetail.set_roads(roads)
	var km := 0.0
	for e: Dictionary in roads["edges"]:
		if float(e["w"]) < RoadDetail.MIN_DECAL_W:
			continue
		var pts: Array = e["pts"]
		for j in pts.size() - 1:
			km += Vector2(pts[j][0], pts[j][1]).distance_to(Vector2(pts[j + 1][0], pts[j + 1][1])) / 1000.0
	var counts := [0, 0, 0]
	var on_road := true
	var on_walk := true
	var in_bld := false
	var same := true
	var color_ok := true
	for cx in 6:
		for cz in 6:
			var data := _chunk(Vector2i(cx, cz))
			if data.is_empty():
				continue
			var a := ChunkBuilder.build(data)
			var b := ChunkBuilder.build(data)
			var da: Dictionary = a["road_detail"]
			var db: Dictionary = b["road_detail"]
			same = same and da.keys() == db.keys()
			for k: int in da:
				same = same and da[k] == db[k]
				counts[k] += (da[k] as PackedFloat32Array).size() / 12
			var layers: Dictionary = data["layers"]
			var road := RoadDetail._index(layers.get("road", []))
			var walk := RoadDetail._index(layers.get("sidewalk", []))
			var blds: Array = data.get("buildings", [])
			for k: int in da:
				var buf: PackedFloat32Array = da[k]
				for i in buf.size() / 12:
					var p := Vector2(buf[i * 12 + 3], buf[i * 12 + 11])
					if k == RoadDetail.COVER:
						on_walk = on_walk and RoadDetail.inside(walk, p)
					else:
						on_road = on_road and RoadDetail.inside(road, p)
					in_bld = in_bld or RoadDetail._in_building(blds, p, 0.0)
			var ground: Dictionary = a["ground"]
			for layer: String in RoadDetail.LANE_LAYERS:
				if ground.has(layer):
					var arr: Array = ground[layer]
					var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
					color_ok = color_ok and cols.size() == (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	print("km %.2f manholes %d grates %d covers %d" % [km, counts[0], counts[1], counts[2]])
	_check(same, "decal placement deterministic")
	_check(km > 1.0, "road length measured")
	var per_km: float = float(counts[0]) / maxf(km, 0.001)
	_check(per_km > 8.0 and per_km < 30.0, "manholes per km %.1f" % per_km)
	_check(counts[1] > 0 and float(counts[1]) / km < 80.0, "grates per km %.1f" % (float(counts[1]) / km))
	_check(counts[2] > 0 and float(counts[2]) / km < 40.0, "covers per km %.1f" % (float(counts[2]) / km))
	_check(on_road, "manholes and grates sit on road triangles")
	_check(on_walk, "covers sit on sidewalk triangles")
	_check(not in_bld, "no decal inside a building")
	_check(color_ok, "lane colours match vertex counts")
	var prm := PackedFloat32Array([10.0, 20.0, 1.0, 0.0, 3.5, 0.0])
	var c := RoadDetail.lane_color(prm, 15.0, 22.0)
	var ang := float(int(c.r * 255.0 + 0.5) * 256 + int(c.g * 255.0 + 0.5)) / 65535.0 * PI
	_check(absf(ang) < 0.001 and absf((c.b - 0.5) * 32.0 - 2.0) < 0.2, "lane colour encodes angle and offset")
	_check(c.a > 0.05 and c.a < 0.5, "lane colour code range")
	for k in RoadDetail.KINDS:
		var m := RoadDetail.mesh(k)
		_check(m.get_aabb().size.x > 0.3 and m.get_aabb().size.y < 0.01, "decal mesh %d" % k)
	var host := Node3D.new()
	RoadDetail.apply(host, {RoadDetail.MANHOLE: PackedFloat32Array([1, 0, 0, 5, 0, 1, 0, 2, 0, 0, 1, 7])})
	var mmi := host.get_child(0) as MultiMeshInstance3D
	_check(mmi != null and mmi.multimesh.instance_count == 1, "multimesh created")
	host.free()
	for path in ["res://shaders/surface.gdshader", "res://shaders/ground.gdshader"]:
		var sh := load(path) as Shader
		var mat := ShaderMaterial.new()
		mat.shader = sh
		_check(sh != null and sh.get_shader_uniform_list().size() > 0, "shader loads " + path)
	for layer in ["road", "sidewalk", "curb", "marks", "parking_asphalt"]:
		_check(Mats.ground(layer) is ShaderMaterial, "material " + layer)
	_check(int((Mats.ground("road") as ShaderMaterial).get_shader_parameter("pattern")) == 12, "road uses lane pattern")
	_real_region()
	print("PASS ground detail" if failures == 0 else "FAIL ground detail (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _real_region() -> void:
	var dir := "res://data/worlds/normal/podlasie"
	var path := dir + "/chunks/c_40_-10.json.gz"
	if not FileAccess.file_exists(path):
		return
	RoadDetail.set_roads(JSON.parse_string(FileAccess.get_file_as_string(dir + "/roads.json")))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var t0 := Time.get_ticks_usec()
	var built := ChunkBuilder.build(data)
	print("real chunk build %d ms" % ((Time.get_ticks_usec() - t0) / 1000))
	var dec: Dictionary = built["road_detail"]
	var road := RoadDetail._index(data["layers"]["road"])
	var ok := true
	var total := 0
	for k: int in dec:
		var buf: PackedFloat32Array = dec[k]
		total += buf.size() / 12
		for i in buf.size() / 12:
			if k != RoadDetail.COVER:
				ok = ok and RoadDetail.inside(road, Vector2(buf[i * 12 + 3], buf[i * 12 + 11]))
	_check(ok, "real chunk decals on road (%d decals)" % total)
	var cols: PackedColorArray = built["ground"]["road"][Mesh.ARRAY_COLOR]
	var found := 0
	for c in cols:
		found += int(c.a > 0.05)
	_check(found > cols.size() * 9 / 10, "real chunk road vertices have lane data (%d/%d)" % [found, cols.size()])
