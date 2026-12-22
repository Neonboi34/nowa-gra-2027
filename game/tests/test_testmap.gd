extends SceneTree

const WORLD := "res://data/worlds/test"
const BOOT_FRAMES := 600
const MAX_WAIT_FRAMES := 6000

var failures := 0
var logger: ErrorLogger


class ErrorLogger extends Logger:
	var errors: PackedStringArray = PackedStringArray()
	var warnings := 0
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		mutex.lock()
		if error_type == 1:
			warnings += 1
		else:
			errors.append("%s (%s:%d %s)" % [rationale if not rationale.is_empty() else code, file, line, function])
		mutex.unlock()


func _initialize() -> void:
	logger = ErrorLogger.new()
	OS.add_logger(logger)
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _load_chunk(streamer: WorldStreamer, key: Vector2i) -> Variant:
	var path := streamer.chunk_path(key)
	if not FileAccess.file_exists(path):
		return null
	if path.ends_with(".gz"):
		return JSON.parse_string(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _components(count: int, pairs: Array) -> int:
	var parent := PackedInt32Array()
	parent.resize(count)
	for i in count:
		parent[i] = i
	for p: Array in pairs:
		var a: int = p[0]
		var b: int = p[1]
		while parent[a] != a:
			a = parent[a]
		while parent[b] != b:
			b = parent[b]
		if a != b:
			parent[a] = b
	var roots := {}
	for i in count:
		var r := i
		while parent[r] != r:
			r = parent[r]
		roots[r] = true
	return roots.size()


func _run() -> void:
	_test_data()
	await _test_boot()
	OS.remove_logger(logger)
	print("PASS testmap" if failures == 0 else "FAIL testmap (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _test_data() -> void:
	var streamer := WorldStreamer.new()
	root.add_child(streamer)
	_check(streamer.load_world(WORLD, ""), "test world loads through the streamer")
	_check(streamer.world_pieces == null and streamer.region_dir.ends_with("/testbed"), "single piece goes through load_region")
	var region := streamer.region
	_check(int(region["chunk_size"]) == 256 and (region["chunks"] as Array).size() == 36, "36 chunks of 256 m")
	_check(bool(region.get("sandbox", false)), "region is flagged as sandbox")
	var sp: Array = region["spawn"]
	var spawn := Vector3(sp[0], 0, sp[1])
	_check(Terrain.loaded() and absf(Terrain.height(spawn.x, spawn.z)) < 0.001, "terrain is loaded and flat at spawn")
	_check(absf(Terrain.height(1500.0, 1500.0)) < 0.001, "terrain is flat at the far corner")
	var rd := streamer.nearest_road(spawn, 10.0)
	_check(not rd.is_empty(), "spawn is within 10 m of a road")

	var net := RoadNetwork.new()
	net.setup(streamer.roads)
	var pairs := []
	for e: Dictionary in net.edges:
		pairs.append([int(e["a"]), int(e["b"])])
	_check(net.nodes.size() > 0 and _components(net.nodes.size(), pairs) == 1, "road network is one component (%d nodes)" % net.nodes.size())
	var dead := 0
	for i in net.nodes.size():
		if net.degree[i] < 2:
			dead += 1
	_check(dead == 0, "road network has no dead ends")
	_check(net.signals.size() == 1, "one signalised junction")

	var ped := PedNetwork.new()
	_check(ped.load_dir(streamer.region_dir, streamer.road_edits()), "walk network loads")
	var comps := {}
	for c in ped.comp:
		comps[c] = true
	_check(comps.size() == 1, "walk network is one component (%d nodes)" % ped.nodes.size())
	var town_bounds := Rect2(150.0, 150.0, 500.0, 500.0)
	var town_walks := true
	for line in ped.e_pts:
		for p in line:
			town_walks = town_walks and town_bounds.has_point(p)
	_check(town_walks and not ped.nodes.is_empty(), "walk graph stays inside Testowo")

	var surf := streamer.surface_at(Vector3(220.0, 0.0, 1170.0))
	_check(String(surf["name"]) == "asphalt" and float(surf["grip"]) >= 1.0, "pad surface is asphalt")
	_check(String(streamer.surface_at(Vector3(1100.0, 0.0, 300.0))["name"]) == "grass", "open field surface is grass")
	_check(not streamer.carriageway_at(Vector2(800.0, 1300.0)).is_empty(), "carriageway query finds the middle of the long Speedway segment")
	_check(String(streamer.surface_at(Vector3(800.0, 0.0, 1307.0))["name"]) == "grass", "Speedway has a grass verge")
	_check(String(streamer.surface_at(Vector3(487.0, 0.0, 820.0))["name"]) == "grass", "South Link outside town has a grass verge")

	var mm: Dictionary = region["minimap"]
	var img := Image.load_from_file(ProjectSettings.globalize_path(streamer.region_dir.path_join("minimap.png")))
	_check(img != null and img.get_width() == int(mm["size"][0]), "minimap image present and sized")

	var built_ok := true
	var verts := 0
	var buildings := 0
	var enter_flags := 0
	var enter_ok := true
	var town_sidewalks := 0
	var rural_sidewalks := 0
	for c: Array in region["chunks"]:
		var key := Vector2i(int(c[0]), int(c[1]))
		var data: Variant = _load_chunk(streamer, key)
		if not data is Dictionary:
			built_ok = false
			continue
		var sidewalk: Array = (data["layers"] as Dictionary).get("sidewalk", [])
		for i in range(0, sidewalk.size(), 2):
			var p := Vector2(sidewalk[i], sidewalk[i + 1]) + Vector2(key) * 256.0
			if town_bounds.has_point(p):
				town_sidewalks += 1
			else:
				rural_sidewalks += 1
		var built := ChunkBuilder.build(data)
		for g: Array in built["ground"].values():
			verts += (g[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		buildings += (data["buildings"] as Array).size()
		for b: Dictionary in data["buildings"]:
			if b.has("enter"):
				enter_flags += 1
				enter_ok = enter_ok and b.has("door")
		WorldChunk.prepare(built)
		var chunk := WorldChunk.new()
		root.add_child(chunk)
		chunk.apply(built)
		chunk.free()
	_check(built_ok and verts > 0 and buildings > 0, "all chunks build (%d ground verts, %d buildings)" % [verts, buildings])
	_check(enter_flags == 1 and enter_ok, "exactly one building is flagged enterable and has a door (%d)" % enter_flags)
	_check(town_sidewalks > 0 and rural_sidewalks == 0, "sidewalk mesh exists only in Testowo")
	WorldChunk.free_shared()
	streamer.free()


func _test_boot() -> void:
	var packed := load("res://scenes/testmap.tscn") as PackedScene
	var main := packed.instantiate()
	main.set("start_at_track", false)
	root.add_child(main)
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	for i in BOOT_FRAMES:
		await physics_frame
	var waited := 0
	while streamer != null and player != null and waited < MAX_WAIT_FRAMES and not streamer.ready_at(Vector2(player.global_position.x, player.global_position.z)):
		await physics_frame
		waited += 1
	for i in 120:
		await physics_frame
	_check(String(main.get("world_name")) == "test", "testmap scene selects the test world")
	_check(player != null and streamer != null, "main scene boots")
	if player != null and streamer != null:
		var p := player.global_position
		_check(streamer.bounds.has_point(Vector2(p.x, p.z)) and absf(p.y) < 3.0, "player stands inside the map")
		_check(streamer.ready_at(Vector2(p.x, p.z)), "chunk under the player is built and applied (%d loaded)" % streamer.loaded_count())
		_check(streamer.edits.spawn_point().is_empty(), "no map edits leaked into the test world")
	var traffic: TrafficManager = main.get("traffic")
	var peds: PedestrianManager = main.get("pedestrians")
	print("traffic cars %d, pedestrians %d, parked %d" % [traffic.cars.size(), peds.peds.size(), (main.get("parking") as ParkingManager).cars.size()])
	_check(traffic.cars.size() > 0, "traffic spawns on the test roads")
	_check(peds.peds.size() > 0, "pedestrians spawn on the test sidewalks")
	var missions: Node = main.get("missions")
	_check(missions != null and not missions.call("active"), "no mission active in the sandbox")
	print("boot warnings: %d" % logger.warnings)
	_check(logger.errors.is_empty(), "no errors during boot (%d)" % logger.errors.size())
	for line in logger.errors:
		print("  ERR " + line)
	main.queue_free()
	await process_frame
