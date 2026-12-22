class_name RifleMesh
extends RefCounted

const MUZZLE := Vector3(0.0, 0.07, -0.83)
const FORE := Vector3(0.0, 0.0, -0.29)
const BUTT := Vector3(0.0, -0.02, 0.43)
const GATE := Vector3(0.045, 0.035, -0.075)
const PORT := Vector3(0.04, 0.1, -0.11)
const LEVER_PIVOT := Vector3(0.0, -0.004, -0.13)
const SIGHT_Y := 0.183
const OPTIC_ROOT := Vector3(0.0, 0.104, -0.105)
const OPTIC_SCALE := 1.25

const WALNUT := Color(0.42, 0.22, 0.105)
const WALNUT_DARK := Color(0.27, 0.13, 0.065)
const STEEL := Color(0.2, 0.215, 0.245)
const STEEL_LIGHT := Color(0.42, 0.45, 0.5)
const BLACK := Color(0.065, 0.065, 0.075)
const BRASS := Color(0.82, 0.62, 0.28)
const RUBBER := Color(0.11, 0.09, 0.085)
const LEATHER := Color(0.3, 0.18, 0.08)

static var _cache: Dictionary = {}


static func make(mods: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.add_child(_part("Body", _body()))
	var lever := _part("Lever", _lever())
	lever.position = LEVER_PIVOT
	root.add_child(lever)
	if String(mods.get("sight", "reflex")) != "none":
		var optic := Node3D.new()
		optic.name = "Optic"
		optic.scale = Vector3.ONE * OPTIC_SCALE
		optic.position = OPTIC_ROOT * (1.0 - OPTIC_SCALE)
		root.add_child(optic)
		optic.add_child(_part("Sight", _sight()))
		var glass := _part("Glass", _glass())
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		optic.add_child(glass)
		var dot := _part("Dot", _dot())
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.visible = false
		optic.add_child(dot)
	if bool(mods.get("sling", true)):
		root.add_child(_part("Sling", _sling()))
	return root


static func _part(nm: String, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	return mi


static func material(nm: String) -> StandardMaterial3D:
	if _cache.has(nm):
		return _cache[nm]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	match nm:
		"wood":
			m.roughness = 0.42
		"metal":
			m.metallic = 0.55
			m.roughness = 0.3
		"leather":
			m.roughness = 0.8
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.05
			m.metallic = 0.6
			m.emission_enabled = true
			m.emission = Color(0.5, 0.3, 0.2)
			m.emission_energy_multiplier = 0.35
		"dot":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(2.4, 2.4, 2.4)
	_cache[nm] = m
	return m


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _commit(mesh: ArrayMesh, st: SurfaceTool, mat: String) -> ArrayMesh:
	st.set_material(material(mat))
	st.commit(mesh)
	return mesh


static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, col: Color) -> void:
	var flip := (c - a).cross(b - a).dot(out) < 0.0
	st.set_color(col)
	st.set_normal(out.normalized())
	st.add_vertex(a)
	st.add_vertex(c if flip else b)
	st.add_vertex(b if flip else c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	_face(st, a, b, c, out, col)
	_face(st, a, c, d, out, col)


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 1.0
			var c := n * h
			var du := u * h
			var dv := v * h
			_quad(st, at + basis * (c - du - dv), at + basis * (c + du - dv), at + basis * (c + du + dv),
				at + basis * (c - du + dv), basis * n, col)


static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, width: float, thick: float, col: Color) -> void:
	var z := (b - a).normalized()
	var x := Vector3.RIGHT if absf(z.x) < 0.9 else Vector3.BACK
	var y := z.cross(x).normalized()
	x = y.cross(z).normalized()
	_box(st, (a + b) * 0.5, Vector3(width, thick, a.distance_to(b) + thick * 0.6), col, Basis(x, y, z))


static func _tube(st: SurfaceTool, z0: float, z1: float, y: float, radius: float, col: Color) -> void:
	for i in 8:
		var a0 := TAU * (i + 0.5) / 8.0
		var a1 := TAU * (i + 1.5) / 8.0
		var p0 := Vector3(cos(a0) * radius, y + sin(a0) * radius, 0.0)
		var p1 := Vector3(cos(a1) * radius, y + sin(a1) * radius, 0.0)
		var out := Vector3(cos(TAU * (i + 1) / 8.0), sin(TAU * (i + 1) / 8.0), 0.0)
		var shade := col.lightened(0.16 * maxf(out.y, 0.0))
		_quad(st, p0 + Vector3(0, 0, z0), p1 + Vector3(0, 0, z0), p1 + Vector3(0, 0, z1), p0 + Vector3(0, 0, z1), out, shade)
		for z: float in [z0, z1]:
			_face(st, Vector3(0, y, z), p0 + Vector3(0, 0, z), p1 + Vector3(0, 0, z),
				Vector3(0, 0, signf(z - (z0 + z1) * 0.5)), col.darkened(0.2))


static func _side(st: SurfaceTool, outline: PackedVector2Array, half: float, col: Color) -> void:
	var area := 0.0
	for i in outline.size():
		area += outline[i].cross(outline[(i + 1) % outline.size()])
	var turn := signf(area)
	var tris := Geometry2D.triangulate_polygon(outline)
	for x: float in [-half, half]:
		for i in range(0, tris.size(), 3):
			var p: Array[Vector3] = []
			for k in 3:
				var q := outline[tris[i + k]]
				p.append(Vector3(x, q.y, q.x))
			_face(st, p[0], p[1], p[2], Vector3(signf(x), 0, 0), col)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var e := (b - a).normalized()
		var n := Vector2(e.y, -e.x) * turn
		_quad(st, Vector3(-half, a.y, a.x), Vector3(half, a.y, a.x), Vector3(half, b.y, b.x), Vector3(-half, b.y, b.x),
			Vector3(0, n.y, n.x), col.lightened(0.12 * maxf(n.y, 0.0)))


static func _body() -> ArrayMesh:
	if _cache.has("body"):
		return _cache["body"]
	var wood := _begin()
	_side(wood, PackedVector2Array([Vector2(0.015, 0.078), Vector2(0.13, 0.05), Vector2(0.24, 0.047), Vector2(0.405, 0.04),
		Vector2(0.41, -0.135), Vector2(0.37, -0.128), Vector2(0.21, -0.058), Vector2(0.135, -0.056), Vector2(0.1, -0.075),
		Vector2(0.068, -0.062), Vector2(0.06, -0.022), Vector2(0.015, -0.006)]), 0.034, WALNUT)
	for x: float in [-0.0352, 0.0352]:
		_beam(wood, Vector3(x, 0.022, 0.09), Vector3(x, -0.035, 0.36), 0.002, 0.014, WALNUT_DARK)
		_beam(wood, Vector3(x, 0.028, 0.2), Vector3(x, 0.005, 0.38), 0.002, 0.008, WALNUT_DARK)
	_side(wood, PackedVector2Array([Vector2(-0.215, 0.062), Vector2(-0.215, -0.012), Vector2(-0.3, -0.022), Vector2(-0.455, 0.002),
		Vector2(-0.47, 0.018), Vector2(-0.47, 0.062)]), 0.04, WALNUT)
	for x: float in [-0.041, 0.041]:
		_box(wood, Vector3(x, 0.022, -0.34), Vector3(0.002, 0.012, 0.19), WALNUT_DARK)
	var metal := _begin()
	_side(metal, PackedVector2Array([Vector2(0.02, 0.086), Vector2(-0.02, 0.102), Vector2(-0.215, 0.102), Vector2(-0.215, -0.006),
		Vector2(-0.02, -0.006), Vector2(0.02, 0.004)]), 0.037, STEEL)
	_box(metal, Vector3(0.0, 0.104, -0.11), Vector3(0.03, 0.004, 0.17), STEEL_LIGHT)
	_box(metal, Vector3(0.038, 0.038, -0.075), Vector3(0.004, 0.028, 0.075), BRASS)
	_box(metal, Vector3(0.039, 0.082, -0.11), Vector3(0.003, 0.02, 0.07), BLACK)
	for x: float in [-0.038, 0.038]:
		_box(metal, Vector3(x, 0.012, -0.17), Vector3(0.004, 0.016, 0.016), STEEL_LIGHT)
		_box(metal, Vector3(x, 0.012, -0.005), Vector3(0.004, 0.016, 0.016), STEEL_LIGHT)
	_tube(metal, -0.215, -0.83, 0.072, 0.026, STEEL)
	_tube(metal, -0.215, -0.76, 0.024, 0.021, STEEL.darkened(0.12))
	_tube(metal, -0.8, -0.835, 0.072, 0.031, STEEL_LIGHT)
	_tube(metal, -0.755, -0.775, 0.024, 0.025, STEEL_LIGHT)
	for z: float in [-0.475, -0.65]:
		_box(metal, Vector3(0.0, 0.048, z), Vector3(0.06, 0.086, 0.022), STEEL_LIGHT.darkened(0.25))
	_box(metal, Vector3(0.0, 0.108, -0.79), Vector3(0.022, 0.018, 0.045), BLACK)
	_box(metal, Vector3(0.0, 0.135, -0.785), Vector3(0.011, 0.045, 0.012), BLACK)
	_box(metal, Vector3(0.0, 0.158, -0.785), Vector3(0.013, 0.008, 0.012), BRASS)
	_beam(metal, Vector3(0.0, 0.085, 0.018), Vector3(0.0, 0.118, 0.03), 0.02, 0.018, BLACK)
	_beam(metal, Vector3(0.0, 0.118, 0.03), Vector3(0.0, 0.128, 0.058), 0.024, 0.012, STEEL_LIGHT)
	_beam(metal, Vector3(0.0, -0.006, -0.038), Vector3(0.0, -0.035, -0.045), 0.011, 0.01, STEEL_LIGHT)
	_beam(metal, Vector3(0.0, -0.035, -0.045), Vector3(0.0, -0.047, -0.035), 0.011, 0.009, STEEL_LIGHT)
	_side(metal, PackedVector2Array([Vector2(0.403, 0.044), Vector2(0.433, 0.04), Vector2(0.438, -0.136), Vector2(0.408, -0.14)]), 0.036, RUBBER)
	_box(metal, Vector3(0.0, -0.11, 0.33), Vector3(0.018, 0.026, 0.018), STEEL_LIGHT)
	var mesh := _commit(_commit(ArrayMesh.new(), wood, "wood"), metal, "metal")
	_cache["body"] = mesh
	return mesh


static func _lever() -> ArrayMesh:
	if _cache.has("lever"):
		return _cache["lever"]
	var st := _begin()
	var path: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.048, -0.066), Vector2(0.095, -0.092), Vector2(0.19, -0.112),
		Vector2(0.238, -0.098), Vector2(0.235, -0.068), Vector2(0.19, -0.056), Vector2(0.12, -0.045), Vector2(0.07, -0.018)]
	for i in path.size() - 1:
		_beam(st, Vector3(0.0, path[i].y, path[i].x), Vector3(0.0, path[i + 1].y, path[i + 1].x), 0.024, 0.017, STEEL_LIGHT)
	var mesh := _commit(ArrayMesh.new(), st, "metal")
	_cache["lever"] = mesh
	return mesh


static func _sight() -> ArrayMesh:
	if _cache.has("sight"):
		return _cache["sight"]
	var st := _begin()
	_box(st, Vector3(0.0, 0.11, -0.105), Vector3(0.044, 0.014, 0.16), STEEL.darkened(0.25))
	_side(st, PackedVector2Array([Vector2(-0.035, 0.114), Vector2(-0.05, 0.142), Vector2(-0.15, 0.142), Vector2(-0.172, 0.114)]), 0.046, STEEL.lightened(0.22))
	for x: float in [-0.049, 0.049]:
		for z: float in [-0.067, -0.135]:
			_box(st, Vector3(x, 0.127, z), Vector3(0.007, 0.018, 0.018), STEEL_LIGHT, Basis(Vector3.RIGHT, PI * 0.25))
	var arch := _arch()
	for i in arch.size() - 1:
		_beam(st, Vector3(arch[i].x, arch[i].y, -0.14), Vector3(arch[i + 1].x, arch[i + 1].y, -0.14), 0.028, 0.012, STEEL.lightened(0.1))
	var mesh := _commit(ArrayMesh.new(), st, "metal")
	_cache["sight"] = mesh
	return mesh


static func _arch() -> Array[Vector2]:
	return [Vector2(-0.043, 0.14), Vector2(-0.046, 0.175), Vector2(-0.034, 0.2), Vector2(-0.014, 0.212), Vector2(0.014, 0.212),
		Vector2(0.034, 0.2), Vector2(0.046, 0.175), Vector2(0.043, 0.14)]


static func _glass() -> ArrayMesh:
	if _cache.has("glass"):
		return _cache["glass"]
	var st := _begin()
	var warm := Color(1.0, 0.45, 0.2, 0.6)
	var cool := Color(0.15, 0.95, 0.9, 0.5)
	var arch := _arch()
	for i in arch.size() - 1:
		var a := arch[i]
		var b := arch[i + 1]
		var la := Vector3(a.x * 0.92, 0.143, -0.132)
		var lb := Vector3(b.x * 0.92, 0.143, -0.132)
		var ha := Vector3(a.x * 0.92, maxf(a.y - 0.006, 0.143), -0.147 + absf(a.x) * 0.22)
		var hb := Vector3(b.x * 0.92, maxf(b.y - 0.006, 0.143), -0.147 + absf(b.x) * 0.22)
		var tint := warm.lerp(cool, float(i) / (arch.size() - 2))
		_quad(st, la, lb, hb, ha, Vector3(0, 0.25, 1), tint)
	var mesh := _commit(ArrayMesh.new(), st, "glass")
	_cache["glass"] = mesh
	return mesh


static func _dot() -> ArrayMesh:
	if _cache.has("dot"):
		return _cache["dot"]
	var st := _begin()
	_box(st, Vector3(0.0, 0.168, -0.134), Vector3(0.018, 0.018, 0.008), Color(1.0, 0.08, 0.04), Basis(Vector3.BACK, PI * 0.25))
	var mesh := _commit(ArrayMesh.new(), st, "dot")
	_cache["dot"] = mesh
	return mesh


static func _sling() -> ArrayMesh:
	if _cache.has("sling"):
		return _cache["sling"]
	var st := _begin()
	var from := Vector3(0.0, -0.118, 0.33)
	var to := Vector3(0.0, 0.004, -0.65)
	var prev := from
	for i in range(1, 13):
		var t := i / 12.0
		var at := from.lerp(to, t) + Vector3(-0.012, -0.11, 0.0) * sin(PI * t)
		_quad(st, prev + Vector3(-0.004, 0.017, 0), prev + Vector3(0.004, -0.017, 0), at + Vector3(0.004, -0.017, 0),
			at + Vector3(-0.004, 0.017, 0), Vector3.LEFT, LEATHER)
		prev = at
	var mesh := _commit(ArrayMesh.new(), st, "leather")
	_cache["sling"] = mesh
	return mesh


static func sidearm(long: bool) -> ArrayMesh:
	var key := "long" if long else "short"
	if _cache.has(key):
		return _cache[key]
	var st := _begin()
	_side(st, PackedVector2Array([Vector2(0.03, -0.075), Vector2(0.045, 0.02), Vector2(0.0, 0.02), Vector2(-0.015, -0.075)]), 0.02, BLACK)
	_box(st, Vector3(0.0, 0.045, -0.06), Vector3(0.044, 0.052, 0.21), STEEL)
	_box(st, Vector3(0.0, 0.075, 0.03), Vector3(0.012, 0.012, 0.016), BLACK)
	_box(st, Vector3(0.0, 0.075, -0.15), Vector3(0.012, 0.012, 0.016), BLACK)
	_beam(st, Vector3(0.0, 0.02, -0.02), Vector3(0.0, -0.012, -0.055), 0.01, 0.009, BLACK)
	_beam(st, Vector3(0.0, -0.012, -0.055), Vector3(0.0, 0.02, -0.075), 0.01, 0.009, BLACK)
	if long:
		_box(st, Vector3(0.0, 0.035, -0.27), Vector3(0.046, 0.05, 0.22), BLACK)
		_tube(st, -0.37, -0.52, 0.05, 0.016, STEEL)
		_side(st, PackedVector2Array([Vector2(0.04, 0.06), Vector2(0.28, 0.045), Vector2(0.28, -0.075), Vector2(0.04, 0.01)]), 0.022, BLACK)
		_side(st, PackedVector2Array([Vector2(-0.09, 0.022), Vector2(-0.16, 0.022), Vector2(-0.2, -0.13), Vector2(-0.14, -0.14)]), 0.018, STEEL.darkened(0.3))
	var mesh := _commit(ArrayMesh.new(), st, "metal")
	_cache[key] = mesh
	return mesh
