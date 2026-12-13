extends SceneTree

var failures := 0
var files: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_expect(file != null, "write " + path)
	if file != null:
		file.store_buffer(bytes)
		files.append(path)


func _json(path: String, value: Dictionary) -> void:
	_write(path, JSON.stringify(value).to_utf8_buffer())


func _piece(dir: String, right: bool) -> void:
	_expect(DirAccess.make_dir_recursive_absolute(dir.path_join("chunks")) == OK, "create piece")
	var nodes := [[256.5, 30], [400, 30]] if right else [[20, 30], [255.5, 30]]
	var chunks := [[0, 0], [1, 0], [0, 1]] if right else [[0, 0], [1, 0]]
	var y := 17.0 if right else 5.0
	var origin := [128, 0] if right else [0, 0]
	_json(dir.path_join("region.json"), {
		"bounds": [0, 0, 512, 512], "chunk_size": 256, "chunks": chunks,
		"spawn": nodes[0], "places": [{"name": "Shared", "pos": [200, 30]}],
		"bus_routes": [{"name": "100", "pts": [[200, 30], [210, 30]]}],
		"terrain": {"file": "height.bin", "origin": origin, "cell": 128, "w": 4, "h": 4,
			"water": {"file": "water_level.bin"}}})
	_json(dir.path_join("roads.json"), {"nodes": nodes,
		"edges": [{"a": 0, "b": 1, "pts": nodes, "w": 5, "cls": "residential"}]})
	var walk := {"nodes": [nodes[0][0], 31, nodes[1][0], 31],
		"edges": [[0, 1, 2, 20, [nodes[0][0], 31, nodes[1][0], 31], 0, 0, 1]]}
	_write(dir.path_join("walks.json.gz"), JSON.stringify(walk).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	var height := PackedFloat32Array()
	var water := PackedFloat32Array()
	for i in 16:
		height.append(y)
		water.append(y + 2.0)
	_write(dir.path_join("height.bin"), height.to_byte_array())
	_write(dir.path_join("water_level.bin"), water.to_byte_array())
	for key: Array in chunks:
		var chunk := MapEdits.empty_chunk(Vector2i(key[0], key[1]))
		chunk["trees"] = [[10, 10, 1, 0]] if right else []
		var path := dir.path_join("chunks/c_%d_%d.json.gz" % key)
		_write(path, JSON.stringify(chunk).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))


func _run() -> void:
	var temp := OS.get_environment("WORLD_PIECES_TEST_DIR")
	if temp.is_empty():
		temp = "user://"
	var dir := temp.path_join("test_world_pieces_%d" % OS.get_process_id())
	var left := dir.path_join("left")
	var right := dir.path_join("right")
	_piece(left, false)
	_piece(right, true)
	var direct := WorldStreamer.new()
	var fallback := WorldStreamer.new()
	_expect(direct.load_region(left), "direct region load")
	_expect(fallback.load_world(dir, left), "fallback without manifest")
	_expect(fallback.region == direct.region and fallback.roads == direct.roads
		and fallback.bounds == direct.bounds and fallback.chunk_path(Vector2i(1, 0)) == direct.chunk_path(Vector2i(1, 0))
		and Terrain.height(300, 30) == 5.0, "fallback matches the legacy loader")
	var manifest := dir.path_join("world.json")
	_json(manifest, {"spawn_region": "left", "pieces": [{"region": "left", "own": [0, 0, 512, 512]}]})
	var single := WorldStreamer.new()
	_expect(single.load_world(dir, left) and single.region == direct.region and single.roads == direct.roads,
		"full-bounds single piece keeps the legacy behavior")
	_json(manifest, {"spawn_region": "left", "pieces": [
		{"region": "left", "own": [0, 0, 256, 512]}, {"region": "right", "own": [100, 0, 512, 512]}]})
	var world := WorldStreamer.new()
	if world.load_world(dir):
		_expect(world.chunk_path(Vector2i(0, 0)).begins_with(left + "/"), "overlapping chunk uses the first owner")
		_expect(world.chunk_path(Vector2i(1, 0)).begins_with(right + "/"), "chunk across the seam uses the right piece")
		_expect(world.chunk_path(Vector2i(0, 1)).begins_with(right + "/"), "earlier owner must list the chunk")
		var edges: Array = world.roads["edges"]
		_expect(edges.size() == 2 and edges[0]["b"] == edges[1]["a"], "road edges share a seam node")
		var walks := PedNetwork.new()
		_expect(walks.load_data(world.world_pieces.merge_walks()) and walks.e_a.size() == 2
			and walks.e_b[0] == walks.e_a[1] and walks.e_road[1] == 1, "walk seam and road references")
		_expect(Terrain.height(255, 30) == 5.0 and Terrain.height(256, 30) == 17.0
			and Terrain.height(600, 30) == 17.0, "height ownership and nearest-piece fallback")
		_expect(Terrain.water_level(300, 30) == 19.0, "right-piece water level")
		_expect(world.region["places"].size() == 1 and world.region["bus_routes"].size() == 1
			and world.region["spawn"] == direct.region["spawn"], "place and route dedupe and spawn metadata")
		world.keep_src = true
		root.add_child(world)
		world.update_focus(Vector3(256, 0, 30))
		var deadline := Time.get_ticks_msec() + 5000
		while (world.pending_count() > 0 or not world.ready_at(Vector2(400, 30))) and Time.get_ticks_msec() < deadline:
			await process_frame
		_expect(world.ready_at(Vector2(400, 30)) and world.chunk_source(Vector2i(1, 0)).get("trees", []).size() == 1,
			"streamer applies the right piece's compressed chunk")
	else:
		_expect(false, "load both pieces")
	for streamer in [direct, fallback, single, world]:
		streamer.free()
	for file in files:
		DirAccess.remove_absolute(file)
	for folder in [left.path_join("chunks"), right.path_join("chunks"), left, right, dir]:
		DirAccess.remove_absolute(folder)
	print("World pieces: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
