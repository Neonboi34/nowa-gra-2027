class_name TreeMeshes
extends RefCounted

enum { TRUNK, BLOB, BIRCH, OAK, PINE, SPRUCE, LINDEN, MAPLE, WILLOW, POPLAR, FRUIT, DEAD, SAPLING, CONIFER, CHESTNUT, ROWAN, HORNBEAM, ALDER, COUNT }

const AUTUMN := {
	BIRCH: Color(0.65, 0.48, 0.08), OAK: Color(0.49, 0.26, 0.08),
	LINDEN: Color(0.61, 0.47, 0.09), MAPLE: Color(0.62, 0.19, 0.06),
	WILLOW: Color(0.48, 0.42, 0.12), POPLAR: Color(0.69, 0.52, 0.11),
	FRUIT: Color(0.56, 0.29, 0.07), SAPLING: Color(0.59, 0.39, 0.10),
	CHESTNUT: Color(0.58, 0.36, 0.07), ROWAN: Color(0.7, 0.22, 0.08),
	HORNBEAM: Color(0.66, 0.5, 0.1), ALDER: Color(0.4, 0.36, 0.14),
}
const CROWNS := {
	BIRCH: Color(0.28, 0.43, 0.13, 1), OAK: Color(0.17, 0.29, 0.09, 1),
	PINE: Color(0.12, 0.24, 0.10, 0), SPRUCE: Color(0.13, 0.24, 0.11, 0),
	LINDEN: Color(0.20, 0.36, 0.10, 1), MAPLE: Color(0.23, 0.34, 0.10, 1),
	WILLOW: Color(0.30, 0.38, 0.14, 1), POPLAR: Color(0.22, 0.36, 0.13, 1),
	FRUIT: Color(0.26, 0.40, 0.10, 1), SAPLING: Color(0.32, 0.45, 0.14, 1),
	CHESTNUT: Color(0.15, 0.30, 0.09, 1), ROWAN: Color(0.27, 0.42, 0.14, 1),
	HORNBEAM: Color(0.19, 0.34, 0.11, 1), ALDER: Color(0.14, 0.27, 0.12, 1),
}
const VARIANT_COUNT := 6
const BASE_VARIANTS := 3
const BARK := Color(0.31, 0.22, 0.14, 0)

const TRUNK_HEIGHTS := {
	BIRCH: 3.0, OAK: 2.30, PINE: 3.50, SPRUCE: 1.0, LINDEN: 2.75, MAPLE: 2.65,
	WILLOW: 2.30, POPLAR: 4.12, FRUIT: 1.53, DEAD: 2.65, SAPLING: 1.36,
	CHESTNUT: 2.2, ROWAN: 1.7, HORNBEAM: 2.2, ALDER: 2.6,
}
const TRUNK_RADII := {
	BIRCH: 0.065, OAK: 0.18, PINE: 0.09, SPRUCE: 0.085, LINDEN: 0.105, MAPLE: 0.10,
	WILLOW: 0.12, POPLAR: 0.075, FRUIT: 0.08, DEAD: 0.09, SAPLING: 0.035,
	CHESTNUT: 0.17, ROWAN: 0.05, HORNBEAM: 0.11, ALDER: 0.065,
}
const SUBSTITUTES := {
	BIRCH: [ALDER, 15], OAK: [HORNBEAM, 14], LINDEN: [CHESTNUT, 20], MAPLE: [HORNBEAM, 18],
	SAPLING: [ROWAN, 30], WILLOW: [ALDER, 20], FRUIT: [ROWAN, 12],
}

static var _cluster: Array
static var _prop_blob: Mesh

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func is_species(kind: int) -> bool:
	return (kind >= BIRCH and kind <= SAPLING) or (kind >= CHESTNUT and kind <= ALDER)


static func batch_key(kind: int, x: float, z: float, origin: Array, frozen: bool = false) -> int:
	var position := Vector2i(roundi((x + float(origin[0])) * 16.0), roundi((z + float(origin[1])) * 16.0))
	var h := hash(position)
	if frozen:
		return kind + COUNT * (h % BASE_VARIANTS)
	var shown := kind
	if SUBSTITUTES.has(kind):
		var sub: Array = SUBSTITUTES[kind]
		if (h / 7) % 100 < int(sub[1]):
			shown = sub[0]
	var variant := h % BASE_VARIANTS
	if (h / BASE_VARIANTS) % 2 == 1:
		variant += BASE_VARIANTS
	return shown + COUNT * variant


static func mesh(kind: int, variant: int = 0) -> Mesh:
	var key := kind + COUNT * variant
	if _meshes.has(key):
		return _meshes[key]
	var m: Mesh
	match kind:
		TRUNK:
			m = _trunk()
		BLOB:
			m = _lobed_blob()
		CONIFER:
			m = _conifer()
		_:
			m = _species(kind, variant)
			if variant >= BASE_VARIANTS:
				m = _restyle(m, kind, variant)
	_meshes[key] = m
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


static func _species(kind: int, variant: int) -> ArrayMesh:
	if _cluster.is_empty():
		_cluster = _blob(6, 4).surface_get_arrays(0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1877 + kind * 83 + variant * 5197
	variant = variant % BASE_VARIANTS
	match kind:
		OAK:
			_oak(st, rng, variant)
		LINDEN, MAPLE:
			_round_crown(st, rng, kind, variant)
		BIRCH:
			_birch(st, rng, variant)
		WILLOW:
			_willow(st, rng, variant)
		POPLAR:
			_poplar(st, rng, variant)
		FRUIT:
			_fruit(st, rng)
		SPRUCE:
			_spruce(st, rng, variant)
		PINE:
			_pine(st, rng, variant)
		DEAD:
			_dead(st, rng, variant)
		SAPLING:
			_sapling(st, rng, variant)
		CHESTNUT:
			_chestnut(st, rng, variant)
		ROWAN:
			_rowan(st, rng, variant)
		HORNBEAM:
			_hornbeam(st, rng, variant)
		ALDER:
			_alder(st, rng, variant)
	return st.commit()


static func _restyle(m: ArrayMesh, kind: int, variant: int) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var us: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var mode := variant % BASE_VARIANTS
	var leafy := false
	for c in cs:
		if c.a > 0.5:
			leafy = true
			break
	var drop := 2 + kind % 3
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var oc := PackedColorArray()
	var ou := PackedVector2Array()
	for t in range(0, vs.size(), 3):
		if mode == 2 and leafy and cs[t].a > 0.5 and int(us[t].x) == drop:
			continue
		for k in 3:
			var p := vs[t + k]
			match mode:
				0:
					p.x += p.y * p.y * 0.07
					p.z += p.y * 0.02
				1:
					p.x *= 1.3 if p.x > 0.0 else 0.75
					p.z *= 0.92
				_:
					if not leafy:
						p.x *= 0.8
						p.z *= 0.8
						p.y *= 1.12
			ov.append(p)
			on.append(ns[t + k])
			oc.append(cs[t + k])
			ou.append(us[t + k])
	a[Mesh.ARRAY_VERTEX] = ov
	a[Mesh.ARRAY_NORMAL] = on
	a[Mesh.ARRAY_COLOR] = oc
	a[Mesh.ARRAY_TEX_UV] = ou
	a[Mesh.ARRAY_TANGENT] = null
	a[Mesh.ARRAY_INDEX] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


static func _chestnut(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[CHESTNUT]
	var fork := Vector3(0.05, height, 0)
	_branch(st, Vector3.ZERO, fork, TRUNK_RADII[CHESTNUT], 0.1, BARK)
	var count := 6 + variant
	for i in count:
		var angle := TAU * i / count + rng.randf_range(-0.2, 0.2)
		var crown := _radial(angle, 0.5 + 0.3 * (i % 2), height + 0.45 + 0.35 * (i % 3))
		if i % 3 == 0:
			_branch(st, fork, crown, 0.08, 0.03, BARK)
		_leaf(st, CHESTNUT, rng, crown, Vector3(0.82, 0.6, 0.76), i + 1)
	_leaf(st, CHESTNUT, rng, Vector3(0, height + 1.2, 0), Vector3(0.8, 0.55, 0.74), count + 1)


static func _rowan(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[ROWAN]
	var top := Vector3(0.04 * variant, height, 0)
	_branch(st, Vector3.ZERO, top, TRUNK_RADII[ROWAN], 0.02, Color(0.4, 0.34, 0.3, 0))
	var berry := Color(0.82, 0.2, 0.08, 0)
	for i in 3 + variant:
		var crown := _radial(i * 2.4 + variant, 0.3 + 0.12 * (i % 2), height - 0.25 + 0.11 * i)
		_branch(st, top - Vector3.UP * 0.5, crown, 0.025, 0.01, BARK)
		_leaf(st, ROWAN, rng, crown, Vector3(0.38, 0.28, 0.36), i + 1)
		_stamp(st, _cluster, crown + _radial(i * 1.7, 0.22, -0.12), Vector3(0.12, 0.09, 0.12), berry, 0.0, i + 9)
	_leaf(st, ROWAN, rng, top, Vector3(0.34, 0.34, 0.32), 8)


static func _hornbeam(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[HORNBEAM]
	_branch(st, Vector3.ZERO, Vector3(0, height, 0), TRUNK_RADII[HORNBEAM], 0.05, Color(0.5, 0.47, 0.42, 0))
	var count := 5 + variant
	for i in count:
		var t := float(i) / float(count)
		var crown := _radial(i * 2.4, 0.3 * sin(t * PI) + 0.1, height - 0.45 + t * 1.55)
		var w := 0.5 * sin(t * PI * 0.9 + 0.35) + 0.18
		_leaf(st, HORNBEAM, rng, crown, Vector3(w, 0.4, w * 0.95), i + 1)


static func _alder(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[ALDER]
	var bark := Color(0.2, 0.17, 0.14, 0)
	var lean := _radial(0.7 + variant, 0.18, 0.0)
	_branch(st, Vector3.ZERO, lean * 0.4 + Vector3.UP * height * 0.5, TRUNK_RADII[ALDER], 0.045, bark)
	_branch(st, lean * 0.4 + Vector3.UP * height * 0.5, lean + Vector3.UP * height, 0.045, 0.015, bark)
	if variant > 0:
		_branch(st, Vector3.ZERO, -lean * 0.5 + Vector3.UP * (height - 0.3), 0.045, 0.02, bark)
	for i in 4 + variant:
		var t := float(i) / float(3 + variant)
		var crown := lean * (0.5 + t * 0.5) + _radial(i * 2.1, 0.22, 1.35 + t * 1.5)
		_leaf(st, ALDER, rng, crown, Vector3(0.44 - 0.12 * t, 0.42, 0.42 - 0.1 * t), i + 1)


static func _radial(angle: float, reach: float, height: float) -> Vector3:
	return Vector3(cos(angle) * reach, height, sin(angle) * reach)


static func _leaf(st: SurfaceTool, kind: int, rng: RandomNumberGenerator, center: Vector3,
		scale: Vector3, tag: int) -> void:
	var color: Color = CROWNS[kind]
	var shade := color * rng.randf_range(0.86, 1.12)
	shade.a = color.a
	_stamp(st, _cluster, center, scale * rng.randf_range(0.9, 1.1), shade, rng.randf_range(0.0, TAU), tag)


static func _oak(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var fork := Vector3(0.08, float(TRUNK_HEIGHTS[OAK]) * 0.53, 0)
	_branch(st, Vector3.ZERO, fork, TRUNK_RADII[OAK], 0.135, BARK)
	var count := 6 + variant
	for arm in 3:
		var angle := TAU * arm / 3.0 + rng.randf_range(-0.3, 0.3)
		var elbow := _radial(angle, rng.randf_range(0.56, 0.76), rng.randf_range(1.62, 1.94))
		_branch(st, fork, elbow, 0.113, 0.075, BARK)
		for j in 3 if arm < count - 6 else 2:
			var heading := angle + (j - 0.5) * 0.66
			var crown := _radial(heading, rng.randf_range(0.88, 1.48), rng.randf_range(2.15, 2.98))
			_branch(st, elbow, crown, 0.063, 0.022, BARK)
			_leaf(st, OAK, rng, crown, Vector3(0.73, 0.62, 0.68), 1 + arm * 3 + j)


static func _round_crown(st: SurfaceTool, rng: RandomNumberGenerator, kind: int, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[kind]
	var radius: float = TRUNK_RADII[kind]
	var linden := kind == LINDEN
	var count := 4 + variant
	_branch(st, Vector3.ZERO, Vector3(0, height, 0), radius, 0.025, BARK)
	for i in count:
		var angle := TAU * i / count + rng.randf_range(-0.17, 0.17)
		var crown := _radial(angle, 0.49 if linden else 0.68, height + rng.randf_range(-0.38, 0.03))
		if i == 0 or i == (count >> 1):
			_branch(st, Vector3(0, height - 1.25, 0), crown, radius * 0.54, 0.019, BARK)
		var scale := Vector3(0.61, 0.79, 0.61) if linden else Vector3(0.75, 0.58, 0.69)
		_leaf(st, kind, rng, crown, scale, i + 1)
	_leaf(st, kind, rng, Vector3(0, height + (0.63 if linden else 0.37), 0),
		Vector3(0.7, 0.88, 0.67) if linden else Vector3(0.87, 0.59, 0.78), count + 1)


static func _birch(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var bark := Color(0.85, 0.82, 0.74, 0)
	var height: float = TRUNK_HEIGHTS[BIRCH]
	var radius: float = TRUNK_RADII[BIRCH]
	var bend := _radial(rng.randf_range(0.0, TAU), 0.22 + 0.05 * variant, 0.0)
	var base := Vector3.ZERO
	for i in 12:
		var t := (i + 1) / 12.0
		var point := bend * t * t + Vector3.UP * height * t
		_branch(st, base, point, radius * (1.0 - 0.85 * i / 12.0), radius * (1.0 - 0.85 * t),
			bark, i if i % 3 != 0 else -1)
		base = point
	var count := 2 if variant == 0 else 3
	for i in count:
		var y := 1.75 + i * (1.32 if count == 2 else 0.72)
		var crown := bend * 0.6 + _radial(i * 2.5 + variant, rng.randf_range(0.36, 0.57), y)
		_branch(st, bend * 0.4 + Vector3.UP * (y - 0.55), crown, 0.033, 0.009, bark)
		_leaf(st, BIRCH, rng, crown, Vector3(0.43, 0.39, 0.36) * (1.0 - 0.11 * i), i + 1)


static func _willow(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[WILLOW]
	var hub := Vector3(0, height - 0.32, 0)
	_branch(st, Vector3.ZERO, hub, TRUNK_RADII[WILLOW], 0.065, BARK)
	_leaf(st, WILLOW, rng, hub + Vector3.UP * 0.36, Vector3(1.52, 0.67, 1.39), 1)
	var count := 10 + variant
	for i in count:
		var angle := TAU * i / count + rng.randf_range(-0.11, 0.11)
		var top := _radial(angle, rng.randf_range(0.88, 1.13), height)
		var knee := _radial(angle, rng.randf_range(1.44, 1.66), top.y - rng.randf_range(0.45, 0.76))
		var tip := _radial(angle + rng.randf_range(-0.11, 0.11), 1.58, rng.randf_range(0.34, 0.93))
		if i % 3 == 0:
			_branch(st, hub - Vector3.UP * 0.38, top, 0.06, 0.018, BARK)
		var color: Color = CROWNS[WILLOW]
		var shade := color * rng.randf_range(0.81, 1.14)
		shade.a = 1.0
		_branch(st, top, knee, 0.26, 0.32, shade, -1, i + 1)
		_branch(st, knee, tip, 0.32, 0.012, shade, -1, i + 1)


static func _poplar(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[POPLAR]
	_branch(st, Vector3.ZERO, Vector3(0, height, 0), TRUNK_RADII[POPLAR], 0.017, BARK)
	var count := 5 + variant
	for i in count:
		var t := float(i) / (count - 1)
		var crown := _radial(i * 2.4 + variant, rng.randf_range(0.09, 0.22), lerpf(1.53, height, t))
		var width := lerpf(0.54, 0.25, t)
		_leaf(st, POPLAR, rng, crown, Vector3(width, 0.71 - t * 0.13, width), i + 1)


static func _fruit(st: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var fork := Vector3.UP * float(TRUNK_HEIGHTS[FRUIT]) * 0.37
	_branch(st, Vector3.ZERO, fork, TRUNK_RADII[FRUIT], 0.064, BARK)
	for i in 3:
		var angle := TAU * i / 3.0 + rng.randf_range(-0.31, 0.31)
		var elbow := _radial(angle, 0.55, rng.randf_range(0.91, 1.21))
		var crown := _radial(angle, rng.randf_range(0.76, 0.99), rng.randf_range(1.28, 1.52))
		_branch(st, fork, elbow, 0.051, 0.035, BARK)
		_branch(st, elbow, crown, 0.035, 0.012, BARK)
		_leaf(st, FRUIT, rng, crown, Vector3(0.68, 0.35, 0.61), i + 1)
	_leaf(st, FRUIT, rng, Vector3.UP * 1.58, Vector3(0.71, 0.38, 0.72), 4)


static func _spruce(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	_branch(st, Vector3.ZERO, Vector3.UP * float(TRUNK_HEIGHTS[SPRUCE]), TRUNK_RADII[SPRUCE], 0.04, BARK)
	var tiers := 6 + variant
	var color: Color = CROWNS[SPRUCE]
	for i in tiers:
		var t := float(i) / (tiers - 1)
		var y := lerpf(0.51, 3.51, t) + rng.randf_range(-0.08, 0.08)
		var width := lerpf(0.96, 0.20, t) * rng.randf_range(0.88, 1.12)
		var apex := _radial(rng.randf_range(0.0, TAU), 0.10 * t, y + lerpf(1.13, 0.67, t))
		var phase := rng.randf_range(0.0, TAU)
		var rim := PackedVector3Array()
		for j in 12:
			var reach := width * (1.0 if j % 2 == 0 else 0.66)
			rim.append(_radial(phase + TAU * j / 12.0, reach * rng.randf_range(0.85, 1.15),
				y + rng.randf_range(-0.09, 0.10)))
		for j in rim.size():
			var a := rim[j]
			var b := rim[(j + 1) % rim.size()]
			_triangle(st, a, b, apex, color, i + 1)
			_triangle(st, b, a, Vector3.UP * (y + 0.13), color, i + 1)


static func _pine(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var rust := Color(0.52, 0.27, 0.15, 0)
	var height: float = TRUNK_HEIGHTS[PINE]
	var radius: float = TRUNK_RADII[PINE]
	var bend := _radial(0.9 * variant, 0.25, height * 0.52)
	var top := _radial(0.9 * variant - 0.5, 0.48, height)
	_branch(st, Vector3.ZERO, bend, radius, 0.067, BARK)
	_branch(st, bend, top, 0.067, 0.023, rust)
	var count := 2 if variant == 0 else 3
	for i in count:
		var angle := TAU * i / count + variant * 0.63
		var crown := _radial(angle, rng.randf_range(0.88, 1.24), height + 0.16 - 0.48 * i)
		var root := bend.lerp(top, 0.9 - i * 0.23)
		var elbow := _radial(angle - 0.31, 0.66, crown.y - 0.38)
		_branch(st, root, elbow, 0.052, 0.034, rust)
		_branch(st, elbow, crown, 0.034, 0.014, rust)
		_leaf(st, PINE, rng, crown, Vector3(0.70, 0.25, 0.53), i + 1)


static func _dead(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var bark := Color(0.42, 0.37, 0.30, 0)
	var radius: float = TRUNK_RADII[DEAD]
	var height: float = TRUNK_HEIGHTS[DEAD]
	var fork := Vector3(-0.13, height * 0.53, 0.06)
	var snag := Vector3(0.09, height * 0.86, -0.09)
	_branch(st, Vector3.ZERO, fork, radius, 0.071, bark)
	_branch(st, fork, snag, 0.071, 0.042, bark)
	_branch(st, snag, Vector3(-0.11, height + variant * 0.12, -0.15), 0.042, 0.016, bark)
	for i in 3 + variant:
		var angle := i * 2.4
		var y := 1.34 + i * 0.23
		var elbow := _radial(angle, rng.randf_range(0.39, 0.65), y + 0.15)
		_branch(st, fork.lerp(snag, i * 0.15), elbow, 0.047, 0.028, bark)
		_branch(st, elbow, _radial(angle + 0.17, 0.86, y + 0.55), 0.028, 0.007, bark)
		_branch(st, elbow, _radial(angle - 0.46, 0.70, y + 0.82), 0.021, 0.004, bark)


static func _sapling(st: SurfaceTool, rng: RandomNumberGenerator, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[SAPLING]
	var top := Vector3(variant * 0.08, height, 0)
	_branch(st, Vector3.ZERO, top, TRUNK_RADII[SAPLING], 0.009, BARK)
	_leaf(st, SAPLING, rng, top, Vector3(0.29, 0.47, 0.26), 1)
	for i in variant + 1:
		var crown := _radial(i * 2.4 + variant, 0.22, 0.85 + i * 0.14)
		_leaf(st, SAPLING, rng, crown, Vector3(0.22, 0.32, 0.22), i + 2)


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, tag: int) -> void:
	st.set_normal((c - a).cross(b - a).normalized())
	st.set_color(color)
	st.set_uv(Vector2(tag, 0))
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)



static func _branch(st: SurfaceTool, start: Vector3, end: Vector3, base: float, tip: float,
		bark: Color, stripe: int = -1, crown_tag: int = 0) -> void:
	st.set_uv(Vector2(crown_tag, 0))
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
