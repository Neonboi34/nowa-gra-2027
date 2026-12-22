extends SceneTree

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _check_site_occlusion() -> void:
	var key := Vector2i(-2, -2)
	var origin: Array = [-512.0, -512.0]
	var built := ChunkBuilder.build({
		"cx": key.x, "cz": key.y, "origin": origin,
		"sites": [[40.0, 40.0, 0.0, "school", 0]], "site_scales": [0.64],
	})
	WorldChunk.prepare(built)
	var chunk := WorldChunk.new()
	chunk.key = key
	chunk.position = Vector3(float(origin[0]), 0.0, float(origin[1]))
	root.add_child(chunk)
	chunk.apply(built)
	var point := Vector2(float(origin[0]) + 36.8, float(origin[1]) + 34.88)
	_check(Sight.inside_building(point), "Scaled school is missing from Sight")
	var entry: Dictionary = Sight.chunks.get(key, {})
	_check(entry.has("shadow_mesh"), "Scaled school is missing its shadow mesh")
	chunk.free()
	_check(not Sight.inside_building(point) and not Sight.chunks.has(key),
		"Scaled school is still in Sight after unload")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var testbed := args.is_empty()
	var region := "res://data/worlds/test/testbed" if testbed else args[0]
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(region.path_join("region.json")))
	if not metadata is Dictionary or not Terrain.load_region(region, metadata.get("terrain", {})):
		push_error("Cannot load generated region terrain.")
		quit(1)
		return
	var chunks := 0
	var sites := 0
	var walls := 0
	var solids := 0
	var occluders := 0
	var kinds: Dictionary = {}
	for file: String in DirAccess.get_files_at(region.path_join("chunks")):
		if not file.ends_with(".json.gz"):
			continue
		chunks += 1
		var bytes := FileAccess.get_file_as_bytes(region.path_join("chunks").path_join(file))
		var json: Variant = JSON.parse_string(bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
		if not json is Dictionary:
			_check(false, file + " invalid chunk JSON")
			continue
		var data: Dictionary = json
		var records: Array = data.get("sites", [])
		# The bundled testbed has standalone shops only. Exercise a shopfront
		# in memory there, keeping explicit generated-region audits strict.
		if testbed and walls == 0 and not records.is_empty() and not data.has("site_walls"):
			data["site_walls"] = [[10, 20, 20, 20, 0, 3.2, "pharmacy", 0]]
			print("Added one test shopfront in memory to ", file)
		var fronts: Array = data.get("site_walls", [])
		sites += records.size()
		walls += fronts.size()
		var origin: Array = data["origin"]
		var scales: Array = data.get("site_scales", [])
		_check(scales.is_empty() or scales.size() == records.size(), file + " scale count")
		if not scales.is_empty() and scales.size() != records.size():
			continue
		for i: int in records.size():
			var record: Array = records[i]
			kinds[record[3]] = true
			var sample := SiteChunk.build({"cx": data["cx"], "cz": data["cz"], "sites": [record],
				"site_scales": [] if scales.is_empty() else [scales[i]]}, origin)
			_check(not sample["colliders"].is_empty(), "%s %s has no collider" % [file, record])
		for record: Array in fronts:
			kinds[record[6]] = true
			var sample := SiteChunk.build({"cx": data["cx"], "cz": data["cz"], "site_walls": [record]}, origin)
			_check(not sample["details"].is_empty(), "%s %s has no wall geometry" % [file, record])
		if records.is_empty() and fronts.is_empty():
			continue
		var chunk_data := ChunkBuilder.build(data)
		var built: Dictionary = chunk_data.get("commercial_sites", {})
		_check(not built.is_empty(), file + " missing site build output")
		if built.is_empty():
			continue
		var mesh: ArrayMesh = built["mesh"]
		_check(mesh.get_surface_count() > 0, file + " has no mesh surfaces")
		for key: String in ["walls", "details"]:
			var arrays: Array = built[key]
			if arrays.is_empty():
				continue
			for i: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
				for vertex: Vector3 in arrays[i]:
					_check(vertex.is_finite(), file + " non-finite vertex or normal")
		for solid: Dictionary in built["colliders"]:
			solids += 1
			var transform: Transform3D = solid["transform"]
			_check(transform.is_finite() and transform.basis.get_scale().is_equal_approx(Vector3.ONE),
				file + " invalid collider transform")
			if solid.has("size"):
				var size: Vector3 = solid["size"]
				_check(size.is_finite() and size.x > 0 and size.y > 0 and size.z > 0, file + " invalid box")
			else:
				for point: Vector3 in solid["points"]:
					_check(point.is_finite(), file + " invalid convex point")
		var rings: Array = built["occluders"]
		occluders += rings.size()
		WorldChunk.prepare(chunk_data)
		var chunk := WorldChunk.new()
		chunk.key = Vector2i(int(data["cx"]), int(data["cz"]))
		chunk.position = Vector3(float(origin[0]), 0.0, float(origin[1]))
		root.add_child(chunk)
		chunk.apply(chunk_data)
		var scene := chunk.get_node_or_null("CommercialSites")
		_check(scene != null, file + " missing applied site node")
		if scene != null:
			_check(scene.get_child(0) is MeshInstance3D, file + " missing site mesh")
			if not built["colliders"].is_empty():
				var bodies := scene.find_children("*", "StaticBody3D", false, false)
				_check(bodies.size() == 1 and bodies[0].get_child_count() == built["colliders"].size(),
					file + " missing site collision shapes")
		if not rings.is_empty():
			var expected: Array = Sight.build_index(rings, origin)["rings"]
			var registered: Dictionary = Sight.chunks.get(chunk.key, {})
			_check(registered.has("shadow_mesh"), file + " missing registered shadow mesh")
			var active_rings: Array = registered.get("rings", [])
			for ring: PackedVector2Array in expected:
				_check(active_rings.has(ring), file + " missing registered site occluder")
		var key := chunk.key
		chunk.free()
		_check(not Sight.chunks.has(key), file + " retained Sight registration after unload")
	_check_site_occlusion()
	WorldChunk.free_shared()
	_check(chunks > 0 and sites > 0 and walls > 0 and solids > 0, "Developer region lacks site coverage")
	print("Site kinds: ", kinds.keys())
	print("Site chunks: %d chunks, %d standalone, %d fronts, %d colliders, %d occluders, %d failures" %
		[chunks, sites, walls, solids, occluders, _failures])
	quit(0 if _failures == 0 else 1)
