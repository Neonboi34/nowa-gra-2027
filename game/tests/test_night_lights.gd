extends SceneTree

const WORLD := "res://data/worlds/test"
const POOL_VERTICES := ChunkBuilder.WINDOW_POOL_VERTICES

var failures := 0
var shader_logger := ShaderLogger.new()


class ShaderLogger extends Logger:
	var errors := 0

	func _log_error(function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if function == "shader_set_code" or code.contains("Shader compilation failed") or rationale.contains("Shader compilation failed"):
			errors += 1


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _reference_random(x: int, y: int, seed: int) -> int:
	var value := PackedInt32Array([(x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)])
	for i in 2:
		var unsigned_value := value[0] & 0xffffffff
		value[0] = ((unsigned_value >> 16) ^ unsigned_value) * 73244475
	var bits := value[0] & 0xffffffff
	return ((bits >> 16) ^ bits) % 100


func _test_pool_limit() -> void:
	var acc := ChunkBuilder.BldAcc.new()
	acc.kind_id = 3.0
	acc.window_pools(Vector2.ZERO, Vector2(1024, 0), 0.0, 1024.0, Vector2(0, -1), 3.0, Color.WHITE)
	var centers := acc.pool_uv
	var match_shader := true
	var emitted := 0
	for cell in 1024:
		if _reference_random(cell, 0, 255) < 35:
			continue
		if emitted == ChunkBuilder.BUILDING_WINDOW_POOL_LIMIT:
			break
		if emitted * POOL_VERTICES >= centers.size() or centers[emitted * POOL_VERTICES] != Vector2(cell + 0.5, 0.0):
			match_shader = false
			break
		emitted += 1
	_check(match_shader and emitted == ChunkBuilder.BUILDING_WINDOW_POOL_LIMIT
		and centers.size() == emitted * POOL_VERTICES, "pool selection matches shader hash and caps a dense building")
	for building in ChunkBuilder.WINDOW_POOL_LIMIT:
		acc.building_pool_start = acc.pool_verts.size()
		var start := Vector2(0, 6 * (building + 1))
		acc.window_pools(start, start + Vector2(1024, 0), 0.0, 1024.0, Vector2(0, -1), 3.0, Color.WHITE)
		if acc.pool_verts.size() >= ChunkBuilder.WINDOW_POOL_LIMIT * POOL_VERTICES:
			break
	_check(acc.pool_verts.size() == ChunkBuilder.WINDOW_POOL_LIMIT * POOL_VERTICES
		and acc.pool_indices.size() == ChunkBuilder.WINDOW_POOL_LIMIT * 36, "chunk caps pool count and indexed volume size")


func _has_lit_window(walls: Array, center: Vector2, outward: Vector2, cool: bool) -> bool:
	var vertices: PackedVector3Array = walls[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = walls[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = walls[Mesh.ARRAY_TEX_UV]
	var info: PackedVector2Array = walls[Mesh.ARRAY_TEX_UV2]
	var colors: PackedColorArray = walls[Mesh.ARRAY_COLOR]
	for i in range(0, vertices.size() - 5, 3):
		var kind := (roundi(info[i].x) % 32) % 16
		if kind == 6 or kind >= 8 or absf(uv[i].y - uv[i + 1].y) > 0.001:
			continue
		if uv[i].y > 0.1 or uv[i + 2].y < 0.55:
			continue
		if Vector2(normals[i].x, normals[i].z).dot(outward) < 0.999:
			continue
		var a := Vector2(vertices[i].x, vertices[i].z)
		var b := Vector2(vertices[i + 1].x, vertices[i + 1].z)
		var ratio := (center - a).dot(b - a) / maxf(a.distance_squared_to(b), 0.000001)
		if ratio < 0.0 or ratio > 1.0 or a.lerp(b, ratio).distance_to(center) > 0.001:
			continue
		var window_u := lerpf(uv[i].x, uv[i + 1].x, ratio)
		var cell := floori(window_u)
		if absf(window_u - float(cell) - 0.5) > 0.001:
			continue
		var seed := roundi(colors[i].a * 255.0)
		var rynek := kind != 7 and fposmod(info[i].y, 10.0) >= 1.95
		var shop := kind == 3 or ((kind == 2 or (kind == 1 and rynek)) and _reference_random(cell, 5, seed) < 70)
		if _reference_random(cell, 0, seed) >= (35 if shop else 55) and cool == (_reference_random(0, cell, 3) >= 86):
			return true
	return false


func _run() -> void:
	OS.add_logger(shader_logger)
	var shaders_ok := true
	for name: String in ["walls", "window_pool", "headlight", "light_pool", "surface"]:
		var shader := load("res://shaders/%s.gdshader" % name) as Shader
		if shader == null or not shader.get_rid().is_valid():
			shaders_ok = false
		else:
			shader.get_shader_uniform_list()
	OS.remove_logger(shader_logger)
	_check(shaders_ok and shader_logger.errors == 0, "lighting shaders load and parse in headless Godot")
	_test_pool_limit()
	var streamer := WorldStreamer.new()
	root.add_child(streamer)
	_check(streamer.load_world(WORLD, ""), "test world loads")
	var count := 0
	var curb_count := 0
	var normals_ok := true
	var pools_ok := true
	for x in 3:
		for z in 3:
			var path := streamer.chunk_path(Vector2i(x, z))
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
			var built := ChunkBuilder.build(data)
			var ground: Dictionary = built["ground"]
			if ground.has("curb"):
				var normals: PackedVector3Array = ground["curb"][Mesh.ARRAY_NORMAL]
				curb_count += normals.size()
				for n in normals:
					normals_ok = normals_ok and n.is_finite() and n.y > 0.94 and n.is_normalized()
			var pools: Array = built["window_pools"]
			if pools.is_empty():
				continue
			var centers: PackedVector2Array = pools[Mesh.ARRAY_TEX_UV]
			var directions: PackedVector2Array = pools[Mesh.ARRAY_TEX_UV2]
			var colors: PackedColorArray = pools[Mesh.ARRAY_COLOR]
			count += centers.size() / POOL_VERTICES
			pools_ok = pools_ok and centers.size() <= ChunkBuilder.WINDOW_POOL_LIMIT * POOL_VERTICES
			for i in range(0, centers.size(), POOL_VERTICES):
				var outward := Vector2.from_angle(directions[i].x)
				pools_ok = _has_lit_window(built["walls"], centers[i], outward, colors[i].r > 0.5) and pools_ok
	_check(normals_ok and curb_count > 0, "%d test-world curb normals are unit length and point up on graded roads" % curb_count)
	_check(pools_ok and count > 0, "%d test-world pools match outward-facing lit facade cells and their tint" % count)
	streamer.free()
	print("PASS night_lights" if failures == 0 else "FAIL night_lights (%d)" % failures)
	quit(0 if failures == 0 else 1)
