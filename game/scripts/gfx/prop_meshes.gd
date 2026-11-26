class_name PropMeshes
extends RefCounted

enum { BENCH, STREET_LAMP, PARK_LAMP, LAMP_HEAD, PARK_HEAD, POOL, BIN, LITTER, FLOWER_BED, FLOWER_HEADS, TUFT, WILD_HEADS, ROCK, BUSH }

const FLAT_UP := [TUFT, WILD_HEADS, FLOWER_HEADS]

const POLE_COL := Color(0.24, 0.25, 0.27)
const WOOD := Color(0.45, 0.3, 0.18)
const IRON := Color(0.16, 0.16, 0.17)

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func mesh(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		BENCH:
			_box(st, Vector3(0, 0.45, 0), Vector3(1.6, 0.07, 0.42), WOOD)
			_box(st, Vector3(0, 0.72, 0.2), Vector3(1.6, 0.32, 0.06), WOOD)
			for x in [-0.68, 0.68]:
				_box(st, Vector3(x, 0.22, 0), Vector3(0.07, 0.44, 0.4), IRON)
		STREET_LAMP:
			_cyl(st, Vector3.ZERO, 0.09, 0.06, 6.5, POLE_COL)
			_box(st, Vector3(0, 6.42, -0.8), Vector3(0.08, 0.08, 1.6), POLE_COL)
			_box(st, Vector3(0, 6.38, -1.6), Vector3(0.28, 0.12, 0.6), POLE_COL)
		PARK_LAMP:
			_cyl(st, Vector3.ZERO, 0.07, 0.05, 3.4, IRON)
		LAMP_HEAD:
			_box(st, Vector3(0, 6.31, -1.6), Vector3(0.22, 0.03, 0.5), Color.WHITE)
		PARK_HEAD:
			_box(st, Vector3(0, 3.55, 0), Vector3(0.32, 0.36, 0.32), Color.WHITE)
		BIN:
			_cyl(st, Vector3.ZERO, 0.26, 0.29, 0.86, Color(0.16, 0.3, 0.2))
			_cyl(st, Vector3(0, 0.84, 0), 0.31, 0.31, 0.06, Color(0.12, 0.13, 0.13))
			_box(st, Vector3(0, 0.9, 0), Vector3(0.3, 0.03, 0.3), Color(0.08, 0.08, 0.08))
		LITTER:
			_box(st, Vector3(0.0, 0.2, 0.0), Vector3(0.24, 0.012, 0.32), Color(0.92, 0.91, 0.86))
			_box(st, Vector3(0.45, 0.22, 0.3), Vector3(0.07, 0.07, 0.13), Color(0.75, 0.12, 0.1))
			_box(st, Vector3(-0.35, 0.22, 0.45), Vector3(0.08, 0.08, 0.26), Color(0.2, 0.42, 0.25))
			_box(st, Vector3(-0.2, 0.2, -0.4), Vector3(0.18, 0.012, 0.14), Color(0.75, 0.68, 0.5))
		FLOWER_BED:
			_cyl(st, Vector3(0, 0.0, 0), 0.75, 0.7, 0.14, Color(0.3, 0.21, 0.14))
			_cyl(st, Vector3(0, 0.12, 0), 0.62, 0.45, 0.12, Color(0.22, 0.38, 0.16))
		FLOWER_HEADS:
			for i in 11:
				var a := float(i) * 2.39996
				var r := 0.58 * sqrt((float(i) + 0.5) / 11.0)
				_flat(st, Vector3(cos(a) * r, 0.27 + 0.03 * float(i % 3), sin(a) * r), 0.07, Color.WHITE)
		TUFT:
			for i in 7:
				var a := float(i) * 2.39996
				var lean := Vector3(cos(a), 0, sin(a)) * (0.12 + 0.05 * float(i % 3))
				_blade(st, Vector3(cos(a), 0, sin(a)) * 0.08, lean + Vector3(0, 0.32 + 0.06 * float(i % 4), 0), 0.05, Color(0.85, 0.95, 0.7), Color(1.0, 1.0, 0.85))
		WILD_HEADS:
			for i in 4:
				var a := float(i) * 2.2 + 0.4
				var p := Vector3(cos(a) * 0.16, 0.0, sin(a) * 0.16)
				_blade(st, p, p * 1.3 + Vector3(0, 0.42, 0), 0.015, Color(0.5, 0.65, 0.35), Color(0.5, 0.65, 0.35))
				_flat(st, p * 1.3 + Vector3(0, 0.43, 0), 0.05, Color.WHITE)
		ROCK, BUSH:
			var rm := TreeMeshes.mesh(TreeMeshes.BLOB)
			_meshes[kind] = rm
			return rm
		POOL:
			var q := QuadMesh.new()
			q.size = Vector2(2, 2)
			q.orientation = PlaneMesh.FACE_Y
			_meshes[kind] = q
			return q
	if not (kind in FLAT_UP):
		st.generate_normals()
	var m := st.commit()
	_meshes[kind] = m
	return m


static func material(kind: int) -> Material:
	if kind == BUSH:
		return TreeMeshes.material(TreeMeshes.BLOB)
	var key := kind if kind in [LAMP_HEAD, PARK_HEAD, POOL] else (TUFT if kind in FLAT_UP else 0)
	if _mats.has(key):
		return _mats[key]
	var m: Material
	if key == TUFT:
		var gm := StandardMaterial3D.new()
		gm.vertex_color_use_as_albedo = true
		gm.roughness = 1.0
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		m = gm
	elif key == 0:
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 0.7
		m = sm
	elif key == POOL:
		var pm := ShaderMaterial.new()
		pm.shader = load("res://shaders/light_pool.gdshader")
		m = pm
	else:
		var hm := ShaderMaterial.new()
		hm.shader = load("res://shaders/lamp_head.gdshader")
		m = hm
	_mats[key] = m
	return m


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o := c + n * h
		var du := u * h
		var dv := v * h
		var p := [o - du - dv, o + du - dv, o + du + dv, o - du + dv]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(p[i])


static func _cyl(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, col: Color) -> void:
	var seg := 6
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var b0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		for p in [b0, t0, t1, b0, t1, b1]:
			st.set_color(col)
			st.add_vertex(p)


static func _blade(st: SurfaceTool, base: Vector3, tip: Vector3, w: float, c0: Color, c1: Color) -> void:
	var up := (tip - base).normalized()
	var side := up.cross(Vector3(0.3, 0.1, 1.0)).normalized() * w
	for v in [[base - side, c0], [base + side, c0], [tip, c1]]:
		st.set_normal(Vector3.UP)
		st.set_color(v[1])
		st.add_vertex(v[0])


static func _flat(st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	var pts: Array[Vector3] = []
	for i in 5:
		var a := TAU * i / 5.0
		pts.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
	for i in 5:
		for p in [c + Vector3(0, 0.01, 0), pts[i], pts[(i + 1) % 5]]:
			st.set_normal(Vector3.UP)
			st.set_color(col)
			st.add_vertex(p)
