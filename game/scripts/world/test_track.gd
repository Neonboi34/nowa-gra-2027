extends RefCounted

const CENTER := Vector2(11590, 1736)
const TEST_CENTER := Vector2(256, 1405)
const HALF := 84.0
const RADIUS := 38.0
const WIDTH := 8.0
const PIT := Rect2(-62, -30, 82, 26)
const ENTRY := Rect2(-13, -105, 10, 59)
const STATION := CENTER + Vector2(-48, -12)
const PAD := CENTER + Vector2(-48, -38)

const COURSE := Rect2(-104, 1, 208, 28)
const GRAVEL := Rect2(-55, 22, 105, 7)
const LANES := [4.5, 11.5, 18.5, 25.5]
const TITLES := ["1   Progi i fale", "2   Skoki  0,6 / 1,2 / 2 m", "3   Wzniesienie 3 m i trawers", "4   Hamowanie na szutrze"]
# Each cross-section stores distance along X and heights at the two shoulders.
# The same breakpoints drive terrain sampling and road triangulation.
const PROFILES := [
	[Vector3(-60,0,0), Vector3(-59,0.12,0.12), Vector3(-58,0,0),
	Vector3(-48,0,0), Vector3(-47,0.22,0.22), Vector3(-46,0,0),
	Vector3(-36,0,0), Vector3(-34,0.4,0.4), Vector3(-32,0,0),
	Vector3(-15,0,0), Vector3(-12,0.5,0.5), Vector3(-9,0,0), Vector3(-6,0.5,0.5),
	Vector3(-3,0,0), Vector3(0,0.5,0.5), Vector3(3,0,0), Vector3(6,0.5,0.5), Vector3(9,0,0),
	Vector3(25,0,0), Vector3(27,0.45,0), Vector3(29,0,0), Vector3(31,0,0.45),
	Vector3(33,0,0), Vector3(35,0.45,0), Vector3(37,0,0), Vector3(39,0,0.45), Vector3(41,0,0)],
	[Vector3(-53,0,0), Vector3(-48,0.6,0.6), Vector3(-45,0,0),
	Vector3(-7,0,0), Vector3(0,1.2,1.2), Vector3(4,0,0),
	Vector3(40,0,0), Vector3(48,2,2), Vector3(54,0,0)],
	[Vector3(-64,0,0), Vector3(-34,3,3), Vector3(-24,3,3), Vector3(-9,0,0),
	Vector3(8,0,0), Vector3(16,0.8,0), Vector3(32,0.8,0), Vector3(40,0,0),
	Vector3(48,0,0.8), Vector3(64,0,0.8), Vector3(72,0,0)]
]

static func relief(x: float, z: float) -> float:
	var lane := floori((z - COURSE.position.y) / 7.0)
	if lane < 0 or lane >= PROFILES.size():
		return 0.0
	var rows: Array = PROFILES[lane]
	var dz: float = z - LANES[lane]
	var edge := clampf(3.5 - absf(dz), 0.0, 1.0)
	var a: Vector3 = rows[0]
	if x <= a.x:
		return 0.0
	for i in range(1, rows.size()):
		var b: Vector3 = rows[i]
		if x <= b.x:
			var section := a.lerp(b, (x-a.x)/(b.x-a.x))
			return edge * lerpf(section.y, section.z, clampf(0.5 + dz/5.0, 0, 1))
		a = b
	return 0.0

static func map_lines(center: Vector2) -> Array:
	var loop := PackedVector2Array()
	for side: float in [1.0, -1.0]:
		for i in 25:
			var dir := Vector2.from_angle((i / 24.0 - 0.5) * PI)
			loop.append(center + side * (Vector2(HALF, 0) + dir * RADIUS))
	loop.append(loop[0])
	var start := center + ENTRY.position + Vector2(ENTRY.size.x / 2, 0)
	return [loop, PackedVector2Array([start, start + Vector2(0, ENTRY.size.y + WIDTH)])]

static func paved(p: Vector2, center := CENTER) -> bool:
	var q := p - center
	if absf(q.x) > 130 or absf(q.y) > 105:
		return false
	var d := Vector2(maxf(absf(q.x) - HALF, 0), q.y).length()
	return absf(d - RADIUS) <= WIDTH or COURSE.has_point(q) or PIT.has_point(q) or ENTRY.has_point(q)

# Keep the driving surface and paint in the same streamed layers as other roads.
static func patch(data: Dictionary, center := CENTER) -> void:
	var org := Vector2(data.origin[0], data.origin[1])
	var chunk := Rect2(org - center, Vector2.ONE * data.size)
	if not chunk.intersects(Rect2(-132, -106, 264, 154)):
		return
	for key in ["trees", "props"]:
		data[key] = data.get(key, []).filter(func(item: Array) -> bool:
			var p := Vector2(item[0], item[1]) + org - center
			return not (Rect2(-133, -49, 266, 98).has_point(p) or ENTRY.grow(2).has_point(p)))
	var crops := []
	for strip: Array in data.get("crops", []):
		var kept := strip.slice(0, 2)
		for i in range(2, strip.size(), 6):
			var tri := PackedVector2Array()
			for j in [0, 2, 4]:
				tri.append(Vector2(strip[i+j], strip[i+j+1]) + org - center)
			var box := Rect2(tri[0], Vector2.ZERO).expand(tri[1]).expand(tri[2])
			if not box.intersects(Rect2(-132, -48, 264, 96)) and not box.intersects(ENTRY.grow(1)):
				kept.append_array(strip.slice(i, i+6))
		if kept.size() > 2:
			crops.append(kept)
	data.crops = crops
	var layers: Dictionary = data.layers.duplicate()
	data.layers = layers
	var asphalt: Array = layers.get("parking_asphalt", []).duplicate()
	var paint: Array = layers.get("marks", []).duplicate()
	layers.parking_asphalt = asphalt
	layers.marks = paint
	_rect(asphalt, chunk, ENTRY)
	_rect(asphalt, chunk, PIT)
	if chunk.intersects(COURSE):
		var gravel: Array = layers.get("gravel", []).duplicate()
		layers.gravel = gravel
		_rect(gravel, chunk, GRAVEL)
		for lane in LANES.size():
			var z: float = LANES[lane]
			var x := COURSE.position.x
			if lane < PROFILES.size():
				for row: Vector3 in PROFILES[lane]:
					for edge in [-3.5, -2.5, 2.5]:
						_rect(asphalt, chunk, Rect2(x, z+edge, row.x-x, 5 if edge == -2.5 else 1))
					if row.y + row.z > 0:
						_rect(paint, chunk, Rect2(row.x-0.25, z-2.5, 0.25, 5))
					x = row.x
			else:
				_rect(asphalt, chunk, Rect2(x, z-3.5, GRAVEL.position.x-x, 7))
				x = GRAVEL.end.x
			_rect(asphalt, chunk, Rect2(x, z-3.5, COURSE.end.x-x, 7))
			for start in [-90, 80]:
				var p := Vector2(start,z) - chunk.position
				if chunk.has_point(Vector2(start,z)):
					_quad(paint, p+Vector2(0,-1.6), p+Vector2(0.8,-1.6), p+Vector2(3,0), p+Vector2(2.2,0))
					_quad(paint, p+Vector2(2.2,0), p+Vector2(3,0), p+Vector2(0.8,1.6), p+Vector2(0,1.6))
		for z in [1,8,15,22,29]:
			_rect(paint, chunk, Rect2(-104,z-0.08,208,0.16))
		for x in range(-55, 51, 5):
			_rect(paint, chunk, Rect2(x,23,0.2,1.5 if x%10 == 0 else 0.75))
	for side: float in [-1.0, 1.0]:
		var z := side * RADIUS
		_rect(asphalt, chunk, Rect2(-HALF, z-WIDTH, HALF*2, WIDTH*2))
		for edge: float in [-7.5, 7.5]:
			_rect(paint, chunk, Rect2(-HALF, z+edge, HALF*2, 0.22))
		for x in range(-84, 84, 12):
			_rect(paint, chunk, Rect2(x, z, 5, 0.24))
		# Each bend fits entirely into one chunk on both maps.
		var c := Vector2(side*HALF, 0)
		if chunk.has_point(c):
			for i in 48:
				var a := Vector2.from_angle((i/48.0 - 0.5)*PI) * side
				var b := Vector2.from_angle(((i+1)/48.0 - 0.5)*PI) * side
				_arc(asphalt, c-chunk.position, a, b, 30, 46)
				for r in [30.5, 45.5]:
					_arc(paint, c-chunk.position, a, b, r, r+0.22)
	for i in 16:
		_rect(paint, chunk, Rect2(-28 + i%2, -46+i, 1, 1))
	for x in range(-60, 20, 10):
		_rect(paint, chunk, Rect2(x, -19, 0.2, 12))

static func _rect(out: Array, chunk: Rect2, rect: Rect2) -> void:
	var clipped := chunk.intersection(rect)
	if clipped.has_area():
		var a := clipped.position - chunk.position
		var b := clipped.end - chunk.position
		_quad(out, a, Vector2(b.x,a.y), b, Vector2(a.x,b.y))

static func _arc(out: Array, c: Vector2, a: Vector2, b: Vector2, inner: float, outer: float) -> void:
	_quad(out, c+a*inner, c+a*outer, c+b*outer, c+b*inner)

static func _quad(out: Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	out.append_array([a.x,a.y,d.x,d.y,c.x,c.y,a.x,a.y,c.x,c.y,b.x,b.y])
