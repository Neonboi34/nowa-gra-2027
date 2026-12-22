extends SceneTree

const Pieces := preload("res://scripts/gfx/site_meshes.gd")

var _failures := 0
var _cases := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		_failures += 1


func _inspect(built: Dictionary, label: String, minimum: Vector3, maximum: Vector3) -> void:
	_cases += 1
	var bounds := AABB()
	var has_vertices := false
	var triangles := 0
	var geometry_valid := true
	for key: String in ["walls", "details"]:
		var surface: Array = built[key]
		if surface.is_empty():
			continue
		var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
		geometry_valid = geometry_valid and indices.size() % 3 == 0 and vertices.size() == normals.size()
		for vertex: Vector3 in vertices:
			geometry_valid = geometry_valid and vertex.is_finite()
			bounds = bounds.expand(vertex) if has_vertices else AABB(vertex, Vector3.ZERO)
			has_vertices = true
		for i: int in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= vertices.size():
				geometry_valid = false
				continue
			var winding := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
			geometry_valid = geometry_valid and normals[a].is_finite() and winding.dot(normals[a]) < 0.0
		triangles += floori(indices.size() / 3.0)
	# Facility pads extend to -0.85 m below grade. Check the visible top
	# and the foundation separately so taller buildings still fail.
	var foundation := maxf(-bounds.position.y, 0.0)
	_check(foundation <= 0.851, label + " foundation depth")
	var size := bounds.size
	_check(has_vertices and geometry_valid and triangles > 0 and triangles <= 1400, label + " finite, outward-facing, low-poly mesh")
	_check(size.is_finite() and size.x >= minimum.x and size.y >= minimum.y and size.z >= minimum.z, label + " minimum AABB")
	_check(size.x <= maximum.x and size.y - foundation <= maximum.y and size.z <= maximum.z, label + " maximum AABB")
	var boxes: Array = built["colliders"]
	_check(not boxes.is_empty(), label + " colliders")
	for box: Dictionary in boxes:
		var transform: Transform3D = box["transform"]
		_check(transform.is_finite(), label + " finite collider transform")
		if box.has("points"):
			var points: PackedVector3Array = box["points"]
			_check(points.size() >= 4, label + " convex collider")
			for point: Vector3 in points:
				_check(point.is_finite() and bounds.grow(0.001).has_point(transform * point), label + " convex point in mesh bounds")
		else:
			var extents: Vector3 = box["size"]
			_check(extents.is_finite() and minf(extents.x, minf(extents.y, extents.z)) > 0.0, label + " finite box")
	var signs: Array = built["signs"]
	for sign: Dictionary in signs:
		var transform: Transform3D = sign["transform"]
		var area: Vector2 = sign["area"]
		var caption: String = sign["text"]
		_check(transform.is_finite() and area.is_finite() and minf(area.x, area.y) > 0.0 and not caption.is_empty(), label + " valid sign")
	print("%s | %d triangles | %d colliders | AABB %.2f x %.2f x %.2f m" % [label, triangles, boxes.size(), size.x, size.y, size.z])


func _init() -> void:
	_run.call_deferred()


func _check_font() -> void:
	var label := Pieces.label({"text": "ę ż ł Ł", "area": Vector2.ONE, "color": Color.WHITE, "transform": Transform3D.IDENTITY})
	var font := label.font
	_check(font == ThemeDB.fallback_font, "site labels use the engine fallback font")
	var names: Array[String] = ["ę ż ł Ł"]
	for key: String in Pieces.BRANDS:
		if key in ["fuel", "ads"]:
			for data: Array in Pieces.BRANDS[key]:
				names.append(data[0])
		else:
			names.append(Pieces.BRANDS[key][0])
	for name: String in names:
		for i: int in name.length():
			_check(font.has_char(name.unicode_at(i)), "%s glyph %s" % [font.get_font_name(), name[i]])
	print("Label3D font: %s (%s) | checked %d brand names plus ę ż ł Ł" % [font.get_font_name(), font.get_class(), names.size() - 1])
	label.free()


func _brand_name(kind: String, variant: int) -> String:
	if kind == "fuel":
		return SiteBuilder.fuel_brand(variant)
	if kind in ["billboard", "wall_billboard"]:
		return Pieces.BRANDS["ads"][variant % 3][0]
	if Pieces.BRANDS.has(kind):
		return Pieces.BRANDS[kind][0]
	return "-"


func _run() -> void:
	_check_font()
	var limits := {
		"fuel": [Vector3(17, 3.8, 18), Vector3(25, 4.2, 20)],
		"convenience": [Vector3(5.9, 2.9, 0.25), Vector3(8.5, 3.6, 5.7)],
		"pharmacy": [Vector3(5.9, 2.9, 0.25), Vector3(6.1, 3.3, 1.2)],
		"discount": [Vector3(21, 4.3, 20), Vector3(27, 4.6, 26)],
		"kiosk": [Vector3(3.1, 2.5, 0.25), Vector3(6.1, 3.3, 3.1)],
		"billboard": [Vector3(5.99, 5.09, 0.5), Vector3(6.01, 5.11, 0.55)],
		"wall_billboard": [Vector3(8.99, 3.99, 0.22), Vector3(9.01, 4.01, 0.27)],
		"school": [Vector3(33, 6.5, 29), Vector3(35, 10.1, 31)],
		"hospital": [Vector3(35, 11, 31), Vector3(37, 15.2, 33)],
		"factory": [Vector3(37, 9.5, 28), Vector3(39, 12, 30)],
		"farm": [Vector3(13, 4.4, 11), Vector3(40, 8.1, 32)],
		"monument": [Vector3(5.7, 3, 5.7), Vector3(8.5, 5.8, 8.5)],
		"castle_wall": [Vector3(7.9, 3.7, 4), Vector3(8.1, 3.9, 4.6)],
		"castle_tower": [Vector3(5.3, 5.9, 6), Vector3(5.7, 7, 6.4)],
		"castle_gate": [Vector3(8.1, 6.2, 5), Vector3(8.3, 6.4, 5.7)],
		"castle_keep": [Vector3(8, 7.2, 6.9), Vector3(8.2, 7.4, 7.3)],
		"bus_stop": [Vector3(6.2, 2.6, 2.6), Vector3(7.4, 3.1, 2.8)],
		"car_dealer": [Vector3(19.9, 3.7, 18.9), Vector3(24.1, 4, 19.1)],
		"ptm": [Vector3(27.9, 7.5, 23.9), Vector3(28.1, 8.2, 24.1)],
	}
	var front_limits := [Vector3(5.9, 2.9, 0.25), Vector3(6.1, 3.3, 0.48)]
	for kind: String in SiteBuilder.VARIANTS:
		var extent: Array = limits.get(kind, front_limits)
		var variants := range(SiteBuilder.VARIANTS[kind])
		if kind == "fuel":
			variants.clear()
			for brand: String in SiteBuilder.FUEL_BRANDS:
				for layout: int in SiteBuilder.FUEL_LAYOUTS:
					var variant := SiteBuilder.fuel_variant(brand, layout)
					_check(variant == SiteBuilder.FUEL_BRANDS.find(brand) * 10 + layout and SiteBuilder.fuel_brand(variant) == brand, "fuel encoding round trip")
					variants.append(variant)
		for variant: int in variants:
			var records := [[0, 0, 0.0, kind, variant]]
			var built := SiteBuilder.build(records, 47)
			var brand := _brand_name(kind, variant)
			var label := "kind=%s variant=%d brand=%s" % [kind, variant, brand]
			var bounds := extent
			if kind == "supermarket":
				bounds = [Vector3(16.99, 4.1, 19.99), Vector3(17.01, 4.4, 20.01)] if variant == 0 else [Vector3(8.99, 2.99, 0.45), Vector3(9.01, 3.01, 0.47)]
			_inspect(built, label, bounds[0], bounds[1])
			_check(built == SiteBuilder.build(records, 47), label + " deterministic buffers")
			if kind == "fuel":
				var layout := variant % SiteBuilder.FUEL_VARIANT_STRIDE
				var count := 6 + 3 * (2 + layout % 3) + (4 if layout >= 3 else 0)
				_check(built["colliders"].size() == count, label + " island and wash colliders")
			var spots: Array = built["spots"]
			_check(spots.size() == (6 + 2 * variant if kind == "car_dealer" else 0), label + " parking spot count")
			for spot: Transform3D in spots:
				_check(spot.is_finite() and spot.basis == Basis.IDENTITY and is_equal_approx(spot.origin.z, 6.6), label + " finite aligned parking spot")
			var has_brand_sign := brand == "-"
			for sign: Dictionary in built["signs"]:
				has_brand_sign = has_brand_sign or sign["text"] == brand
			_check(has_brand_sign, label + " brand sign")
			if kind in ["fuel", "convenience", "discount", "school", "hospital", "factory", "car_dealer"] or (kind == "supermarket" and variant == 0):
				var has_top_sign := false
				for sign: Dictionary in built["signs"]:
					var pose: Transform3D = sign["transform"]
					has_top_sign = has_top_sign or pose.basis.z.is_equal_approx(Vector3.UP)
				_check(has_top_sign, label + " top-facing sign")
	for kind: String in SiteBuilder.FRONTS:
		for variant: int in 2:
			if kind == "supermarket" and variant == 0:
				continue
			var built := SiteBuilder.shopfront(Vector3(15, 2, 8), Vector3(15, 2.3, 14), 3.5, kind, variant)
			var label := "mounted kind=%s variant=%d brand=%s" % [kind, variant, _brand_name(kind, variant)]
			_inspect(built, label, Vector3(0.25, 2.9, 5.89), Vector3(1.2 if kind == "pharmacy" else 0.48, 3.3, 5.91))
			_check(built == SiteBuilder.shopfront(Vector3(15, 2, 8), Vector3(15, 2.3, 14), 3.5, kind, variant), label + " deterministic buffers")
	for variant: int in 3:
		var built := SiteBuilder.wall_billboard(Vector3(15, 2, 8), Vector3(15, 2, 20), 8.0, variant)
		_inspect(built, "mounted kind=wall_billboard variant=%d brand=%s" % [variant, _brand_name("wall_billboard", variant)], Vector3(0.22, 3.99, 8.99), Vector3(0.27, 4.01, 9.01))

	var mixed := [[14, 23, 0.7, "fuel", 5], [-2, 9, -1.2, "discount", 1], [0, 4, 0.3, "billboard", 4], [40, 65, 1.1, "car_dealer", 1], [60, 65, 0.2, "castle_tower", 0]]
	var heights := PackedFloat64Array([2.0, 4.5, 8.0, 6.0, 3.0])
	var worker := Thread.new()
	if worker.start(SiteBuilder.build.bind(mixed, 47, heights)) == OK:
		var built: Dictionary = worker.wait_to_finish()
		_check(built == SiteBuilder.build(mixed, 47, heights), "mixed worker batch matches main thread")
		_check(built["walls"] != SiteBuilder.build(mixed, 48, heights)["walls"], "seed changes shell tint")
		var boxes: Array = built["colliders"]
		var first: Transform3D = boxes[0]["transform"]
		_check(first.is_equal_approx(Transform3D(Basis(Vector3.UP, 0.7), Vector3(14, 2, 23)).translated_local(Vector3(-2, 1.625, -5.7))), "record yaw and elevation")
		var parking: Array = built["spots"]
		var spot: Transform3D = parking[0]
		_check(spot.is_equal_approx(Transform3D(Basis(Vector3.UP, 1.1), Vector3(40, 6, 65)).translated_local(Vector3(-3.5 * 2.65, 0, 6.6))), "parking spot inherits record yaw and elevation")
		var parent := Node3D.new()
		root.add_child(parent)
		var scene := SiteBuilder.apply(parent, built)
		if scene == null or scene.get_child_count() < 3:
			parent.free()
			_check(false, "main-thread apply returns a populated site")
			quit(1)
			return
		_check(scene.get_parent() == parent and scene.get_child_count() == 2 + built["signs"].size(), "main-thread apply creates the model, collision body and signs")
		var model := scene.get_child(0) as MeshInstance3D
		var body := scene.get_child(1) as StaticBody3D
		var sign := scene.get_child(2) as Label3D
		_check(model != null and model.mesh.get_surface_count() == 2 and model.mesh.get_aabb().has_volume(), "applied ArrayMesh surfaces")
		_check(body != null and body.get_child_count() == boxes.size(), "applied collision shapes")
		for i: int in boxes.size():
			var collision := body.get_child(i) as CollisionShape3D
			if boxes[i].has("points"):
				_check(collision.shape is ConvexPolygonShape3D and collision.shape.points == boxes[i]["points"], "applied convex collider")
			else:
				_check(collision.shape is BoxShape3D and collision.shape.size == boxes[i]["size"], "applied box collider")
		_check(sign != null and sign.alpha_cut == Label3D.ALPHA_CUT_DISCARD and sign.pixel_size > 0.0, "applied opaque cutout label")
		parent.free()
	else:
		_check(false, "worker thread starts")
	_check(SiteBuilder.fuel_variant("", 0) == -1 and SiteBuilder.fuel_variant(SiteBuilder.FUEL_BRANDS[0], 6) == -1, "invalid fuel encoding")
	var invalid := SiteBuilder.build([[NAN, 0, 0, "fuel", 0], [0, 0, 0, "fuel", 6], [0, 0, 0, "fuel", 19], [0, 0, 0, "fuel", 50], [0, 0, 0, "unknown", 0]])
	_check(invalid["details"].is_empty() and invalid["colliders"].is_empty(), "invalid records leave an empty batch")
	var short_wall := SiteBuilder.shopfront(Vector3.ZERO, Vector3.RIGHT, 1.2, "bakery", 0)
	_check(short_wall["details"].is_empty(), "shopfront skips undersized wall")
	print("Sites: %d cases, %d failures" % [_cases, _failures])
	quit(0 if _failures == 0 else 1)
