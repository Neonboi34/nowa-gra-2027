class_name VehicleBody
extends RefCounted

const GLASS := Color(0.1, 0.13, 0.18)
const TRIM := Color(0.08, 0.08, 0.09)
const ARC_STEPS := 4

static var _cache: Dictionary = {}
static var _mat: StandardMaterial3D
static var _wreck_mat: StandardMaterial3D


static func material(wrecked: bool) -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.5
		_wreck_mat = _mat.duplicate()
		_wreck_mat.albedo_color = Color(0.22, 0.2, 0.19)
		_wreck_mat.roughness = 0.9
	return _wreck_mat if wrecked else _mat


static func mesh(kind: String, col: Color, variant: int, length: float, height: float, bottom: float) -> ArrayMesh:
	var key := "%s_%s_%d_%.2f_%.2f_%.2f" % [kind, col.to_html(), variant, length, height, bottom]
	if _cache.has(key):
		return _cache[key]
	var spec := _bus_spec() if kind == "bus" else _car_spec(variant)
	var m := _build(spec, col, length, height, bottom, kind == "bus")
	_cache[key] = m
	return m


static func _car_spec(variant: int) -> Dictionary:
	var glass_end := 92.0 if variant == 1 else 80.0
	var windows := [[33.0, 56.0], [59.0, glass_end]]
	if variant == 1:
		windows = [[33.0, 56.0], [59.0, 76.0], [79.0, glass_end]]
	return {"w": 48.0, "h": 100.0, "rect": [3.0, 2.0, 45.0, 98.0], "r": 10.0, "windows": windows,
		"belt": 0.56, "front_glass": false}


static func _bus_spec() -> Dictionary:
	var windows := []
	var z := 20.0
	while z + 22.0 <= 252.0:
		windows.append([z, z + 22.0])
		z += 26.0
	return {"w": 56.0, "h": 260.0, "rect": [2.0, 2.0, 54.0, 258.0], "r": 6.0, "windows": windows,
		"belt": 0.42, "front_glass": true}


static func _outline(spec: Dictionary) -> PackedVector2Array:
	var rc: Array = spec["rect"]
	var x0: float = float(rc[0]) + 0.5
	var y0: float = float(rc[1]) + 0.5
	var x1: float = float(rc[2]) - 0.5
	var y1: float = float(rc[3]) - 0.5
	var r: float = float(spec["r"]) - 0.5
	var cuts := []
	for wnd in spec["windows"]:
		cuts.append(float(wnd[0]))
		cuts.append(float(wnd[1]))
	cuts.sort()
	var pts := PackedVector2Array()
	_arc(pts, Vector2(x1 - r, y0 + r), r, -PI * 0.5, 0.0)
	for c in cuts:
		if c > y0 + r and c < y1 - r:
			pts.append(Vector2(x1, c))
	_arc(pts, Vector2(x1 - r, y1 - r), r, 0.0, PI * 0.5)
	_arc(pts, Vector2(x0 + r, y1 - r), r, PI * 0.5, PI)
	for i in range(cuts.size() - 1, -1, -1):
		var c: float = cuts[i]
		if c > y0 + r and c < y1 - r:
			pts.append(Vector2(x0, c))
	_arc(pts, Vector2(x0 + r, y0 + r), r, PI, PI * 1.5)
	return pts


static func _arc(pts: PackedVector2Array, c: Vector2, r: float, a0: float, a1: float) -> void:
	for i in ARC_STEPS + 1:
		var a := lerpf(a0, a1, float(i) / ARC_STEPS)
		pts.append(c + Vector2(cos(a), sin(a)) * r)


static func _in_window(spec: Dictionary, row: float) -> bool:
	for wnd in spec["windows"]:
		if row > float(wnd[0]) and row < float(wnd[1]):
			return true
	return false


static func _build(spec: Dictionary, col: Color, length: float, height: float, bottom: float, bus: bool) -> ArrayMesh:
	var w: float = spec["w"]
	var h: float = spec["h"]
	var ps := length / (h - 4.0)
	var outline := _outline(spec)
	var centre := Vector2(w * 0.5, h * 0.5)
	var top := height - 0.03
	var sill := bottom + (0.16 if bus else 0.12)
	var belt := lerpf(bottom, top, float(spec["belt"]))
	var roof := top - (0.1 if bus else 0.06)
	var paint := col.darkened(0.12)
	var bands := [[bottom, sill, 0], [sill, belt, 1], [belt, roof, 2], [roof, top, 1]]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var n := outline.size()
	for i in n:
		var a := outline[i]
		var b := outline[(i + 1) % n]
		var d := b - a
		if d.length() < 0.01:
			continue
		var nrm2 := Vector2(-d.y, d.x).normalized()
		if nrm2.dot((a + b) * 0.5 - centre) < 0.0:
			nrm2 = -nrm2
		var mid := (a + b) * 0.5
		var long_side := absf(nrm2.x) > 0.95
		var front := nrm2.y < -0.95
		var glass := (long_side and _in_window(spec, mid.y)) or (front and bool(spec["front_glass"]))
		var pa := Vector3((a.x - w * 0.5) * ps, 0.0, (a.y - h * 0.5) * ps)
		var pb := Vector3((b.x - w * 0.5) * ps, 0.0, (b.y - h * 0.5) * ps)
		var nrm := Vector3(nrm2.x, 0.0, nrm2.y)
		var right := Vector3.UP.cross(nrm)
		var l := pa
		var r := pb
		if (pb - pa).dot(right) < 0.0:
			l = pb
			r = pa
		for band in bands:
			var y0: float = band[0]
			var y1: float = band[1]
			var c := TRIM
			match int(band[2]):
				1:
					c = paint
				2:
					c = GLASS if glass else paint
			var lt := Vector3(l.x, y1, l.z)
			var rt := Vector3(r.x, y1, r.z)
			var rb := Vector3(r.x, y0, r.z)
			var lb := Vector3(l.x, y0, l.z)
			for p in [lt, rt, rb, lt, rb, lb]:
				verts.append(p)
				norms.append(nrm)
				cols.append(c)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
