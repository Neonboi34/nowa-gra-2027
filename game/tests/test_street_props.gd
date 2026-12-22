extends SceneTree

const FIRST_KIND := 54
const LAST_KIND := 69
const WORLD := "res://data/worlds/test"

var _failures := 0
var _logger := ErrorLogger.new()


class ErrorLogger extends Logger:
	var errors := PackedStringArray()
	var mutex := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type != 1:
			mutex.lock()
			errors.append(rationale if not rationale.is_empty() else code)
			mutex.unlock()


func _initialize() -> void:
	OS.add_logger(_logger)
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		_failures += 1


func _run() -> void:
	_test_meshes()
	_test_font()
	_test_collision()
	_test_showcase()
	WorldChunk.free_shared()
	OS.remove_logger(_logger)
	_check(_logger.errors.is_empty(), "engine errors (%s)" % ", ".join(_logger.errors))
	print("PASS street props" if _failures == 0 else "FAIL street props (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_meshes() -> void:
	_check(PropMeshes.BIN_SLATTED == 99 and PropMeshes.MAST_GREY == 117, "mesh ids append after the legacy range")
	var names := ["slatted bin", "hooded bin", "120 l wheelie", "240 l wheelie", "1100 l container", "billboard", "citylight",
		"fence banner", "poster column", "notice board", "direction sign", "B-5", "B-2", "B-18", "B-1", "yellow railing",
		"signal direction plate", "billboard lamp lenses"]
	for kind in range(PropMeshes.BIN_SLATTED, PropMeshes.MAST_GREY):
		var mesh := PropMeshes.mesh(kind)
		var bounds := mesh.get_aabb()
		var valid := mesh.get_surface_count() == 1 and mesh.get_faces().size() >= 18
		valid = valid and bounds.position.is_finite() and bounds.size.is_finite()
		valid = valid and bounds.size.x > 0.1 and bounds.size.x <= 12.01 and bounds.size.y > 0.01 and bounds.end.y < 8.0
		valid = valid and bounds.size.z > 0.01 and bounds.size.z < 1.6
		_check(valid and PropMeshes.material(kind) != null, names[kind - PropMeshes.BIN_SLATTED] + " mesh, bounds and material")
		if StreetPropMeshes.printed(kind):
			var arrays := mesh.surface_get_arrays(0)
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var has_print := false
			for i in uv.size():
				if uv[i].x > 0.0 and normals[i].z > 0.99:
					has_print = true
					break
			_check(has_print, names[kind - PropMeshes.BIN_SLATTED] + " outward-facing artwork")
	var billboard := PropMeshes.mesh(PropMeshes.BILLBOARD).get_aabb()
	_check(is_equal_approx(billboard.size.x, 12.0) and billboard.end.y >= 7.6, "billboard dimensions")
	var art := ProcTex.street_art(PropMeshes.CITYLIGHT).get_image()
	var tile_h := art.get_height() / ProcTex.STREET_VARIANTS
	var left := art.get_region(Rect2i(0, 0, art.get_width(), tile_h)).get_data()
	var right := art.get_region(Rect2i(0, tile_h, art.get_width(), tile_h)).get_data()
	_check(left != right, "neighboring artwork seeds yield different images")


func _test_font() -> void:
	var supported := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789ąćęłńóśźżĄĆĘŁŃÓŚŹŻ←→↑"
	var missing := ""
	for glyph: String in supported:
		if not PixelFont.GLYPHS.has(glyph):
			missing += glyph
	_check(missing.is_empty(), "font includes both cases of all Polish letters, digits and arrows")
	var invalid := ""
	for glyph: String in PixelFont.GLYPHS:
		var img := Image.create_empty(5, PixelFont.HEIGHT, false, Image.FORMAT_RGBA8)
		PixelFont.draw(img, glyph, Vector2i.ZERO, 1, Color.WHITE)
		var ink := img.get_used_rect()
		if (glyph == " " and ink.has_area()) or (glyph != " " and not ink.has_area()):
			invalid += glyph
	_check(invalid.is_empty(), "font renders all %d glyphs" % PixelFont.GLYPHS.size())


func _test_collision() -> void:
	var expected := [1, 1, 1, 1, 1, 2, 1, 0, 1, 2, 1, 1, 1, 1, 1, 1]
	var base := {"cx": 0, "cz": 0, "origin": [0.0, 0.0], "size": 256.0, "layers": {}, "buildings": [], "trees": []}
	var empty_faces: PackedVector3Array = ChunkBuilder.build(base)["faces"]
	for kind in range(FIRST_KIND, LAST_KIND + 1):
		base["props"] = [[10.0, 10.0, 0.3, kind, 2]]
		var built := ChunkBuilder.build(base)
		var props: Dictionary = built["props"]
		var faces: PackedVector3Array = built["faces"]
		var face_count := faces.size() - empty_faces.size()
		var rails: PackedVector3Array = built["rail_faces"]
		_check(rails.size() == (30 if kind == 69 else 0), "only the railing uses the vault collision layer")
		face_count += rails.size()
		var breakable := kind <= 58 or (kind >= 64 and kind <= 68)
		var parts: Array = props["breakables"]
		for entry: Dictionary in parts:
			face_count += (entry["faces"] as PackedVector3Array).size()
		var buffer: PackedFloat32Array = props[PropMeshes.BIN_SLATTED + kind - FIRST_KIND]
		_check(buffer.size() == 16 and face_count == 30 * expected[kind - FIRST_KIND]
			and parts.size() == int(breakable) and is_finite(Breakables.profile(kind).y) == breakable,
			"kind %d instances with expected collision and breakability" % kind)


func _test_showcase() -> void:
	var streamer := WorldStreamer.new()
	root.add_child(streamer)
	if not streamer.load_world(WORLD):
		_check(false, "load showcase world")
		streamer.free()
		return
	var placed := {}
	for key: Vector2i in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)]:
		var packed := FileAccess.get_file_as_bytes(streamer.chunk_path(key))
		var data: Variant = JSON.parse_string(packed.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
		if not data is Dictionary:
			_check(false, "read showcase chunk %s" % key)
			continue
		for row: Array in data["props"]:
			if int(row[3]) >= FIRST_KIND and int(row[3]) <= LAST_KIND:
				placed[int(row[3])] = true
		var built := ChunkBuilder.build(data)
		WorldChunk.prepare(built)
		var chunk := WorldChunk.new()
		chunk.key = key
		chunk.position = Vector3(key.x * 256, 0, key.y * 256)
		root.add_child(chunk)
		chunk.apply(built)
		var collider_count := 0
		var manager := chunk.get_node_or_null("Breakables")
		if manager:
			for child: StaticBody3D in manager.get_children():
				for owner in child.get_shape_owners():
					var prop := Breakables.lookup(child, child.shape_owner_get_shape_index(owner, 0))
					if prop != null and prop.kind is int and int(prop.kind) >= FIRST_KIND:
						collider_count += 1
		_check(chunk.applied and (collider_count > 0 or key == Vector2i(0, 2)), "showcase chunk %s applies with street colliders" % key)
		chunk.free()
	_check(placed.size() == LAST_KIND - FIRST_KIND + 1, "showcase includes all 16 chunk kinds")
	var traffic := TrafficManager.new()
	root.add_child(traffic)
	traffic.setup(streamer, null, null)
	var signals := traffic._build_light(0)
	var plates := signals.find_children("DirectionPlate", "MeshInstance3D", true, false)
	_check(plates.size() == 1 and (plates[0] as MeshInstance3D).mesh == PropMeshes.mesh(PropMeshes.SIGN_DIRECTION_PLATE),
		"direction plate attaches to Testowo signal pole")
	traffic.net.turns.stop_warm()
	if traffic.net.turns._shadow != null:
		traffic.net.turns._shadow.turns = null
	traffic.net.turns = null
	traffic.free()
	streamer.free()
