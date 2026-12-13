class_name TreeMeshes
extends RefCounted

enum { TRUNK, BLOB, BIRCH, OAK, PINE, SPRUCE, LINDEN, MAPLE, WILLOW, POPLAR, FRUIT, DEAD, SAPLING, CONIFER, COUNT }

const AUTUMN := {
	BIRCH: Color(0.65, 0.48, 0.08), OAK: Color(0.49, 0.26, 0.08),
	LINDEN: Color(0.61, 0.47, 0.09), MAPLE: Color(0.62, 0.19, 0.06),
	WILLOW: Color(0.48, 0.42, 0.12), POPLAR: Color(0.69, 0.52, 0.11),
	FRUIT: Color(0.56, 0.29, 0.07), SAPLING: Color(0.59, 0.39, 0.10),
}
const CROWNS := {
	BIRCH: [Vector3(0.44, 0.56, 0.46), 2.45, 0.65, 4, Color(0.28, 0.43, 0.13)],
	OAK: [Vector3(0.85, 0.65, 0.85), 2.08, 0.94, 5, Color(0.17, 0.29, 0.09)],
	PINE: [Vector3(0.7, 0.29, 0.7), 3.43, 0.64, 4, Color(0.12, 0.24, 0.10)],
	LINDEN: [Vector3(0.81, 0.96, 0.81), 2.35, 0.36, 3, Color(0.20, 0.36, 0.10)],
	MAPLE: [Vector3(0.84, 0.72, 0.84), 2.3, 0.50, 5, Color(0.23, 0.34, 0.10)],
	WILLOW: [Vector3(0.47, 0.99, 0.47), 1.52, 0.94, 6, Color(0.30, 0.38, 0.14)],
	POPLAR: [Vector3(0.42, 1.06, 0.42), 2.93, 0.20, 4, Color(0.22, 0.36, 0.13)],
	FRUIT: [Vector3(0.52, 0.41, 0.52), 1.31, 0.43, 4, Color(0.26, 0.40, 0.10)],
	SAPLING: [Vector3(0.25, 0.46, 0.25), 1.02, 0.13, 3, Color(0.32, 0.45, 0.14)],
}

const TRUNK_HEIGHTS := {
	BIRCH: 3.0, OAK: 2.30, PINE: 3.50, SPRUCE: 1.0, LINDEN: 2.75, MAPLE: 2.65,
	WILLOW: 2.30, POPLAR: 4.12, FRUIT: 1.53, DEAD: 2.65, SAPLING: 1.36,
}
const TRUNK_RADII := {
	BIRCH: 0.065, OAK: 0.18, PINE: 0.09, SPRUCE: 0.085, LINDEN: 0.105, MAPLE: 0.10,
	WILLOW: 0.12, POPLAR: 0.075, FRUIT: 0.08, DEAD: 0.09, SAPLING: 0.035,
}

static var _cluster: Array
static var _prop_blob: Mesh

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func is_species(kind: int) -> bool:
	return kind >= BIRCH and kind <= SAPLING


static func mesh(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	match kind:
		TRUNK:
			m = _trunk()
		BLOB:
			m = _lobed_blob()
		CONIFER:
			m = _conifer()
		_:
			m = _species(kind)
	_meshes[kind] = m
	return m


static func material(kind: int) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	if is_species(kind):
		var species := ShaderMaterial.new()
		species.shader = preload("res://shaders/tree_season.gdshader")
		species.set_shader_parameter("autumn_color", AUTUMN.get(kind, Color.WHITE))
		_mats[kind] = species
		return species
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
		sm.set_shader_parameter("tex", ProcTex.noise_gray(303 + (2 if kind == CONIFER else kind), 0.62, 1.12, 0.35))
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


static func prop_blob() -> Mesh:
	if _prop_blob == null:
		_prop_blob = _blob()
	return _prop_blob


static func _blob(seg: int = 9, rings: int = 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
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


static func _lobed_blob() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobe := _blob(6, 4).surface_get_arrays(0)
	for i in 5:
		var a := i * TAU / 5.0
		_stamp(st, lobe, Vector3(cos(a) * 0.39, sin(i * 2.4) * 0.16, sin(a) * 0.39),
			Vector3(0.61, 0.8, 0.64), Color.WHITE, a, i + 1)
	return st.commit()


static func _conifer() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tiers := [[0.0, 0.34, 1.0], [0.15, 0.48, 0.86], [0.31, 0.62, 0.68], [0.47, 0.77, 0.53], [0.63, 0.89, 0.36], [0.77, 1.0, 0.21]]
	var seg := 12
	st.set_smooth_group(-1)
	for t in tiers:
		var y0: float = t[0]
		var y1: float = t[1]
		var r: float = t[2]
		var apex := Vector3(0, y1, 0)
		for i in seg:
			var a0 := TAU * i / seg + y0 * 8.0
			var a1 := TAU * ((i + 1) % seg) / seg + y0 * 8.0
			var r0 := r * (0.85 + 0.22 * cos(a0 * 5.0) + 0.17 * cos(i * PI))
			var r1 := r * (0.85 + 0.22 * cos(a1 * 5.0) - 0.17 * cos(i * PI))
			var p0 := Vector3(cos(a0) * r0, y0 + 0.025 * sin(a0 * 3.0), sin(a0) * r0)
			var p1 := Vector3(cos(a1) * r1, y0 + 0.025 * sin(a1 * 3.0), sin(a1) * r1)
			st.set_uv(Vector2(1.0 + y0 * 8.0, 0.0))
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


static func _species(kind: int) -> ArrayMesh:
	if _cluster.is_empty():
		_cluster = _blob(6, 4).surface_get_arrays(0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height: float = TRUNK_HEIGHTS[kind]
	var radius: float = TRUNK_RADII[kind]
	var bark := Color(0.31, 0.22, 0.14, 0.0)
	if kind == BIRCH:
		bark = Color(0.78, 0.76, 0.68, 0.0)
	elif kind == DEAD:
		bark = Color(0.42, 0.37, 0.30, 0.0)
	var sections := 13 if kind == BIRCH else (4 if kind == PINE else 1)
	for section in sections:
		var bottom := float(section) / sections
		var top := float(section + 1) / sections
		_branch(st, Vector3(0, bottom * height, 0), Vector3(0, top * height, 0),
			radius * lerpf(1.0, 0.16, bottom), radius * lerpf(1.0, 0.16, top),
			Color(0.48, 0.24, 0.12, 0.0) if kind == PINE and section >= 2 else bark,
			section if kind == BIRCH and section % 3 != 0 else -1)
	if kind == SPRUCE:
		_stamp(st, mesh(CONIFER).surface_get_arrays(0), Vector3(0, 0.48, 0),
			Vector3(0.85, 3.6, 0.85), Color(0.13, 0.24, 0.11, 0.0), 0.0)
		return st.commit()

	var crown: Array = CROWNS.get(kind, [Vector3.ZERO, 1.9, 0.59, 4, Color.BLACK])
	var spread: float = crown[2]
	var count: int = crown[3]
	var center: float = crown[1]
	var scale: Vector3 = crown[0]
	var foliage: Color = crown[4]
	foliage.a = 1.0 if AUTUMN.has(kind) else 0.0
	for i in count:
		var angle := TAU * i / count + 0.35 * sin(float(i) * 2.5)
		var dy := sin(i * 2.4) * 0.29
		if kind == POPLAR or kind == BIRCH:
			dy = lerpf(-0.49, 0.65, float(i) / (count - 1))
		elif kind == PINE:
			dy *= 0.45
		var reach := spread * (1.0 + 0.17 * sin(i * 3.8 + kind))
		var offset := Vector3(cos(angle) * reach, center + dy, sin(angle) * reach)
		var fork := Vector3(0, lerpf(center * 0.55, center * 0.78, float(i) / count), 0)
		var elbow := fork.lerp(offset, 0.63)
		elbow.y += 0.18
		var tip := offset + Vector3(0, 0.23, 0)
		_branch(st, fork, elbow, radius * 0.53, radius * 0.28, bark)
		_branch(st, elbow, tip, radius * 0.28, radius * 0.08, bark)
		if kind != DEAD:
			var shade := foliage * (0.90 + 0.13 * cos(i * 2.4))
			shade.a = foliage.a
			_stamp(st, _cluster, offset, scale * (0.83 + 0.17 * cos(i * 3.2)), shade, angle, i + 1)
	if kind in [OAK, LINDEN, MAPLE, POPLAR, WILLOW]:
		_stamp(st, _cluster, Vector3(0, center + scale.y * 0.55, 0), scale, foliage, 0.0, count + 1)
	return st.commit()


static func _branch(st: SurfaceTool, start: Vector3, end: Vector3, base: float, tip: float,
		bark: Color, stripe: int = -1) -> void:
	st.set_uv(Vector2.ZERO)
	var axis := (end - start).normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.z) > 0.9 else Vector3.FORWARD).normalized()
	var across := side.cross(axis)
	for i in 5:
		var a := TAU * i / 5.0
		var b := TAU * (i + 1) / 5.0
		var n0 := side * cos(a) + across * sin(a)
		var n1 := side * cos(b) + across * sin(b)
		var normal := (n0 + n1).normalized()
		var shade := bark.darkened(0.58 if stripe >= 0 and (i + stripe * 2) % 5 == 0 else 0.05 * i)
		for point: Vector3 in [start + n0 * base, end + n1 * tip, end + n0 * tip,
				start + n0 * base, start + n1 * base, end + n1 * tip]:
			st.set_normal(normal)
			st.set_color(shade)
			st.add_vertex(point)


static func _stamp(st: SurfaceTool, arrays: Array, center: Vector3, scale: Vector3, color: Color, yaw: float, lobe: int = 0) -> void:
	var rotation := Basis(Vector3.UP, yaw)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if lobe == 0 else PackedVector2Array()
	for i in vertices.size():
		var p := vertices[i]
		var jitter := 1.0 + 0.12 * sin(p.dot(Vector3(9.1, 15.3, 22.7)) + lobe * 5.1) if lobe > 0 else 1.0
		st.set_uv(uv[i] if lobe == 0 else Vector2(float(lobe), 0.0))
		st.set_normal(rotation * (normals[i] / scale).normalized())
		st.set_color(color)
		st.add_vertex(center + rotation * (p * scale * jitter))
