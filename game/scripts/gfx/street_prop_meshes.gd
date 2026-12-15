class_name StreetPropMeshes
extends RefCounted

const STEEL := Color("#777e82")
const DARK := Color("#333b3d")
const CREAM := Color("#f7f5eb")
const RED := Color("#bc2427")
const YELLOW := Color("#e8b817")
const BILLBOARD_LEG_X := 3.8
const RAIL_SPAN := 2.5
const MAST_HEIGHT := 40.0
const MAST_BASE_R := 1.6
const MAST_TOP_R := 0.45
const MAST_COMPOUND_HALF := 4.0
const GALVANISED := Color("#a8aeb2")
const PANEL := Color("#dfe2e3")
const CABINET := Color("#8d9a8f")
const CONCRETE := Color("#9a9a96")


static func build(st: SurfaceTool, kind: int) -> void:
	match kind:
		PropMeshes.BIN_SLATTED, PropMeshes.BIN_HOODED:
			_small_bin(st, kind == PropMeshes.BIN_HOODED)
		PropMeshes.WHEELIE_120, PropMeshes.WHEELIE_240, PropMeshes.CONTAINER_1100:
			_wheelie(st, kind)
		PropMeshes.BILLBOARD:
			for x: float in [-BILLBOARD_LEG_X, BILLBOARD_LEG_X]:
				PropMeshes._box(st, Vector3(x, 2.75, 0), Vector3(0.35, 5.5, 0.39), STEEL)
				PropMeshes._box(st, Vector3(x, 0.1, 0), Vector3(0.68, 0.2, 0.68), DARK)
			PropMeshes._box(st, Vector3(0, 5.05, -0.24), Vector3(11.9, 0.2, 0.23), STEEL)
			_frame(st, Vector3(0, 5.6, 0), Vector2(12, 4), 0.22, Vector2(11.75, 3.75))
			for x: float in [-4.25, 0.0, 4.25]:
				PropMeshes._box(st, Vector3(x, 7.59, 0.35), Vector3(0.07, 0.07, 0.7), STEEL)
				PropMeshes._box(st, Vector3(x, 7.55, 0.7), Vector3(0.32, 0.11, 0.22), DARK)
		PropMeshes.BILLBOARD_LAMPS:
			for x: float in [-4.25, 0.0, 4.25]:
				PropMeshes._box(st, Vector3(x, 7.491, 0.7), Vector3(0.27, 0.016, 0.18), Color.WHITE)
		PropMeshes.CITYLIGHT:
			PropMeshes._box(st, Vector3(0, 0.16, 0), Vector3(0.9, 0.32, 0.27), DARK)
			_frame(st, Vector3(0, 1.28, 0), Vector2(1.32, 2.02), 0.19, Vector2(1.15, 1.82), true)
		PropMeshes.FENCE_BANNER:
			_frame(st, Vector3(0, 0.78, 0.075), Vector2(2.36, 0.84), 0.025, Vector2(2.20, 0.70))
			for x: float in [-1.135, 0.0, 1.135]:
				for y: float in [0.39, 1.17]:
					_disc(st, Vector2(x, y), 0.024, 0.091, STEEL, 10)
					_disc(st, Vector2(x, y), 0.010, 0.092, DARK, 8)
		PropMeshes.POSTER_COLUMN:
			_column(st)
		PropMeshes.NOTICE_BOARD:
			for x: float in [-0.71, 0.71]:
				_pole(st, x, 1.99, -0.05)
			_frame(st, Vector3(0, 1.56, 0), Vector2(1.95, 1.04), 0.12, Vector2(1.80, 0.91))
			PropMeshes._box(st, Vector3(0, 2.12, 0.02), Vector3(2.06, 0.09, 0.30), DARK)
		PropMeshes.SIGN_DIRECTION, PropMeshes.SIGN_DIRECTION_PLATE:
			var y := 2.44 if kind == PropMeshes.SIGN_DIRECTION else 0.0
			if kind == PropMeshes.SIGN_DIRECTION:
				_pole(st, 0.0, 2.62)
			else:
				PropMeshes._box(st, Vector3(0, y, -0.14), Vector3(0.23, 0.16, 0.19), STEEL)
			_frame(st, Vector3(0, y, 0), Vector2(1.94, 0.52), 0.055, Vector2(1.90, 0.48))
		PropMeshes.SIGN_B5, PropMeshes.SIGN_B2, PropMeshes.SIGN_B18, PropMeshes.SIGN_B1:
			_prohibition(st, kind)
		PropMeshes.RAILING_YELLOW:
			_railing(st)
		PropMeshes.MAST_GREY, PropMeshes.MAST_BANDED:
			_mast(st, kind == PropMeshes.MAST_BANDED)
		PropMeshes.MAST_LIGHT:
			PropMeshes._box(st, Vector3(0, MAST_HEIGHT + 3.15, 0), Vector3(0.28, 0.3, 0.28), Color.WHITE)


static func printed(kind: int) -> bool:
	return kind in [PropMeshes.BILLBOARD, PropMeshes.CITYLIGHT, PropMeshes.FENCE_BANNER, PropMeshes.POSTER_COLUMN,
		PropMeshes.NOTICE_BOARD, PropMeshes.SIGN_DIRECTION, PropMeshes.SIGN_DIRECTION_PLATE, PropMeshes.SIGN_B18]


static func finish(source: SurfaceTool, kind: int) -> ArrayMesh:
	var arrays := source.commit_to_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if printed(kind) else PackedVector2Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if kind == PropMeshes.RAILING_YELLOW else -1)
	for i in range(0, vertices.size(), 3):
		for j: int in [i, i + 2, i + 1]:
			st.set_color(colors[j])
			if not uv.is_empty():
				st.set_uv(uv[j])
			st.add_vertex(vertices[j])
	st.generate_normals()
	return st.commit()


static func material(kind: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/street_print.gdshader")
	var art := ProcTex.street_art(kind)
	mat.set_shader_parameter("artwork", art)
	mat.set_shader_parameter("cell_size", art.get_size() / Vector2(1, ProcTex.STREET_VARIANTS))
	if kind == PropMeshes.BILLBOARD or kind == PropMeshes.CITYLIGHT:
		mat.set_shader_parameter("illumination", 0.52 if kind == PropMeshes.BILLBOARD else 1.0)
	return mat


static func _small_bin(st: SurfaceTool, hood: bool) -> void:
	var body := Color("#375447") if hood else Color("#675343")
	PropMeshes._cyl(st, Vector3.ZERO, 0.20, 0.25, 0.10, DARK, 16)
	PropMeshes._cyl(st, Vector3(0, 0.10, 0), 0.19, 0.26, 0.66, body, 16)
	if not hood:
		for i in 12:
			var angle := TAU * float(i) / 12.0
			PropMeshes._cyl(st, Vector3(cos(angle) * 0.218, 0.15, sin(angle) * 0.218), 0.025, 0.028, 0.58, body.lightened(0.18))
	PropMeshes._annulus(st, 0.76, 0.17, 0.27, DARK, 16)
	PropMeshes._annulus(st, 0.69, 0.0, 0.18, Color("#1b2421"), 16)
	PropMeshes._wall(st, 0.69, 0.76, 0.17, DARK, 16, false)
	if hood:
		for x: float in [-0.205, 0.205]:
			PropMeshes._box(st, Vector3(x, 0.855, 0), Vector3(0.07, 0.20, 0.36), body)
		PropMeshes._cyl(st, Vector3(0, 0.93, 0), 0.265, 0.20, 0.045, body, 16)
		PropMeshes._annulus(st, 0.975, 0.0, 0.20, body, 16)


static func _wheelie(st: SurfaceTool, kind: int) -> void:
	var wide := kind == PropMeshes.CONTAINER_1100
	var dims := Vector3(0.48, 0.91, 0.52)
	if kind == PropMeshes.WHEELIE_240:
		dims = Vector3(0.59, 0.99, 0.66)
	elif wide:
		dims = Vector3(1.32, 1.20, 0.99)
	var white := Color.WHITE
	var base_y := 0.14 if wide else 0.10
	var rim_y := dims.y - 0.09
	var lower := Vector2(dims.x, dims.z) * 0.40
	var upper := Vector2(dims.x, dims.z) * 0.5
	var normals: Array[Vector3] = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
	var corners: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var p := Vector3(a.x * lower.x, base_y, a.y * lower.y)
		var q := Vector3(b.x * lower.x, base_y, b.y * lower.y)
		var r := Vector3(b.x * upper.x, rim_y, b.y * upper.y)
		var s := Vector3(a.x * upper.x, rim_y, a.y * upper.y)
		PropMeshes._tri(st, p, q, r, white.darkened(0.13), normals[i])
		PropMeshes._tri(st, p, r, s, white.darkened(0.13), normals[i])
	PropMeshes._box(st, Vector3(0, rim_y, 0), Vector3(dims.x + 0.025, 0.07, dims.z + 0.027), white)
	PropMeshes._box(st, Vector3(0, dims.y - 0.033, 0), Vector3(dims.x + 0.06, 0.066, dims.z + 0.08), white.lightened(0.2))
	PropMeshes._box(st, Vector3(0, rim_y + 0.04, -dims.z * 0.55), Vector3(dims.x * 0.76, 0.05, 0.07), DARK)
	var axles := PackedFloat64Array([-dims.z * 0.33, dims.z * 0.33]) if wide else PackedFloat64Array([-dims.z * 0.37])
	for z: float in axles:
		for x: float in [-dims.x * 0.42, dims.x * 0.42]:
			if wide:
				PropMeshes._box(st, Vector3(x, 0.16, z), Vector3(0.09, 0.10, 0.10), STEEL)
			_tube(st, [Vector3(x - 0.033, 0.09, z), Vector3(x + 0.033, 0.09, z)], 0.09, DARK)
			_tube(st, [Vector3(x - 0.035, 0.09, z), Vector3(x + 0.035, 0.09, z)], 0.035, STEEL)
	if wide:
		for x: float in [-0.4, 0.0, 0.4]:
			PropMeshes._box(st, Vector3(x, dims.y + 0.015, 0), Vector3(0.065, 0.030, dims.z * 0.84), white.darkened(0.12))


static func _pole(st: SurfaceTool, x: float, height: float, z: float = -0.05) -> void:
	PropMeshes._cyl(st, Vector3(x, 0, z), 0.035, 0.035, height, Color(0.55, 0.55, 0.55), 8)


static func _disc(st: SurfaceTool, center: Vector2, radius: float, z: float, ink: Color, sides: int = 32) -> void:
	var origin := Vector3(center.x, center.y, z)
	for i in sides:
		var angle := TAU * float(i) / sides
		var next := TAU * float(i + 1) / sides
		var a := origin + Vector3(cos(angle), sin(angle), 0) * radius
		var b := origin + Vector3(cos(next), sin(next), 0) * radius
		PropMeshes._tri(st, origin, a, b, ink, Vector3.BACK if z > 0 else Vector3.FORWARD)


static func _prohibition(st: SurfaceTool, kind: int) -> void:
	_pole(st, 0, 2.35)
	var center := Vector2(0, 2.05)
	_disc(st, center, 0.40, -0.02, STEEL)
	_disc(st, center, 0.40, 0.02, RED)
	if kind == PropMeshes.SIGN_B2:
		PropMeshes._box(st, Vector3(0, center.y, 0.023), Vector3(0.55, 0.13, 0.008), CREAM)
		return
	_disc(st, center, 0.316, 0.024, CREAM)
	if kind == PropMeshes.SIGN_B18:
		_print_face(st, Vector3(0, center.y, 0.028), Vector2(0.49, 0.20))
	elif kind == PropMeshes.SIGN_B5:
		var ink := Color("#181819")
		PropMeshes._box(st, Vector3(-0.09, 2.09, 0.032), Vector3(0.27, 0.17, 0.01), ink)
		PropMeshes._box(st, Vector3(0.146, 2.035, 0.032), Vector3(0.19, 0.09, 0.01), ink)
		PropMeshes._box(st, Vector3(0.12, 2.085, 0.032), Vector3(0.12, 0.09, 0.01), ink)
		PropMeshes._box(st, Vector3(0.135, 2.102, 0.039), Vector3(0.057, 0.04, 0.005), CREAM)
		for x: float in [-0.145, 0.16]:
			_disc(st, Vector2(x, 1.975), 0.042, 0.039, ink, 16)


static func _frame(st: SurfaceTool, c: Vector3, size: Vector2, depth: float, print_size: Vector2, two_sided: bool = false) -> void:
	PropMeshes._box(st, c, Vector3(size.x, size.y, depth), DARK)
	_print_face(st, c + Vector3(0, 0, depth * 0.5 + 0.002), print_size)
	if two_sided:
		_print_face(st, c - Vector3(0, 0, depth * 0.5 + 0.002), print_size, -1.0)


static func _print_face(st: SurfaceTool, c: Vector3, size: Vector2, face: float = 1.0) -> void:
	var dx := Vector3(size.x * face * 0.5, 0, 0)
	var dy := Vector3(0, size.y * 0.5, 0)
	_print_quad(st, c - dx + dy, c + dx + dy, c + dx - dy, c - dx - dy, 0.0, 1.0)


static func _print_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, u1: float) -> void:
	var points: Array[Vector3] = [a, b, c, d]
	var uv0 := lerpf(0.125, 1.0, u0)
	var uv1 := lerpf(0.125, 1.0, u1)
	var uv: Array[Vector2] = [Vector2(uv0, 0), Vector2(uv1, 0), Vector2(uv1, 1), Vector2(uv0, 1)]
	for i: int in [0, 2, 1, 0, 3, 2]:
		st.set_color(Color.WHITE)
		st.set_uv(uv[i])
		st.add_vertex(points[i])
	st.set_uv(Vector2.ZERO)


static func _column(st: SurfaceTool) -> void:
	var masonry := Color("#747970")
	PropMeshes._cyl(st, Vector3.ZERO, 0.76, 0.74, 0.18, masonry, 32)
	PropMeshes._annulus(st, 0.18, 0.67, 0.74, masonry, 32)
	PropMeshes._cyl(st, Vector3(0, 0.18, 0), 0.67, 0.67, 2.51, masonry, 32)
	for i in 32:
		var r0 := TAU * float(i) / 32.0
		var r1 := TAU * float(i + 1) / 32.0
		var a := Vector3(sin(r0), 0, cos(r0)) * 0.674
		var b := Vector3(sin(r1), 0, cos(r1)) * 0.674
		_print_quad(st, a + Vector3.UP * 2.57, b + Vector3.UP * 2.57, b + Vector3.UP * 0.33, a + Vector3.UP * 0.33, float(i) / 32.0, float(i + 1) / 32.0)
	PropMeshes._cyl(st, Vector3(0, 2.63, 0), 0.75, 0.75, 0.12, DARK, 32)
	PropMeshes._cyl(st, Vector3(0, 2.75, 0), 0.75, 0.06, 0.20, STEEL, 32)
	PropMeshes._annulus(st, 2.95, 0.0, 0.06, STEEL, 16)


static func _railing(st: SurfaceTool) -> void:
	var path: Array[Vector3] = [Vector3(-1.19, 0, 0)]
	for i in 9:
		var angle := PI - PI * 0.5 * float(i) / 8.0
		path.append(Vector3(-0.96 + cos(angle) * 0.23, 0.77 + sin(angle) * 0.23, 0))
	for i in 9:
		var angle := PI * 0.5 * (1.0 - float(i) / 8.0)
		path.append(Vector3(0.96 + cos(angle) * 0.23, 0.77 + sin(angle) * 0.23, 0))
	path.append(Vector3(1.19, 0, 0))
	_tube(st, path, 0.055, YELLOW)
	_tube(st, [Vector3(-1.19, 0.49, 0), Vector3(1.19, 0.49, 0)], 0.036, YELLOW)
	for x: float in [-1.19, 1.19]:
		PropMeshes._box(st, Vector3(x, 0.018, 0), Vector3(0.15, 0.036, 0.16), DARK)


static func _mast_point(leg: int, y: float) -> Vector3:
	var a := deg_to_rad(90.0 + 120.0 * float(leg))
	var r := lerpf(MAST_BASE_R, MAST_TOP_R, y / MAST_HEIGHT)
	return Vector3(cos(a) * r, y, sin(a) * r)


static func _mast_dir(angle_deg: float) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(cos(a), 0, sin(a))


static func _mast_radius(y: float) -> float:
	return lerpf(MAST_BASE_R, MAST_TOP_R, y / MAST_HEIGHT)


static func _rbox(st: SurfaceTool, c: Vector3, size: Vector3, yaw: float, tint: Color) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for ai in 3:
		var u := axes[(ai + 1) % 3]
		var v := axes[(ai + 2) % 3]
		for sgn: float in [-1.0, 1.0]:
			var n := axes[ai] * sgn
			var o := c + basis * (n * h)
			var du := basis * (u * (h * u).length())
			var dv := basis * (v * (h * v).length())
			var out := basis * n
			PropMeshes._tri(st, o - du - dv, o + du - dv, o + du + dv, tint, out)
			PropMeshes._tri(st, o - du - dv, o + du + dv, o - du + dv, tint, out)


static func _dish(st: SurfaceTool, c: Vector3, axis: Vector3, radius: float) -> void:
	var side := axis.cross(Vector3.UP).normalized()
	var up := side.cross(axis).normalized()
	var apex := c - axis * 0.18
	for i in 16:
		var a0 := TAU * float(i) / 16.0
		var a1 := TAU * float(i + 1) / 16.0
		var p0 := c + (side * cos(a0) + up * sin(a0)) * radius
		var p1 := c + (side * cos(a1) + up * sin(a1)) * radius
		PropMeshes._tri(st, apex, p0, p1, CREAM, axis)
		PropMeshes._tri(st, apex, p0, p1, STEEL, -axis)
	_rbox(st, c + axis * 0.42, Vector3(0.12, 0.12, 0.12), atan2(axis.x, axis.z), DARK)
	_tube(st, [c, c + axis * 0.42], 0.025, DARK)


static func _mast(st: SurfaceTool, banded: bool) -> void:
	var bands := [RED, CREAM, RED, CREAM, RED]
	var levels := 10
	var step := MAST_HEIGHT / float(levels)
	for s in 5:
		var tint: Color = bands[s] if banded else GALVANISED
		for leg in 3:
			_tube(st, [_mast_point(leg, float(s) * 8.0), _mast_point(leg, float(s + 1) * 8.0)], 0.07, tint)
	for l in levels + 1:
		var y := float(l) * step
		var tint: Color = bands[clampi(int(y / 8.0), 0, 4)] if banded else GALVANISED
		if l > 0:
			for leg in 3:
				_tube(st, [_mast_point(leg, y), _mast_point((leg + 1) % 3, y)], 0.035, tint)
		if l < levels:
			var mid_tint: Color = bands[clampi(int((y + step * 0.5) / 8.0), 0, 4)] if banded else GALVANISED
			for leg in 3:
				var nxt := (leg + 1) % 3
				if (l + leg) % 2 == 0:
					_tube(st, [_mast_point(leg, y), _mast_point(nxt, y + step)], 0.03, mid_tint)
				else:
					_tube(st, [_mast_point(nxt, y), _mast_point(leg, y + step)], 0.03, mid_tint)
	for leg in 3:
		var foot := _mast_point(leg, 0.0)
		PropMeshes._box(st, Vector3(foot.x, 0.1, foot.z), Vector3(0.45, 0.35, 0.45), CONCRETE)
	PropMeshes._box(st, Vector3(0, MAST_HEIGHT + 0.06, 0), Vector3(1.3, 0.12, 1.3), DARK)
	_tube(st, [Vector3(0, MAST_HEIGHT, 0), Vector3(0, MAST_HEIGHT + 3.0, 0)], 0.04, STEEL)
	for row in 2:
		var y := MAST_HEIGHT - 1.9 - 3.6 * float(row)
		for k in 3:
			var deg := 90.0 + 120.0 * float(k) + 30.0 * float(row)
			var d := _mast_dir(deg)
			var r := _mast_radius(y)
			_tube(st, [d * r + Vector3(0, y, 0), d * (r + 0.5) + Vector3(0, y, 0)], 0.03, STEEL)
			_rbox(st, d * (r + 0.55) + Vector3(0, y, 0), Vector3(0.34, 1.4, 0.1), atan2(d.x, d.z), PANEL)
	for k in 2:
		var y := 28.5 - 4.0 * float(k)
		var d := _mast_dir(150.0 + 120.0 * float(k))
		var r := _mast_radius(y)
		_tube(st, [d * r + Vector3(0, y, 0), d * (r + 0.9) + Vector3(0, y, 0)], 0.04, STEEL)
		_dish(st, d * (r + 0.95) + Vector3(0, y, 0), d, 0.6 if k == 0 else 0.45)
	_compound(st)


static func _compound(st: SurfaceTool) -> void:
	var half := MAST_COMPOUND_HALF
	PropMeshes._box(st, Vector3(0, -0.05, 0), Vector3(half * 2.0 - 0.4, 0.2, half * 2.0 - 0.4), CONCRETE)
	for side in 4:
		var yaw := PI * 0.5 * float(side)
		var basis := Basis(Vector3.UP, yaw)
		for y: float in [0.15, 1.0, 1.9]:
			_rbox(st, basis * Vector3(0, y, half), Vector3(half * 2.0, 0.05, 0.05), yaw, STEEL)
		for i in 11:
			var x := -half + float(i) * half * 0.2
			var tall := i % 5 == 0
			var width := 0.1 if tall else 0.03
			PropMeshes._box(st, basis * Vector3(x, 1.0, half), Vector3(width, 2.0 if tall else 1.8, width), STEEL if tall else Color("#4d5a4f"))
	PropMeshes._box(st, Vector3(-2.3, 0.95, 2.0), Vector3(1.4, 1.8, 0.9), CABINET)
	PropMeshes._box(st, Vector3(-2.3, 1.88, 2.0), Vector3(1.5, 0.1, 1.0), DARK)
	PropMeshes._box(st, Vector3(-2.3, 0.9, 2.46), Vector3(1.0, 1.4, 0.04), CABINET.darkened(0.2))
	PropMeshes._box(st, Vector3(2.4, 0.5, 1.8), Vector3(0.9, 1.0, 0.7), CABINET.lightened(0.1))
	PropMeshes._box(st, Vector3(-1.0, 0.12, 0.9), Vector3(0.3, 0.06, 2.4), DARK)
	PropMeshes._box(st, Vector3(-0.3, 0.12, 0.0), Vector3(1.4, 0.06, 0.3), DARK)


static func _tube(st: SurfaceTool, path: Array[Vector3], radius: float, tint: Color) -> void:
	const SIDES := 12
	var rings: Array[PackedVector3Array] = []
	for i in path.size():
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
		var ref := Vector3.BACK if absf(tangent.z) < 0.99 else Vector3.RIGHT
		var radial := ref.cross(tangent).normalized()
		var ring := PackedVector3Array()
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			ring.append(path[i] + radius * (radial * cos(a) + ref * sin(a)))
		rings.append(ring)
	for i in range(path.size() - 1):
		for j in SIDES:
			var k := (j + 1) % SIDES
			var out := rings[i][j] - path[i]
			PropMeshes._tri(st, rings[i][j], rings[i + 1][j], rings[i + 1][k], tint, out)
			PropMeshes._tri(st, rings[i][j], rings[i + 1][k], rings[i][k], tint, out)
	for j in SIDES:
		var k := (j + 1) % SIDES
		PropMeshes._tri(st, path[0], rings[0][j], rings[0][k], tint, path[0] - path[1])
		PropMeshes._tri(st, path[-1], rings[-1][j], rings[-1][k], tint, path[-1] - path[-2])
