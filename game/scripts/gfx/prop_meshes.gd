class_name PropMeshes
extends RefCounted

enum { BENCH, STREET_LAMP, PARK_LAMP, LAMP_HEAD, PARK_HEAD, POOL, BIN, LITTER, FLOWER_BED, FLOWER_HEADS, TUFT, WILD_HEADS, ROCK, BUSH,
	GRAVE_SLAB, GRAVE_CROSS, GRAVE_FRAME, GRAVE_TOMB, CANDLE, GATE_WOOD, GATE_METAL, FENCE_PICKET, FENCE_METAL, WALL_LOW,
	WALL_RAIL, GRASS, BAG_ONE, BAG_PILE, CONTAINER, HYDRANT, SHRINE_PILLAR, SHRINE_WOOD, SHRINE_IRON, CARPET_BEATER,
	PLAYGROUND, HAY_BALE, WOODPILE, POLE_CONCRETE, POLE_WOOD, SIGN_WARN, SIGN_PRIO, SIGN_ROUND, SIGN_BLUE, PALLET, CRATES,
	HEDGE, FOUNTAIN, FOUNTAIN_WATER, STATUE, URN,
	CAFE_TOP, CAFE_BASE, PLANTER, PLANTER_TREE, PLANTER_FLOWERS, RACK, BOLLARD, ORNATE_LAMP, ORNATE_HEAD, INFO_BOARD,
	CULVERT_WALL, CULVERT_WING, CULVERT_PIPE, RAILING, GATE_WOOD_L, GATE_WOOD_R, GATE_METAL_L, GATE_METAL_R, VERGE_PICKET, CROSS_LATIN, CROSS_ORTHO,
	VEG_BED, VEG_PLANTS, GREENHOUSE, WASH_LINE, WASH_CLOTHES_A, WASH_CLOTHES_B, DOGHOUSE, GARDEN_TABLE, GARDEN_CHAIR, GARDEN_PARASOL,
	BARREL, COMPOST, SWING, SWING_CANOPY, TRAMPOLINE, TRAMPOLINE_PAD, DECO_GNOME, DECO_BIRDBATH, DECO_POTS,
	GARAGE_BRICK, GARAGE_TIN, GARAGE_DOUBLE, DECOR_FLAMINGO, DECOR_SUNFLOWERS, DECOR_PUMPKINS, DECOR_LEAVES, DECOR_SNOWMAN,
	DECOR_SPRUCE, BIN_SLATTED, BIN_HOODED, WHEELIE_120, WHEELIE_240, CONTAINER_1100, BILLBOARD,
	CITYLIGHT, FENCE_BANNER, POSTER_COLUMN, NOTICE_BOARD, SIGN_DIRECTION, SIGN_B5, SIGN_B2, SIGN_B18,
	SIGN_B1, RAILING_YELLOW, SIGN_DIRECTION_PLATE, BILLBOARD_LAMPS, MAST_GREY, MAST_BANDED, MAST_LIGHT, COUNT }

const BLOCK := COUNT

const FLAT_UP := [TUFT, WILD_HEADS, FLOWER_HEADS, GRASS]
const LOW_PLANTS := [TUFT, WILD_HEADS, FLOWER_HEADS, GRASS, FLOWER_BED, VEG_BED, VEG_PLANTS]
const SMALL := [GRASS, BAG_ONE, BAG_PILE, CANDLE, PLAYGROUND, GRAVE_SLAB, GRAVE_CROSS, GRAVE_FRAME, GRAVE_TOMB, ORNATE_HEAD, VEG_BED, VEG_PLANTS]

const POLE_COL := Color(0.24, 0.25, 0.27)
const WOOD := Color(0.45, 0.3, 0.18)
const IRON := Color(0.16, 0.16, 0.17)

const FENCE_LIFT := {
	GATE_WOOD: 1.35, GATE_METAL: 1.3, GATE_WOOD_L: 1.5, GATE_WOOD_R: 1.5, GATE_METAL_L: 1.35, GATE_METAL_R: 1.35,
	FENCE_PICKET: 1.5, FENCE_METAL: 1.4, WALL_LOW: 1.45, WALL_RAIL: 1.3, HEDGE: 1.45, RAILING: 1.35, VERGE_PICKET: 1.3,
}

static var _ys := 1.0
static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func mesh(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if StreetPropMeshes.printed(kind):
		st.set_uv(Vector2.ZERO)
	_ys = float(FENCE_LIFT.get(kind, 1.0))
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
			_cyl(st, Vector3(0, -0.3, 0), 0.76, 0.7, 0.44, Color(0.3, 0.21, 0.14))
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
			var rm := TreeMeshes.prop_blob() if kind == ROCK else TreeMeshes.mesh(TreeMeshes.BLOB)
			_meshes[kind] = rm
			return rm
		BLOCK:
			_box(st, Vector3(0, 0.5, 0), Vector3(2.0, 1.0, 2.0), Color(0.6, 0.59, 0.56))
		POOL:
			var q := BoxMesh.new()
			q.size = Vector3(2.0, 4.0, 2.0)
			_meshes[kind] = q
			return q
		_:
			_build_extra(st, kind)
	_ys = 1.0
	if kind >= BIN_SLATTED and kind < COUNT:
		var street_mesh := StreetPropMeshes.finish(st, kind)
		_meshes[kind] = street_mesh
		return street_mesh
	if not (kind in FLAT_UP):
		st = _flipped(st)
		st.generate_normals()
	var m := st.commit()
	_meshes[kind] = m
	return m


static func _flipped(source: SurfaceTool) -> SurfaceTool:
	var arrays := source.commit_to_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, vertices.size(), 3):
		for j: int in [i, i + 2, i + 1]:
			st.set_color(colors[j])
			st.add_vertex(vertices[j])
	return st


static func material(kind: int) -> Material:
	if kind == BUSH:
		if not _mats.has(kind):
			var bush := TreeMeshes.material(TreeMeshes.BLOB).duplicate() as ShaderMaterial
			bush.set_shader_parameter("bend_bush", true)
			_mats[kind] = bush
		return _mats[kind]
	if StreetPropMeshes.printed(kind):
		if not _mats.has(kind):
			_mats[kind] = StreetPropMeshes.material(kind)
		return _mats[kind]
	if kind in [WASH_CLOTHES_A, WASH_CLOTHES_B, GARDEN_PARASOL, CAFE_TOP]:
		if not _mats.has(kind):
			var cw := ShaderMaterial.new()
			cw.shader = preload("res://shaders/cloth_wind.gdshader")
			if kind == GARDEN_PARASOL or kind == CAFE_TOP:
				cw.set_shader_parameter("mode", 1)
				cw.set_shader_parameter("pin_y", 2.05)
			_mats[kind] = cw
		return _mats[kind]
	var key := kind if kind in [LAMP_HEAD, PARK_HEAD, POOL, CANDLE, FOUNTAIN_WATER, ORNATE_HEAD, BILLBOARD_LAMPS, MAST_LIGHT] else (TUFT if kind in LOW_PLANTS else 0)
	if _mats.has(key):
		return _mats[key]
	var m: Material
	if key == TUFT:
		var gm := ShaderMaterial.new()
		gm.shader = preload("res://shaders/low_plants.gdshader")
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
	elif key == CANDLE:
		var cm := ShaderMaterial.new()
		cm.shader = load("res://shaders/candle.gdshader")
		m = cm
	elif key == FOUNTAIN_WATER:
		var wm := StandardMaterial3D.new()
		wm.vertex_color_use_as_albedo = true
		wm.roughness = 0.08
		wm.metallic_specular = 0.9
		wm.cull_mode = BaseMaterial3D.CULL_DISABLED
		m = wm
	elif key == MAST_LIGHT:
		var mm := ShaderMaterial.new()
		mm.shader = load("res://shaders/mast_light.gdshader")
		m = mm
	else:
		var hm := ShaderMaterial.new()
		hm.shader = load("res://shaders/lamp_head.gdshader")
		m = hm
	_mats[key] = m
	return m


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	if _ys != 1.0:
		c.y *= _ys
		size.y *= _ys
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


static func _cyl(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, col: Color, seg: int = 12) -> void:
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


static func _annulus(st: SurfaceTool, y: float, r0: float, r1: float, col: Color, seg: int) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var o := Vector3(0, y, 0)
		if r0 <= 0.001:
			_tri(st, o, o + d0 * r1, o + d1 * r1, col, Vector3.UP)
		else:
			_tri(st, o + d0 * r0, o + d0 * r1, o + d1 * r1, col, Vector3.UP)
			_tri(st, o + d0 * r0, o + d1 * r1, o + d1 * r0, col, Vector3.UP)


static func _wall(st: SurfaceTool, y0: float, y1: float, r: float, col: Color, seg: int, outward: bool) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var out := (d0 + d1) * (1.0 if outward else -1.0)
		_tri(st, d0 * r + Vector3(0, y0, 0), d1 * r + Vector3(0, y0, 0), d1 * r + Vector3(0, y1, 0), col, out)
		_tri(st, d0 * r + Vector3(0, y0, 0), d1 * r + Vector3(0, y1, 0), d0 * r + Vector3(0, y1, 0), col, out)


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


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, out: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot(out) < 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		st.set_color(col)
		st.add_vertex(p)


static func _gable(st: SurfaceTool, base: Vector3, w: float, h: float, d: float, col: Color) -> void:
	var hw := w * 0.5
	var hd := d * 0.5
	var a := base + Vector3(-hw, 0, -hd)
	var b := base + Vector3(hw, 0, -hd)
	var c := base + Vector3(hw, 0, hd)
	var e := base + Vector3(-hw, 0, hd)
	var r0 := base + Vector3(-hw, h, 0)
	var r1 := base + Vector3(hw, h, 0)
	var front := Vector3(0, hd, h)
	var back := Vector3(0, hd, -h)
	_tri(st, e, c, r1, col, front)
	_tri(st, e, r1, r0, col, front)
	_tri(st, a, b, r1, col, back)
	_tri(st, a, r1, r0, col, back)
	_tri(st, b, c, r1, col, Vector3.RIGHT)
	_tri(st, a, e, r0, col, Vector3.LEFT)


static func _hcyl(st: SurfaceTool, c: Vector3, r: float, len: float, col: Color, along_z: bool, seg: int = 14, cap: Color = Color(0, 0, 0, 0)) -> void:
	var axis := Vector3(0, 0, 1) if along_z else Vector3(1, 0, 0)
	var u := Vector3(0, 1, 0)
	var v := axis.cross(u)
	var half := axis * len * 0.5
	var cc := cap if cap.a > 0.0 else col
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var o0 := u * cos(a0) * r + v * sin(a0) * r
		var o1 := u * cos(a1) * r + v * sin(a1) * r
		var mid := (o0 + o1) * 0.5
		_tri(st, c - half + o0, c + half + o0, c + half + o1, col, mid)
		_tri(st, c - half + o0, c + half + o1, c - half + o1, col, mid)
		_tri(st, c + half, c + half + o0, c + half + o1, cc, axis)
		_tri(st, c - half, c - half + o0, c - half + o1, cc, -axis)


static func _bag(st: SurfaceTool, c: Vector3, s: float, col: Color) -> void:
	_cyl(st, c, 0.12 * s, 0.28 * s, 0.14 * s, col)
	_cyl(st, c + Vector3(0, 0.14 * s, 0), 0.28 * s, 0.22 * s, 0.2 * s, col)
	_cyl(st, c + Vector3(0, 0.34 * s, 0), 0.22 * s, 0.05 * s, 0.12 * s, col)
	_cyl(st, c + Vector3(0, 0.46 * s, 0), 0.05 * s, 0.03 * s, 0.1 * s, col)


static func _plate(st: SurfaceTool, pts: Array, z: float, col: Color) -> void:
	var cen := Vector2.ZERO
	for p in pts:
		cen += p
	cen /= float(pts.size())
	for i in pts.size():
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % pts.size()]
		_tri(st, Vector3(cen.x, cen.y, z), Vector3(p0.x, p0.y, z), Vector3(p1.x, p1.y, z), col, Vector3(0, 0, 1))
		_tri(st, Vector3(cen.x, cen.y, -z * 0.4), Vector3(p0.x, p0.y, -z * 0.4), Vector3(p1.x, p1.y, -z * 0.4), Color(0.5, 0.5, 0.5), Vector3(0, 0, -1))


static func _ngon(r: float, n: int, c: Vector2, rot: float = 0.0) -> Array:
	var out := []
	for i in n:
		var a := rot + TAU * i / n
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


static func _pallet(st: SurfaceTool, y: float, off: float) -> void:
	var col := Color(0.8, 0.66, 0.46)
	for i in 5:
		var z := -0.32 + float(i) * 0.16
		_box(st, Vector3(off, y + 0.125, z), Vector3(1.2, 0.022, 0.12), col * (0.9 + 0.1 * float(i % 2)))
	for z in [-0.33, 0.0, 0.33]:
		_box(st, Vector3(off, y + 0.07, z), Vector3(1.2, 0.09, 0.1), col * 0.8)
	for x in [-0.55, 0.0, 0.55]:
		_box(st, Vector3(off + x, y + 0.011, 0), Vector3(0.1, 0.022, 0.8), col * 0.85)


static func _chair(st: SurfaceTool, c: Vector3, fx: float, fz: float) -> void:
	var wood := Color(0.3, 0.22, 0.17)
	_box(st, c + Vector3(0, 0.45, 0), Vector3(0.4, 0.04, 0.4), wood)
	var back := Vector3(0.03 if fx != 0.0 else 0.38, 0.4, 0.38 if fx != 0.0 else 0.03)
	_box(st, c + Vector3(fx * 0.19, 0.67, fz * 0.19), back, wood * 1.1)
	for lx in [-0.17, 0.17]:
		for lz in [-0.17, 0.17]:
			_box(st, c + Vector3(lx, 0.22, lz), Vector3(0.03, 0.44, 0.03), wood * 0.9)


static func _build_extra(st: SurfaceTool, kind: int) -> void:
	var stone := Color(0.9, 0.9, 0.9)
	var wood_l := Color(0.82, 0.72, 0.56)
	var metal := Color(0.45, 0.46, 0.47)
	match kind:
		GRAVE_SLAB:
			_box(st, Vector3(0, -0.3, 0.1), Vector3(0.84, 0.64, 1.84), Color(0.38, 0.34, 0.29))
			_box(st, Vector3(0, 0.07, 0.1), Vector3(0.9, 0.14, 1.9), stone * 0.92)
			_box(st, Vector3(0, 0.55, -0.85), Vector3(0.8, 1.0, 0.12), stone)
			_box(st, Vector3(0, 1.08, -0.85), Vector3(0.6, 0.12, 0.12), stone * 0.9)
			_box(st, Vector3(0, 0.2, -0.85), Vector3(0.9, 0.12, 0.3), stone * 0.85)
		GRAVE_CROSS:
			_box(st, Vector3(0, -0.3, 0.1), Vector3(0.74, 0.64, 1.74), Color(0.34, 0.3, 0.25))
			_box(st, Vector3(0, 0.07, 0.1), Vector3(0.8, 0.14, 1.8), Color(0.55, 0.47, 0.38))
			_box(st, Vector3(0, 0.3, -0.8), Vector3(0.6, 0.5, 0.25), stone)
			_box(st, Vector3(0, 1.0, -0.8), Vector3(0.1, 0.95, 0.08), metal)
			_box(st, Vector3(0, 1.25, -0.8), Vector3(0.5, 0.1, 0.08), metal)
		GRAVE_FRAME:
			_box(st, Vector3(0, -0.3, 0.05), Vector3(1.0, 0.64, 1.94), Color(0.38, 0.34, 0.29))
			for sx in [-0.5, 0.5]:
				_box(st, Vector3(sx, 0.08, 0.05), Vector3(0.08, 0.16, 2.0), stone * 0.9)
			for sz in [-0.95, 1.05]:
				_box(st, Vector3(0, 0.08, sz), Vector3(1.08, 0.16, 0.08), stone * 0.9)
			_box(st, Vector3(0, 0.06, 0.05), Vector3(0.92, 0.1, 1.9), Color(0.66, 0.6, 0.5))
			_box(st, Vector3(0, 0.6, -0.85), Vector3(0.9, 1.2, 0.14), stone)
			_box(st, Vector3(0, 1.25, -0.85), Vector3(0.5, 0.12, 0.14), stone * 0.9)
			_box(st, Vector3(0.3, 0.2, -0.55), Vector3(0.14, 0.2, 0.14), metal)
		GRAVE_TOMB:
			_box(st, Vector3(0, -0.15, 0.05), Vector3(0.96, 0.9, 1.96), stone * 0.8)
			_box(st, Vector3(0, 0.35, 0.05), Vector3(1.0, 0.7, 2.0), stone * 0.88)
			_box(st, Vector3(0, 0.75, 0.05), Vector3(1.12, 0.1, 2.12), stone * 0.96)
			_box(st, Vector3(0, 1.3, -0.85), Vector3(0.1, 1.0, 0.1), metal)
			_box(st, Vector3(0, 1.55, -0.85), Vector3(0.5, 0.1, 0.1), metal)
		CANDLE:
			_cyl(st, Vector3.ZERO, 0.07, 0.065, 0.22, Color.WHITE)
		GATE_WOOD:
			for sx in [-1.6, 1.6]:
				_box(st, Vector3(sx, 0.8, 0), Vector3(0.22, 1.9, 0.22), wood_l * 0.85)
				_box(st, Vector3(sx, 1.78, 0), Vector3(0.3, 0.07, 0.3), wood_l * 0.7)
		GATE_METAL:
			for sx in [-1.6, 1.6]:
				_box(st, Vector3(sx, 0.95, 0), Vector3(0.4, 2.0, 0.4), Color(0.88, 0.85, 0.8))
				_box(st, Vector3(sx, 1.97, 0), Vector3(0.5, 0.1, 0.5), Color(0.8, 0.78, 0.74))
		GATE_WOOD_L, GATE_WOOD_R:
			var gd := 1.0 if kind == GATE_WOOD_L else -1.0
			var gc := gd * 0.72
			_box(st, Vector3(gc, 0.65, 0), Vector3(1.4, 0.95, 0.05), wood_l)
			_box(st, Vector3(gc, 0.65, 0.04), Vector3(1.4, 0.09, 0.03), wood_l * 0.75)
			_box(st, Vector3(gc, 0.3, 0.04), Vector3(1.4, 0.09, 0.03), wood_l * 0.75)
			_box(st, Vector3(gc, 1.0, 0.04), Vector3(1.4, 0.09, 0.03), wood_l * 0.75)
		GATE_METAL_L, GATE_METAL_R:
			var md := 1.0 if kind == GATE_METAL_L else -1.0
			var mc := md * 0.7
			_box(st, Vector3(mc, 1.45, 0), Vector3(1.4, 0.06, 0.05), metal)
			_box(st, Vector3(mc, 0.25, 0), Vector3(1.4, 0.06, 0.05), metal)
			for i in 8:
				var bx: float = mc - 0.6 + float(i) * 0.17
				_box(st, Vector3(bx, 0.85, 0), Vector3(0.03, 1.2, 0.03), metal)
				_box(st, Vector3(bx, 1.52, 0), Vector3(0.04, 0.1, 0.04), metal * 0.9)
		CULVERT_WALL:
			var cc := Color(0.92, 0.92, 0.9)
			_box(st, Vector3(0, 0.15, 0), Vector3(1.0, 1.1, 0.35), cc)
			_box(st, Vector3(0, 0.71, 0), Vector3(1.0, 0.06, 0.45), cc * 1.05)
		CULVERT_WING:
			_box(st, Vector3(0, 0.1, 0), Vector3(0.3, 1.0, 0.9), Color(0.88, 0.88, 0.86))
			_box(st, Vector3(0, 0.61, 0), Vector3(0.38, 0.05, 0.98), Color(0.96, 0.96, 0.94))
		CULVERT_PIPE:
			_hcyl(st, Vector3(0, 0.3, 0.2), 0.34, 0.06, Color(0.78, 0.78, 0.76), true, 10, Color(0.8, 0.8, 0.78))
			_hcyl(st, Vector3(0, 0.3, 0.235), 0.27, 0.02, Color(0.04, 0.04, 0.045), true, 10, Color(0.04, 0.04, 0.045))
		RAILING:
			for sx in [-1.2, 0.0, 1.2]:
				_box(st, Vector3(sx, 0.55, 0), Vector3(0.07, 1.1, 0.07), Color(0.92, 0.92, 0.92))
			_box(st, Vector3(0, 1.05, 0), Vector3(2.5, 0.06, 0.06), Color.WHITE)
			_box(st, Vector3(0, 0.62, 0), Vector3(2.5, 0.05, 0.05), Color.WHITE)
			_box(st, Vector3(0, 0.25, 0), Vector3(2.5, 0.04, 0.04), Color(0.9, 0.9, 0.9))
		VERGE_PICKET:
			for sx in [-1.2, 1.2]:
				_box(st, Vector3(sx, 0.55, -0.03), Vector3(0.09, 1.1, 0.09), Color(0.86, 0.86, 0.86))
			for ry in [0.32, 0.78]:
				_box(st, Vector3(0, ry, -0.05), Vector3(2.4, 0.05, 0.035), Color(0.8, 0.8, 0.8))
			for i in 17:
				var sx2: float = -1.12 + float(i) * 0.14
				var sh := 0.9 + 0.07 * float(i % 2)
				_box(st, Vector3(sx2, 0.1 + sh * 0.5, 0.0), Vector3(0.075, sh, 0.025), Color.WHITE * (0.94 + 0.06 * float(i % 3) * 0.5))
		CROSS_LATIN, CROSS_ORTHO:
			var cwood := Color(0.6, 0.5, 0.4)
			_box(st, Vector3(0, 0.08, 0), Vector3(0.7, 0.16, 0.7), stone * 0.8)
			_box(st, Vector3(0, 1.65, 0), Vector3(0.15, 3.0, 0.15), cwood)
			for fx in [-0.75, 0.75]:
				for fz in [-0.75, 0.75]:
					_box(st, Vector3(fx, 0.35, fz), Vector3(0.07, 0.7, 0.07), cwood * 1.15)
			for ry in [0.28, 0.58]:
				_box(st, Vector3(0, ry, 0.75), Vector3(1.5, 0.05, 0.04), cwood * 1.1)
				_box(st, Vector3(0, ry, -0.75), Vector3(1.5, 0.05, 0.04), cwood * 1.1)
				_box(st, Vector3(0.75, ry, 0), Vector3(0.04, 0.05, 1.5), cwood * 1.1)
				_box(st, Vector3(-0.75, ry, 0), Vector3(0.04, 0.05, 1.5), cwood * 1.1)
			if kind == CROSS_LATIN:
				_box(st, Vector3(0, 2.55, 0), Vector3(1.0, 0.14, 0.14), cwood)
			else:
				_box(st, Vector3(0, 3.0, 0), Vector3(0.5, 0.12, 0.12), cwood)
				_box(st, Vector3(0, 2.55, 0), Vector3(0.95, 0.14, 0.14), cwood)
				_box(st, Vector3(-0.1, 1.85, 0), Vector3(0.22, 0.1, 0.12), cwood * 0.9)
				_box(st, Vector3(0.1, 1.72, 0), Vector3(0.22, 0.1, 0.12), cwood * 0.9)
		FENCE_PICKET:
			for sx in [-1.2, 1.2]:
				_box(st, Vector3(sx, 0.5, 0), Vector3(0.1, 1.3, 0.1), wood_l * 0.8)
			_box(st, Vector3(0, 0.35, -0.06), Vector3(2.4, 0.07, 0.04), wood_l * 0.85)
			_box(st, Vector3(0, 0.85, -0.06), Vector3(2.4, 0.07, 0.04), wood_l * 0.85)
			for i in 11:
				var bx: float = -1.0 + float(i) * 0.2
				var hh := 0.9 + 0.06 * float(i % 3)
				_box(st, Vector3(bx, 0.15 + hh * 0.5, 0), Vector3(0.1, hh, 0.03), wood_l * (0.92 + 0.08 * float(i % 2)))
		FENCE_METAL:
			for sx in [-1.2, 1.2]:
				_box(st, Vector3(sx, 0.65, 0), Vector3(0.08, 1.5, 0.08), metal)
			_box(st, Vector3(0, 1.3, 0), Vector3(2.4, 0.05, 0.05), metal)
			_box(st, Vector3(0, 0.22, 0), Vector3(2.4, 0.05, 0.05), metal)
			for i in 15:
				var bx: float = -1.05 + float(i) * 0.15
				_box(st, Vector3(bx, 0.76, 0), Vector3(0.025, 1.08, 0.025), metal * 1.1)
		WALL_LOW:
			_box(st, Vector3(0, 0.45, 0), Vector3(2.5, 0.9, 0.26), stone * 0.72)
			for ly in [0.16, 0.45, 0.74]:
				for sz in [-1.0, 1.0]:
					_box(st, Vector3(0, ly, 0.14 * sz), Vector3(2.3, 0.23, 0.04), stone * 1.04)
					for vx in [-0.55, 0.0, 0.55]:
						_box(st, Vector3(vx, ly, 0.165 * sz), Vector3(0.05, 0.17, 0.02), stone * 0.8)
			_box(st, Vector3(0, 0.94, 0), Vector3(2.5, 0.08, 0.4), stone)
			for sx in [-1.25, 1.25]:
				_box(st, Vector3(sx, 0.6, 0), Vector3(0.34, 1.2, 0.34), stone * 0.9)
				_box(st, Vector3(sx, 1.24, 0), Vector3(0.44, 0.08, 0.44), stone)
		WALL_RAIL:
			_box(st, Vector3(0, 0.2, 0), Vector3(2.5, 0.4, 0.26), stone * 0.9)
			for sx in [-1.2, 1.2]:
				_box(st, Vector3(sx, 0.75, 0), Vector3(0.2, 1.5, 0.2), stone * 0.85)
			_box(st, Vector3(0, 1.3, 0), Vector3(2.4, 0.06, 0.06), metal)
			_box(st, Vector3(0, 0.5, 0), Vector3(2.4, 0.05, 0.05), metal)
			for i in 14:
				var bx: float = -1.0 + float(i) * 0.154
				_box(st, Vector3(bx, 0.9, 0), Vector3(0.03, 0.85, 0.03), metal)
		GRASS:
			for i in 16:
				var a := float(i) * 2.39996
				var rr := 0.06 + 0.05 * float(i % 5)
				var base := Vector3(cos(a), 0, sin(a)) * rr
				var lean := Vector3(cos(a + 0.4), 0, sin(a + 0.4)) * (0.14 + 0.05 * float(i % 4))
				_blade(st, base, base + lean + Vector3(0, 0.55 + 0.1 * float(i % 4), 0), 0.05, Color(0.75, 0.82, 0.6), Color(1.0, 1.0, 0.88))
		BAG_ONE:
			_bag(st, Vector3.ZERO, 1.0, Color(0.95, 0.95, 0.95))
		BAG_PILE:
			_bag(st, Vector3(0, 0, 0), 1.0, Color(0.95, 0.95, 0.95))
			_bag(st, Vector3(0.38, 0, 0.12), 0.85, Color(0.85, 0.88, 0.9))
			_bag(st, Vector3(-0.2, 0, 0.36), 0.9, Color(0.9, 0.9, 0.9))
			_box(st, Vector3(0.1, 0.03, -0.45), Vector3(0.4, 0.06, 0.3), Color(0.5, 0.42, 0.3))
		CONTAINER:
			_box(st, Vector3(0, 0.58, 0), Vector3(1.3, 0.85, 1.05), Color.WHITE)
			_box(st, Vector3(0, 1.04, 0), Vector3(1.38, 0.07, 1.12), Color(0.62, 0.62, 0.62))
			_box(st, Vector3(0, 0.97, 0.56), Vector3(0.9, 0.05, 0.05), Color(0.2, 0.2, 0.2))
			for sx in [-0.5, 0.5]:
				_box(st, Vector3(sx, 0.1, -0.4), Vector3(0.1, 0.2, 0.1), Color(0.12, 0.12, 0.12))
				_box(st, Vector3(sx, 0.1, 0.4), Vector3(0.1, 0.2, 0.1), Color(0.12, 0.12, 0.12))
		HYDRANT:
			_cyl(st, Vector3.ZERO, 0.13, 0.13, 0.06, Color(0.6, 0.6, 0.6))
			_cyl(st, Vector3(0, 0.06, 0), 0.1, 0.085, 0.7, Color.WHITE)
			_cyl(st, Vector3(0, 0.76, 0), 0.11, 0.05, 0.1, Color.WHITE)
			_box(st, Vector3(-0.13, 0.5, 0), Vector3(0.12, 0.1, 0.1), Color(0.9, 0.9, 0.9))
			_box(st, Vector3(0.13, 0.5, 0), Vector3(0.12, 0.1, 0.1), Color(0.9, 0.9, 0.9))
			_box(st, Vector3(0, 0.45, 0.13), Vector3(0.12, 0.12, 0.12), Color(0.9, 0.9, 0.9))
		SHRINE_PILLAR:
			_box(st, Vector3(0, 0.2, 0), Vector3(0.95, 0.4, 0.95), stone * 0.85)
			_box(st, Vector3(0, 1.05, 0), Vector3(0.58, 1.3, 0.58), Color(0.95, 0.94, 0.9))
			_box(st, Vector3(0, 1.3, 0.3), Vector3(0.32, 0.46, 0.06), Color(0.18, 0.17, 0.16))
			_box(st, Vector3(0, 1.25, 0.34), Vector3(0.1, 0.24, 0.04), Color(0.85, 0.8, 0.7))
			_box(st, Vector3(0, 1.74, 0), Vector3(0.7, 0.08, 0.7), stone * 0.9)
			_gable(st, Vector3(0, 1.78, 0), 0.85, 0.34, 0.85, Color(0.55, 0.42, 0.36))
			_box(st, Vector3(0, 2.3, 0), Vector3(0.05, 0.36, 0.05), metal)
			_box(st, Vector3(0, 2.38, 0), Vector3(0.2, 0.05, 0.05), metal)
		SHRINE_WOOD:
			_box(st, Vector3(0, 0.1, 0), Vector3(0.6, 0.2, 0.6), stone * 0.8)
			_box(st, Vector3(0, 1.4, 0), Vector3(0.17, 2.6, 0.17), wood_l * 0.7)
			_box(st, Vector3(0, 2.05, 0), Vector3(1.1, 0.13, 0.14), wood_l * 0.7)
			_box(st, Vector3(0, 1.85, 0.1), Vector3(0.16, 0.36, 0.05), Color(0.8, 0.75, 0.65))
			_gable(st, Vector3(0, 2.7, 0), 0.55, 0.26, 0.5, wood_l * 0.5)
		SHRINE_IRON:
			_box(st, Vector3(0, 0.35, 0), Vector3(0.6, 0.7, 0.6), stone * 0.9)
			_box(st, Vector3(0, 0.74, 0), Vector3(0.72, 0.08, 0.72), stone)
			_box(st, Vector3(0, 1.9, 0), Vector3(0.1, 2.3, 0.1), metal * 0.7)
			_box(st, Vector3(0, 2.55, 0), Vector3(0.75, 0.09, 0.09), metal * 0.7)
			_box(st, Vector3(0, 2.2, 0.07), Vector3(0.14, 0.4, 0.04), Color(0.7, 0.66, 0.55))
		CARPET_BEATER:
			for sx in [-1.25, 1.25]:
				_box(st, Vector3(sx, 1.1, 0), Vector3(0.11, 2.4, 0.11), metal * 1.3)
				_box(st, Vector3(sx, 0.05, 0), Vector3(0.3, 0.1, 0.3), stone * 0.7)
			_box(st, Vector3(0, 2.3, 0), Vector3(2.5, 0.09, 0.09), metal * 1.3)
			_box(st, Vector3(0, 1.3, 0), Vector3(2.5, 0.07, 0.07), metal * 1.3)
		PLAYGROUND:
			var plank := Color(0.7, 0.55, 0.38)
			for sz in [-2.5, -0.1]:
				_box(st, Vector3(0, 0.11, sz), Vector3(2.4, 0.22, 0.12), plank)
			for sx in [-1.2, 1.2]:
				_box(st, Vector3(sx, 0.11, -1.3), Vector3(0.12, 0.22, 2.4), plank)
			_box(st, Vector3(0, 0.1, -1.3), Vector3(2.28, 0.12, 2.28), Color(0.85, 0.77, 0.6))
			var frame := Color(0.75, 0.45, 0.38)
			for sx in [-1.2, 1.2]:
				for sz in [1.0, 1.9]:
					_box(st, Vector3(sx, 1.0, sz), Vector3(0.1, 2.0, 0.1), frame)
				_box(st, Vector3(sx, 2.0, 1.45), Vector3(0.1, 0.1, 1.0), frame)
			_box(st, Vector3(0, 2.0, 1.45), Vector3(2.5, 0.1, 0.1), frame)
			for sx in [-0.5, 0.5]:
				_box(st, Vector3(sx - 0.17, 1.05, 1.45), Vector3(0.02, 1.9, 0.02), Color(0.3, 0.3, 0.3))
				_box(st, Vector3(sx + 0.17, 1.05, 1.45), Vector3(0.02, 1.9, 0.02), Color(0.3, 0.3, 0.3))
				_box(st, Vector3(sx, 0.55, 1.45), Vector3(0.4, 0.04, 0.22), Color(0.2, 0.2, 0.22))
		HAY_BALE:
			_hcyl(st, Vector3(0, 0.68, 0), 0.68, 1.2, Color(0.95, 0.9, 0.78), false, 10, Color(0.8, 0.72, 0.55))
		WOODPILE:
			for row in 5:
				var cnt := 8 - row
				for i in cnt:
					var lx: float = (float(i) - float(cnt - 1) * 0.5) * 0.2
					var shade := 0.7 + 0.3 * fmod(float(i * 7 + row * 13), 5.0) / 4.0
					_hcyl(st, Vector3(lx, 0.1 + float(row) * 0.17, 0), 0.095, 1.0, Color(0.68, 0.52, 0.36) * shade, true, 6, Color(0.82, 0.7, 0.5) * shade)
			for sx in [-0.95, 0.95]:
				for sz in [-0.4, 0.4]:
					_box(st, Vector3(sx, 0.5, sz), Vector3(0.06, 1.0, 0.06), Color(0.55, 0.45, 0.35))
		POLE_CONCRETE:
			_cyl(st, Vector3(0, -0.2, 0), 0.2, 0.2, 0.2, Color(0.55, 0.55, 0.53))
			_cyl(st, Vector3.ZERO, 0.2, 0.11, 9.0, Color(0.6, 0.6, 0.58))
			_box(st, Vector3(0, 8.6, 0), Vector3(2.2, 0.12, 0.12), Color(0.3, 0.3, 0.32))
			for sx in [-0.9, 0.0, 0.9]:
				_cyl(st, Vector3(sx, 8.66, 0), 0.05, 0.04, 0.2, Color(0.6, 0.55, 0.5))
		POLE_WOOD:
			_cyl(st, Vector3(0, -0.2, 0), 0.14, 0.14, 0.2, Color(0.3, 0.24, 0.18))
			_cyl(st, Vector3.ZERO, 0.14, 0.1, 9.0, Color(0.42, 0.34, 0.26))
			_box(st, Vector3(0, 8.5, 0), Vector3(2.0, 0.1, 0.12), Color(0.36, 0.29, 0.22))
			for sx in [-1, 1]:
				_box(st, Vector3(float(sx) * 0.45, 8.15, 0), Vector3(0.05, 0.7, 0.07), Color(0.36, 0.29, 0.22))
			for sx in [-0.85, 0.0, 0.85]:
				_cyl(st, Vector3(sx, 8.55, 0), 0.05, 0.04, 0.2, Color(0.6, 0.55, 0.5))
		SIGN_WARN:
			_cyl(st, Vector3(0, 0, -0.05), 0.035, 0.035, 2.4, Color(0.55, 0.55, 0.55))
			_plate(st, _ngon(0.52, 3, Vector2(0, 1.95), PI * 0.5), 0.02, Color(0.62, 0.17, 0.15))
			_plate(st, _ngon(0.34, 3, Vector2(0, 1.9), PI * 0.5), 0.03, Color(0.9, 0.87, 0.8))
		SIGN_PRIO:
			_cyl(st, Vector3(0, 0, -0.05), 0.035, 0.035, 2.2, Color(0.55, 0.55, 0.55))
			_plate(st, _ngon(0.5, 4, Vector2(0, 2.0), PI * 0.5), 0.02, Color(0.88, 0.86, 0.8))
			_plate(st, _ngon(0.4, 4, Vector2(0, 2.0), PI * 0.5), 0.03, Color(0.8, 0.66, 0.2))
		SIGN_ROUND:
			_cyl(st, Vector3(0, 0, -0.05), 0.035, 0.035, 2.3, Color(0.55, 0.55, 0.55))
			_plate(st, _ngon(0.4, 10, Vector2(0, 2.0)), 0.02, Color(0.6, 0.16, 0.14))
			_plate(st, _ngon(0.3, 10, Vector2(0, 2.0)), 0.03, Color(0.9, 0.88, 0.82))
			_box(st, Vector3(0, 2.0, 0.04), Vector3(0.2, 0.12, 0.01), Color(0.15, 0.15, 0.15))
		SIGN_BLUE:
			_cyl(st, Vector3(0, 0, -0.05), 0.035, 0.035, 2.3, Color(0.55, 0.55, 0.55))
			_box(st, Vector3(0, 2.0, 0), Vector3(0.62, 0.62, 0.025), Color(0.2, 0.3, 0.5))
			_box(st, Vector3(0, 2.0, 0.02), Vector3(0.1, 0.36, 0.01), Color(0.9, 0.88, 0.82))
			_box(st, Vector3(0, 2.14, 0.02), Vector3(0.26, 0.1, 0.01), Color(0.9, 0.88, 0.82))
		PALLET:
			for i in 4:
				_pallet(st, float(i) * 0.145, 0.015 * float((i * 5) % 3 - 1))
		HEDGE:
			var leaf := Color(0.9, 0.95, 0.88)
			_box(st, Vector3(0, 0.4, 0), Vector3(2.0, 0.8, 0.7), leaf * 0.85)
			for i in 4:
				var bx := -0.75 + float(i) * 0.5
				var bh := 0.2 + 0.06 * float((i * 3) % 4)
				_box(st, Vector3(bx, 0.8 + bh * 0.5 - 0.04, 0), Vector3(0.52, bh, 0.6), leaf * (0.92 + 0.08 * float(i % 2)))
		FOUNTAIN:
			var rim := Color(0.88, 0.87, 0.84)
			_wall(st, -0.6, 0.55, 2.05, rim * 0.9, 16, true)
			_annulus(st, 0.55, 1.75, 2.05, rim, 16)
			_wall(st, 0.3, 0.55, 1.75, rim * 0.8, 16, false)
			_annulus(st, 0.3, 0.0, 1.75, rim * 0.7, 16)
			_cyl(st, Vector3(0, 0.3, 0), 0.5, 0.32, 1.0, rim * 0.95, 10)
			_cyl(st, Vector3(0, 1.3, 0), 0.3, 0.9, 0.3, rim, 12)
			_cyl(st, Vector3(0, 1.6, 0), 0.9, 0.95, 0.08, rim * 0.9, 12)
			_cyl(st, Vector3(0, 1.68, 0), 0.2, 0.12, 0.5, rim * 0.95, 8)
		FOUNTAIN_WATER:
			var wc := Color(0.35, 0.55, 0.65)
			_annulus(st, 0.46, 0.0, 1.75, wc, 16)
			_annulus(st, 1.64, 0.0, 0.85, wc * 1.1, 12)
			_cyl(st, Vector3(0, 1.66, 0), 0.05, 0.03, 1.0, Color(0.75, 0.88, 0.95), 5)
			for i in 6:
				var ja := TAU * float(i) / 6.0
				_cyl(st, Vector3(cos(ja) * 1.2, 0.46, sin(ja) * 1.2), 0.035, 0.02, 0.55 + 0.1 * float(i % 2), Color(0.75, 0.88, 0.95), 5)
		STATUE:
			var sc := Color(0.92, 0.92, 0.9)
			_box(st, Vector3(0, 0.12, 0), Vector3(1.0, 0.24, 1.0), sc * 0.85)
			_box(st, Vector3(0, 0.72, 0), Vector3(0.66, 0.96, 0.66), sc * 0.95)
			_box(st, Vector3(0, 1.26, 0), Vector3(0.84, 0.12, 0.84), sc * 0.85)
			for lx in [-0.1, 0.1]:
				_box(st, Vector3(lx, 1.7, 0), Vector3(0.15, 0.76, 0.17), sc)
			_box(st, Vector3(0, 2.36, 0), Vector3(0.42, 0.56, 0.24), sc * 0.95)
			_box(st, Vector3(-0.3, 2.3, 0), Vector3(0.12, 0.5, 0.12), sc)
			_box(st, Vector3(0.3, 2.55, 0.08), Vector3(0.12, 0.12, 0.45), sc)
			_cyl(st, Vector3(0, 2.64, 0), 0.1, 0.1, 0.24, sc, 8)
		URN:
			var uc := Color(0.92, 0.92, 0.9)
			_box(st, Vector3(0, 0.12, 0), Vector3(1.0, 0.24, 1.0), uc * 0.85)
			_box(st, Vector3(0, 0.64, 0), Vector3(0.62, 0.8, 0.62), uc * 0.95)
			_box(st, Vector3(0, 1.1, 0), Vector3(0.8, 0.12, 0.8), uc * 0.85)
			_cyl(st, Vector3(0, 1.16, 0), 0.2, 0.34, 0.3, uc, 10)
			_cyl(st, Vector3(0, 1.46, 0), 0.34, 0.24, 0.3, uc * 0.95, 10)
			_cyl(st, Vector3(0, 1.76, 0), 0.24, 0.28, 0.1, uc * 0.9, 10)
		CRATES:
			_pallet(st, 0.0, 0.0)
			_box(st, Vector3(-0.3, 0.42, 0), Vector3(0.56, 0.5, 0.6), Color(0.75, 0.6, 0.4))
			_box(st, Vector3(0.3, 0.42, 0), Vector3(0.56, 0.5, 0.6), Color(0.7, 0.56, 0.38))
			_box(st, Vector3(0.0, 0.92, 0), Vector3(0.56, 0.5, 0.6), Color(0.72, 0.58, 0.4))
			for sx in [-0.3, 0.3]:
				for sy in [0.32, 0.52]:
					_box(st, Vector3(sx, sy, 0.31), Vector3(0.56, 0.04, 0.02), Color(0.5, 0.4, 0.28))
		CAFE_TOP:
			for i in 8:
				var a0 := TAU * float(i) / 8.0
				var a1 := TAU * float(i + 1) / 8.0
				var p0 := Vector3(cos(a0) * 1.35, 2.05, sin(a0) * 1.35)
				var p1 := Vector3(cos(a1) * 1.35, 2.05, sin(a1) * 1.35)
				var am := (a0 + a1) * 0.5
				var shade := 1.0 if i % 2 == 0 else 0.9
				_tri(st, Vector3(0, 2.55, 0), p0, p1, Color(shade, shade, shade), Vector3(cos(am), 0.6, sin(am)))
				_tri(st, Vector3(0, 2.5, 0), p0, p1, Color(0.7, 0.7, 0.7), Vector3(-cos(am), -0.6, -sin(am)))
				var q0 := Vector3(cos(a0) * 1.35, 1.93, sin(a0) * 1.35)
				var q1 := Vector3(cos(a1) * 1.35, 1.93, sin(a1) * 1.35)
				_tri(st, q0, q1, p1, Color(shade, shade, shade) * 0.95, Vector3(cos(am), 0, sin(am)))
				_tri(st, q0, p1, p0, Color(shade, shade, shade) * 0.95, Vector3(cos(am), 0, sin(am)))
		CAFE_BASE:
			_cyl(st, Vector3.ZERO, 0.3, 0.3, 0.05, Color(0.3, 0.3, 0.32), 8)
			_cyl(st, Vector3(0, 0.05, 0), 0.04, 0.04, 2.3, Color(0.62, 0.62, 0.64), 6)
			_cyl(st, Vector3(0, 0.7, 0), 0.42, 0.42, 0.04, Color(0.28, 0.24, 0.2), 10)
			_chair(st, Vector3(0.78, 0, 0), 1.0, 0.0)
			_chair(st, Vector3(-0.78, 0, 0), -1.0, 0.0)
			_chair(st, Vector3(0, 0, 0.78), 0.0, 1.0)
			_chair(st, Vector3(0, 0, -0.78), 0.0, -1.0)
		PLANTER:
			var gr := Color(0.62, 0.61, 0.58)
			_box(st, Vector3(0, 0.3, 0), Vector3(1.0, 0.6, 1.0), gr)
			_box(st, Vector3(0, 0.63, 0), Vector3(1.06, 0.06, 1.06), gr * 1.12)
			_box(st, Vector3(0, 0.66, 0), Vector3(0.86, 0.02, 0.86), Color(0.2, 0.14, 0.1))
		PLANTER_TREE:
			var lc := Color(0.3, 0.46, 0.2)
			_cyl(st, Vector3(0, 0.3, 0), 0.05, 0.04, 1.6, Color(0.3, 0.22, 0.16), 6)
			_cyl(st, Vector3(0, 1.45, 0), 0.2, 0.55, 0.28, lc * 0.9, 8)
			_cyl(st, Vector3(0, 1.73, 0), 0.55, 0.64, 0.3, lc, 8)
			_cyl(st, Vector3(0, 2.03, 0), 0.64, 0.4, 0.26, lc * 1.08, 8)
			_cyl(st, Vector3(0, 2.29, 0), 0.4, 0.06, 0.16, lc * 1.12, 8)
		PLANTER_FLOWERS:
			_cyl(st, Vector3(0, 0.5, 0), 0.42, 0.28, 0.28, Color(0.22, 0.38, 0.16), 8)
			var fcs: Array[Color] = [Color(0.85, 0.2, 0.22), Color(0.95, 0.75, 0.2), Color(0.9, 0.9, 0.88), Color(0.8, 0.35, 0.6)]
			for i in 12:
				var fa := float(i) * 2.39996
				var fr := 0.3 * sqrt((float(i) + 0.5) / 12.0)
				_box(st, Vector3(cos(fa) * fr, 0.8 + 0.04 * float(i % 3), sin(fa) * fr), Vector3(0.1, 0.07, 0.1), fcs[i % 4])
		RACK:
			var steel := Color(0.58, 0.6, 0.63)
			for i in 4:
				var hx := -0.825 + float(i) * 0.55
				for sx in [-0.2, 0.2]:
					_box(st, Vector3(hx + sx, 0.38, 0), Vector3(0.035, 0.76, 0.035), steel)
				_box(st, Vector3(hx, 0.76, 0), Vector3(0.435, 0.035, 0.035), steel)
				_box(st, Vector3(hx, 0.02, 0), Vector3(0.43, 0.025, 0.12), steel * 0.8)
		BOLLARD:
			var bc := Color(0.15, 0.15, 0.16)
			_cyl(st, Vector3.ZERO, 0.1, 0.075, 0.82, bc, 8)
			_cyl(st, Vector3(0, 0.55, 0), 0.105, 0.105, 0.05, bc * 1.3, 8)
			_cyl(st, Vector3(0, 0.82, 0), 0.095, 0.05, 0.08, bc * 1.2, 8)
		ORNATE_LAMP:
			var ic := Color(0.13, 0.14, 0.14)
			_cyl(st, Vector3.ZERO, 0.22, 0.14, 0.7, ic, 8)
			_cyl(st, Vector3(0, 0.7, 0), 0.075, 0.05, 3.3, ic, 8)
			_cyl(st, Vector3(0, 0.95, 0), 0.12, 0.12, 0.08, ic * 1.3, 8)
			_cyl(st, Vector3(0, 3.85, 0), 0.1, 0.1, 0.07, ic * 1.3, 8)
			_box(st, Vector3(0, 4.0, 0), Vector3(1.3, 0.05, 0.05), ic)
			_box(st, Vector3(0, 4.1, 0), Vector3(0.05, 0.25, 0.05), ic)
			for lx in [-0.6, 0.0, 0.6]:
				var ly := 4.2 if lx == 0.0 else 4.0
				_box(st, Vector3(lx, ly + 0.02, 0), Vector3(0.3, 0.04, 0.3), ic)
				_cyl(st, Vector3(lx, ly + 0.4, 0), 0.2, 0.03, 0.22, ic, 4)
				for cx in [-0.12, 0.12]:
					for cz in [-0.12, 0.12]:
						_box(st, Vector3(lx + cx, ly + 0.2, cz), Vector3(0.025, 0.36, 0.025), ic)
			_box(st, Vector3(0, 3.35, 0.2), Vector3(0.04, 0.04, 0.4), ic)
			_box(st, Vector3(0, 3.35, -0.2), Vector3(0.04, 0.04, 0.4), ic)
			for bz in [-0.4, 0.4]:
				_cyl(st, Vector3(0, 3.1, bz), 0.1, 0.2, 0.2, Color(0.2, 0.3, 0.16), 8)
				for fi in 6:
					var fa2 := float(fi) * 1.047
					var fcol := Color(0.85, 0.25, 0.3) if fi % 2 == 0 else Color(0.9, 0.85, 0.88)
					_box(st, Vector3(cos(fa2) * 0.12, 3.34, bz + sin(fa2) * 0.12), Vector3(0.08, 0.07, 0.08), fcol)
		ORNATE_HEAD:
			for lx in [-0.6, 0.0, 0.6]:
				var ly := 4.2 if lx == 0.0 else 4.0
				_box(st, Vector3(lx, ly + 0.2, 0), Vector3(0.2, 0.32, 0.2), Color.WHITE)
		INFO_BOARD:
			var dk := Color(0.2, 0.22, 0.25)
			for sx in [-0.72, 0.72]:
				_box(st, Vector3(sx, 1.15, 0), Vector3(0.08, 2.3, 0.08), dk)
			_box(st, Vector3(0, 1.6, 0), Vector3(1.7, 1.1, 0.06), dk)
			_box(st, Vector3(0, 1.6, 0.035), Vector3(1.5, 0.9, 0.02), Color(0.82, 0.8, 0.7))
			_box(st, Vector3(0, 1.85, 0.05), Vector3(1.2, 0.08, 0.01), Color(0.35, 0.38, 0.45))
			_box(st, Vector3(0, 1.55, 0.05), Vector3(1.2, 0.3, 0.01), Color(0.7, 0.72, 0.68))
			_box(st, Vector3(0, 2.22, 0), Vector3(1.8, 0.06, 0.12), dk * 1.2)
		VEG_BED:
			_box(st, Vector3(0, -0.04, 0), Vector3(5.0, 0.2, 3.0), Color(0.36, 0.26, 0.17))
			for r in 5:
				_box(st, Vector3(0, 0.09, -1.2 + float(r) * 0.6), Vector3(4.8, 0.12, 0.34), Color(0.3, 0.21, 0.14))
		VEG_PLANTS:
			for r in 5:
				for i in 8:
					if (r == 4 and i > 4) or (r == 2 and i % 4 == 3):
						continue
					var px := -2.15 + float(i) * 0.61
					var ph := 0.2 + 0.07 * float((i * 3 + r * 5) % 4)
					var pg := 0.88 + 0.12 * float((i + r) % 3) * 0.5
					_cyl(st, Vector3(px, 0.14, -1.2 + float(r) * 0.6), 0.2 + 0.03 * float(r % 2), 0.12, ph, Color(0.62, 0.85, 0.5) * pg, 5)
		GREENHOUSE:
			var foil := Color(0.88, 0.92, 0.88)
			var rib := Color(0.68, 0.74, 0.68)
			var gseg := 8
			var arc: Array[Vector2] = []
			for i in gseg + 1:
				var ga := PI * float(i) / float(gseg)
				arc.append(Vector2(cos(ga) * 1.5, sin(ga) * 1.6))
			for i in gseg:
				var p0 := arc[i]
				var p1 := arc[i + 1]
				var gm := PI * (float(i) + 0.5) / float(gseg)
				var nrm := Vector3(0, sin(gm), cos(gm))
				var sh := 0.94 + 0.06 * float(i % 2)
				var q0 := Vector3(-3, p0.y, p0.x)
				var q1 := Vector3(3, p0.y, p0.x)
				var q2 := Vector3(3, p1.y, p1.x)
				var q3 := Vector3(-3, p1.y, p1.x)
				_tri(st, q0, q1, q2, foil * sh, nrm)
				_tri(st, q0, q2, q3, foil * sh, nrm)
				for ex in [-3.0, 3.0]:
					_tri(st, Vector3(ex, 0, 0), Vector3(ex, p0.y, p0.x), Vector3(ex, p1.y, p1.x), foil * 0.9, Vector3(signf(ex), 0, 0))
				for k in 7:
					var rx := -3.0 + float(k)
					var r0 := p0 * 1.02
					var r1 := p1 * 1.02
					_tri(st, Vector3(rx - 0.04, r0.y, r0.x), Vector3(rx + 0.04, r0.y, r0.x), Vector3(rx + 0.04, r1.y, r1.x), rib, nrm)
					_tri(st, Vector3(rx - 0.04, r0.y, r0.x), Vector3(rx + 0.04, r1.y, r1.x), Vector3(rx - 0.04, r1.y, r1.x), rib, nrm)
			for sz in [-1.5, 1.5]:
				_box(st, Vector3(0, 0.05, sz), Vector3(6.0, 0.1, 0.12), Color(0.35, 0.27, 0.2))
			_box(st, Vector3(3.02, 0.6, 0), Vector3(0.03, 1.2, 0.7), Color(0.6, 0.68, 0.6))
		WASH_LINE:
			var pc := Color(0.55, 0.57, 0.58)
			for sx in [-2.0, 2.0]:
				_box(st, Vector3(sx, 1.05, 0), Vector3(0.07, 2.1, 0.07), pc)
				_box(st, Vector3(sx, 1.95, 0), Vector3(0.08, 0.06, 0.9), pc)
			for sz in [-0.35, 0.35]:
				_box(st, Vector3(0, 1.9, sz), Vector3(4.0, 0.012, 0.012), Color(0.88, 0.88, 0.85))
		WASH_CLOTHES_A:
			_cloth(st, -1.35, -0.35, 0.95, 0.85, Color(0.9, 0.9, 0.86))
			_cloth(st, -0.45, -0.35, 0.5, 0.7, Color(0.78, 0.2, 0.18))
			_cloth(st, 0.2, -0.35, 0.5, 0.62, Color(0.92, 0.78, 0.2))
			_cloth(st, 0.85, -0.35, 0.16, 0.8, Color(0.22, 0.32, 0.6))
			_cloth(st, 1.07, -0.35, 0.16, 0.8, Color(0.22, 0.32, 0.6))
			_cloth(st, 1.6, -0.35, 0.12, 0.2, Color(0.9, 0.9, 0.9))
			_cloth(st, -1.0, 0.35, 0.6, 0.9, Color(0.35, 0.58, 0.45))
			_cloth(st, -0.2, 0.35, 0.45, 0.55, Color(0.85, 0.85, 0.9))
			_cloth(st, 0.45, 0.35, 0.45, 0.55, Color(0.85, 0.5, 0.6))
			_cloth(st, 1.2, 0.35, 0.8, 0.5, Color(0.95, 0.95, 0.95))
		WASH_CLOTHES_B:
			_cloth(st, -1.4, -0.35, 0.7, 1.0, Color(0.4, 0.55, 0.75))
			_cloth(st, -0.6, -0.35, 0.45, 0.6, Color(0.9, 0.9, 0.9))
			_cloth(st, -0.05, -0.35, 0.45, 0.6, Color(0.9, 0.9, 0.9))
			_cloth(st, 0.55, -0.35, 0.9, 0.8, Color(0.82, 0.74, 0.55))
			_cloth(st, 1.35, -0.35, 0.5, 0.45, Color(0.7, 0.18, 0.2))
			_cloth(st, -1.2, 0.35, 0.16, 0.8, Color(0.3, 0.3, 0.34))
			_cloth(st, -0.98, 0.35, 0.16, 0.8, Color(0.3, 0.3, 0.34))
			_cloth(st, -0.4, 0.35, 0.5, 0.65, Color(0.95, 0.8, 0.3))
			_cloth(st, 0.3, 0.35, 0.5, 0.65, Color(0.3, 0.6, 0.55))
			_cloth(st, 0.95, 0.35, 0.5, 0.65, Color(0.9, 0.9, 0.86))
			_cloth(st, 1.6, 0.35, 0.12, 0.2, Color(0.8, 0.3, 0.3))
		DOGHOUSE:
			var dw := Color(0.76, 0.6, 0.4)
			_box(st, Vector3(0, 0.3, 0), Vector3(1.0, 0.6, 0.78), dw)
			_gable(st, Vector3(0, 0.6, 0), 1.0, 0.3, 0.92, dw * 0.7)
			_box(st, Vector3(0.505, 0.24, 0), Vector3(0.02, 0.4, 0.34), Color(0.1, 0.07, 0.05))
			_box(st, Vector3(0.505, 0.46, 0), Vector3(0.02, 0.06, 0.24), Color(0.1, 0.07, 0.05))
			_cyl(st, Vector3(0.95, 0, 0.3), 0.12, 0.1, 0.06, Color(0.5, 0.52, 0.55), 8)
			_box(st, Vector3(1.0, 0.012, -0.1), Vector3(0.9, 0.015, 0.02), Color(0.4, 0.4, 0.42))
			_cyl(st, Vector3(1.45, 0, -0.1), 0.025, 0.025, 0.25, Color(0.4, 0.4, 0.42), 4)
		GARDEN_TABLE:
			var tc := Color(0.95, 0.95, 0.93)
			_cyl(st, Vector3.ZERO, 0.05, 0.05, 0.7, tc * 0.9, 6)
			_cyl(st, Vector3(0, 0.7, 0), 0.52, 0.52, 0.04, tc, 10)
			_annulus(st, 0.74, 0.0, 0.52, tc, 10)
			_box(st, Vector3(0, 0.02, 0), Vector3(0.7, 0.03, 0.06), tc * 0.85)
			_box(st, Vector3(0, 0.02, 0), Vector3(0.06, 0.03, 0.7), tc * 0.85)
		GARDEN_CHAIR:
			var cc := Color(0.95, 0.95, 0.93)
			_box(st, Vector3(0, 0.44, 0), Vector3(0.44, 0.05, 0.44), cc)
			_box(st, Vector3(0, 0.72, -0.2), Vector3(0.44, 0.5, 0.05), cc * 0.95)
			for lx in [-0.18, 0.18]:
				for lz in [-0.18, 0.18]:
					_box(st, Vector3(lx, 0.21, lz), Vector3(0.04, 0.42, 0.04), cc * 0.85)
		GARDEN_PARASOL:
			_cyl(st, Vector3.ZERO, 0.025, 0.025, 2.3, Color(0.55, 0.55, 0.55), 5)
			for i in 8:
				var a0 := TAU * float(i) / 8.0
				var a1 := TAU * float(i + 1) / 8.0
				var am := (a0 + a1) * 0.5
				var p0 := Vector3(cos(a0) * 1.15, 2.05, sin(a0) * 1.15)
				var p1 := Vector3(cos(a1) * 1.15, 2.05, sin(a1) * 1.15)
				var shade := 1.0 if i % 2 == 0 else 0.88
				_tri(st, Vector3(0, 2.4, 0), p0, p1, Color(shade, shade, shade), Vector3(cos(am), 0.6, sin(am)))
				_tri(st, Vector3(0, 2.3, 0), p0, p1, Color(0.6, 0.6, 0.6), Vector3(-cos(am), -0.6, -sin(am)))
		BARREL:
			var bw := Color(0.95, 0.95, 0.95)
			_cyl(st, Vector3.ZERO, 0.4, 0.37, 0.95, bw, 10)
			for hy in [0.18, 0.74]:
				_cyl(st, Vector3(0, hy, 0), 0.41, 0.405, 0.05, Color(0.45, 0.46, 0.48), 10)
			_cyl(st, Vector3(0, 0.95, 0), 0.38, 0.37, 0.03, bw * 0.8, 10)
			_annulus(st, 0.98, 0.0, 0.37, bw * 0.8, 10)
			_box(st, Vector3(0, 0.22, 0.43), Vector3(0.07, 0.07, 0.1), Color(0.5, 0.5, 0.52))
		COMPOST:
			var cw := Color(0.72, 0.58, 0.4)
			for px in [-0.55, 0.55]:
				for pz in [-0.55, 0.55]:
					_box(st, Vector3(px, 0.47, pz), Vector3(0.08, 0.95, 0.08), cw * 0.8)
			for ly in [0.15, 0.33, 0.51, 0.69, 0.87]:
				_box(st, Vector3(0, ly, -0.55), Vector3(1.1, 0.14, 0.03), cw)
				for sx in [-0.55, 0.55]:
					_box(st, Vector3(sx, ly, 0), Vector3(0.03, 0.14, 1.1), cw * 0.92)
				if ly < 0.6:
					_box(st, Vector3(0, ly, 0.55), Vector3(1.1, 0.14, 0.03), cw * 0.96)
			_cyl(st, Vector3(0, 0.55, 0), 0.5, 0.45, 0.2, Color(0.24, 0.18, 0.12), 6)
			_cyl(st, Vector3(0, 0.75, 0), 0.45, 0.2, 0.2, Color(0.3, 0.26, 0.14), 6)
		SWING:
			var fm := Color(0.24, 0.4, 0.3)
			_box(st, Vector3(0, 2.05, 0), Vector3(2.4, 0.06, 0.06), fm)
			for sx in [-1.1, 1.1]:
				_strut(st, Vector3(sx, 0.0, -0.7), Vector3(sx, 2.05, 0.0), 0.06, fm)
				_strut(st, Vector3(sx, 0.0, 0.7), Vector3(sx, 2.05, 0.0), 0.06, fm)
			for sx in [-0.7, 0.7]:
				_box(st, Vector3(sx, 1.25, 0.05), Vector3(0.015, 1.5, 0.015), Color(0.7, 0.7, 0.72))
			_box(st, Vector3(0, 0.5, 0.05), Vector3(1.5, 0.06, 0.48), Color(0.78, 0.64, 0.44))
			_box(st, Vector3(0, 0.85, -0.18), Vector3(1.5, 0.42, 0.05), Color(0.74, 0.6, 0.42))
			for sx in [-0.75, 0.75]:
				_box(st, Vector3(sx, 0.66, 0.05), Vector3(0.05, 0.05, 0.4), Color(0.7, 0.56, 0.4))
		SWING_CANOPY:
			var cn := [Vector3(-1.3, 2.15, -0.8), Vector3(-1.3, 2.3, 0.0), Vector3(-1.3, 2.15, 0.8), Vector3(1.3, 2.15, 0.8), Vector3(1.3, 2.3, 0.0), Vector3(1.3, 2.15, -0.8)]
			_tri(st, cn[0], cn[5], cn[4], Color(1, 1, 1), Vector3(0, 1, -0.3))
			_tri(st, cn[0], cn[4], cn[1], Color(1, 1, 1), Vector3(0, 1, -0.3))
			_tri(st, cn[1], cn[4], cn[3], Color(0.88, 0.88, 0.88), Vector3(0, 1, 0.3))
			_tri(st, cn[1], cn[3], cn[2], Color(0.88, 0.88, 0.88), Vector3(0, 1, 0.3))
			_tri(st, cn[0], cn[5], cn[4], Color(0.6, 0.6, 0.6), Vector3(0, -1, 0.3))
			_tri(st, cn[0], cn[4], cn[1], Color(0.6, 0.6, 0.6), Vector3(0, -1, 0.3))
			_tri(st, cn[1], cn[4], cn[3], Color(0.6, 0.6, 0.6), Vector3(0, -1, -0.3))
			_tri(st, cn[1], cn[3], cn[2], Color(0.6, 0.6, 0.6), Vector3(0, -1, -0.3))
			for sz in [-0.8, 0.8]:
				_box(st, Vector3(0, 2.12, sz), Vector3(2.6, 0.08, 0.03), Color(0.95, 0.95, 0.95))
		TRAMPOLINE:
			var tm := Color(0.28, 0.29, 0.32)
			var tops: Array[Vector3] = []
			for i in 6:
				var ta := TAU * float(i) / 6.0
				var tp := Vector3(cos(ta) * 1.45, 0.0, sin(ta) * 1.45)
				_box(st, Vector3(cos(ta) * 1.35, 0.4, sin(ta) * 1.35), Vector3(0.06, 0.8, 0.06), tm)
				_box(st, tp + Vector3(0, 1.5, 0), Vector3(0.04, 1.3, 0.04), tm)
				tops.append(tp + Vector3(0, 2.15, 0))
			for i in 6:
				_strut(st, tops[i], tops[(i + 1) % 6], 0.025, tm)
			_annulus(st, 0.86, 0.0, 1.3, Color(0.07, 0.07, 0.09), 12)
		TRAMPOLINE_PAD:
			_annulus(st, 0.9, 1.25, 1.5, Color.WHITE, 12)
			_wall(st, 0.76, 0.9, 1.5, Color.WHITE * 0.9, 12, true)
		DECO_GNOME:
			_cyl(st, Vector3.ZERO, 0.13, 0.11, 0.05, Color(0.6, 0.6, 0.58), 6)
			_cyl(st, Vector3(0, 0.05, 0), 0.11, 0.09, 0.28, Color(0.25, 0.4, 0.7), 6)
			_box(st, Vector3(0, 0.4, 0), Vector3(0.1, 0.1, 0.1), Color(0.9, 0.72, 0.6))
			_box(st, Vector3(0, 0.33, 0.05), Vector3(0.12, 0.1, 0.04), Color(0.95, 0.95, 0.95))
			_cyl(st, Vector3(0, 0.44, 0), 0.09, 0.01, 0.3, Color(0.8, 0.12, 0.1), 6)
		DECO_BIRDBATH:
			_cyl(st, Vector3.ZERO, 0.22, 0.2, 0.08, stone * 0.85, 8)
			_cyl(st, Vector3(0, 0.08, 0), 0.1, 0.08, 0.62, stone, 8)
			_cyl(st, Vector3(0, 0.7, 0), 0.1, 0.38, 0.14, stone * 0.95, 10)
			_annulus(st, 0.82, 0.0, 0.32, Color(0.4, 0.55, 0.62), 10)
		DECO_POTS:
			var pt := Color(0.72, 0.4, 0.26)
			var fl: Array[Color] = [Color(0.85, 0.2, 0.22), Color(0.95, 0.78, 0.2), Color(0.85, 0.4, 0.6)]
			var pots: Array[Vector3] = [Vector3(-0.25, 0.2, 0.0), Vector3(0.05, 0.25, 0.18), Vector3(0.28, 0.18, -0.1)]
			for i in 3:
				var pp := pots[i]
				_cyl(st, Vector3(pp.x, 0, pp.z), pp.y * 0.55, pp.y * 0.75, pp.y, pt, 8)
				_cyl(st, Vector3(pp.x, pp.y, pp.z), pp.y * 0.78, pp.y * 0.78, 0.03, pt * 0.85, 8)
				_cyl(st, Vector3(pp.x, pp.y + 0.03, pp.z), pp.y * 0.65, 0.3 * pp.y, 0.1, Color(0.3, 0.5, 0.22), 6)
				_box(st, Vector3(pp.x, pp.y + 0.16, pp.z), Vector3(0.1, 0.07, 0.1), fl[i])
		GARAGE_BRICK:
			_garage_body(st, 2.9, 4.8, 2.4, Color(0.55, 0.28, 0.2), Color(0.3, 0.3, 0.32), false, 1)
		GARAGE_TIN:
			_garage_body(st, 2.7, 4.5, 2.3, Color(0.42, 0.5, 0.56), Color(0.36, 0.4, 0.43), true, 1)
		GARAGE_DOUBLE:
			_garage_body(st, 5.2, 4.8, 2.5, Color(0.6, 0.34, 0.25), Color(0.3, 0.3, 0.32), false, 2)
		DECOR_FLAMINGO:
			var pink := Color(0.95, 0.45, 0.55)
			for lx: float in [-0.04, 0.04]:
				_cyl(st, Vector3(lx, 0, 0), 0.012, 0.012, 0.5, Color(0.9, 0.5, 0.55), 4)
			_cyl(st, Vector3(0, 0.5, 0), 0.07, 0.12, 0.2, pink, 6)
			_cyl(st, Vector3(0, 0.68, 0.0), 0.02, 0.02, 0.32, pink, 4)
			_box(st, Vector3(0, 1.02, 0.03), Vector3(0.06, 0.06, 0.1), pink)
			_box(st, Vector3(0, 1.0, 0.1), Vector3(0.03, 0.025, 0.06), Color(0.1, 0.1, 0.1))
			_cyl(st, Vector3(0, 0, 0), 0.1, 0.1, 0.03, Color(0.4, 0.4, 0.38), 6)
		DECOR_SUNFLOWERS:
			for i in 4:
				var sx := -0.45 + 0.3 * float(i)
				var sz := 0.12 * float((i % 2) * 2 - 1)
				var sh := 1.5 + 0.2 * float(i % 3)
				_cyl(st, Vector3(sx, 0, sz), 0.025, 0.02, sh, Color(0.25, 0.45, 0.2), 4)
				_cyl(st, Vector3(sx, sh, sz), 0.2, 0.2, 0.05, Color(0.98, 0.78, 0.1), 8)
				_cyl(st, Vector3(sx, sh + 0.04, sz), 0.1, 0.1, 0.04, Color(0.3, 0.17, 0.08), 8)
				_box(st, Vector3(sx + 0.1, sh * 0.5, sz), Vector3(0.18, 0.02, 0.08), Color(0.25, 0.5, 0.2))
		DECOR_PUMPKINS:
			var pcs: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0.42, 0, 0.12), Vector3(-0.3, 0, 0.34)]
			for i in 3:
				var pr := 0.26 - 0.04 * float(i)
				var pp2 := pcs[i]
				_cyl(st, Vector3(pp2.x, 0, pp2.z), pr * 0.8, pr, pr * 0.9, Color(0.93, 0.5, 0.1), 8)
				_cyl(st, Vector3(pp2.x, pr * 0.9, pp2.z), pr, pr * 0.55, pr * 0.5, Color(0.9, 0.46, 0.08), 8)
				_cyl(st, Vector3(pp2.x, pr * 1.35, pp2.z), 0.04, 0.03, 0.1, Color(0.3, 0.4, 0.15), 4)
		DECOR_LEAVES:
			_cyl(st, Vector3.ZERO, 0.85, 0.3, 0.3, Color(0.75, 0.42, 0.12), 9)
			_cyl(st, Vector3(0.2, 0.0, -0.1), 0.55, 0.15, 0.4, Color(0.8, 0.3, 0.1), 7)
			_cyl(st, Vector3(-0.3, 0.0, 0.2), 0.45, 0.12, 0.35, Color(0.85, 0.65, 0.15), 7)
		DECOR_SNOWMAN:
			var snow := Color(0.95, 0.96, 0.98)
			_cyl(st, Vector3(0, 0, 0), 0.34, 0.24, 0.3, snow, 8)
			_cyl(st, Vector3(0, 0.3, 0), 0.24, 0.3, 0.3, snow, 8)
			_cyl(st, Vector3(0, 0.55, 0), 0.3, 0.2, 0.28, snow, 8)
			_cyl(st, Vector3(0, 0.83, 0), 0.2, 0.16, 0.22, snow, 8)
			_cyl(st, Vector3(0, 1.04, 0), 0.14, 0.14, 0.03, Color(0.15, 0.15, 0.17), 8)
			_cyl(st, Vector3(0, 1.07, 0), 0.09, 0.09, 0.14, Color(0.15, 0.15, 0.17), 8)
			_box(st, Vector3(0, 0.95, 0.18), Vector3(0.04, 0.04, 0.14), Color(0.95, 0.5, 0.1))
			_box(st, Vector3(-0.06, 1.0, 0.16), Vector3(0.03, 0.03, 0.02), Color(0.05, 0.05, 0.05))
			_box(st, Vector3(0.06, 1.0, 0.16), Vector3(0.03, 0.03, 0.02), Color(0.05, 0.05, 0.05))
			_box(st, Vector3(0, 0.82, 0.0), Vector3(0.4, 0.06, 0.4), Color(0.7, 0.15, 0.15))
		DECOR_SPRUCE:
			_cyl(st, Vector3.ZERO, 0.07, 0.06, 0.3, Color(0.3, 0.2, 0.12), 5)
			_cyl(st, Vector3(0, 0.25, 0), 0.7, 0.05, 0.75, Color(0.12, 0.32, 0.2), 8)
			_cyl(st, Vector3(0, 0.7, 0), 0.5, 0.04, 0.65, Color(0.14, 0.36, 0.22), 8)
			_cyl(st, Vector3(0, 1.1, 0), 0.32, 0.02, 0.55, Color(0.16, 0.4, 0.24), 8)
			for i in 9:
				var la := float(i) * 2.4
				var lh := 0.45 + 0.13 * float(i)
				var lr := maxf(0.62 - 0.05 * float(i), 0.12)
				var lc := Color(1.0, 0.85, 0.35) if i % 3 == 0 else (Color(1.0, 0.35, 0.3) if i % 3 == 1 else Color(0.5, 0.8, 1.0))
				_box(st, Vector3(cos(la) * lr, lh, sin(la) * lr), Vector3(0.07, 0.07, 0.07), lc)
			_box(st, Vector3(0, 1.68, 0), Vector3(0.1, 0.1, 0.1), Color(1.0, 0.9, 0.4))
		_:
			StreetPropMeshes.build(st, kind)


static func _garage_body(st: SurfaceTool, w: float, d: float, h: float, wall: Color, roof: Color, ribbed: bool, doors: int) -> void:
	_box(st, Vector3(0, h * 0.5, 0), Vector3(w, h, d), wall)
	if ribbed:
		var n := int(w / 0.18)
		for i in n:
			var rx := -w * 0.5 + (float(i) + 0.5) * w / float(n)
			var rc := wall * (0.88 if i % 2 == 0 else 1.1)
			_box(st, Vector3(rx, h * 0.5, d * 0.5 + 0.015), Vector3(w / float(n) * 0.5, h, 0.03), rc)
			_box(st, Vector3(rx, h * 0.5, -d * 0.5 - 0.015), Vector3(w / float(n) * 0.5, h, 0.03), rc)
		var m := int(d / 0.18)
		for i in m:
			var rz := -d * 0.5 + (float(i) + 0.5) * d / float(m)
			var rc2 := wall * (0.88 if i % 2 == 0 else 1.1)
			for sx: float in [-1.0, 1.0]:
				_box(st, Vector3(sx * (w * 0.5 + 0.015), h * 0.5, rz), Vector3(0.03, h, d / float(m) * 0.5), rc2)
		_gable(st, Vector3(0, h, 0), w + 0.3, 0.32, d + 0.5, roof)
	else:
		_box(st, Vector3(0, h + 0.06, 0), Vector3(w + 0.3, 0.12, d + 0.4), roof)
		_box(st, Vector3(0, h + 0.15, d * 0.5 + 0.1), Vector3(w + 0.3, 0.06, 0.12), roof * 0.8)
	var dw := (w - 0.5) / float(doors) - 0.2 if doors > 1 else w - 0.5
	var dh := minf(h - 0.3, 2.0)
	var door_col := Color(0.82, 0.82, 0.78) if not ribbed else Color(0.55, 0.45, 0.4)
	for k in doors:
		var dx := (float(k) - float(doors - 1) * 0.5) * (dw + 0.3)
		_box(st, Vector3(dx, dh * 0.5, d * 0.5 + 0.03), Vector3(dw, dh, 0.06), door_col)
		for j in 4:
			_box(st, Vector3(dx, dh * (float(j) + 1.0) / 5.0, d * 0.5 + 0.065), Vector3(dw, 0.025, 0.02), door_col * 0.7)
		_box(st, Vector3(dx, dh * 0.15, d * 0.5 + 0.075), Vector3(0.3, 0.04, 0.03), Color(0.15, 0.15, 0.16))
	if not ribbed:
		_box(st, Vector3(0, 0.05, d * 0.5 + 0.02), Vector3(w + 0.1, 0.1, 0.08), Color(0.5, 0.5, 0.48))


static func _cloth(st: SurfaceTool, x: float, z: float, w: float, h: float, col: Color) -> void:
	_box(st, Vector3(x, 1.9 - h * 0.5 - 0.01, z), Vector3(w, h, 0.02), col)


static func _strut(st: SurfaceTool, a: Vector3, b: Vector3, t: float, col: Color) -> void:
	var d := (b - a).normalized()
	var ref := Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.UP
	var u := d.cross(ref).normalized() * t * 0.5
	var v := d.cross(u).normalized() * t * 0.5
	var c: Array[Vector3] = [a - u - v, a + u - v, a + u + v, a - u + v, b - u - v, b + u - v, b + u + v, b - u + v]
	var mid := (a + b) * 0.5
	for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		var fc: Vector3 = (c[f[0]] + c[f[1]] + c[f[2]] + c[f[3]]) * 0.25
		_tri(st, c[f[0]], c[f[1]], c[f[2]], col, fc - mid)
		_tri(st, c[f[0]], c[f[2]], c[f[3]], col, fc - mid)
