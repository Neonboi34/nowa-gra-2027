class_name VehicleBody
extends RefCounted

const ARC_STEPS := 4
const DECAL_STEP := 0.006

static var _cache: Dictionary = {}
static var _entry_cache: Dictionary = {}
static var _mat: ShaderMaterial
static var _rims: Dictionary = {}


static func styled_wheel(source: ArrayMesh, style: int) -> ArrayMesh:
	var key := "%d/%d" % [source.get_instance_id(), style]
	if _rims.has(key):
		return _rims[key]
	var arrays := source.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var radius := source.get_aabb().size.x * 0.5
	for i in range(0, vertices.size(), 3):
		var center := (vertices[i] + vertices[i + 1] + vertices[i + 2]) / 3.0
		if Vector2(center.x, center.z).length() > radius * 0.64:
			continue
		var col := Color("#36383a")
		if style == 2:
			col = Color("#d5d0c4")
		elif style == 3:
			var sector := floori(atan2(center.z, center.x) * 10.0 / TAU)
			col = Color("#bac4ce") if sector % 2 == 0 else Color("#303338")
		for j in 3:
			colors[i + j] = col
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh_out := ArrayMesh.new()
	mesh_out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_rims[key] = mesh_out
	return mesh_out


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
	var spec := VehicleModels.spec(model_id)
	var m := TwoWheelMesh.new().body(spec, parts["blocks"], variant) if spec["two_wheel"] else build(parts["blocks"], parts["decals"])
	_cache[key] = m
	return m


# The moving panel uses the original paint and window geometry of the cabin.
static func entry_meshes(model_id: String, livery: String, variant: int) -> Dictionary:
	var key := "%s|%s|%d" % [model_id, livery, variant]
	if _entry_cache.has(key):
		return _entry_cache[key]
	var layout := _door_layout(VehicleModels.spec(model_id))
	if layout.is_empty():
		return {"body": mesh(model_id, livery, variant)}
	var parts := VehicleModels.assemble(model_id, livery, variant)
	var shell := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var panel := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	for block: Dictionary in parts["blocks"]:
		_block(block, shell[0], shell[1], shell[2], layout, panel)
	_decals(parts["decals"], shell[0], shell[1], shell[2])
	var h: Vector3 = layout["handle"]
	var side: float = layout["side"]
	var x := h.x - side * 0.042
	_block({"x": [minf(x, h.x), maxf(x, h.x)], "y": [h.y - 0.021, h.y + 0.021],
		"z": [h.z - 0.073, h.z + 0.073], "side": "trim", "top": "trim", "r": 0.012},
		panel[0], panel[1], panel[2])
	layout["body"] = _surface(shell[0], shell[1], shell[2])
	layout["door"] = _surface(panel[0], panel[1], panel[2])
	_entry_cache[key] = layout
	return layout


static func _door_layout(spec: Dictionary) -> Dictionary:
	if spec["two_wheel"]:
		return {}
	var side := 1.0 if spec["kind"] == "bus" else -1.0
	for cabin: Dictionary in spec["blocks"]:
		var windows: Array = cabin.get("win", [])
		if windows.is_empty() and cabin.get("front") != "glass":
			continue
		var yr: Array = cabin["y"]
		var zr: Array = cabin["z"]
		var xr: Array = cabin["x"]
		var inset := float(cabin.get("r", 0.0)) + 0.018
		var span: Array = zr if windows.is_empty() else windows[0]
		var front := maxf(float(zr[0]) + inset, float(span[0]) - 0.09)
		var rear := minf(float(zr[1]) - inset, float(span[1]) + 0.095)
		var x := absf(float(xr[0]))
		var sill := float(yr[0])
		var panel_x := x
		for lower: Dictionary in spec["blocks"]:
			var ly: Array = lower["y"]
			var lz: Array = lower["z"]
			var lx: Array = lower["x"]
			if not is_equal_approx(float(ly[1]), float(yr[0])) or float(lz[0]) >= front or float(lz[1]) <= rear:
				continue
			if absf(float(lx[0])) < x - 0.04 or absf(float(lx[0])) > x + 0.23:
				continue
			sill = float(ly[0])
			panel_x = absf(float(lx[0]))
			break
		var handle_y := lerpf(sill, float(yr[0]), 0.87)
		return {"side": side, "front": front, "rear": rear, "sill": sill, "top": float(yr[1]),
			"hinge": Vector3(side * panel_x, sill, front),
			"handle": Vector3(side * (panel_x + 0.035), handle_y, rear - 0.12)}
	return {}


static func build(blocks: Array, decals: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for b in blocks:
		_block(b, verts, norms, cols)
	_decals(decals, verts, norms, cols)
	return _surface(verts, norms, cols)


static func _surface(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> ArrayMesh:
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


static func _mudguards(axle: Dictionary, cab_half: float, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var radius: float = axle["r"]
	var step := deg_to_rad(20.0)
	var inner := (radius + CarParts.SUSP_UP + 0.015) / cos(step * 0.5)
	var outer := inner + 0.055
	var edge := float(axle["x"]) + float(axle["w"]) * 0.5 + 0.035
	var paint := role_color("paint", 1.0, 0.0)
	var trim := role_color("trim", 1.0, 0.0)
	for side: float in [-1.0, 1.0]:
		var prev := PackedVector3Array()
		for i in 6:
			var angle := (i - 2.5) * step
			var radial := Vector3(0, cos(angle), sin(angle))
			var root := Vector3(side * (cab_half - 0.025), radius, axle["z"])
			var tip := Vector3(side * edge, radius, axle["z"])
			var ring := PackedVector3Array([root + radial * outer, tip + radial * outer, tip + radial * inner, root + radial * inner])
			if i == 0 or i == 5:
				var end := Vector3(0, -sin(angle), cos(angle)) * signf(angle)
				_tri(verts, norms, cols, ring[0], ring[1], ring[2], paint, end)
				_tri(verts, norms, cols, ring[0], ring[2], ring[3], paint, end)
			if i > 0:
				var hints := [radial, Vector3.RIGHT * side, -radial, Vector3.LEFT * side]
				for j in 4:
					var k := (j + 1) % 4
					var color := trim if j == 2 else paint
					_tri(verts, norms, cols, prev[j], prev[k], ring[k], color, hints[j])
					_tri(verts, norms, cols, prev[j], ring[k], ring[j], color, hints[j])
			prev = ring


static func _block(b: Dictionary, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, door: Dictionary = {}, panel: Array = []) -> void:
	if b.has("mudguards"):
		_mudguards(b["mudguards"], b["cab_half"], verts, norms, cols)
		return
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
	var door_tag := 0
	if not door.is_empty() and y0 >= float(door["sill"]) - 0.001 and y1 <= float(door["top"]) + 0.001:
		var side: float = door["side"]
		var edge := x1 if side > 0.0 else -x0
		var front: float = door["front"]
		var rear: float = door["rear"]
		if edge > absf(float(door["hinge"].x)) - 0.24 and front > z0 + r and rear < z1 - r:
			door_tag = 1 if side > 0.0 else 3
			for z: float in [front, front + 0.009, rear - 0.009, rear]:
				if not cut_list.has(z):
					cut_list.append(z)
	cut_list.sort()
	var cb := PackedFloat32Array()
	var ct := PackedFloat32Array()
	for z: float in cut_list:
		cb.append(z)
		var along := (z - z0 - r) / maxf(z1 - z0 - 2.0 * r, 0.001)
		ct.append(lerpf(tz0 + rt, tz1 - rt, along))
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
	var underside := role_color("trim", 1.0, 0.0)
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
		var col := role_color("#09202a" if role == "glass" and b.get("tint", false) else role, shade, 0.0)
		var mid := (pa + pb) * 0.5
		var hint := Vector3(mid.x - cx, 0.0, mid.z - cz)
		if hint.length_squared() < 1e-8:
			hint = Vector3(0.0, 0.0, 1.0)
		if door_tag != 0 and tag == door_tag and mid.z > float(door["front"]) and mid.z < float(door["rear"]):
			# Leave a narrow shut line at both vertical edges.
			if mid.z > float(door["front"]) + 0.009 and mid.z < float(door["rear"]) - 0.009:
				_tri(panel[0], panel[1], panel[2], pa, pb, tb, col, hint)
				_tri(panel[0], panel[1], panel[2], pa, tb, ta, col, hint)
				var lining := col if role == "glass" else role_color("trim", 1.0, 0.0)
				var inset_x := Vector3(-float(door["side"]) * 0.018, 0.0, 0.0)
				_tri(panel[0], panel[1], panel[2], pa + inset_x, pb + inset_x, tb + inset_x, lining, -hint)
				_tri(panel[0], panel[1], panel[2], pa + inset_x, tb + inset_x, ta + inset_x, lining, -hint)
		else:
			_tri(verts, norms, cols, pa, pb, tb, col, hint)
			_tri(verts, norms, cols, pa, tb, ta, col, hint)
		_tri(verts, norms, cols, Vector3(cx, y0, cz), pa, pb, underside, Vector3.DOWN)
	if top_role != "":
		var tcol := role_color(top_role, tshade, lift)
		var cen := Vector3(cx + (tx0 + tx1 - x0 - x1) * 0.5, y1, cz + (tz0 + tz1 - z0 - z1) * 0.5)
		for i in n:
			var j := (i + 1) % n
			_tri(verts, norms, cols, cen, Vector3(top[i].x, y1, top[i].y), Vector3(top[j].x, y1, top[j].y), tcol, Vector3.UP)


static func _decals(decals: Array, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var placed: Array = []
	for d in decals:
		if d.has("plane"):
			_plane_decal(d, verts, norms, cols)
			continue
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


static func _plane_decal(d: Dictionary, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var pts: Array = d["pts"]
	var off: float = d["off"]
	var along_x: bool = d["plane"] == "x"
	var col := role_color(String(d["role"]), float(d.get("shade", 1.0)), float(d.get("lift", 0.0)))
	var sides: Array = [off, -off] if (along_x and d.get("both", false)) else [off]
	for o: float in sides:
		var hint := Vector3(signf(o), 0.0, 0.0) if along_x else Vector3(0.0, 0.0, signf(o))
		var v: Array = []
		for p in pts:
			var u: float = p[0]
			var h: float = p[1]
			v.append(Vector3(o, h, u) if along_x else Vector3(u, h, o))
		for i in range(1, v.size() - 1):
			_tri(verts, norms, cols, v[0], v[i], v[i + 1], col, hint)
