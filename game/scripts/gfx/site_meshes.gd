extends RefCounted

const BRANDS := {
	"fuel": [
		["Patriotex", Color("#a02539"), Color("#faf0ed"), ["Unleaded  5.79", "Diesel  5.89", "Air / Water", "Car Wash", "Road snacks", "Coffee to go"], ["wings", Color("#691b30"), Color("#fff4ec"), Color("#ffc0b8"), 1.45]],
		["Mussel", Color("#167570"), Color("#a4dfd6"), ["Unleaded  5.79", "Diesel  5.89", "Air / Water", "Car Wash", "Road snacks", "Coffee to go"], ["mussel", Color("#6cc4b8"), Color("#142634"), Color("#537d8e"), 1.45]],
		["Paliwex", Color("#584575"), Color("#efbd66"), ["Unleaded  5.79", "Diesel  5.89", "Air / Water", "Car Wash", "Road snacks", "Coffee to go"], ["diamond", Color("#392c51"), Color("#efbd66"), Color("#fff0cf"), 1.45]],
		["Łukasiewicz", Color("#315780"), Color("#ecad86"), ["Unleaded  5.79", "Diesel  5.89", "Air / Water", "Car Wash", "Road snacks", "Coffee to go"], ["bars", Color("#233954"), Color("#ecad86"), Color("#fff0e2"), 1.45]],
		["Naftopol", Color("#4b5840"), Color("#d6e0a2"), ["Unleaded  5.79", "Diesel  5.89", "Air / Water", "Car Wash", "Road snacks", "Coffee to go"], ["rings", Color("#323f2b"), Color("#d6e0a2"), Color("#f1f1d2"), 1.45]],
	],
	"convenience": ["Wężyk", Color("#23764e"), Color("#d5e889"), ["Snacks for the road", "One more coffee"], ["snake", Color("#164d48"), Color("#c2e67b"), Color("#214840"), 1.25]],
	"discount": ["Rynnica", Color("#285e78"), Color("#98d6ed"), ["Big shop. Small bill.", "Trolleys"], ["rain", Color("#233d57"), Color("#b6eaf5"), Color("#6aa9cb"), 2.45]],
	"supermarket": ["Rumianek", Color("#563a66"), Color("#f5d477"), ["Fresh produce", "Daily essentials"], ["chamomile", Color("#40294e"), Color("#fff9ee"), Color("#f0bd43"), 1.65]],
	"grocery": ["Corner Pantry", Color("#456750"), Color("#f0e2b6"), ["Fresh produce", "Daily essentials"]],
	"kiosk": ["Punkt Pop", Color("#3d604c"), Color("#f2d89e"), ["News & tickets", "Cold drinks"]],
	"pharmacy": ["Green Cross Pharmacy", Color("#285f49"), Color("#a5edb2"), ["Open today", "Health essentials"]],
	"bakery": ["Crust & Crumb", Color("#81472d"), Color("#f4cd91"), ["Fresh bread", "Warm rolls"]],
	"liquor": ["Bottles 24h", Color("#594356"), Color("#f6cb80"), ["Open 24 hours", "Wine & spirits"]],
	"mobile": ["Pocket Signal", Color("#385573"), Color("#9de1e0"), ["Phones & repairs", "Chargers here"]],
	"hairdresser": ["The Fringe", Color("#784453"), Color("#ffd6cf"), ["Walk-ins welcome", "Cuts & colour"]],
	"ads": [
		["SofaBarge", Color("#362e63"), Color("#f8c575"), "Sit down. You've peaked.", -1.0],
		["Turnip Pop", Color("#28605c"), Color("#f5dd9c"), "Now with fewer turnips.", 1.0],
		["Nap Bureau", Color("#823e54"), Color("#ffe4aa"), "Put tomorrow on hold.", -1.0],
	],
}

const PLASTER := Color("#b5ab94")
const ROOF := Color("#575957")
const STEEL := Color("#50585a")
const FRAME := Color("#343d41")
const GLASS := Color("#455d6c")
const GLASS_LIGHT := Color("#748c95")
const CONCRETE := Color("#9c9b92")
const ASPHALT := Color("#555755")
const MARKING := Color("#e0dcd0")
const TEXT := Color("#fff3da")

class Batch:
	var shell := Buffer.new()
	var detail := Buffer.new()
	var leds := Buffer.new()
	var colliders: Array[Dictionary] = []
	var signs: Array[Dictionary] = []
	var spots: Array[Transform3D] = []
	var occluders: Array[Dictionary] = []
	var pads := PackedFloat32Array()
	var placement := Transform3D.IDENTITY

	func box(at: Vector3, size: Vector3, color: Color, solid: bool = false, masonry: bool = false) -> void:
		var transform := placement.translated_local(at)
		var buffer := shell if masonry else detail
		buffer.box(transform, size, color)
		if solid:
			var scale := transform.basis.get_scale()
			colliders.append({"transform": transform.orthonormalized(), "size": size if scale.is_equal_approx(Vector3.ONE) else size * scale})
		if solid and masonry and at.y - size.y * 0.5 < 1.2 and size.y >= 1.5:
			_occlude(transform, PackedVector3Array([
				Vector3(-size.x, 0, -size.z) * 0.5, Vector3(size.x, 0, -size.z) * 0.5,
				Vector3(size.x, 0, size.z) * 0.5, Vector3(-size.x, 0, size.z) * 0.5,
			]))

	func pad(at: Vector3, size: Vector2, color: Color) -> void:
		var top := Vector3(0.0, 0.05, 0.0)
		box(at + top - Vector3.UP * 0.45, Vector3(size.x, 0.9, size.y), color)
		var corners: Array[Vector2] = []
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var wp := placement * (at + Vector3(c.x * size.x * 0.5, 0.0, c.y * size.y * 0.5))
			corners.append(Vector2(wp.x, wp.z))
		for tri: Array in [[0, 1, 2], [0, 2, 3]]:
			var p0 := corners[tri[0]]
			var p1 := corners[tri[1]]
			var p2 := corners[tri[2]]
			if (p1 - p0).cross(p2 - p0) < 0.0:
				var sw := p1
				p1 = p2
				p2 = sw
			pads.append_array([p0.x, p0.y, p1.x, p1.y, p2.x, p2.y])

	func led_cross(at: Vector3, size: float) -> void:
		var transform := placement.translated_local(at)
		var phase := fposmod(transform.origin.x * 0.137 + transform.origin.z * 0.291, 1.0)
		var half := size * 0.5
		var arm := size * 0.34
		detail.box(transform, Vector3(0.12, arm, size), FRAME)
		detail.box(transform, Vector3(0.12, size, arm), FRAME)
		detail.box(transform.translated_local(Vector3(0, 0, -half - 0.08)), Vector3(0.06, 0.06, 0.16), FRAME)
		leds.plate(transform, Vector3(0.065, 0, 0), Vector3.FORWARD * half, Vector3.UP * half, phase)
		leds.plate(transform, Vector3(-0.065, 0, 0), Vector3.BACK * half, Vector3.UP * half, phase)

	func _occlude(transform: Transform3D, points: PackedVector3Array) -> void:
		var flat: Array = []
		for local: Vector3 in points:
			var point := transform * local
			flat.append_array([point.x, point.z])
		occluders.append({"r": flat})

	func sign(at: Vector3, caption: String, area: Vector2, color: Color = TEXT) -> void:
		signs.append({"transform": placement.translated_local(at), "text": caption, "area": area, "color": color})

	func top_sign(at: Vector3, caption: String, area: Vector2, color: Color = TEXT) -> void:
		signs.append({"transform": placement * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at), "text": caption, "area": area, "color": color})

	func disk(at: Vector3, radius: Vector2, color: Color, sides: int = 8) -> void:
		detail.polygon(placement, ring(at, radius, sides), Vector3.UP, color)

	func cylinder(at: Vector3, radius: float, height: float, color: Color, sides: int = 8, occludes: bool = false) -> void:
		var base := ring(at, Vector2.ONE * radius, sides)
		prism(base, Vector3.UP * height, color)
		if occludes:
			_occlude(placement, base)

	func prism(base: PackedVector3Array, rise: Vector3, color: Color) -> void:
		var cap := PackedVector3Array()
		var center := Vector3.ZERO
		for point: Vector3 in base:
			cap.append(point + rise)
			center += point
		center = center / float(base.size()) + rise * 0.5
		detail.polygon(placement, base, -rise, color)
		detail.polygon(placement, cap, rise, color)
		for i: int in base.size():
			var j := (i + 1) % base.size()
			detail.polygon(placement, PackedVector3Array([base[i], base[j], cap[j], cap[i]]), (base[i] + cap[j]) * 0.5 - center, color)
		var points := base + cap
		var scale := placement.basis.get_scale()
		if not scale.is_equal_approx(Vector3.ONE):
			for i: int in points.size():
				points[i] *= scale
		colliders.append({"transform": placement.orthonormalized(), "points": points})

	static func ring(at: Vector3, radius: Vector2, sides: int) -> PackedVector3Array:
		var points := PackedVector3Array()
		for i: int in sides:
			var angle := TAU * float(i) / float(sides)
			points.append(at + Vector3(cos(angle) * radius.x, 0, sin(angle) * radius.y))
		return points

	func finish() -> Dictionary:
		return {"walls": shell.arrays(), "details": detail.arrays(), "leds": leds.arrays(), "colliders": colliders, "signs": signs, "spots": spots, "occluders": occluders, "pads": pads}


class Buffer:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var indices := PackedInt32Array()

	func box(transform: Transform3D, size: Vector3, color: Color) -> void:
		var x := Vector3.RIGHT * size.x * 0.5
		var y := Vector3.UP * size.y * 0.5
		var z := Vector3.BACK * size.z * 0.5
		_face(transform, z, x, y, color)
		_face(transform, -z, -x, y, color)
		_face(transform, x, -z, y, color)
		_face(transform, -x, z, y, color)
		_face(transform, y, x, -z, color)
		_face(transform, -y, x, z, color)

	func _face(transform: Transform3D, center: Vector3, across: Vector3, up: Vector3, color: Color) -> void:
		var base := vertices.size()
		var normal := (transform.basis * center).normalized()
		for point: Vector3 in [center - across - up, center - across + up, center + across + up, center + across - up]:
			vertices.append(transform * point)
			normals.append(normal)
			colors.append(color)
			uv.append(Vector2(point.dot(across.normalized()), point.dot(up.normalized()) + up.length()))
			uv2.append(Vector2(11.0, 0.0))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

	func plate(transform: Transform3D, center: Vector3, across: Vector3, up: Vector3, phase: float) -> void:
		var base := vertices.size()
		var normal := (transform.basis * center).normalized()
		var corners := [center - across - up, center - across + up, center + across + up, center + across - up]
		var coords := [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]
		for i: int in 4:
			vertices.append(transform * (corners[i] as Vector3))
			normals.append(normal)
			colors.append(Color(phase, 0.0, 0.0, 1.0))
			uv.append(coords[i])
			uv2.append(Vector2.ZERO)
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

	func polygon(transform: Transform3D, points: PackedVector3Array, outward: Vector3, color: Color) -> void:
		var normal := (points[2] - points[0]).cross(points[1] - points[0]).normalized()
		var reverse := normal.dot(outward) < 0.0
		var base := vertices.size()
		for point: Vector3 in points:
			vertices.append(transform * point)
			normals.append((transform.basis.inverse().transposed() * (-normal if reverse else normal)).normalized())
			colors.append(color)
			uv.append(Vector2.ZERO)
			uv2.append(Vector2.ZERO)
		for i: int in range(1, points.size() - 1):
			indices.append_array(PackedInt32Array([base, base + i + 1, base + i] if reverse else [base, base + i, base + i + 1]))

	func arrays() -> Array:
		if vertices.is_empty():
			return []
		var result: Array = []
		result.resize(Mesh.ARRAY_MAX)
		result[Mesh.ARRAY_VERTEX] = vertices
		result[Mesh.ARRAY_NORMAL] = normals
		result[Mesh.ARRAY_COLOR] = colors
		result[Mesh.ARRAY_TEX_UV] = uv
		result[Mesh.ARRAY_TEX_UV2] = uv2
		result[Mesh.ARRAY_INDEX] = indices
		return result


static func storefront(batch: Batch, width: float, height: float, brand: Dictionary, variant: int) -> void:
	var sx := width / 6.0
	var sy := height / 3.2
	var primary: Color = brand["primary"]
	var accent: Color = brand["accent"]
	var copy: Array = brand["copy"]
	var door_x := 1.65 if variant == 0 else -1.65
	var window_x := -door_x * 0.55
	batch.box(Vector3(0, 1.5 * sy, 0.06), Vector3(width, 3.0 * sy, 0.12), PLASTER)
	glazing(batch, Vector3(window_x * sx, 1.23 * sy, 0.13), Vector2(3.2 * sx, 1.55 * sy), 3)
	glazing(batch, Vector3(door_x * sx, 1.07 * sy, 0.13), Vector2(1.05 * sx, 2.14 * sy), 1)
	batch.box(Vector3((door_x + 0.32) * sx, 1.0 * sy, 0.23), Vector3(0.13 * sx, 0.045 * sy, 0.08), MARKING)
	batch.box(Vector3(0, 2.65 * sy, 0.16), Vector3(width, 0.63 * sy, 0.24), primary)
	batch.box(Vector3(0, 2.31 * sy, 0.23), Vector3(width, 0.10 * sy, 0.46 * minf(sx, 1.0)), accent)
	batch.sign(Vector3(0, 2.65 * sy, 0.29), brand["name"], Vector2(width * 0.73, 0.39 * sy))
	if brand["cross"]:
		batch.box(Vector3(-2.62 * sx, 2.65 * sy, 0.29), Vector3(0.38 * sx, 0.13 * sy, 0.045), accent)
		batch.box(Vector3(-2.62 * sx, 2.65 * sy, 0.29), Vector3(0.13 * sx, 0.40 * sy, 0.046), accent)
		batch.led_cross(Vector3(width * 0.5 - 0.3, 2.62 * sy, 0.25 + 0.425), 0.85)
	for i: int in 2:
		var px := (window_x + (float(i) - 0.5) * 1.08) * sx
		batch.box(Vector3(px, 1.01 * sy, 0.226), Vector3(0.83 * sx, 0.52 * sy, 0.02), primary if i == 0 else FRAME)
		batch.sign(Vector3(px, 1.01 * sy, 0.238), copy[i], Vector2(0.73 * sx, 0.19 * sy), accent)
	batch.box(Vector3(0, 0.09 * sy, 0.115), Vector3(width, 0.18 * sy, 0.23), CONCRETE, true)
	if brand.has("mark") and not brand["mark"].is_empty() and brand["mark"][0] == "snake":
		batch.top_sign(Vector3(0, 2.967 * sy, 0.16), brand["name"], Vector2(width * 0.7, 0.20))
	if brand["mark"].size() > 0 and brand["mark"][0] == "chamomile":
		var mark: Array = brand["mark"].duplicate()
		mark[4] = minf(0.31 * sy, 0.46 * sx)
		var original := batch.placement
		batch.placement = original * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-2.51 * sx, 2.65 * sy, 0.285))
		roof_mark(batch, Vector3.ZERO, mark)
		batch.placement = original


static func roof_mark(batch: Batch, at: Vector3, mark: Array) -> void:
	var ink: Color = mark[2]
	var contrast: Color = mark[3]
	var scale: float = mark[4]
	var layer := Vector3.UP * 0.003
	batch.disk(at, Vector2(1.0, 0.85) * scale, mark[1])
	at += layer
	match mark[0]:
		"snake":
			var trail: Array[Vector2] = [Vector2(-0.70, 0.45), Vector2(0.25, 0.36), Vector2(0.51, 0.11), Vector2(-0.36, -0.02), Vector2(-0.51, -0.32), Vector2(0.26, -0.43)]
			for i: int in trail.size() - 1:
				var start := trail[i]
				var end := trail[i + 1]
				var across := (end - start).normalized().orthogonal()
				var width := 0.09 if i > 0 else 0.025
				_mark_polygon(batch, at + layer * i, scale, ink, [start - across * width, end - across * 0.11, end + across * 0.11, start + across * width])
				batch.disk(at + layer * (i + 0.5) + Vector3(end.x, 0, end.y) * scale, Vector2.ONE * 0.11 * scale, ink, 6)
			batch.disk(at + layer * 6.0 + Vector3(0.30, 0, -0.43) * scale, Vector2(0.26, 0.17) * scale, ink, 6)
			batch.disk(at + layer * 7.0 + Vector3(0.43, 0, -0.46) * scale, Vector2.ONE * 0.051 * scale, contrast, 6)
		"rain":
			_mark_polygon(batch, at, scale, contrast, [Vector2(-0.79, 0.21), Vector2(0.75, 0.21), Vector2(0.54, 0.51), Vector2(-0.56, 0.51)])
			for x: float in [-0.48, 0.0, 0.48]:
				_mark_polygon(batch, at, scale, ink, [Vector2(x, -0.61), Vector2(x + 0.14, -0.27), Vector2(x, -0.13), Vector2(x - 0.14, -0.27)])
		"wings":
			for side: float in [-1.0, 1.0]:
				_mark_polygon(batch, at, scale, ink, [Vector2(side * 0.08, 0.21), Vector2(side * 0.27, -0.32), Vector2(side * 0.82, -0.45), Vector2(side * 0.58, -0.13)])
			_mark_polygon(batch, at, scale, contrast, [Vector2(-0.16, 0.14), Vector2(0, -0.14), Vector2(0.16, 0.14), Vector2(0, 0.53)])
		"mussel":
			_mark_polygon(batch, at, scale, ink, [Vector2(-0.80, 0.02), Vector2(-0.31, -0.32), Vector2(0.35, -0.44), Vector2(0.76, -0.18), Vector2(0.78, 0.17), Vector2(0.39, 0.40), Vector2(-0.23, 0.32)])
			_mark_polygon(batch, at + layer, scale, contrast, [Vector2(-0.49, 0.01), Vector2(0.28, -0.29), Vector2(0.58, -0.16)])
		"diamond":
			_mark_polygon(batch, at, scale, ink, [Vector2(0, -0.67), Vector2(0.66, 0), Vector2(0, 0.67), Vector2(-0.66, 0)])
			_mark_polygon(batch, at + layer, scale, contrast, [Vector2(0, -0.29), Vector2(0.29, 0), Vector2(0, 0.29), Vector2(-0.29, 0)])
		"bars":
			for i: int in 3:
				var x := float(i - 1) * 0.42
				var top := 0.04 - 0.27 * i
				_mark_polygon(batch, at, scale, ink, [Vector2(x - 0.13, top + 0.09), Vector2(x + 0.13, top), Vector2(x + 0.13, 0.48), Vector2(x - 0.13, 0.48)])
		"rings":
			batch.disk(at, Vector2(0.67, 0.57) * scale, ink)
			batch.disk(at + layer, Vector2(0.46, 0.36) * scale, mark[1])
			batch.disk(at + layer * 2.0, Vector2.ONE * 0.21 * scale, contrast)
		"chamomile":
			for i: int in 9:
				var angle := TAU * float(i) / 9.0
				var direction := Vector2(cos(angle), sin(angle))
				var across := direction.orthogonal() * 0.095
				_mark_polygon(batch, at, scale, ink, [direction * 0.20, direction * 0.48 + across, direction * 0.73, direction * 0.48 - across])
			var rim := Batch.ring(at + layer, Vector2.ONE * 0.26 * scale, 8)
			var crown := Batch.ring(at + Vector3.UP * 0.10 * scale, Vector2.ONE * 0.14 * scale, 8)
			batch.detail.polygon(batch.placement, crown, Vector3.UP, contrast.lightened(0.15))
			for i: int in rim.size():
				var next := (i + 1) % rim.size()
				batch.detail.polygon(batch.placement, PackedVector3Array([rim[i], rim[next], crown[next], crown[i]]), Vector3.UP, contrast)


static func _mark_polygon(batch: Batch, at: Vector3, scale: float, color: Color, outline: Array[Vector2]) -> void:
	var points := PackedVector3Array()
	for point: Vector2 in outline:
		points.append(at + Vector3(point.x, 0, point.y) * scale)
	batch.detail.polygon(batch.placement, points, Vector3.UP, color)


static func glazing(batch: Batch, at: Vector3, size: Vector2, panes: int) -> void:
	batch.box(at, Vector3(size.x, size.y, 0.1), FRAME)
	var pitch := size.x / float(panes)
	for i: int in panes:
		var x := (float(i) + 0.5) * pitch - size.x * 0.5
		batch.box(at + Vector3(x, 0, 0.06), Vector3(pitch * 0.91, size.y * 0.91, 0.024), GLASS)
		batch.box(at + Vector3(x, size.y * 0.28, 0.074), Vector3(pitch * 0.91, size.y * 0.075, 0.01), GLASS_LIGHT)


static func billboard(batch: Batch, width: float, height: float, center: Vector3, ad: Array) -> void:
	var primary: Color = ad[1]
	var accent: Color = ad[2]
	var side: float = ad[4]
	batch.box(center, Vector3(width, height, 0.18), STEEL, true)
	batch.box(center + Vector3(0, 0, 0.105), Vector3(width * 0.96, height * 0.92, 0.035), primary)
	batch.box(center + Vector3(width * 0.337 * side, 0, 0.13), Vector3(width * 0.255, height * 0.84, 0.02), accent)
	batch.box(center + Vector3(-width * 0.126 * side, -height * 0.31, 0.13), Vector3(width * 0.62, height * 0.105, 0.02), accent)
	batch.sign(center + Vector3(width * 0.337 * side, 0, 0.145), ad[0], Vector2(width * 0.23, height * 0.22), primary)
	batch.sign(center + Vector3(-width * 0.126 * side, height * 0.07, 0.145), ad[3], Vector2(width * 0.61, height * 0.35))


static func label(record: Dictionary) -> Label3D:
	var node := Label3D.new()
	var area: Vector2 = record["area"]
	var caption: String = record["text"]
	node.text = caption
	node.font_size = 64
	var font := ThemeDB.fallback_font
	node.font = font
	var text_size := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, node.font_size)
	node.pixel_size = minf(area.x / maxf(text_size.x, 1.0), area.y / maxf(text_size.y, 1.0))
	node.outline_size = 0
	node.modulate = record["color"]
	node.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	node.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
	node.shaded = true
	node.double_sided = false
	node.transform = record["transform"]
	return node
