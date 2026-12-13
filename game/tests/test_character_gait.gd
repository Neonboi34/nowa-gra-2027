extends SceneTree

const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hero := _sample(CharLook.hero(), Vector3.FORWARD * 7.5)
	var civilian := _sample(CharLook.random(rng), Vector3.FORWARD * 1.3)
	var runner := _sample(CharLook.random(rng), Vector3.FORWARD * 4.6)
	var strafe := _sample(CharLook.uniform(Color.NAVY_BLUE, Color.BLACK, rng), Vector3.RIGHT * 1.8)
	var passed := _gait_in_range(hero, 105.0, 130.0, 0.32, 0.45)
	passed = _gait_in_range(civilian, 40.0, 70.0, 0.06, 0.12) and passed
	passed = _gait_in_range(runner, 100.0, 130.0, 0.28, 0.41) and passed
	passed = _gait_in_range(strafe, 40.0, 70.0, 0.045, 0.09) and passed
	var idle_passed := _check_idle_feet(rng)
	var stage_passed := _check_freed_chunk()
	var slope_passed := _check_slope()
	passed = passed and idle_passed and stage_passed and slope_passed
	_bench_prepare()
	print("Character gait ", "OK" if passed else "FAILED")
	quit(0 if passed else 1)


func _gait_in_range(gait: Vector3, min_bend: float, max_bend: float, min_lift: float, max_lift: float) -> bool:
	var bend := rad_to_deg(gait.x)
	var lift := gait.y - gait.z
	return bend >= min_bend and bend <= max_bend and lift >= min_lift and lift <= max_lift \
		and absf(gait.z - 0.075) < 0.015


func _sample(look: CharLook, velocity: Vector3) -> Vector3:
	var body := CharBody.new()
	body.setup(look)
	root.add_child(body)
	body.set_process(false)
	body.auto_idle = false
	body._phase = 0.0
	var max_bend := 0.0
	var max_ankle := 0.0
	var min_ankle := INF
	for frame in 180:
		body.position += velocity * DT
		body._motion(DT, body.global_position)
		body._animate(DT)
		if frame < 60:
			continue
		for leg in [CharMesh.ULEG_L, CharMesh.ULEG_R]:
			var hip := body.skel.get_bone_global_pose(leg).origin
			var knee := body.skel.get_bone_global_pose(leg + 1).origin
			var ankle := body.skel.get_bone_global_pose(leg + 2).origin
			max_bend = maxf(max_bend, (knee - hip).angle_to(ankle - knee))
			max_ankle = maxf(max_ankle, ankle.y / look.body_scale())
			min_ankle = minf(min_ankle, ankle.y / look.body_scale())
	body.free()
	print("Speed %.1f, knee flexion %.0f degrees, normalized ankle height %.3f to %.3f"
		% [velocity.length(), rad_to_deg(max_bend), min_ankle, max_ankle])
	return Vector3(max_bend, max_ankle, min_ankle)


func _check_idle_feet(rng: RandomNumberGenerator) -> bool:
	var chunk := WorldChunk.new()
	chunk.key = Vector2i(1, 0)
	chunk.position.x = 64.0
	root.add_child(chunk)
	var built := ChunkBuilder.build({"origin": [64.0, 0.0], "size": 64.0, "layers": {
		"shore": [0.0, 1.0, 2.0, 1.0, 0.0, 4.0, 2.0, 1.0, 2.0, 4.0, 0.0, 4.0],
		"marsh": [0.0, 1.0, 2.0, 1.0, 0.0, 4.0, 2.0, 1.0, 2.0, 4.0, 0.0, 4.0],
		"road": [2.0, 1.0, 4.0, 1.0, 2.0, 4.0, 4.0, 1.0, 4.0, 4.0, 2.0, 4.0],
		"curb": [4.0, 1.0, 4.25, 1.0, 4.0, 4.0],
		"sidewalk_end": [4.25, 1.0, 4.25, 4.0, 4.0, 4.0],
		"sidewalk": [4.25, 1.0, 6.0, 1.0, 4.25, 34.0, 6.0, 1.0, 6.0, 34.0, 4.25, 34.0],
	}})
	var water: Array = built["ground"]["sidewalk"].duplicate()
	var water_vertices: PackedVector3Array = water[Mesh.ARRAY_VERTEX].duplicate()
	for i in water_vertices.size():
		water_vertices[i].y = 0.75
	water[Mesh.ARRAY_VERTEX] = water_vertices
	built["ground"]["water"] = water
	WorldChunk.prepare(built)
	chunk.apply_stage(built, 0)
	var body := CharBody.new()
	body.setup(CharLook.hero())
	root.add_child(body)
	body.set_process(false)
	body.auto_idle = false
	body._rng.seed = rng.randi()
	var road: float = Mats.LAYER_HEIGHT["road"]
	var curb: float = Mats.LAYER_HEIGHT["curb"]
	var sidewalk: float = Mats.LAYER_HEIGHT["sidewalk"]
	var passed := true
	for fixture: Array in [["shore and marsh", 1.0, 0.0, 0.0], ["road", 3.0, road, road],
			["sidewalk", 5.0, sidewalk, sidewalk], ["road to kerb edge", 4.0, road, curb],
			["kerb to sidewalk edge", 4.25, curb, sidewalk]]:
		var x := 64.0 + float(fixture[1])
		var base := WorldChunk.ground_height(x, 2.0)
		body.position = Vector3(x, base, 2.0)
		body._has_prev = false
		for frame in 180:
			body._motion(DT, body.global_position)
			body._animate(DT)
		var left := _lowest_shoe_vertex(body, CharMesh.FOOT_L)
		var right := _lowest_shoe_vertex(body, CharMesh.FOOT_R)
		var left_target := float(fixture[2])
		var right_target := float(fixture[3])
		var left_tolerance := 0.03 if fixture[0] == "road to kerb edge" else 0.015
		var planted := absf(left - left_target) <= left_tolerance and absf(right - right_target) <= 0.015
		print("Idle on %s: %s (sole heights %.3f, %.3f m; expected %.3f, %.3f m)"
			% [fixture[0], "OK" if planted else "FAILED", left, right, left_target, right_target])
		passed = passed and planted
	body.free()
	var player_walk := _check_walk_on_sidewalk(4.2)
	var civilian_walk := _check_walk_on_sidewalk(1.3)
	var cache_passed := _check_surface_cache()
	var transition_passed := _check_walk_off_sidewalk()
	chunk.free()
	var fallback := is_equal_approx(WorldChunk.ground_height(69.0, 3.0), Terrain.height(69.0, 3.0))
	print("Unloaded ground fallback: ", "OK" if fallback else "FAILED")
	return passed and player_walk and civilian_walk and cache_passed and transition_passed and fallback



func _check_walk_on_sidewalk(speed: float) -> bool:
	var player := Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.position = Vector3(69.0, 0.0, 33.5)
	var body := player.body
	body.set_process(false)
	body.auto_idle = false
	body._phase = 0.0
	var expected: float = Mats.LAYER_HEIGHT["sidewalk"]
	var error := 0.0
	var plants := Vector2i.ZERO
	for frame in 360:
		var before := body._phase / TAU
		player.position.z -= speed * DT
		player._snap_ground(DT)
		body._motion(DT, body.global_position)
		body._animate(DT)
		if frame < 60:
			continue
		for side in 2:
			var offset := side * 0.5
			if fposmod(body._phase / TAU + offset, 1.0) < fposmod(before + offset, 1.0):
				var foot := CharMesh.FOOT_L if side == 0 else CharMesh.FOOT_R
				var signed_error := _lowest_shoe_vertex(body, foot) - expected
				error = maxf(error, absf(signed_error))
				plants[side] += 1
	var passed := plants.x > 0 and plants.y > 0 and error <= 0.04
	print("Sidewalk walking at %.1f m/s: %s (%d left, %d right plants; max sole error %.3f m)"
		% [speed, "OK" if passed else "FAILED", plants.x, plants.y, error])
	player.free()
	return passed


func _check_walk_off_sidewalk() -> bool:
	var player := Player.new()
	var pedestrian := Pedestrian.new()
	var fighter := Fighter.new()
	var characters: Array[Node3D] = [player, pedestrian, fighter]
	var snap_steps: Array[Callable] = [player._snap_ground, pedestrian._snap_feet, fighter._snap_feet]
	var passed := true
	for i in characters.size():
		var character := characters[i]
		var snap := snap_steps[i]
		root.add_child(character)
		character.set_physics_process(false)
		character.position = Vector3(69.0, 0.0, 2.0)
		snap.call(0.0)
		var max_step := 0.0
		var road_error := 0.0
		var sidewalk_error := 0.0
		for target_x: float in [67.0, 69.0, 67.0]:
			for frame in 130:
				var previous_y := character.position.y
				character.position.x = move_toward(character.position.x, target_x, 1.8 * DT)
				snap.call(DT)
				max_step = maxf(max_step, absf(character.position.y - previous_y))
			var error := absf(character.position.y - WorldChunk.ground_height(target_x, 2.0))
			if target_x == 67.0:
				road_error = maxf(road_error, error)
			else:
				sidewalk_error = error
		var eased := max_step <= 0.03 and road_error <= 0.01 and sidewalk_error <= 0.01
		print("%s sidewalk to road and back at 60 fps: %s (max Y step %.3f m, road error %.3f m, sidewalk error %.3f m)"
			% [["Player", "Pedestrian", "Fighter"][i], "OK" if eased else "FAILED", max_step, road_error, sidewalk_error])
		passed = passed and eased
		character.free()
	return passed


func _check_surface_cache() -> bool:
	var cache := WorldChunk.SurfaceCache.new()
	var curb: float = Mats.LAYER_HEIGHT["curb"]
	var sidewalk: float = Mats.LAYER_HEIGHT["sidewalk"]
	var initial := cache.height(68.20, 2.0, 0.0)
	var nearby := cache.height(68.30, 2.0, 0.1)
	var timed := cache.height(68.30, 2.0, 0.1)
	var moved := cache.height(68.14, 2.0, DT)
	var timed_target := lerpf(curb, sidewalk, 1.0 - exp(-15.0 * 0.1))
	var moved_target := lerpf(timed_target, curb, 1.0 - exp(-15.0 * DT))
	var snapped := cache.height(68.30, 2.0, 0.0)
	var passed := is_equal_approx(initial, curb) and is_equal_approx(nearby, curb) 		and is_equal_approx(timed, timed_target) and is_equal_approx(moved, moved_target) 		and is_equal_approx(snapped, sidewalk)
	print("Surface cache refresh at 0.2 s or over 0.15 m, with single easing and immediate snap: ", "OK" if passed else "FAILED")
	return passed


func _check_slope() -> bool:
	var original := {"origin": Vector2(Terrain.ox, Terrain.oz), "cell": Terrain.cell,
		"w": Terrain.w, "h": Terrain.h, "data": Terrain.data, "water": Terrain.water,
		"min": Terrain.min_h, "max": Terrain.max_h}
	var slope := 0.30
	var rise := 32.0 * slope
	Terrain._set_grid({"origin": Vector2.ZERO, "cell": 32.0, "w": 2, "h": 2,
		"data": PackedFloat32Array([0.0, rise, 0.0, rise]), "water": PackedFloat32Array(),
		"min": 0.0, "max": rise})
	var strip := [0.0, 1.0, 20.0, 1.0, 0.0, 4.0, 20.0, 1.0, 20.0, 4.0, 0.0, 4.0]
	var built := ChunkBuilder.build({"origin": [0.0, 0.0], "size": 32.0,
		"layers": {"gravel": strip, "flower": strip}})
	WorldChunk.prepare(built)
	var chunk := WorldChunk.new()
	root.add_child(chunk)
	chunk.apply_stage(built, 0)
	var player := Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	var offset: float = Mats.LAYER_HEIGHT["flower"] + 0.03
	var passed := true
	for speed: float in [1.5, 7.5]:
		var max_error := 0.0
		for direction: float in [1.0, -1.0]:
			player._place_on_surface(Vector3(2.0 if direction > 0.0 else 17.0, 0.0, 2.0))
			for frame in 120:
				player.position.x += direction * speed * DT
				player._snap_ground(DT)
				var expected := player.position.x * slope + offset
				max_error = maxf(max_error, absf(player.position.y - expected))
		var follows_slope := max_error < 0.03
		print("Player up and down a 30%% slope at %.1f m/s: %s (max base error %.6f m)"
			% [speed, "OK" if follows_slope else "FAILED", max_error])
		passed = passed and follows_slope
	player.free()
	chunk.free()
	Terrain._set_grid(original)
	return passed


func _check_freed_chunk() -> bool:
	var streamer := WorldStreamer.new()
	var chunk := WorldChunk.new()
	streamer._stage_queue.append([chunk, {}, 1, 0])
	chunk.free()
	streamer._apply_step(0.0)
	var passed := streamer._stage_queue.is_empty()
	print("Freed stage queue entry: ", "OK" if passed else "FAILED")
	streamer.free()
	return passed


func _bench_prepare() -> void:
	_bench_region("testbed", "res://data/worlds/test/testbed/", [Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 2)])
	_bench_region("podlasie_south", "res://data/worlds/normal/podlasie_south/", [Vector2i(47, -13), Vector2i(60, 3), Vector2i(43, -10)])


func _bench_region(label: String, dir: String, keys: Array[Vector2i]) -> void:
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "region.json"))
	if not info is Dictionary or not Terrain.load_region(dir, info.get("terrain", {})):
		print("Prepare %s: region terrain unavailable headless" % label)
		return
	for key: Vector2i in keys:
		var path := dir + "chunks/c_%d_%d.json.gz" % [key.x, key.y]
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_bytes(path)
			.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
		if not data is Dictionary:
			print("Prepare %s %d,%d: chunk data unavailable headless" % [label, key.x, key.y])
			continue
		var build_times: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
		var prepare_times: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
		for trial in 8:
			for order in 2:
				var indexed := (trial + order) % 2
				var start := Time.get_ticks_usec()
				var built := ChunkBuilder.build(data, indexed == 1)
				var prepared := Time.get_ticks_usec()
				WorldChunk.prepare(built)
				var finished := Time.get_ticks_usec()
				if trial > 0:
					build_times[indexed].append(float(prepared - start) / 1000.0)
					prepare_times[indexed].append(float(finished - prepared) / 1000.0)
		for indexed in 2:
			build_times[indexed].sort()
			prepare_times[indexed].sort()
		print("Prepare %s %d,%d (median of 7): without index %.3f ms, with index %.3f ms; build without index %.3f ms, with index %.3f ms"
			% [label, key.x, key.y, prepare_times[0][3], prepare_times[1][3], build_times[0][3], build_times[1][3]])


func _lowest_shoe_vertex(body: CharBody, foot: int) -> float:
	var mesh := body.skel.get_node("Mesh") as MeshInstance3D
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skinning := body.skel.global_transform * body.skel.get_bone_global_pose(foot) * body.skel.get_bone_global_rest(foot).affine_inverse()
	var lowest := INF
	for i in vertices.size():
		if bones[i * 4] == foot and weights[i * 4] == 1.0:
			lowest = minf(lowest, (skinning * vertices[i]).y)
	return lowest
