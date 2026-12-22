extends SceneTree

const CHUNKS := "res://data/worlds/test/testbed/chunks"
const TREE_NAMES := ["birch", "oak", "pine", "spruce", "linden", "maple",
	"willow", "poplar", "fruit tree", "dead tree", "sapling", "conifer", "chestnut", "rowan", "hornbeam", "alder"]

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _run() -> void:
	_test_meshes()
	_test_variant_selection()
	_test_materials()
	_test_crop_rows()
	_test_arboretum()
	_test_farmland()
	print("PASS nature variety" if failures == 0 else "FAIL nature variety (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _test_meshes() -> void:
	for kind in TreeMeshes.COUNT:
		var variants := TreeMeshes.VARIANT_COUNT if TreeMeshes.is_species(kind) else 1
		for variant in variants:
			var mesh := TreeMeshes.mesh(kind, variant)
			var bounds := mesh.get_aabb()
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var valid := vertices.size() >= 24 and bounds.position.is_finite() and bounds.size.is_finite()
			var vertex_limit := 1200 if kind in [TreeMeshes.SPRUCE, TreeMeshes.PINE, TreeMeshes.CONIFER] else 1800
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var corners := vertices.size() if indices.is_empty() else indices.size()
			_check(vertices.size() < vertex_limit and corners % 3 == 0 and corners / 3 <= 800,
				"tree %d variant %d: %d vertices, %d triangles" % [kind, variant, vertices.size(), corners / 3])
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
				_check(valid, "tree %d %s variant %d mesh and material" % [kind, TREE_NAMES[kind - TreeMeshes.BIRCH], variant])


func _test_variant_selection() -> void:
	for kind in range(TreeMeshes.BIRCH, TreeMeshes.SAPLING + 1):
		var origin := [128_000.0, -72_192.0]
		var records: Array = []
		var batches := {}
		var variants_seen := {}
		var family := [kind]
		if TreeMeshes.SUBSTITUTES.has(kind):
			family.append(TreeMeshes.SUBSTITUTES[kind][0])
		var stable := true
		for i in 48:
			var x := 3.125 + i * 4.875
			var z := 5.25 + (i * 13 % 47) * 4.25
			var batch := TreeMeshes.batch_key(kind, x, z, origin)
			stable = stable and batch == TreeMeshes.batch_key(kind, x, z, origin)
			stable = stable and batch == TreeMeshes.batch_key(kind, x + 256.0, z, [origin[0] - 256.0, origin[1]])
			batches[batch] = int(batches.get(batch, 0)) + 1
			variants_seen[batch / TreeMeshes.COUNT] = true
			records.append([x, z, 0.75, kind])
		var built := Breakables.build_trees(records, origin, {}, ChunkBuilder._tree_transforms)
		for batch: int in batches:
			var instances: PackedFloat32Array = built.get(batch, PackedFloat32Array())
			stable = stable and family.has(batch % TreeMeshes.COUNT) and instances.size() == int(batches[batch]) * 16
		var entries: Array = built["breakables"]
		stable = stable and entries.size() == records.size()
		for entry: Dictionary in entries:
			var pos: Vector3 = entry["position"]
			var span: Array = entry["visuals"][0]
			var batch := TreeMeshes.batch_key(kind, pos.x, pos.z, origin)
			var instances: PackedFloat32Array = built[batch]
			var offset := int(span[1]) * 16
			stable = stable and span[0] == batch and offset + 11 < instances.size()
			stable = stable and is_equal_approx(instances[offset + 3], pos.x) and is_equal_approx(instances[offset + 11], pos.z)
		_check(stable and variants_seen.size() == TreeMeshes.VARIANT_COUNT,
			"%s position hash uses all six variants and keeps breakable instance indices" % TREE_NAMES[kind - TreeMeshes.BIRCH])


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
	var expected := {
		"canopy": "bend_bush", "tree_season": "autumn_color", "crop": "plants",
		"greenery": "sway", "low_plants": "sway",
	}
	for name: String in expected:
		var shader := load("res://shaders/%s.gdshader" % name) as Shader
		var uniforms: Array[String] = []
		if shader != null:
			for uniform: Dictionary in shader.get_shader_uniform_list():
				uniforms.append(String(uniform["name"]))
		_check(expected[name] in uniforms, "%s shader loads and exposes compiled uniforms" % name)


func _test_crop_rows() -> void:
	var triangles := [0, 0, 256, 0, 0, 256, 0, 256, 256, 0, 256, 256]
	var field := {"cx": 500, "cz": -282, "crops": [[3, 0.31] + triangles]}
	var origin := [128_000.0, -72_192.0]
	var a := CropBuilder.build(field, origin)
	var b := CropBuilder.build(field, origin)
	var first := CropBuilder.multimesh(a["rows"])
	var second := CropBuilder.multimesh(b["rows"])
	_check(first.instance_count > 1000 and first.instance_count <= CropBuilder.MAX_PLANTS,
		"crop MultiMesh count is capped (%d / %d)" % [first.instance_count, CropBuilder.MAX_PLANTS])
	var stable: bool = first.instance_count == second.instance_count and a["rows"] == b["rows"]
	for i in mini(12, mini(first.instance_count, second.instance_count)):
		stable = stable and first.get_instance_transform(i).is_equal_approx(second.get_instance_transform(i))
		var p := first.get_instance_transform(i).origin
		stable = stable and p.x >= 0.0 and p.x <= 256.0 and p.z >= 0.0 and p.z <= 256.0
	_check(stable, "crop MultiMesh count and first transforms are deterministic and inside the strip")
	var narrow_strips: Array = []
	for row in 32:
		var y := (float(row) + 0.5) * CropBuilder.ROW_SPACE
		narrow_strips.append([0, 0.0, 0.0, y - 0.2, 256.0, y - 0.2, 0.0, y + 0.2,
			0.0, y + 0.2, 256.0, y - 0.2, 256.0, y + 0.2])
	var capped := CropBuilder.build({"crops": narrow_strips}, [0.0, 0.0])
	_check(CropBuilder.multimesh(capped["rows"]).instance_count == CropBuilder.MAX_PLANTS,
		"crop rows stop at the hard limit")
	field["origin"] = origin
	var built := ChunkBuilder.build(field)
	WorldChunk.prepare(built)
	var chunk := WorldChunk.new()
	root.add_child(chunk)
	chunk.apply(built)
	var crop_batches := 0
	for child in chunk.get_children():
		var mmi := child as MultiMeshInstance3D
		if mmi != null and mmi.material_override == CropBuilder.plant_material():
			crop_batches += int(mmi.multimesh.instance_count == first.instance_count)
	_check(crop_batches == 1, "chunk attaches one crop MultiMesh with the expected instance count")
	chunk.free()
	var bare := CropBuilder.build({"crops": [[6, 0.31] + triangles]}, origin)
	_check(not bare["meshes"].is_empty() and bare["rows"].is_empty(), "ploughed rows retain ground without plants")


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
					if TreeMeshes.is_species(kind):
						var batch := TreeMeshes.batch_key(kind, record[0], record[1], data["origin"])
						counts[batch] = int(counts.get(batch, 0)) + 1
			for batch: int in counts:
				var instances: PackedFloat32Array = buf.get(batch, PackedFloat32Array())
				valid = valid and instances.size() >= int(counts[batch]) * 16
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


func _test_farmland() -> void:
	var plots := {
		0: Rect2(832, 704, 120, 60), 3: Rect2(832, 776, 120, 60), 4: Rect2(832, 848, 120, 60),
		5: Rect2(960, 704, 120, 60), 6: Rect2(960, 776, 120, 60), 7: Rect2(960, 848, 120, 60),
	}
	var areas := {}
	var valid := true
	var crop_batches := 0
	for cx in range(3, 5):
		for cz in range(2, 4):
			var path := "%s/c_%d_%d.json.gz" % [CHUNKS, cx, cz]
			var raw := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
			var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
			if not parsed is Dictionary:
				valid = false
				continue
			var data: Dictionary = parsed
			var origin := Vector2(cx, cz) * 256.0
			for strip: Array in data.get("crops", []):
				var crop_id := int(strip[0])
				if not plots.has(crop_id):
					valid = false
					continue
				var bounds: Rect2 = plots[crop_id]
				for i in range(2, strip.size(), 6):
					var a := Vector2(strip[i], strip[i + 1])
					var b := Vector2(strip[i + 2], strip[i + 3])
					var c := Vector2(strip[i + 4], strip[i + 5])
					for p: Vector2 in [a, b, c]:
						valid = valid and Rect2(0, 0, 256, 256).grow(0.01).has_point(p)
						valid = valid and bounds.grow(0.01).has_point(p + origin)
					areas[crop_id] = float(areas.get(crop_id, 0.0)) + absf((b - a).cross(c - a)) * 0.5
			var built := ChunkBuilder.build(data)
			WorldChunk.prepare(built)
			var chunk := WorldChunk.new()
			root.add_child(chunk)
			chunk.apply(built)
			for child in chunk.get_children():
				var mmi := child as MultiMeshInstance3D
				if mmi != null and mmi.material_override == CropBuilder.plant_material():
					crop_batches += int(mmi.multimesh.instance_count > 0)
			chunk.free()
	WorldChunk.free_shared()
	for crop_id: int in plots:
		valid = valid and is_equal_approx(float(areas.get(crop_id, 0.0)), 7200.0)
	_check(valid, "farmland contains all six 120 x 60 m crop strips with chunk-local triangles")
	_check(crop_batches == 4, "all four farmland chunks attach a crop MultiMesh")
