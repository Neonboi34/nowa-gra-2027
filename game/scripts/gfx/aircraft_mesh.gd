class_name AircraftMesh
extends RefCounted

const S := 1.5
const CG_Y := 1.0
const PROP_Y := 0.95
const PROP_Z := -2.55
const PROP_R := 0.78
const NOSE_WHEEL := Vector3(0.0, 0.28, -1.45)
const MAIN_WHEEL := Vector3(1.15, 0.33, 0.4)
const NOSE_R := 0.28
const MAIN_R := 0.33
const HELI_S := 1.4

const WHITE := Color(0.92, 0.91, 0.86)
const GLASS := Color(0.16, 0.22, 0.3)
const DARK := Color(0.14, 0.14, 0.15)
const GREY := Color(0.55, 0.57, 0.6)

static var _cache: Dictionary = {}


class Buf:
	extends RefCounted
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

	func tri(a: Vector3, b: Vector3, d: Vector3, col: Color) -> void:
		var nn := (b - a).cross(d - a)
		if nn.length_squared() < 1e-12:
			return
		nn = nn.normalized()
		v.append(a)
		v.append(d)
		v.append(b)
		for i in 3:
			n.append(nn)
			c.append(col)

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color) -> void:
		tri(a, b, d, col)
		tri(a, d, e, col)

	func box(ctr: Vector3, size: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
		var h := size * 0.5
		var p: Array[Vector3] = []
		for i in 8:
			var sx := 1.0 if (i & 1) != 0 else -1.0
			var sy := 1.0 if (i & 2) != 0 else -1.0
			var sz := 1.0 if (i & 4) != 0 else -1.0
			p.append(ctr + basis * Vector3(h.x * sx, h.y * sy, h.z * sz))
		quad(p[1], p[5], p[7], p[3], col)
		quad(p[0], p[2], p[6], p[4], col)
		quad(p[2], p[3], p[7], p[6], col)
		quad(p[0], p[4], p[5], p[1], col)
		quad(p[4], p[6], p[7], p[5], col)
		quad(p[0], p[1], p[3], p[2], col)

	func beam(a: Vector3, b: Vector3, thick: float, col: Color) -> void:
		var d := b - a
		var len := d.length()
		if len < 0.001:
			return
		var zaxis := d / len
		var ref := Vector3.UP if absf(zaxis.y) < 0.9 else Vector3.RIGHT
		var xaxis := ref.cross(zaxis).normalized()
		var yaxis := zaxis.cross(xaxis)
		box((a + b) * 0.5, Vector3(thick, thick, len), col, Basis(xaxis, yaxis, zaxis))

	func cyl(ctr: Vector3, axis: Vector3, radius: float, width: float, col: Color, col2: Color, sides := 20) -> void:
		var ax := axis.normalized()
		var ref := Vector3.UP if absf(ax.y) < 0.9 else Vector3.FORWARD
		var u := ref.cross(ax).normalized()
		var w := ax.cross(u)
		var h := ax * width * 0.5
		for i in sides:
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var p0 := (u * cos(a0) + w * sin(a0)) * radius
			var p1 := (u * cos(a1) + w * sin(a1)) * radius
			quad(ctr + p0 - h, ctr + p1 - h, ctr + p1 + h, ctr + p0 + h, col)
			tri(ctr + h, ctr + p0 + h, ctr + p1 + h, col2)
			tri(ctr - h, ctr + p1 - h, ctr + p0 - h, col2)

	func prism(ring_a: Array, ring_b: Array, col: Color) -> void:
		var na := ring_a.size()
		for i in na:
			var j := (i + 1) % na
			quad(ring_a[i], ring_a[j], ring_b[j], ring_b[i], col)
		for i in range(1, na - 1):
			tri(ring_a[0], ring_a[i + 1], ring_a[i], col)
			tri(ring_b[0], ring_b[i], ring_b[i + 1], col)

	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		var m := ArrayMesh.new()
		if v.size() > 0:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m


static func P(x: float, y: float, z: float) -> Vector3:
	return Vector3(x * S, (y - CG_Y) * S, z * S)


static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.75
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func disc_material(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.85, 0.88, 0.9, alpha)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func shadow_material() -> StandardMaterial3D:
	var key := "shadow_mat"
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.0, 0.0, 0.0, 0.34)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 2
	_cache[key] = m
	return m


static func _loft(b: Buf, st: Array, body: Color, accent: Color, sides := 20) -> void:
	var rings: Array = []
	for s: Array in st:
		var ring: Array = []
		for k in sides:
			var a := TAU * float(k) / float(sides) + PI / float(sides)
			var cx := cos(a)
			var sy := sin(a)
			var px := signf(cx) * pow(absf(cx), 0.7) * float(s[1])
			var py := signf(sy) * pow(absf(sy), 0.7) * float(s[2])
			ring.append(P(px, float(s[3]) + py, float(s[0])))
		rings.append(ring)
	for i in range(rings.size() - 1):
		var ra: Array = rings[i]
		var rb: Array = rings[i + 1]
		var cowl: bool = float(st[i][0]) < -1.45
		for k in sides:
			var j := (k + 1) % sides
			var a := TAU * (float(k) + 0.5) / float(sides) + PI / float(sides)
			var col := accent if (cowl or sin(a) < -0.3) else body
			b.quad(ra[k], rb[k], rb[j], ra[j], col)
	var first: Array = rings[0]
	var last: Array = rings[rings.size() - 1]
	for k in range(1, sides - 1):
		b.tri(first[0], first[k], first[k + 1], accent)
		b.tri(last[0], last[k + 1], last[k], body)


static func _wing_half(b: Buf, side: float, x0: float, x1: float, le0: float, te0: float, le1: float, te1: float,
		y0: float, y1: float, t0: float, t1: float, col: Color, tip: Color) -> void:
	var a: Array = [P(side * x0, y0 + t0, le0), P(side * x0, y0 + t0, te0), P(side * x0, y0 - t0, te0), P(side * x0, y0 - t0, le0)]
	var c: Array = [P(side * x1, y1 + t1, le1), P(side * x1, y1 + t1, te1), P(side * x1, y1 - t1, te1), P(side * x1, y1 - t1, le1)]
	if side < 0.0:
		a.reverse()
		c.reverse()
	b.prism(a, c, col)
	if tip != col:
		b.box(P(side * (x1 + 0.03), y1, (le1 + te1) * 0.5), Vector3(0.06, t1 * 2.0 + 0.02, te1 - le1) * S, tip)


static func _prop(b: Buf, col: Color) -> void:
	var tip := Color(0.9, 0.78, 0.2)
	for sgn in [-1.0, 1.0]:
		b.box(Vector3(0.0, sgn * PROP_R * 0.5 * S, 0.0), Vector3(0.07, PROP_R * S, 0.015), col)
		b.box(Vector3(0.0, sgn * PROP_R * 0.92 * S, 0.0), Vector3(0.075, PROP_R * 0.16 * S, 0.016), tip)
	b.box(Vector3.ZERO, Vector3(0.16, 0.16, 0.12) * S, DARK)


static func plane_parts(style: Dictionary) -> Dictionary:
	var key := "plane_%s_%s_%s" % [style.get("body", WHITE).to_html(), style.get("accent", Color.RED).to_html(), style.get("duster", false)]
	if _cache.has(key):
		return _cache[key]
	var body: Color = style.get("body", WHITE)
	var accent: Color = style.get("accent", Color(0.78, 0.12, 0.1))
	var hull := Buf.new()
	var stations := [
		[-2.30, 0.28, 0.28, 0.95], [-1.95, 0.50, 0.46, 0.95], [-1.55, 0.56, 0.52, 0.98], [-1.50, 0.60, 0.62, 1.10],
		[-0.80, 0.64, 0.78, 1.35], [0.60, 0.62, 0.74, 1.32], [1.60, 0.50, 0.55, 1.28], [3.20, 0.30, 0.32, 1.27],
		[4.60, 0.16, 0.20, 1.35], [5.00, 0.08, 0.12, 1.40]]
	_loft(hull, stations, body, accent)
	for sgn in [-1.0, 1.0]:
		hull.box(P(sgn * 0.655, 1.55, -0.35), Vector3(0.03, 0.42, 1.55) * S, GLASS)
		hull.box(P(sgn * 0.5, 1.63, 1.0), Vector3(0.03, 0.34, 0.5) * S, GLASS)
	hull.quad(P(-0.44, 1.85, -1.38), P(0.44, 1.85, -1.38), P(0.44, 2.14, -0.82), P(-0.44, 2.14, -0.82), GLASS)
	for sgn in [-1.0, 1.0]:
		_wing_half(hull, sgn, 0.0, 2.6, -0.9, 0.65, -0.82, 0.62, 2.12, 2.14, 0.07, 0.06, body, body)
		_wing_half(hull, sgn, 2.6, 5.5, -0.82, 0.25, -0.62, 0.0, 2.14, 2.22, 0.06, 0.04, body, accent)
		hull.beam(P(sgn * 0.55, 1.05, -0.4), P(sgn * 2.7, 2.1, -0.35), 0.07 * S, GREY)
		hull.beam(P(sgn * 1.2, 1.55, -0.38), P(sgn * 1.2, 2.1, -0.3), 0.04 * S, GREY)
		hull.beam(P(sgn * 0.45, 1.0, 0.3), P(sgn * MAIN_WHEEL.x, MAIN_WHEEL.y + 0.1, MAIN_WHEEL.z), 0.09 * S, GREY)
		_wing_half(hull, sgn, 0.0, 1.7, 4.05, 4.65, 4.15, 4.65, 1.38, 1.4, 0.04, 0.03, body, accent)
		var wc := P(sgn * MAIN_WHEEL.x, MAIN_WHEEL.y, MAIN_WHEEL.z)
		hull.cyl(wc, Vector3.RIGHT, MAIN_R * S, 0.17 * S, DARK, GREY)
	var fin: Array = [P(0.04, 1.3, 3.7), P(0.04, 1.3, 4.85), P(0.04, 2.65, 4.85), P(0.04, 2.65, 4.45)]
	var fin2: Array = [P(-0.04, 1.3, 3.7), P(-0.04, 1.3, 4.85), P(-0.04, 2.65, 4.85), P(-0.04, 2.65, 4.45)]
	fin.reverse()
	hull.prism(fin, fin2, body)
	hull.beam(P(0.0, 0.95, -1.35), P(0.0, NOSE_WHEEL.y + 0.08, NOSE_WHEEL.z), 0.08 * S, GREY)
	hull.box(P(0.0, 1.72, -1.8), Vector3(0.7, 0.05, 0.45) * S, accent)
	if style.get("duster", false):
		hull.box(P(0.0, 1.95, -1.1), Vector3(0.62, 0.34, 0.7) * S, Color(0.85, 0.62, 0.12))
		hull.beam(P(-4.6, 1.95, 0.62), P(4.6, 1.95, 0.62), 0.05 * S, DARK)
	var elev := Buf.new()
	elev.box(Vector3(0.0, 0.0, 0.225 * S), Vector3(3.3, 0.04, 0.45) * S, accent)
	var rud := Buf.new()
	rud.box(Vector3(0.0, 0.65 * S, 0.2 * S), Vector3(0.05, 1.3, 0.42) * S, accent)
	var ail := Buf.new()
	ail.box(Vector3(0.0, 0.0, 0.12 * S), Vector3(2.7, 0.035, 0.26) * S, accent)
	var blades := Buf.new()
	_prop(blades, DARK)
	var nose := Buf.new()
	nose.cyl(Vector3.ZERO, Vector3.RIGHT, NOSE_R * S, 0.13 * S, DARK, GREY)
	var parts := {"hull": hull.mesh(), "elevator": elev.mesh(), "rudder": rud.mesh(), "aileron": ail.mesh(), "blades": blades.mesh(), "nose": nose.mesh()}
	_cache[key] = parts
	return parts


static func disc_mesh(radius: float, segs := 40) -> ArrayMesh:
	var key := "disc_%.2f" % radius
	if _cache.has(key):
		return _cache[key]
	var b := Buf.new()
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		b.tri(Vector3.ZERO, Vector3(cos(a0), sin(a0), 0.0) * radius, Vector3(cos(a1), sin(a1), 0.0) * radius, Color(1, 1, 1))
	var m := b.mesh()
	_cache[key] = m
	return m


static func plane_shadow() -> ArrayMesh:
	if _cache.has("plane_shadow"):
		return _cache["plane_shadow"]
	var b := Buf.new()
	var up := Color(0, 0, 0)
	b.quad(Vector3(-0.42, 0.0, -2.4) * S, Vector3(-0.42, 0.0, 4.6) * S, Vector3(0.42, 0.0, 4.6) * S, Vector3(0.42, 0.0, -2.4) * S, up)
	b.quad(Vector3(-5.5, 0.0, -0.85) * S, Vector3(-5.5, 0.0, 0.25) * S, Vector3(5.5, 0.0, 0.25) * S, Vector3(5.5, 0.0, -0.85) * S, up)
	b.quad(Vector3(-1.7, 0.0, 4.1) * S, Vector3(-1.7, 0.0, 4.95) * S, Vector3(1.7, 0.0, 4.95) * S, Vector3(1.7, 0.0, 4.1) * S, up)
	var m := b.mesh()
	_cache["plane_shadow"] = m
	return m


static func heli_shadow() -> ArrayMesh:
	if _cache.has("heli_shadow"):
		return _cache["heli_shadow"]
	var b := Buf.new()
	var up := Color(0, 0, 0)
	var h := HELI_S
	b.quad(Vector3(-0.8, 0.0, -1.7) * h, Vector3(-0.8, 0.0, 1.0) * h, Vector3(0.8, 0.0, 1.0) * h, Vector3(0.8, 0.0, -1.7) * h, up)
	b.quad(Vector3(-0.12, 0.0, 1.0) * h, Vector3(-0.12, 0.0, 5.2) * h, Vector3(0.12, 0.0, 5.2) * h, Vector3(0.12, 0.0, 1.0) * h, up)
	var segs := 14
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		b.tri(Vector3.ZERO, Vector3(cos(a0), 0.0, sin(a0)) * 2.9 * h, Vector3(cos(a1), 0.0, sin(a1)) * 2.9 * h, up)
	var m := b.mesh()
	_cache["heli_shadow"] = m
	return m


static func heli_parts(style: Dictionary) -> Dictionary:
	var key := "heli_%s_%s" % [style.get("body", WHITE).to_html(), style.get("accent", Color.RED).to_html()]
	if _cache.has(key):
		return _cache[key]
	var body: Color = style.get("body", Color(0.82, 0.84, 0.86))
	var accent: Color = style.get("accent", Color(0.2, 0.3, 0.55))
	var h := HELI_S
	var hull := Buf.new()
	var st := [[-1.7, 0.1, 0.12, 1.0], [-1.3, 0.6, 0.55, 1.1], [-0.4, 0.82, 0.78, 1.25], [0.6, 0.78, 0.7, 1.25], [1.2, 0.35, 0.35, 1.3], [1.5, 0.14, 0.18, 1.35]]
	var rings: Array = []
	for s: Array in st:
		var ring: Array = []
		for k in 8:
			var a := TAU * float(k) / 8.0 + PI / 8.0
			ring.append(Vector3(cos(a) * float(s[1]), float(s[3]) + sin(a) * float(s[2]), float(s[0])) * h)
		rings.append(ring)
	for i in range(rings.size() - 1):
		for k in 8:
			var j := (k + 1) % 8
			var a := TAU * (float(k) + 0.5) / 8.0 + PI / 8.0
			hull.quad(rings[i][k], rings[i + 1][k], rings[i + 1][j], rings[i][j], accent if sin(a) < -0.2 else body)
	hull.quad(Vector3(-0.5, 1.34, -1.2) * h, Vector3(0.5, 1.34, -1.2) * h, Vector3(0.62, 1.55, -0.55) * h, Vector3(-0.62, 1.55, -0.55) * h, GLASS)
	for sgn in [-1.0, 1.0]:
		hull.box(Vector3(sgn * 0.8, 1.35, -0.2) * h, Vector3(0.03, 0.4, 0.9) * h, GLASS)
		hull.beam(Vector3(sgn * 0.7, 0.35, -0.9) * h, Vector3(sgn * 0.7, 0.35, 0.8) * h, 0.07 * h, DARK)
		hull.beam(Vector3(sgn * 0.5, 0.85, -0.6) * h, Vector3(sgn * 0.7, 0.38, -0.6) * h, 0.05 * h, GREY)
		hull.beam(Vector3(sgn * 0.5, 0.85, 0.45) * h, Vector3(sgn * 0.7, 0.38, 0.45) * h, 0.05 * h, GREY)
	hull.beam(Vector3(0.0, 1.3, 1.4) * h, Vector3(0.0, 1.35, 5.0) * h, 0.2 * h, body)
	hull.box(Vector3(0.0, 1.75, 5.0) * h, Vector3(0.04, 0.8, 0.5) * h, accent)
	hull.box(Vector3(0.0, 1.42, 4.8) * h, Vector3(0.9, 0.04, 0.35) * h, accent)
	hull.box(Vector3(0.0, 2.05, 0.0) * h, Vector3(0.22, 0.4, 0.22) * h, DARK)
	var rotor := Buf.new()
	for k in 2:
		rotor.box(Vector3.ZERO, Vector3(5.8, 0.025, 0.2) * h, DARK, Basis(Vector3.UP, PI * 0.5 * float(k)))
	var tail := Buf.new()
	tail.box(Vector3.ZERO, Vector3(0.03, 1.0, 0.1) * h, DARK)
	tail.box(Vector3.ZERO, Vector3(0.03, 0.1, 1.0) * h, DARK)
	var parts := {"hull": hull.mesh(), "rotor": rotor.mesh(), "tail": tail.mesh()}
	_cache[key] = parts
	return parts
