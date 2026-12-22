extends SceneTree

var _failures := 0
var _logger := ErrorLogger.new()


class ErrorLogger extends Logger:
	var errors := 0
	var mutex := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type != 1:
			mutex.lock()
			errors += 1
			mutex.unlock()


func _initialize() -> void:
	OS.add_logger(_logger)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_failures += 1


func _run() -> void:
	_test_actors()
	_test_materials()
	_test_roofs()
	_test_yard()
	_test_chunks()
	OS.remove_logger(_logger)
	_check(_logger.errors == 0, "no engine, script or shader errors during the test (%d)" % _logger.errors)
	print("PASS test_plant_bend" if _failures == 0 else "FAIL test_plant_bend (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_actors() -> void:
	InputSetup.ensure()
	var player := Player.new()
	var vehicle := Vehicle.new()
	var ped := Node3D.new()
	ped.add_to_group("pedestrians")
	player.position = Vector3(13000, 0, -8200)
	vehicle.position = player.position + Vector3(8, 0, 0)
	ped.position = player.position + Vector3(0, 0, 10)
	root.add_child(player)
	root.add_child(vehicle)
	root.add_child(ped)
	var bend := PlantBend.new()
	bend.update(player, 1.0 / 60.0)
	var foot_disc := bend.image.get_pixel(0, 0)
	var car_disc := bend.image.get_pixel(1, 0)
	var ped_disc := bend.image.get_pixel(2, 0)
	_check(bend.count == 3 and foot_disc.r == player.position.x and foot_disc.g == player.position.z and
			car_disc.r == vehicle.position.x and car_disc.b > vehicle.length * 0.5 and ped_disc.g == ped.position.z,
			"actor texture packs player, vehicle and pedestrian world positions and radii")
	var global_names := RenderingServer.global_shader_parameter_get_list()
	_check(&"plant_discs" in global_names and &"plant_disc_count" in global_names and &"plant_disc_bounds" in global_names,
			"actor texture, count and bounds are registered shader globals")
	player.vehicle = vehicle
	vehicle.position.x += 2.0
	bend.update(player, 1.0 / 60.0)
	_check(bend.image.get_pixel(0, 0).r == vehicle.position.x and bend.image.get_pixel(2, 0).a < 1.0 and bend.count == 3,
			"driven vehicle is first and motion leaves a weaker recovery disc")
	for i in 60:
		bend.update(player, 1.0 / 60.0)
	_check(bend.count == 2, "stationary actors recover without retaining trail discs")
	var crowd := Node3D.new()
	root.add_child(crowd)
	for i in PlantBend.CAPACITY:
		var extra := Node3D.new()
		extra.position = vehicle.position + Vector3(15 + i, 0, 0)
		extra.add_to_group("pedestrians")
		crowd.add_child(extra)
	bend.update(player, PlantBend.SCAN_PERIOD)
	_check(bend.count == PlantBend.CAPACITY and bend.image.get_pixel(0, 0).r == vehicle.position.x,
			"actor budget caps at 32 and retains the driven vehicle")
	bend.clear()
	crowd.free()
	player.vehicle = null
	player.free()
	vehicle.free()
	ped.free()


func _test_materials() -> void:
	var include_code := FileAccess.get_file_as_string("res://shaders/plant_bend.gdshaderinc")
	var used := include_code.contains("texelFetch(plant_discs") and include_code.contains("i < plant_disc_count")
	for id: int in PropMeshes.LOW_PLANTS + [PropMeshes.BUSH, PropMeshes.COUNT]:
		var material := GreenMeshes.material() if id == PropMeshes.COUNT else PropMeshes.material(id) as ShaderMaterial
		if material == null or material.shader == null:
			used = false
			continue
		var shader := material.shader
		shader.get_shader_uniform_list()
		used = (used and shader.get_rid().is_valid() and shader.code.contains("plant_bend.gdshaderinc")
				and shader.code.contains("plant_bend(wp") and not shader.code.contains("ALPHA =")
				and not shader.code.contains("depth_test_disabled"))
	_check(used, "low plant, bush and greenery materials use opaque depth-tested bend shaders")
	var bush := PropMeshes.material(PropMeshes.BUSH) as ShaderMaterial
	var crown := TreeMeshes.material(TreeMeshes.BLOB) as ShaderMaterial
	_check(bush.get_shader_parameter("bend_bush") == true and crown.get_shader_parameter("bend_bush") != true,
			"small bushes bend without deforming mature tree crowns")


func _test_roofs() -> void:
	var points := PackedVector2Array([Vector2(-6, -4), Vector2(6, -4), Vector2(6, 4), Vector2(-6, 4)])
	var triangles: Array = [-6.0, -4.0, 6.0, -4.0, 6.0, 4.0, -6.0, -4.0, 6.0, 4.0, -6.0, 4.0]
	var checked := 0
	var clear := true
	for seed_v in 240:
		var acc := ChunkBuilder.BldAcc.new()
		ChunkBuilder._add_building(acc, points, triangles, 7.0, "house", seed_v, 0.0, 0.0, 1.0)
		var frame := Rect2()
		var bricks: Array[Vector2] = []
		var has_panel := false
		var brick: Color = ChunkBuilder.BRICK_COLS[(seed_v >> 2) % ChunkBuilder.BRICK_COLS.size()]
		for i in acc.rv.size():
			var v := acc.rv[i]
			var p := Vector2(v.x, v.z)
			if acc.rc[i].is_equal_approx(ChunkBuilder.SOLAR_FRAME):
				frame = frame.expand(p) if has_panel else Rect2(p, Vector2.ZERO)
				has_panel = true
			elif acc.rc[i].is_equal_approx(brick) or acc.rc[i].is_equal_approx(brick * 0.7):
				bricks.append(p)
		if not has_panel or bricks.is_empty():
			continue
		checked += 1
		clear = (clear and (frame.position.y > 0.0 or frame.end.y < 0.0)
				and Rect2(-6.0, -4.0, 12.0, 8.0).encloses(frame))
		for start in range(0, bricks.size(), 30):
			var footprint := Rect2(bricks[start], Vector2.ZERO)
			for i in range(start, mini(start + 30, bricks.size())):
				footprint = footprint.expand(bricks[i])
			clear = clear and not footprint.intersects(frame.grow(0.39))
	_check(checked > 0 and clear, "%d synthetic roofs emit separate panels and chimney footprints within the roof" % checked)


func _test_yard() -> void:
	var props: Array = [[20.0, 20.0, 0.4, 41], [20.0, 20.0, 0.9, 45], [26.0, 20.0, 0.9, 45]]
	var fitted := ChunkBuilder._fit_yard_props(props)
	_check(fitted == [props[0], props[2]], "yard footprint check keeps a clear prop and skips the intersecting prop")


func _test_chunks() -> void:
	var streamer := WorldStreamer.new()
	root.add_child(streamer)
	var loaded := streamer.load_world("res://data/worlds/test", "")
	var built_count := 0
	if loaded:
		for entry: Array in streamer.region["chunks"]:
			var path := streamer.chunk_path(Vector2i(int(entry[0]), int(entry[1])))
			var bytes := FileAccess.get_file_as_bytes(path)
			var data: Variant = JSON.parse_string(bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
			if data is Dictionary:
				var built := ChunkBuilder.build(data)
				if built.has("terrain") and built.has("props") and built.has("roofs"):
					built_count += 1
	_check(built_count == 36, "all 36 test world chunks build")
	streamer.free()
