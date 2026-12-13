extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _build(data: Dictionary, built: Dictionary) -> void:
	built.merge(ChunkBuilder.build(data))
	built["origin"] = data["origin"]
	var t0 := Time.get_ticks_usec()
	WorldChunk.prepare(built)
	print("worker prepare ms: %.1f" % ((Time.get_ticks_usec() - t0) / 1000.0))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var region: String = args[0] if args.size() > 0 else "res://data/worlds/normal/podlasie_south"
	var keys: Array = []
	for i in range(1, args.size()):
		var p := args[i].split(",")
		keys.append(Vector2i(int(p[0]), int(p[1])))
	if keys.is_empty():
		keys = [Vector2i(52, -16), Vector2i(51, -16), Vector2i(52, -14), Vector2i(51, -14)]
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(region.path_join("region.json")))
	Terrain.load_region(region, metadata.get("terrain", {}))
	var worst := 0
	var budget := 4000
	for k: Vector2i in keys:
		var path := region.path_join("chunks/c_%d_%d.json.gz" % [k.x, k.y])
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
		var built := {}
		var tid := WorkerThreadPool.add_task(_build.bind(data, built))
		WorkerThreadPool.wait_for_task_completion(tid)
		var chunk := WorldChunk.new()
		chunk.key = k
		chunk.position = Vector3(built["origin"][0], 0, built["origin"][1])
		root.add_child(chunk)
		var line := "chunk %d,%d stages(ms):" % [k.x, k.y]
		var total := 0
		var frames := 0
		var last5 := 0
		for st in WorldChunk.STAGES:
			var again := true
			while again:
				var t0 := Time.get_ticks_usec()
				again = chunk.apply_stage(built, st, budget)
				var dt := Time.get_ticks_usec() - t0
				total += dt
				frames += 1
				if st == 5:
					last5 = dt
				worst = maxi(worst, dt)
		print(line, " frames=%d total=%.1f final_stage5_call=%.1f" % [frames, total / 1000.0, last5 / 1000.0])
	print("worst single stage ms: %.1f" % (worst / 1000.0))
	WorldChunk.free_shared()
	quit(0)
