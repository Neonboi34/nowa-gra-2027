class_name TreeMeshes
extends RefCounted

enum { TRUNK, BLOB, CONIFER }

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func mesh(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	match kind:
		TRUNK:
			m = _trunk()
		BLOB:
			m = _blob()
		_:
			m = _conifer()
	_meshes[kind] = m
	return m


static func material(kind: int) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var mat: Material
	if kind == TRUNK:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		m.albedo_texture = ProcTex.noise_gray(301, 0.7, 1.05, 0.2)
		m.uv1_scale = Vector3(0.8, 0.8, 0.8)
		mat = m
	else:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/canopy.gdshader")
		sm.set_shader_parameter("tex", ProcTex.noise_gray(303 + kind, 0.62, 1.12, 0.35))
		mat = sm
	_mats[kind] = mat
	return mat


static func _trunk() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var seg := 6
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var b0 := Vector3(cos(a0), 0, sin(a0))
		var b1 := Vector3(cos(a1), 0, sin(a1))
		var t0 := b0 * 0.6 + Vector3(0, 1, 0)
		var t1 := b1 * 0.6 + Vector3(0, 1, 0)
		for p in [b0, t0, t1, b0, t1, b1]:
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _bump(d: Vector3) -> float:
	var r := 1.0
	r += 0.12 * sin(d.x * 4.1 + d.z * 1.7) * cos(d.y * 3.3 + d.x * 2.0)
	r += 0.07 * sin(d.z * 6.3 - d.y * 2.9 + 1.3)
	if d.y < -0.2:
		r *= lerpf(1.0, 0.72, clampf((-d.y - 0.2) / 0.8, 0.0, 1.0))
	return r


static func _blob() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var seg := 9
	var rings := 6
	var grid := []
	for j in rings + 1:
		var phi := PI * j / rings
		var row := []
		for i in seg:
			var th := TAU * i / seg + (0.35 if j % 2 == 1 else 0.0)
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			row.append(d * _bump(d))
		grid.append(row)
	for j in rings:
		for i in seg:
			var i1 := (i + 1) % seg
			var a: Vector3 = grid[j][i]
			var b: Vector3 = grid[j][i1]
			var c: Vector3 = grid[j + 1][i]
			var d: Vector3 = grid[j + 1][i1]
			if j > 0:
				for p in [a, c, b]:
					st.add_vertex(p)
			if j < rings - 1:
				for p in [b, c, d]:
					st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _conifer() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := [[0.0, 0.55, 1.0], [0.3, 0.8, 0.74], [0.56, 1.0, 0.48]]
	var seg := 8
	for t in tiers:
		var y0: float = t[0]
		var y1: float = t[1]
		var r: float = t[2]
		var apex := Vector3(0, y1, 0)
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
			var p1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
			var n := (p1 - p0).cross(apex - p0).normalized()
			if n.y < 0.0:
				n = -n
			for p in [p0, apex, p1]:
				st.set_normal(n)
				st.add_vertex(p)
			var c := Vector3(0, y0 + 0.05, 0)
			for p in [p0, p1, c]:
				st.set_normal(Vector3.DOWN)
				st.add_vertex(p)
	return st.commit()
