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
	BLOB: Color(0.65, 0.91, 0.89, 1), CONIFER: Color(0.65, 0.87, 0.98, 0),
	BIRCH: Color(0.19, 0.41, 0.16, 1), OAK: Color(0.13, 0.32, 0.13, 1),
	PINE: Color(0.15, 0.35, 0.16, 0), SPRUCE: Color(0.11, 0.30, 0.24, 0),
	LINDEN: Color(0.16, 0.37, 0.13, 1), MAPLE: Color(0.14, 0.33, 0.17, 1),
	WILLOW: Color(0.37, 0.53, 0.16, 1), POPLAR: Color(0.17, 0.37, 0.19, 1),
	FRUIT: Color(0.18, 0.38, 0.13, 1), SAPLING: Color(0.20, 0.43, 0.15, 1),
	CHESTNUT: Color(0.13, 0.32, 0.14, 1), ROWAN: Color(0.19, 0.40, 0.17, 1),
	HORNBEAM: Color(0.14, 0.34, 0.14, 1), ALDER: Color(0.12, 0.30, 0.16, 1),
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
const CROWN_SIZES := {
	BIRCH: Vector2(1.0, 3.4), OAK: Vector2(1.6, 3.5), PINE: Vector2(1.2, 3.9), SPRUCE: Vector2(1.2, 4.2),
	LINDEN: Vector2(1.2, 4.1), MAPLE: Vector2(1.35, 3.65), WILLOW: Vector2(1.4, 3.4), POPLAR: Vector2(0.5, 4.7),
	FRUIT: Vector2(1.2, 2.7), DEAD: Vector2(0.7, 2.7), SAPLING: Vector2(0.3, 1.7), CHESTNUT: Vector2(1.5, 3.8),
	ROWAN: Vector2(0.75, 2.1), HORNBEAM: Vector2(0.85, 3.6), ALDER: Vector2(0.75, 3.2),
}
const SUBSTITUTES := {
	BIRCH: [ALDER, 15], OAK: [HORNBEAM, 14], LINDEN: [CHESTNUT, 20], MAPLE: [HORNBEAM, 18],
	SAPLING: [ROWAN, 30], WILLOW: [ALDER, 20], FRUIT: [ROWAN, 12],
}

enum { SMALL, MEDIUM, LARGE }

class TreeSurface:
	var kind: int
	var variant: int
	var rng := RandomNumberGenerator.new()
	var center := Vector3.ZERO
	var bearing: float
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var tag := 0

	func _init(species: int, style: int = 0) -> void:
		kind = species
		variant = style
		rng.seed = 1877 + kind * 83 + variant * 5197
		bearing = rng.randf_range(0.0, TAU)

	func point(p: Vector3, n: Vector3, color: Color) -> int:
		vertices.append(p)
		normals.append(n)
		colors.append(color)
		uv.append(Vector2(tag, 0))
		return vertices.size() - 1

	func triangle(a: int, b: int, c: int) -> void:
		indices.append(a)
		indices.append(b)
		indices.append(c)

	func connect_rings(first: int, sides: int) -> void:
		for i in sides:
			var a := first + i
			var b := first + (i + 1) % sides
			triangle(a, b, a + sides)
			triangle(a + sides, b, b + sides)

	func commit() -> ArrayMesh:
		if variant >= BASE_VARIANTS:
			var mode := variant % BASE_VARIANTS
			for i in vertices.size():
				var p := vertices[i]
				var n := normals[i]
				if mode == 0:
					p.x += p.y * 0.16
					p.z += p.y * 0.02
					n.y -= n.x * 0.16 + n.z * 0.02
				elif mode == 1:
					var scale := Vector3(1.3 if p.x > 0.0 else 0.75, 1.0, 0.92)
					p *= scale
					n /= scale
				elif not AUTUMN.has(kind):
					p *= Vector3(0.8, 1.12, 0.8)
					n /= Vector3(0.8, 1.12, 0.8)
				vertices[i] = p
				normals[i] = n.normalized()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result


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
		sm.set_shader_parameter("canopy_gain", 1.65 if kind == CONIFER else 1.24)
		sm.set_shader_parameter("tex", ProcTex.noise_gray(303 + (2 if kind == CONIFER else kind), 0.62, 1.12, 0.35))
		mat = sm
	_mats[kind] = mat
	return mat


static func _trunk() -> ArrayMesh:
	var st := TreeSurface.new(TRUNK)
	var bark := Color(1, 1, 1, 0)
	_branch(st, Vector3.ZERO, Vector3.UP * 0.23, 1.48, 0.96, bark, 12)
	_branch(st, Vector3.UP * 0.23, Vector3.UP, 0.96, 0.55, bark, 12, false, true)
	for i in 3:
		var angle := i * TAU / 3.0
		var root := Vector3.UP * (0.66 + 0.05 * i)
		var side := _radial(angle + PI * 0.5, 0.34)
		var tip := _radial(angle, 2.36 - 0.21 * i, 0.95 + 0.04 * i)
		var high := root + Vector3.UP * 0.078
		var low := root - Vector3.UP * 0.078
		var shade := bark.darkened(0.33)
		_face(st, tip, high, root - side, bark, bark, shade)
		_face(st, tip, root - side, low, bark, shade, shade)
		_face(st, tip, low, root + side, bark, shade, shade)
		_face(st, tip, root + side, high, bark, shade, bark)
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


static func _blob(seg: int = 14, rings: int = 9) -> ArrayMesh:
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


static func _radial(angle: float, reach: float, height: float = 0.0) -> Vector3:
	return Vector3(cos(angle) * reach, height, sin(angle) * reach)


static func _face(st: TreeSurface, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var first := st.point(a, normal, ca)
	st.point(b, normal, cb)
	st.point(c, normal, cc)
	st.triangle(first, first + 1, first + 2)


static func _branch(st: TreeSurface, start: Vector3, end: Vector3, base: float, tip: float,
		bark: Color = BARK, sides: int = 4, marked: bool = false, capped: bool = false) -> void:
	st.tag = 0
	var axis := (end - start).normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.z) > 0.9 else Vector3.BACK).normalized()
	var across := side.cross(axis)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var u := side * cos(a) + across * sin(a)
		var v := side * cos(b) + across * sin(b)
		var lo := start + u * base
		var hi := end + u * tip
		var lo_next := start + v * base
		var hi_next := end + v * tip
		var light := bark.darkened(0.06 * ((i * 3) % 5))
		var dark := light.darkened(0.22)
		_face(st, lo, lo_next, hi_next, dark, dark, light)
		if tip > 0.0:
			_face(st, lo, hi_next, hi, dark, light, light)
		# Interpolate around the taper without smoothing the end grain.
		if sides >= 6 and tip > 0.0:
			var taper := axis * ((base - tip) / start.distance_to(end))
			var n0 := (u + taper).normalized()
			var n1 := (v + taper).normalized()
			var first := st.normals.size() - 6
			for j in 6:
				st.normals[first + j] = n0 if j == 0 or j == 3 or j == 5 else n1
		if capped:
			_face(st, end, hi, hi_next, bark, light, light)
		if marked:
			var ink := Color(0.105, 0.085, 0.075, 0)
			var offset := (u + v) * 0.001
			for j in 2:
				var t := 0.06 + 0.39 * j + 0.052 * ((i * 5 + j) % 6)
				var p := lo.lerp(hi, t) + offset
				var q := lo_next.lerp(hi_next, t + 0.012) + offset
				_face(st, p, q, p + axis * (0.025 + 0.008 * i), ink, ink, ink)


static func _stem(st: TreeSurface, kind: int, fork: Vector3, tip: float, bark: Color = BARK) -> Vector3:
	var radius: float = TRUNK_RADII[kind]
	var collar := Vector3.UP * minf(0.38, fork.y * 0.46)
	# Reserve the 800 triangle canopy budget for dense deciduous species.
	var sides := 10 if kind in [PINE, SPRUCE, SAPLING, DEAD, ROWAN, ALDER] else 6
	_branch(st, Vector3.ZERO, collar, radius * 1.65, radius, bark, sides)
	_branch(st, collar, fork, radius, tip, bark, sides, kind == BIRCH, kind in [OAK, FRUIT, WILLOW, DEAD])
	return collar


static func _tone(color: Color, light: float, warmth: float = 0.0) -> Color:
	return Color(color.r * light * (1.0 + warmth), color.g * light,
		color.b * light * (1.0 - warmth), color.a).clamp()


static func _pad(st: TreeSurface, center: Vector3, size: Vector3, detail: int, tag: int) -> void:
	var rounded := true
	if detail != SMALL:
		var azimuth := st.rng.randf_range(0.0, TAU)
		var offset := _radial(azimuth, 0.79, st.rng.randf_range(-0.49, 0.58))
		_pad(st, center + size * offset, size * 0.54, SMALL, tag + 40)
		size *= 0.89
	st.tag = tag
	var sides := 6 if detail == LARGE else (5 if detail == MEDIUM else 4)
	var rings := 1 if rounded and detail == SMALL else 2
	var yaw := st.rng.randf_range(0.0, TAU)
	var phase := st.rng.randf_range(0.0, TAU)
	var radii := size * Vector3(st.rng.randf_range(0.94, 1.08), st.rng.randf_range(0.90, 1.04),
		st.rng.randf_range(0.90, 1.08))
	var outward := (center - st.center).normalized()
	var color := _tone(CROWNS[st.kind], st.rng.randf_range(0.94, 1.05), 0.065 * sin(tag * 2.4 + st.bearing))
	var start := st.vertices.size()
	for ring in rings:
		var y := 0.0 if rings == 1 else ring * 2.0 - 1.0
		var h := y * 0.49
		var radius := 1.0 if rings == 1 else 0.87
		for i in sides:
			var a := yaw + TAU * i / sides + 0.37 * y
			var wave := 0.16 * sin(3.0 * a + phase) + 0.066 * cos(2.0 * a - yaw)
			var direction := _radial(a, 1.0)
			var rise := h + 0.085 * sin(2.0 * a + phase) + 0.068 * cos(a - yaw)
			var local := direction * radius * (1.0 + wave) + Vector3.UP * rise
			var p := center + radii * local
			var normal := (local / radii).normalized()
			if rounded:
				normal = (p - center).normalized()
			else:
				normal = (normal + 0.44 * outward + Vector3.UP * 0.24).normalized()
			var light := 0.81 + 0.25 * h + 0.13 * direction.dot(outward)
			st.point(p, normal, _tone(color, light, -0.035 * h))
		if ring > 0:
			st.connect_rings(start + (ring - 1) * sides, sides)
	var cap := radii.y * 0.95
	var bottom := st.point(center - Vector3.UP * cap,
		Vector3.DOWN if rounded else (Vector3.DOWN + outward * 0.2).normalized(), _tone(color, 0.48))
	var top := st.point(center + Vector3.UP * cap,
		Vector3.UP if rounded else (Vector3.UP + outward * 0.2).normalized(), _tone(color, 1.09, -0.06))
	var last := start + (rings - 1) * sides
	for i in sides:
		var j := (i + 1) % sides
		st.triangle(bottom, start + j, start + i)
		st.triangle(top, last + i, last + j)


static func _leaf_point(st: TreeSurface, center: Vector3, offset: Vector3, extent: Vector3, color: Color) -> int:
	var p := center + offset
	var normal := offset.normalized()
	var local := (p - st.center) / extent
	var exposure := smoothstep(0.08, 1.0, local.length())
	var height := clampf(local.y, -1.0, 1.0)
	var light := 0.69 + 0.25 * exposure + 0.10 * height + 0.22 * normal.y
	return st.point(p, normal, _tone(color, light, 0.045 * normal.y))


static func _lobe(st: TreeSurface, center: Vector3, shape: Basis, axis: Vector3, extent: Vector3, color: Color) -> void:
	var across := axis.cross(Vector3.UP).normalized().rotated(axis, st.rng.randf_range(0.0, TAU))
	var along := across.cross(axis)
	var reach := st.rng.randf_range(0.70, 0.81)
	var origin := center + shape * (axis * reach)
	var rim := st.vertices.size()
	for i in 6:
		var a := i * TAU / 6.0
		var edge := across * cos(a) + along * sin(a)
		_leaf_point(st, origin, shape * (edge * 0.51 + axis * (0.46 - reach)), extent, color)
	var cap := st.vertices.size()
	for i in 3:
		var a := (2 * i + 1) * TAU / 6.0
		var edge := across * cos(a) + along * sin(a)
		var tip := edge * 0.31 + axis * (0.46 if i == 0 else 0.37)
		_leaf_point(st, origin, shape * tip, extent, color)
	for i in 3:
		var a := rim + 2 * i
		var b := rim + (2 * i + 2) % 6
		st.triangle(a, a + 1, cap + i)
		st.triangle(a + 1, b, cap + i)
		st.triangle(cap + i, b, cap + (i + 1) % 3)
	st.triangle(cap, cap + 1, cap + 2)


static func _clump(st: TreeSurface, center: Vector3, size: Vector3, detail: int, tag: int,
		sweep: Vector3 = Vector3.ZERO) -> void:
	if st.variant == VARIANT_COUNT - 1 and AUTUMN.has(st.kind) and tag == 2 + st.kind % 3:
		return
	if st.kind == PINE or st.kind == WILLOW:
		_pad(st, center, size, detail, tag)
		return
	var crown: Vector2 = CROWN_SIZES.get(st.kind, Vector2.ONE)
	var extent := Vector3(crown.x, maxf(0.3, crown.y - st.center.y), crown.x)
	var radii := size * Vector3(st.rng.randf_range(0.94, 1.06), st.rng.randf_range(0.95, 1.06),
		st.rng.randf_range(0.94, 1.06))
	var shape := Basis.from_scale(radii)
	shape.y -= sweep
	var color := _tone(CROWNS[st.kind], st.rng.randf_range(0.94, 1.04), 0.055 * sin(tag * 2.4 + st.bearing))
	var yaw := st.rng.randf_range(0.0, TAU)
	var sides := 6 if detail == LARGE else 5
	var rings := 3 if detail == LARGE else 2
	st.tag = tag
	var first := st.vertices.size()
	for ring in rings:
		var h := sin(PI * (float(ring + 1) / (rings + 1) - 0.47))
		for i in sides:
			var a := yaw + TAU * (i + 0.5 * ring) / sides
			var y := h + 0.045 * sin(2.0 * a + tag)
			var d := _radial(a, sqrt(1.0 - y * y), y)
			_leaf_point(st, center, shape * d, extent, color)
		if ring > 0:
			st.connect_rings(first + (ring - 1) * sides, sides)
	var last := first + (rings - 1) * sides
	var bottom := _leaf_point(st, center, -shape.y, extent, color)
	var top := _leaf_point(st, center, shape.y, extent, color)
	for i in sides:
		var j := (i + 1) % sides
		st.triangle(bottom, first + j, first + i)
		st.triangle(top, last + i, last + j)
	if detail == SMALL:
		return
	var outward := center - st.center
	var heading := atan2(outward.z, outward.x) + st.rng.randf_range(-0.42, 0.42)
	var sign_side := 1.0 if tag % 2 == 0 else -1.0
	for i in 2:
		var angle := heading + sign_side * (1.91 * i - 0.75)
		var lift := st.rng.randf_range(-0.38, 0.21) if i == 0 else st.rng.randf_range(0.45, 1.35)
		var axis := _radial(angle, 1.0, lift).normalized()
		st.tag = tag + 40 * (i + 1)
		_lobe(st, center, shape, axis, extent, color)


static func _tuft(st: TreeSurface, root: Vector3, end: Vector3, size: Vector3, detail: int,
		tag: int, sweep: Vector3 = Vector3.ZERO, bark: Color = BARK) -> void:
	_branch(st, root, end, 0.015 if detail == SMALL else 0.027, 0.006 if st.kind == PINE else 0.0, bark, 3)
	_clump(st, end, size, detail, tag, sweep)


static func _heading(st: TreeSurface, i: int, count: int, gap: float) -> float:
	var arc := TAU - gap
	return st.bearing + gap * 0.5 + arc * (i + 0.5) / count + st.rng.randf_range(-0.12, 0.12)


static func _lobed_blob() -> ArrayMesh:
	var st := TreeSurface.new(BLOB)
	var bark := Color(0.90, 0.41, 0.36, 0)
	st.center = _radial(st.bearing + PI, 0.10, 0.04)
	for i in 5:
		var angle := _heading(st, i, 5, 0.67)
		var fork := _radial(angle, 0.34, -0.13)
		_branch(st, Vector3.DOWN * 0.39, fork, 0.052, 0.028, bark)
		var side := _radial(angle + PI * 0.5, 0.22)
		var outer := _radial(angle, st.rng.randf_range(0.57, 0.69), st.rng.randf_range(-0.35, -0.12))
		_tuft(st, fork, outer, Vector3(0.36, 0.36, 0.34), MEDIUM, i + 6, Vector3.ZERO, bark)
		var tip := outer + side * 1.42 + _radial(angle, 0.09, st.rng.randf_range(-0.09, 0.19))
		_tuft(st, fork, tip, Vector3(0.23, 0.22, 0.23), SMALL, i + 1, Vector3.ZERO, bark)
		var upper := st.center + _radial(angle - 0.25, 0.44, st.rng.randf_range(0.10, 0.34))
		_tuft(st, fork, upper, Vector3(0.41, 0.39, 0.40), LARGE, i + 11, Vector3.ZERO, bark)
	for i in 3:
		var peak := st.center + _radial(st.bearing + TAU * i / 3.0, 0.23, 0.48 - 0.08 * i)
		_tuft(st, Vector3.DOWN * 0.39, peak, Vector3(0.31, 0.30, 0.31), MEDIUM, 16 + i, Vector3.ZERO, bark)
	return st.commit()


static func _conifer() -> ArrayMesh:
	var st := TreeSurface.new(CONIFER)
	_branch(st, Vector3.ZERO, Vector3.UP, 0.080, 0.014, Color(0.91, 0.53, 0.43, 0))
	_sprays(st, 1)
	return st.commit()


static func _species(kind: int, variant: int) -> ArrayMesh:
	var st := TreeSurface.new(kind, variant)
	var shape := variant % BASE_VARIANTS
	match kind:
		OAK:
			_oak(st, shape)
		LINDEN, MAPLE, CHESTNUT:
			_round_crown(st, shape)
		BIRCH:
			_birch(st, shape)
		WILLOW:
			_willow(st, shape)
		POPLAR, HORNBEAM, ALDER:
			_upright(st, shape)
		FRUIT, ROWAN:
			_orchard(st, shape)
		SPRUCE:
			var trunk := Vector3.UP * float(TRUNK_HEIGHTS[SPRUCE])
			_stem(st, SPRUCE, trunk, 0.065)
			_branch(st, trunk, Vector3.UP * 4.20, 0.065, 0.012)
			_sprays(st, shape)
		PINE:
			_pine(st, shape)
		DEAD:
			_dead(st, st.rng, shape)
		SAPLING:
			_sapling(st, shape)
	return st.commit()


static func _birch(st: TreeSurface, variant: int) -> void:
	var bark := Color(0.90, 0.88, 0.79, 0)
	var top := _radial(0.6 + variant, 0.18 + 0.06 * variant, TRUNK_HEIGHTS[BIRCH])
	var collar := _stem(st, BIRCH, top, 0.014, bark)
	st.center = top - Vector3.UP * 0.52
	var count := 5 + variant
	for i in count:
		var t := float(i) / (count - 1)
		var sector := (i >> 1) + (0 if i % 2 == 0 else ((count + 1) >> 1))
		var angle := _heading(st, sector, count, 0.90)
		var root := collar.lerp(top, 0.41 + 0.41 * t)
		var elbow := root + _radial(angle, 0.32 - 0.14 * t, 0.37)
		var tip := elbow + _radial(angle + 0.23, st.rng.randf_range(0.39, 0.53) - 0.17 * t, 0.04)
		_branch(st, root, elbow, 0.032 - 0.012 * t, 0.015, bark, 3)
		_tuft(st, elbow, tip, Vector3(0.27, 0.30, 0.26), MEDIUM, i + 10, _radial(angle, 0.07), bark)
		var fringe := tip + _radial(angle + 0.75, 0.16, st.rng.randf_range(-0.32, -0.20))
		_tuft(st, tip, fringe, Vector3(0.17, 0.24, 0.16), SMALL, i + 1, _radial(angle, 0.08))
		if i == 1 or i == count - 2 or (count < 7 and i == 2):
			var plume := elbow + _radial(angle - 0.95, 0.23, 0.18)
			_tuft(st, elbow, plume, Vector3(0.29, 0.28, 0.29), LARGE, 20 + i, Vector3.ZERO, bark)
		if i == 0 or i == count - 3:
			var drop := fringe + _radial(angle - 0.74, 0.09, -0.22)
			_tuft(st, fringe, drop, Vector3(0.13, 0.17, 0.12), SMALL, 35 + i, _radial(angle, 0.05))
	for i in 2:
		var tuft := top + _radial(st.bearing + i * PI, 0.17, i * 0.20 - 0.10)
		_tuft(st, top, tuft, Vector3(0.24, 0.29, 0.23), MEDIUM, i + 30, Vector3.ZERO, bark)


static func _oak(st: TreeSurface, variant: int) -> void:
	var fork := Vector3(0.09, float(TRUNK_HEIGHTS[OAK]) * 0.52, -0.04)
	_stem(st, OAK, fork, 0.14)
	var leader := fork + Vector3(-0.23, 0.85, 0.13)
	st.center = _radial(st.bearing + PI, 0.19, 2.45)
	var crest := st.center + Vector3.UP * 0.62
	_branch(st, fork, leader, 0.115, 0.082)
	_branch(st, leader, crest, 0.084, 0.026)
	_clump(st, crest, Vector3(0.48, 0.43, 0.47), MEDIUM, 19)
	for i in 2:
		var bud := crest + _radial(st.bearing + 0.87 + PI * i, 0.47, 0.09 - 0.17 * i)
		_tuft(st, crest, bud, Vector3(0.32, 0.28, 0.31), SMALL, 20 + i)
	for i in 5:
		var angle := _heading(st, i, 5, 0.55 + 0.16 * variant)
		var knee := _radial(angle - 0.39, 0.51, st.rng.randf_range(1.38, 1.68))
		var knuckle := _radial(angle + 0.10, 0.86, knee.y + 0.36)
		_branch(st, fork, knee, 0.108, 0.082)
		_branch(st, knee, knuckle, 0.087, 0.067, BARK, 3)
		var extent := st.rng.randf_range(1.01, 1.32) + (0.16 if i == 1 + variant else 0.0)
		var outer := _radial(angle - 0.11, extent, knuckle.y + 0.31)
		var high := st.center + _radial(angle + 0.16, st.rng.randf_range(0.63, 0.82), st.rng.randf_range(0.12, 0.49))
		var spur := _radial(angle + 0.30, extent + 0.10, knuckle.y + 0.17)
		_branch(st, knuckle, high, 0.058, 0.0, BARK, 3)
		_clump(st, high, Vector3(0.59, 0.49, 0.56), LARGE if i % 2 == 0 else MEDIUM, i + 11)
		_tuft(st, knuckle, outer, Vector3(0.46, 0.39, 0.45), MEDIUM, i + 6)
		_tuft(st, knuckle, spur, Vector3(0.30, 0.28, 0.30), SMALL, i + 1)


static func _round_crown(st: TreeSurface, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[st.kind]
	var radius: float = TRUNK_RADII[st.kind]
	var maple := st.kind == MAPLE
	var chestnut := st.kind == CHESTNUT
	var spread := 1.04 if maple else (0.95 if chestnut else 0.77)
	var rise := 0.52 if maple else (1.18 if chestnut else 0.94)
	var size := Vector3(0.61, 0.64, 0.60)
	if maple:
		size = Vector3(0.50, 0.43, 0.47)
	elif chestnut:
		size = Vector3(0.67, 0.65, 0.66)
	var top := _radial(variant * 1.9, 0.12, height + rise * 0.80)
	var collar := _stem(st, st.kind, top, 0.035)
	st.center = _radial(st.bearing + PI, 0.13, height + rise * 0.18)
	var count := 6 if variant == 1 else 5
	for i in count:
		var angle := _heading(st, i, count, 0.84 if maple else 0.38)
		var root := collar.lerp(top, 0.38 + 0.06 * (i % 3))
		var elbow := _radial(angle - 0.24, spread * 0.58, root.y + 0.44)
		_branch(st, root, elbow, radius * 0.61, radius * 0.39, BARK, 3)
		var y := height + st.rng.randf_range(-0.26, 0.02) + (0.29 if chestnut else 0.0)
		var end := _radial(angle, spread * st.rng.randf_range(0.84, 1.07), y)
		var lobe := end + _radial(angle + 1.04, size.x * st.rng.randf_range(0.68, 0.91), 0.17 if maple else -0.21)
		_tuft(st, elbow, end, size * 0.84, MEDIUM, i + 10)
		_tuft(st, end, lobe, size * 0.57, SMALL, i + 1)
		if i == 1 + variant:
			var spur := end + _radial(angle - 0.49, size.x * 0.85, 0.07)
			_tuft(st, end, spur, size * 0.48, SMALL, 33)
		if count == 5 or i % 3 != 1:
			var reach := spread * (0.76 if maple else 0.60)
			var lift := rise * st.rng.randf_range(0.31, 0.55)
			if maple:
				lift += 0.20 if i % 2 == 0 else -0.16
			var upper := st.center + _radial(angle - 0.28, reach, lift)
			var detail := MEDIUM if count == 6 and i == 3 else LARGE
			_tuft(st, elbow, upper, size * 0.98, detail, i + 20)
	for i in 2:
		var peak := top + _radial(st.bearing + PI * i, 0.37 if maple else 0.23, 0.13 - i * 0.16)
		_tuft(st, top, peak, size * 0.88, MEDIUM, i + 30)


static func _willow(st: TreeSurface, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[WILLOW]
	var lean := _radial(st.bearing + 0.8, 0.44)
	var fork := lean + Vector3.UP * 1.27
	_stem(st, WILLOW, fork, 0.09)
	st.center = lean * 0.7 + Vector3.UP * height
	var leader := st.center + Vector3.UP * 0.86
	_branch(st, fork, leader, 0.068, 0.016)
	_clump(st, leader, Vector3(0.44, 0.26, 0.42), SMALL, 26)
	for i in 5:
		var angle := _heading(st, i, 5, 0.55 + variant * 0.13)
		var knee := st.center + _radial(angle - 0.24, 0.55, st.rng.randf_range(0.48, 0.71))
		var tip := st.center + _radial(angle, st.rng.randf_range(1.09, 1.29), st.rng.randf_range(0.11, 0.34))
		_branch(st, fork, knee, 0.057, 0.03)
		_branch(st, knee, tip, 0.03, 0.009)
		_clump(st, knee, Vector3(0.37, 0.23, 0.36), SMALL, 20 + i)
		for j in 25:
			var t := (j % 5 + st.rng.randf()) / 5.0
			var anchor := leader.lerp(knee, t * 3.0) if t < 0.33 else knee.lerp(tip, (t - 0.33) / 0.67)
			var fan := (floorf(j / 5.0) - 2.0) * 0.23 + st.rng.randf_range(-0.09, 0.09)
			_strand(st, anchor, angle + fan, fan, i + 1)


static func _strand(st: TreeSurface, anchor: Vector3, angle: float, fan: float, tag: int) -> void:
	st.tag = tag
	var length := anchor.y - st.rng.randf_range(1.0, 1.49)
	var reach := st.rng.randf_range(0.32, 0.62)
	var side := _radial(angle + PI * 0.5 + st.rng.randf_range(-0.68, 0.68), 1.0)
	var green := _tone(CROWNS[WILLOW], st.rng.randf_range(0.83, 1.12))
	var width := st.rng.randf_range(0.033, 0.054)
	var drift := _radial(angle + PI * 0.5, fan * 0.56)
	var first := st.vertices.size()
	for k in 3:
		var t := 0.39 * k
		var mid := anchor + _radial(angle, reach * sin(t * 2.1), -length * t * t) + drift * minf(1.0, t * 2.5)
		for sign_index in 2:
			var edge := side * (sign_index * 2.0 - 1.0)
			var normal := (_radial(angle, 1.0, 0.85 - t) + edge * 0.38).normalized()
			st.point(mid + edge * width * (1.0 - 0.48 * t), normal, _tone(green, 1.0 - 0.23 * t))
		if k > 0:
			var p := first + 2 * k
			st.triangle(p - 2, p, p - 1)
			st.triangle(p - 1, p, p + 1)
	var end := st.point(anchor + _radial(angle, reach * 0.86, -length) + drift, _radial(angle, 1.0), _tone(green, 0.78))
	st.triangle(end - 2, end, end - 1)


static func _pine(st: TreeSurface, variant: int) -> void:
	var height: float = TRUNK_HEIGHTS[PINE]
	var rust := Color(0.59, 0.29, 0.14, 0)
	var bend := _radial(0.9 * variant, 0.15, height * 0.51)
	var top := bend + _radial(0.9 * variant - 0.72, 0.39 if variant == 2 else 0.23, height - bend.y)
	_stem(st, PINE, bend, 0.065)
	_branch(st, bend, top, 0.065, 0.022, rust)
	st.center = top - Vector3.UP * 0.24
	var count := 4 if variant == 0 else 5
	for i in count:
		var t := float(i) / (count - 1)
		var angle := i * 2.4 + st.bearing + st.rng.randf_range(-0.19, 0.19)
		var root := bend.lerp(top, lerpf(0.46 if variant == 2 else 0.31, 0.85, t))
		var knee := root + _radial(angle - 0.27, 0.56, 0.22)
		var pad := root + _radial(angle, st.rng.randf_range(0.83, 1.18) - 0.23 * t, 0.46)
		_branch(st, root, knee, 0.048, 0.031, rust)
		_branch(st, knee, pad, 0.032, 0.012, rust)
		_clump(st, pad, Vector3(0.60, 0.33, 0.56), LARGE, i + 1)
		var fringe := pad + _radial(angle + 1.57, 0.48, st.rng.randf_range(-0.13, 0.09))
		_tuft(st, knee, fringe, Vector3(0.40, 0.17, 0.34), SMALL, i + 8, Vector3.ZERO, rust)
		if i % 2 == 0:
			var inner := pad + _radial(angle - 1.97, 0.38, 0.09)
			_tuft(st, knee, inner, Vector3(0.44, 0.19, 0.40), MEDIUM, i + 16, Vector3.ZERO, rust)
	for i in 2:
		var cap := top + _radial(st.bearing + i * PI, 0.27, 0.08 + i * 0.12)
		_tuft(st, top, cap, Vector3(0.48, 0.22, 0.44), MEDIUM, i + 24, Vector3.ZERO, rust)


static func _sprays(st: TreeSurface, variant: int) -> void:
	var scale_y := 1.0 / 3.78 if st.kind == CONIFER else 1.0
	var offset := -0.46 if st.kind == CONIFER else 0.0
	var tiers := 7 + variant
	var tag := 1
	for i in tiers:
		var t := float(i) / (tiers - 1)
		var count := 4 if i >= 5 else 7 - (i >> 1)
		var phase := st.bearing + i * 2.4 + st.rng.randf_range(-0.23, 0.23)
		var level := lerpf(1.58, 4.20, t) + offset
		var reach := lerpf(1.23, 0.16, t) * st.rng.randf_range(0.94, 1.06)
		for j in count:
			var angle := phase + TAU * j / count + st.rng.randf_range(-0.14, 0.14)
			var length := reach * st.rng.randf_range(0.77, 1.11)
			var drop := lerpf(1.00, 0.65, t) * st.rng.randf_range(0.85, 1.12)
			var y := minf(level + st.rng.randf_range(-0.08, 0.06), 4.19 + offset)
			var root := Vector3.UP * y * scale_y
			var way := _radial(angle, 1.0)
			var across := _radial(angle + PI * 0.5, 1.0)
			var green := _tone(CROWNS[st.kind], st.rng.randf_range(0.94, 1.04) + 0.06 * t)
			var bend := st.rng.randf_range(-0.20, 0.20)
			st.tag = tag
			var base := st.point(root, Vector3.UP, _tone(green, 0.89))
			for k in 2:
				var pos := 0.36 if k == 0 else 0.75
				var width := length * (0.30 if k == 0 else 0.14)
				var mid := root + way * (length * pos) + across * (bend * pos * pos * length)
				mid.y -= drop * (0.37 if k == 0 else 0.82) * scale_y
				var depth := drop * (0.34 if k == 0 else 0.16) * scale_y
				var lift := _tone(green, 1.02 + 0.10 * k)
				var top := (Vector3.UP + way * 0.55).normalized()
				var flank := (way * 0.48 + Vector3.UP * 0.35).normalized()
				st.point(mid + Vector3.UP * depth, top, lift)
				st.point(mid - across * width - Vector3.UP * depth * 0.29,
					(flank - across).normalized(), green)
				st.point(mid - Vector3.UP * depth, (way * 0.26 + Vector3.DOWN).normalized(), _tone(green, 0.84))
				st.point(mid + across * width * 0.92 - Vector3.UP * depth * 0.48,
					(flank + across).normalized(), green)
			var tip := root + (way + across * bend) * length - Vector3.UP * drop * scale_y
			var end := st.point(tip, (way + Vector3.UP * 0.36).normalized(), _tone(green, 1.27, 0.03))
			st.connect_rings(base + 1, 4)
			for k in 4:
				var a := base + 1 + k
				var b := base + 1 + (k + 1) % 4
				st.triangle(base, b, a)
				st.triangle(end, a + 4, b + 4)
			tag += 1


static func _orchard(st: TreeSurface, variant: int) -> void:
	var fruit := st.kind == FRUIT
	var height: float = TRUNK_HEIGHTS[st.kind]
	var fork := Vector3(-0.12, height * 0.41, 0.06) if fruit else Vector3(0.07 * variant, height, 0)
	var bark := BARK if fruit else Color(0.40, 0.34, 0.30, 0)
	var collar := _stem(st, st.kind, fork, 0.067 if fruit else 0.021, bark)
	st.center = _radial(st.bearing + PI, 0.12, height)
	var count := 4 + variant if fruit else 5 + variant
	for i in count:
		var angle := _heading(st, i, count, 0.42 if fruit else 0.98)
		var root := fork if fruit else collar.lerp(fork, 0.44 + 0.052 * i)
		var knee := root + _radial(angle, 0.25, 0.28)
		var end := knee + _radial(angle, 0.29, 0.14)
		if fruit:
			knee = _radial(angle - 0.49, 0.45, st.rng.randf_range(0.82, 1.06))
			end = _radial(angle, st.rng.randf_range(0.76, 0.96), st.rng.randf_range(1.23, 1.48))
		_branch(st, root, knee, 0.055 if fruit else 0.029, 0.033 if fruit else 0.018, bark, 3)
		var size := Vector3(0.37, 0.32, 0.38) if fruit else Vector3(0.27, 0.23, 0.25)
		_tuft(st, knee, end, size, MEDIUM, i + 10)
		var tuft := end + _radial(angle + 1.23, size.x * 0.97, st.rng.randf_range(-0.14, 0.16))
		_tuft(st, end, tuft, size * 0.67, SMALL, i + 1)
		if i == 1 or (i == 3 and count < 6):
			var spur := end + _radial(angle - 0.85, size.x, 0.06)
			_tuft(st, end, spur, size * 0.57, SMALL, 35 + i)
		if fruit and (i < 4 if count < 6 else i % 2 == 0):
			var spur := _radial(angle - 0.65, 0.53, end.y + 0.19)
			_tuft(st, knee, spur, size * 1.10, LARGE, i + 20)
		elif not fruit and i in [1, 3]:
			var plume := knee + _radial(angle - 1.08, 0.19, 0.29)
			_tuft(st, knee, plume, size, MEDIUM, i + 20, Vector3.ZERO, bark)
		_berries(st, end + _radial(angle, size.x * 0.84, -0.10), 0.072 if fruit else 0.093, i + 10)
	for i in 2:
		var cap := st.center + _radial(st.bearing + i * PI, 0.21, 0.23 - 0.15 * i)
		var size := Vector3(0.34, 0.31, 0.33) if fruit else Vector3(0.25, 0.25, 0.24)
		_tuft(st, fork, cap, size, MEDIUM, 30 + i)


static func _berries(st: TreeSurface, center: Vector3, radius: float, tag: int) -> void:
	st.tag = tag
	var red := Color(0.78, 0.12, 0.035, 1)
	var gold := Color(1.0, 0.39, 0.05, 1)
	for i in 4:
		var a := center + _radial(i * PI * 0.5, radius)
		var b := center + _radial((i + 1) * PI * 0.5, radius)
		_face(st, center + Vector3.UP * radius, a, b, gold, red, red)
		_face(st, center - Vector3.UP * radius, b, a, red.darkened(0.35), red, red)


static func _upright(st: TreeSurface, variant: int) -> void:
	var poplar := st.kind == POPLAR
	var alder := st.kind == ALDER
	var tip := Vector3.UP * float(TRUNK_HEIGHTS[st.kind])
	var bark := BARK
	var base_y := 1.58
	if st.kind == HORNBEAM:
		tip.y += 0.92
		base_y = 1.67
		bark = Color(0.50, 0.47, 0.42, 0)
	elif alder:
		tip += _radial(0.7 + variant, 0.21, 0.19)
		base_y = 1.44
		bark = Color(0.23, 0.18, 0.14, 0)
	var collar := _stem(st, st.kind, tip, 0.018, bark)
	var second := tip - _radial(0.7 + variant, 0.56, 0.39)
	if alder:
		_branch(st, collar, second, 0.046, 0.014, bark)
	st.center = collar.lerp(tip, 0.66) + _radial(st.bearing + PI, 0.08)
	var count := 5 + variant
	for i in count:
		var angle := i * 2.4 + st.bearing + st.rng.randf_range(-0.18, 0.18)
		var t := float(i) / count
		var y := lerpf(base_y, tip.y, t)
		var stem := second if alder and i % 2 == 0 else tip
		var root := collar.lerp(stem, (y - 0.62 - collar.y) / (stem.y - collar.y))
		var reach := 0.26 - 0.12 * t
		var size := Vector3(0.29 - 0.06 * t, 0.43, 0.28 - 0.06 * t)
		if st.kind == HORNBEAM:
			reach = 0.24 + 0.23 * sin(t * PI)
			size = Vector3(0.41, 0.44, 0.40)
		elif alder:
			reach = st.rng.randf_range(0.31, 0.47)
			size = Vector3(0.30, 0.30, 0.29)
		var knee := root + _radial(angle, reach * 0.78, 0.39)
		var end := root + _radial(angle, reach, 0.62)
		_branch(st, root, knee, 0.038 - t * 0.016, 0.021, bark, 3)
		var large := i % 2 == 0 and (count < 7 or i in [2, 4])
		_tuft(st, knee, end, size, LARGE if large else MEDIUM, i + 11, Vector3.ZERO, bark)
		var tuft := knee + _radial(angle + 1.1, size.x * 0.93, st.rng.randf_range(-0.05, 0.13))
		_tuft(st, knee, tuft, size * 0.70, SMALL, i + 1, Vector3.ZERO, bark)
		if i == 1 + variant:
			var spur := end + _radial(angle - 0.94, size.x, 0.13)
			_tuft(st, end, spur, size * 0.60, SMALL, 35, Vector3.ZERO, bark)
		if i % 2 == 1:
			var inner := end + _radial(angle - 1.87, size.x * 0.94, 0.30 if poplar else 0.20)
			_tuft(st, knee, inner, size * 0.87, SMALL if alder else MEDIUM, i + 21, Vector3.ZERO, bark)
	for i in 2:
		var top := tip + _radial(st.bearing + i * PI, 0.12, 0.12 * i)
		var size := Vector3(0.23, 0.42, 0.22) if poplar else Vector3(0.31, 0.35, 0.31)
		_tuft(st, tip, top, size, MEDIUM, 31 + i, Vector3.ZERO, bark)


static func _dead(st: TreeSurface, rng: RandomNumberGenerator, variant: int) -> void:
	var bark := Color(0.46, 0.39, 0.31, 0)
	var height: float = TRUNK_HEIGHTS[DEAD]
	var fork := Vector3(-0.13, height * 0.48, 0.06)
	var snag := Vector3(0.09, height * 0.85, -0.09)
	_stem(st, DEAD, fork, 0.071, bark)
	_branch(st, fork, snag, 0.071, 0.046, bark)
	var broken := Vector3(-0.12, height + variant * 0.12, -0.14)
	_branch(st, snag, broken, 0.046, 0.031, bark, 4, false, true)
	for i in 4 + variant:
		var angle := i * 2.4 + variant
		var root := fork.lerp(snag, i * 0.15)
		var elbow := root + _radial(angle, rng.randf_range(0.38, 0.59), 0.18)
		var crook := elbow + _radial(angle + 0.44, 0.28, 0.33)
		_branch(st, root, elbow, 0.049, 0.028, bark)
		_branch(st, elbow, crook, 0.030, 0.017, bark)
		_branch(st, crook, crook + _radial(angle - 0.54, 0.22, 0.29), 0.017, 0.004, bark)
		_branch(st, elbow, elbow + _radial(angle - 0.95, 0.34, 0.42), 0.023, 0.005, bark)


static func _sapling(st: TreeSurface, variant: int) -> void:
	var top := Vector3(variant * 0.059, TRUNK_HEIGHTS[SAPLING], 0)
	st.center = top - Vector3.UP * 0.17
	var collar := _stem(st, SAPLING, top, 0.009)
	var stake := Vector3(-0.12, 0, 0.03)
	_branch(st, stake, stake + Vector3.UP * 1.07, 0.029, 0.029, Color(0.65, 0.46, 0.25, 0), 4, false, true)
	for i in 2:
		var y := 0.57 + 0.34 * i
		var tie := collar.lerp(top, (y - collar.y) / (top.y - collar.y))
		_branch(st, stake + Vector3.UP * y, tie, 0.017, 0.017, Color(0.14, 0.16, 0.12, 0))
		_tuft(st, top, top + _radial(i * PI, 0.11, -0.11 * i), Vector3(0.21, 0.39, 0.20), MEDIUM, i + 8)
	for i in 2 + variant:
		var root := collar.lerp(top, 0.31 + 0.11 * i)
		var tip := root + _radial(i * 2.4 + variant, 0.21, 0.24)
		_branch(st, root, tip, 0.013, 0.004)
		_clump(st, tip, Vector3(0.18, 0.26, 0.18), SMALL, i + 1)
