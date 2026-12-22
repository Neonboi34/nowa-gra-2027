class_name InteriorMesh
extends RefCounted

enum Pat { PLAIN, HERRING, PLANK, TERRAZZO, TILE, LINO, CONCRETE, STRIPE, FLOWER, GEO, LAMPERIA, BATHTILE, BOARDS, BRICK, GRAIN, FABRIC, RUG, CHECK, GLOSS, METAL }

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var idx := PackedInt32Array()
var xf := Transform3D.IDENTITY
var pat := Pat.PLAIN
var param := 0.0
var y_off := 0.0
var _stack: Array[Transform3D] = []


func is_empty() -> bool:
	return verts.is_empty()


func at(pos: Vector3, yaw := 0.0) -> void:
	xf = Transform3D(Basis(Vector3.UP, yaw), pos)


func at_add(pos: Vector3, yaw := 0.0) -> void:
	_stack.append(xf)
	xf = xf * Transform3D(Basis(Vector3.UP, yaw), pos)


func pop() -> void:
	xf = _stack.pop_back()


func reset() -> void:
	xf = Transform3D.IDENTITY
	pat = Pat.PLAIN
	param = 0.0


func use(p: int, value := 0.0) -> void:
	pat = p as Pat
	param = value


func poly(pts: Array[Vector3], n: Vector3, col: Color, custom: Array[Vector2] = []) -> void:
	var wn := (xf.basis * n).normalized()
	var base := verts.size()
	var count := pts.size()
	var side := wn.abs()
	var axis := 1 if side.y >= side.x and side.y >= side.z else (0 if side.x >= side.z else 2)
	var tag := Vector2(float(pat), param)
	for i in count:
		var p := xf * pts[i]
		verts.append(p)
		norms.append(wn)
		cols.append(col)
		uv2s.append(tag)
		if not custom.is_empty():
			uvs.append(custom[i])
		elif axis == 1:
			uvs.append(Vector2(p.x, p.z))
		elif axis == 0:
			uvs.append(Vector2(p.z, p.y + y_off))
		else:
			uvs.append(Vector2(p.x, p.y + y_off))
	var flip := (verts[base + 1] - verts[base]).cross(verts[base + 2] - verts[base]).dot(wn) > 0.0
	for i in range(1, count - 1):
		idx.append(base)
		idx.append(base + (i + 1 if flip else i))
		idx.append(base + (i if flip else i + 1))


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	poly([a, b, c, d], n, col)


func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var base := verts.size()
	verts.append(a)
	verts.append(b)
	verts.append(c)
	verts.append(d)
	var tag := Vector2(float(pat), param)
	var side := n.abs()
	for i in 4:
		norms.append(n)
		cols.append(col)
		uv2s.append(tag)
	if side.y >= side.x and side.y >= side.z:
		uvs.append(Vector2(a.x, a.z))
		uvs.append(Vector2(b.x, b.z))
		uvs.append(Vector2(c.x, c.z))
		uvs.append(Vector2(d.x, d.z))
	elif side.x >= side.z:
		uvs.append(Vector2(a.z, a.y + y_off))
		uvs.append(Vector2(b.z, b.y + y_off))
		uvs.append(Vector2(c.z, c.y + y_off))
		uvs.append(Vector2(d.z, d.y + y_off))
	else:
		uvs.append(Vector2(a.x, a.y + y_off))
		uvs.append(Vector2(b.x, b.y + y_off))
		uvs.append(Vector2(c.x, c.y + y_off))
		uvs.append(Vector2(d.x, d.y + y_off))
	idx.append(base)
	idx.append(base + 1)
	idx.append(base + 2)
	idx.append(base)
	idx.append(base + 2)
	idx.append(base + 3)


func box(c: Vector3, s: Vector3, col: Color, top := Color(-1, 0, 0), bottom := false) -> void:
	var h := s * 0.5
	var ex := xf.basis.x * h.x
	var ey := xf.basis.y * h.y
	var ez := xf.basis.z * h.z
	var o := xf * c
	var p000 := o - ex - ey - ez
	var p100 := o + ex - ey - ez
	var p010 := o - ex + ey - ez
	var p110 := o + ex + ey - ez
	var p001 := o - ex - ey + ez
	var p101 := o + ex - ey + ez
	var p011 := o - ex + ey + ez
	var p111 := o + ex + ey + ez
	var nx := xf.basis.x.normalized()
	var ny := xf.basis.y.normalized()
	var nz := xf.basis.z.normalized()
	_face(p010, p110, p111, p011, ny, top if top.r >= 0.0 else col)
	_face(p001, p011, p111, p101, nz, col)
	_face(p000, p100, p110, p010, -nz, col)
	_face(p100, p101, p111, p110, nx, col)
	_face(p000, p010, p011, p001, -nx, col)
	if bottom:
		_face(p000, p001, p101, p100, -ny, col)


func soft(c: Vector3, s: Vector3, col: Color, r := 0.08, top := Color(-1, 0, 0)) -> void:
	var h := s * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.9)
	var i := h - Vector3(r, r, r)
	var tc := top if top.r >= 0.0 else col
	poly([c + Vector3(-i.x, h.y, -i.z), c + Vector3(i.x, h.y, -i.z), c + Vector3(i.x, h.y, i.z), c + Vector3(-i.x, h.y, i.z)], Vector3.UP, tc)
	for sz: float in [-1.0, 1.0]:
		poly([c + Vector3(-i.x, -i.y, sz * h.z), c + Vector3(i.x, -i.y, sz * h.z), c + Vector3(i.x, i.y, sz * h.z), c + Vector3(-i.x, i.y, sz * h.z)], Vector3(0, 0, sz), col)
		poly([c + Vector3(-i.x, i.y, sz * h.z), c + Vector3(i.x, i.y, sz * h.z), c + Vector3(i.x, h.y, sz * i.z), c + Vector3(-i.x, h.y, sz * i.z)], Vector3(0, 1, sz), tc.lerp(col, 0.5))
	for sx: float in [-1.0, 1.0]:
		poly([c + Vector3(sx * h.x, -i.y, -i.z), c + Vector3(sx * h.x, -i.y, i.z), c + Vector3(sx * h.x, i.y, i.z), c + Vector3(sx * h.x, i.y, -i.z)], Vector3(sx, 0, 0), col)
		poly([c + Vector3(sx * h.x, i.y, -i.z), c + Vector3(sx * h.x, i.y, i.z), c + Vector3(sx * i.x, h.y, i.z), c + Vector3(sx * i.x, h.y, -i.z)], Vector3(sx, 1, 0), tc.lerp(col, 0.5))
		for sz: float in [-1.0, 1.0]:
			poly([c + Vector3(sx * h.x, -i.y, sz * i.z), c + Vector3(sx * i.x, -i.y, sz * h.z), c + Vector3(sx * i.x, i.y, sz * h.z), c + Vector3(sx * h.x, i.y, sz * i.z)], Vector3(sx, 0, sz), col)
			poly([c + Vector3(sx * h.x, i.y, sz * i.z), c + Vector3(sx * i.x, i.y, sz * h.z), c + Vector3(sx * i.x, h.y, sz * i.z)], Vector3(sx, 1, sz), tc.lerp(col, 0.5))


func cyl(c: Vector3, r_top: float, r_bot: float, h: float, col: Color, sides := 8, top := Color(-1, 0, 0), capped := true) -> void:
	var cap: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		var b := TAU * float(i + 1) / float(sides)
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		var m := (da + db).normalized()
		poly([c + da * r_bot + Vector3(0, -h * 0.5, 0), c + db * r_bot + Vector3(0, -h * 0.5, 0), c + db * r_top + Vector3(0, h * 0.5, 0), c + da * r_top + Vector3(0, h * 0.5, 0)], Vector3(m.x, (r_bot - r_top) / maxf(h, 0.001), m.z), col)
		cap.append(c + da * r_top + Vector3(0, h * 0.5, 0))
	if capped and r_top > 0.005:
		poly(cap, Vector3.UP, top if top.r >= 0.0 else col)


func rod(a: Vector3, b: Vector3, t: float, col: Color) -> void:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	var u := d.cross(up).normalized() * t * 0.5
	var v := d.cross(u).normalized() * t * 0.5
	for pair: Array in [[u, v], [v, -u], [-u, -v], [-v, u]]:
		var p: Vector3 = pair[0]
		var q: Vector3 = pair[1]
		var n: Vector3 = (p + q).normalized()
		poly([a + p - q, b + p - q, b + p + q, a + p + q], p.normalized() if n.length() > 0.0 else Vector3.UP, col)


func ball(c: Vector3, r: float, col: Color, sides := 6, squash := 1.0) -> void:
	cyl(c + Vector3(0, r * 0.55 * squash, 0), r * 0.35, r * 0.87, r * 0.62 * squash, col.lightened(0.08), sides)
	cyl(c, r * 0.87, r * 0.87, r * 0.5 * squash, col, sides, col, false)
	cyl(c - Vector3(0, r * 0.55 * squash, 0), r * 0.87, r * 0.4, r * 0.62 * squash, col.darkened(0.12), sides, col, false)


func flat(c: Vector3, sx: float, sz: float, col: Color, unit_uv := false) -> void:
	var pts: Array[Vector3] = [c + Vector3(-sx * 0.5, 0, -sz * 0.5), c + Vector3(sx * 0.5, 0, -sz * 0.5), c + Vector3(sx * 0.5, 0, sz * 0.5), c + Vector3(-sx * 0.5, 0, sz * 0.5)]
	if unit_uv:
		poly(pts, Vector3.UP, col, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	else:
		poly(pts, Vector3.UP, col)


func commit() -> ArrayMesh:
	if verts.is_empty():
		return null
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
