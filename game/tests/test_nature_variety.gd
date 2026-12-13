extends SceneTree

const CHUNKS := "res://data/worlds/test/testbed/chunks"
const TREE_NAMES := ["birch", "oak", "pine", "spruce", "linden", "maple",
	"willow", "poplar", "fruit tree", "dead tree", "sapling"]

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _run() -> void:
	_test_meshes()
	_test_materials()
	_test_arboretum()
	print("PASS nature variety" if failures == 0 else "FAIL nature variety (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _test_meshes() -> void:
	for kind in TreeMeshes.COUNT:
		var mesh := TreeMeshes.mesh(kind)
		var bounds := mesh.get_aabb()
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var valid := vertices.size() >= 24 and bounds.position.is_finite() and bounds.size.is_finite()
		valid = valid and bounds.size.x > 0.1 and bounds.size.z > 0.1 and bounds.size.y > 0.5
		valid = valid and bounds.size.length() < 7.0 and TreeMeshes.material(kind) != null
		if not TreeMeshes.is_species(kind):
			_check(valid, "legacy tree mesh part %d" % kind)
		else:
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var foliage := 0
			for c in colors:
				foliage += int(c.a > 0.5)
			var mat := TreeMeshes.material(kind) as ShaderMaterial
			valid = valid and mat != null and not colors.is_empty()
			if TreeMeshes.AUTUMN.has(kind):
				valid = valid and foliage > 0 and foliage < vertices.size()
				valid = valid and mat.get_shader_parameter("autumn_color") == TreeMeshes.AUTUMN[kind]
			else:
				valid = valid and foliage == 0
			_check(valid, "tree %d %s mesh and material" % [kind, TREE_NAMES[kind - TreeMeshes.BIRCH]])


func _test_materials() -> void:
	var img := Image.create_empty(4, 4, false, Image.FORMAT_RGB8)
	var ground := Mats.ground_splat(ImageTexture.create_from_image(img))
	var surface := Mats.ground("parking_concrete") as ShaderMaterial
	var tree := TreeMeshes.material(TreeMeshes.BIRCH) as ShaderMaterial
	_check(ground.shader != null and ground.shader.get_shader_uniform_list().size() > 0
		and ground.get_shader_parameter("splat") != null, "ground shader and splat material")
	_check(surface.shader != null and surface.shader.get_shader_uniform_list().size() > 0
		and int(surface.get_shader_parameter("pattern")) == 11, "surface shader and concrete material")
	_check(tree.shader != null and tree.shader.get_shader_uniform_list().size() > 0, "tree season shader")
	var old_day := GameDate.day
	var days := [60, 152, 244, 335]
	for i in days.size():
		GameDate.from_dict({"day": days[i]})
		_check(GameDate.season_index() == i and GameDate.season() == GameDate.SEASONS[i]
			and ProjectSettings.has_setting("shader_globals/nature_season"), "season parameter %s" % GameDate.season())
	GameDate.set_day(old_day)


func _test_arboretum() -> void:
	var rows := PackedInt32Array()
	rows.resize(TreeMeshes.SAPLING + 1)
	var samples := {"parking_concrete": false, "plaza": false, "gravel": false}
	var splat_classes := {}
	var grass_grip := true
	var valid := true
	for cx in range(3, 5):
		for cz in 3:
			var path := "%s/c_%d_%d.json.gz" % [CHUNKS, cx, cz]
			var raw := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
			var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
			if not parsed is Dictionary:
				valid = false
				continue
			var data: Dictionary = parsed
			var built := ChunkBuilder.build(data)
			var buf: Dictionary = built["trees"]
			var splat: Image = built["splat"]
			for center: Vector2i in [Vector2i(1050, 200), Vector2i(1110, 200), Vector2i(1190, 200)]:
				if Rect2i(cx * 256, cz * 256, 256, 256).has_point(center):
					var color := splat.get_pixel(center.x % 256, center.y % 256)
					splat_classes[color] = true
					grass_grip = grass_grip and maxf(color.r, maxf(color.g, color.b)) <= 0.5
			var counts := {}
			for record: Array in data["trees"]:
				var kind: int = record[3]
				var x := float(record[0]) + cx * 256
				var z := float(record[1]) + cz * 256
				if kind >= 0 and kind < rows.size() and x >= 820.0 and x <= 932.0 and is_equal_approx(z, 176.0 + kind * 38.0):
					rows[kind] += 1
					counts[kind] = int(counts.get(kind, 0)) + 1
			for kind: int in counts:
				if TreeMeshes.is_species(kind):
					var instances: PackedFloat32Array = buf.get(kind, PackedFloat32Array())
					valid = valid and instances.size() == int(counts[kind]) * 16
			for entry: Dictionary in buf["breakables"]:
				for span: Array in entry["visuals"]:
					var instances: PackedFloat32Array = buf[span[0]]
					valid = valid and int(span[1]) * 16 < instances.size()
			for layer: String in samples:
				if built["ground"].has(layer):
					samples[layer] = true
			WorldChunk.prepare(built)
			var chunk := WorldChunk.new()
			root.add_child(chunk)
			chunk.apply(built)
			valid = valid and chunk.applied
			chunk.free()
	WorldChunk.free_shared()
	for count in rows:
		valid = valid and count == 5
	_check(valid, "arboretum chunks apply with five trees per kind")
	_check(not samples.values().has(false) and splat_classes.size() == 3, "arboretum paving and three splat samples")
	_check(grass_grip, "arboretum splat samples stay below the grip thresholds")
