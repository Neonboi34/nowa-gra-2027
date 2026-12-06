class_name VehicleBody
extends RefCounted

const ARC_STEPS := 4
const DECAL_STEP := 0.006

static var _cache: Dictionary = {}
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/vehicle.gdshader")
	return _mat


static func role_color(role: String, shade: float, lift: float) -> Color:
	match role:
		"paint":
			return Color(shade * 0.5, lift, 0.0, 0.6)
		"paint2":
			return Color(shade * 0.5, lift, 1.0, 0.6)
		"glass":
			return Color(0.10, 0.13, 0.18, 0.2)
		"chrome":
			return Color(0.75, 0.75, 0.75, 0.8)
		"trim":
			return Color(0.08, 0.08, 0.08, 1.0)
		"dark":
			return Color(0.03, 0.03, 0.03, 1.0)
		"light":
			return Color(0.86, 0.86, 0.80, 1.0)
		"red":
			return Color(0.30, 0.06, 0.05, 1.0)
		"amber":
			return Color(0.95, 0.60, 0.10, 1.0)
		"white":
			return Color(0.92, 0.92, 0.90, 1.0)
	if role.begins_with("#"):
		var c := Color.html(role)
		return Color(c.r * shade, c.g * shade, c.b * shade, 1.0)
	return Color(0.5, 0.0, 0.0, 0.6)


static func mesh(model_id: String, livery: String = "", variant: int = 0) -> ArrayMesh:
	var key := "%s|%s|%d" % [model_id, livery, variant]
	if _cache.has(key):
		return _cache[key]
	var parts := VehicleModels.assemble(model_id, livery, variant)
	var m := build(parts["blocks"], parts["decals"])
	_cache[key] = m
	return m


static func build(blocks: Array, decals: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for b in blocks:
		_block(b, verts, norms, cols)
	_decals(decals, verts, norms, cols)
	var m := ArrayMesh.new()
	if verts.is_empty():
		return m
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _tri(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, col: Color, hint: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if n.dot(hint) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	verts.append(a)
	verts.append(b)
	verts.append(c)
	norms.append(n)
	norms.append(n)
	norms.append(n)
	cols.append(col)
	cols.append(col)
	cols.append(col)


static func _ring(x0: float, x1: float, z0: float, z1: float, r: float, steps: int, cuts: PackedFloat32Array, tags: PackedInt32Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	tags.clear()
	var corners := [Vector2(x1 - r, z0 + r), Vector2(x1 - r, z1 - r), Vector2(x0 + r, z1 - r), Vector2(x0 + r, z0 + r)]
	var starts := [-PI * 0.5, 0.0, PI * 0.5, PI]
	var leave := [1, 2, 3, 0]
	for k in 4:
		var c: Vector2 = corners[k]
		var cnt := steps + 1
		for i in cnt:
			var ang: float = starts[k] + (PI * 0.5) * float(i) / float(maxi(steps, 1))
			if steps == 0:
				ang = starts[k] + PI * 0.25
			var p := c + Vector2(cos(ang), sin(ang)) * r
			if steps == 0:
				p = Vector2(x1 if k < 2 else x0, z0 if k == 0 or k == 3 else z1)
			pts.append(p)
			tags.append(4 if i < cnt - 1 else int(leave[k]))
		if k == 0:
			for z in cuts:
				pts.append(Vector2(x1, z))
				tags.append(1)
		elif k == 2:
			for i in range(cuts.size() - 1, -1, -1):
				pts.append(Vector2(x0, cuts[i]))
				tags.append(3)
	return pts


static func _block(b: Dictionary, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var xr: Array = b["x"]
	var zr: Array = b["z"]
	var yr: Array = b["y"]
	var x0: float = xr[0]
	var x1: float = xr[1]
	var z0: float = zr[0]
	var z1: float = zr[1]
	var y0: float = yr[0]
	var y1: float = yr[1]
	var inset: Array = b.get("in", [0.0, 0.0, 0.0])
	var tx0: float = x0 + float(inset[2])
	var tx1: float = x1 - float(inset[2])
	var tz0: float = z0 + float(inset[0])
	var tz1: float = z1 - float(inset[1])
	var r: float = minf(float(b.get("r", 0.0)), minf((x1 - x0) * 0.5, (z1 - z0) * 0.5) - 0.001)
	r = maxf(r, 0.0)
	var steps := ARC_STEPS if r >= 0.01 else 0
	var rt := minf(r, minf((tx1 - tx0) * 0.5, (tz1 - tz0) * 0.5) - 0.001)
	rt = maxf(rt, 0.0)
	var wins: Array = b.get("win", [])
	var cut_list: Array = []
	for w in wins:
		for e in w:
			var z: float = e
			if z > z0 + r + 0.005 and z < z1 - r - 0.005 and not cut_list.has(z):
				cut_list.append(z)
	cut_list.sort()
	var cb := PackedFloat32Array()
	var ct := PackedFloat32Array()
	for z in cut_list:
		cb.append(z)
		var s: float = (z - z0) / (z1 - z0)
		ct.append(clampf(tz0 + s * (tz1 - tz0), tz0 + rt, tz1 - rt))
	var tags := PackedInt32Array()
	var tags2 := PackedInt32Array()
	var base := _ring(x0, x1, z0, z1, r, steps, cb, tags)
	var top := _ring(tx0, tx1, tz0, tz1, rt, steps, ct, tags2)
	var n := base.size()
	var shade: float = b.get("shade", 0.88)
	var tshade: float = b.get("tshade", 1.0)
	var lift: float = b.get("lift", 0.0)
	var side_role: String = b.get("side", "paint")
	var front_role: String = b.get("front", side_role)
	var back_role: String = b.get("back", side_role)
	var top_role: String = b.get("top", "paint")
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	for i in n:
		var j := (i + 1) % n
		var pa := Vector3(base[i].x, y0, base[i].y)
		var pb := Vector3(base[j].x, y0, base[j].y)
		var ta := Vector3(top[i].x, y1, top[i].y)
		var tb := Vector3(top[j].x, y1, top[j].y)
		var tag: int = tags[i]
		var role := side_role
		match tag:
			0:
				role = front_role
			2:
				role = back_role
			1, 3:
				var mz := (base[i].y + base[j].y) * 0.5
				for w in wins:
					if mz > float(w[0]) and mz < float(w[1]):
						role = "glass"
						break
		var col := role_color(role, shade, 0.0)
		var mid := (pa + pb) * 0.5
		var hint := Vector3(mid.x - cx, 0.0, mid.z - cz)
		if hint.length_squared() < 1e-8:
			hint = Vector3(0.0, 0.0, 1.0)
		_tri(verts, norms, cols, pa, pb, tb, col, hint)
		_tri(verts, norms, cols, pa, tb, ta, col, hint)
	if top_role != "":
		var tcol := role_color(top_role, tshade, lift)
		var cen := Vector3(cx + (tx0 + tx1 - x0 - x1) * 0.5, y1, cz + (tz0 + tz1 - z0 - z1) * 0.5)
		for i in n:
			var j := (i + 1) % n
			_tri(verts, norms, cols, cen, Vector3(top[i].x, y1, top[i].y), Vector3(top[j].x, y1, top[j].y), tcol, Vector3.UP)


static func _decals(decals: Array, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var placed: Array = []
	for d in decals:
		var y: float = d["y"]
		var rect := Rect2()
		var pts := PackedVector2Array()
		if d.has("rect"):
			var rc: Array = d["rect"]
			var x0: float = rc[0]
			var z0: float = rc[1]
			var x1: float = rc[2]
			var z1: float = rc[3]
			rect = Rect2(x0, z0, x1 - x0, z1 - z0)
			var r: float = minf(float(d.get("r", 0.0)), minf((x1 - x0) * 0.5, (z1 - z0) * 0.5))
			if r < 0.01:
				pts = PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
			else:
				var tg := PackedInt32Array()
				pts = _ring(x0, x1, z0, z1, r, 3, PackedFloat32Array(), tg)
		else:
			var c: Array = d["circle"]
			var rad: float = c[2]
			rect = Rect2(float(c[0]) - rad, float(c[1]) - rad, rad * 2.0, rad * 2.0)
			for i in 14:
				var ang := TAU * float(i) / 14.0
				pts.append(Vector2(float(c[0]) + cos(ang) * rad, float(c[1]) + sin(ang) * rad))
		var layer := 1
		for e in placed:
			if absf(float(e[0]) - y) < 0.003 and (e[1] as Rect2).intersects(rect):
				layer = maxi(layer, int(e[2]) + 1)
		placed.append([y, rect, layer])
		var yy := y + DECAL_STEP * float(layer)
		var col := role_color(String(d["role"]), float(d.get("shade", 1.0)), float(d.get("lift", 0.0)))
		var cen := Vector2.ZERO
		for p in pts:
			cen += p
		cen /= float(pts.size())
		var cv := Vector3(cen.x, yy, cen.y)
		for i in pts.size():
			var j := (i + 1) % pts.size()
			_tri(verts, norms, cols, cv, Vector3(pts[i].x, yy, pts[i].y), Vector3(pts[j].x, yy, pts[j].y), col, Vector3.UP)
