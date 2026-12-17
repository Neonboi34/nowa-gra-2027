class_name GreenMeshes
extends RefCounted

enum { SHORT, TALL, FLOWER, FERN, SHRUB, WEED, SEDGE, BRAMBLE, SAPLING, MOSS, THISTLE, MEADOW_DEBRIS, COUNT }

const VARIANTS := [6, 3, 3, 2, 4, 4, 2, 2, 3, 2, 1, 2]
const NAMES := ["short", "tall", "flower", "fern", "shrub", "weed", "sedge", "bramble", "sapling", "moss", "thistle", "meadow_debris"]

const P_BIRCH := 8
const P_BROWN := 9
const P_BERRY := 10
const P_THISTLE := 11
const P_CLOVER := 12
const P_DANDELION := 13
const P_DAISY := 14
const P_JUNIPER := 15

static var _meshes: Dictionary = {}
static var _vmeshes: Dictionary = {}
static var _mat: ShaderMaterial
static var _cv := 0.0
static var _cp := -1.0


static func prewarm() -> void:
	for t in COUNT:
		mesh(t)
		for v in VARIANTS[t]:
			variant_mesh(t, v)
	material()


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/greenery.gdshader")
	return _mat


static func variant_mesh(kind: int, v: int) -> Mesh:
	var key := kind * 16 + v
	if _vmeshes.has(key):
		return _vmeshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	_cv = float(v)
	_cp = -1.0
	rng.seed = 7001 + kind * 101 + v * 13
	_variant(st, kind, v, rng)
	_cv = 0.0
	_cp = -1.0
	var m := st.commit()
	_vmeshes[key] = m
	return m


static func mesh(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	for v in VARIANTS[kind]:
		_cv = float(v)
		_cp = -1.0
		rng.seed = 7001 + kind * 101 + v * 13
		_variant(st, kind, v, rng)
	_cv = 0.0
	_cp = -1.0
	var m := st.commit()
	_meshes[kind] = m
	return m


static func _variant(st: SurfaceTool, kind: int, v: int, rng: RandomNumberGenerator) -> void:
	match kind:
		SHORT:
			if v == 0:
				_rosette(st, rng, 9, 0.8, 1.0, 0.22, 0.3, 0.24, 0.3, 1.0)
				_rosette(st, rng, 7, 0.45, 0.6, 0.35, 0.45, 0.17, 0.5, 0.6)
			elif v == 1:
				_rosette(st, rng, 12, 0.7, 0.95, 0.18, 0.28, 0.16, 0.4, 1.0)
				_rosette(st, rng, 6, 0.4, 0.55, 0.38, 0.5, 0.14, 0.5, 0.6)
			elif v == 2:
				_rosette(st, rng, 8, 0.7, 0.9, 0.2, 0.28, 0.22, 0.3, 1.0)
				_rosette(st, rng, 4, 0.4, 0.5, 0.3, 0.4, 0.16, 0.5, 0.6)
				for i in 4:
					var a := TAU * float(i) / 4.0 + rng.randf()
					var r := 0.2 + 0.4 * rng.randf()
					var h := 0.33 + 0.1 * rng.randf()
					_cp = -1.0
					_head(st, Vector3(cos(a) * r, h, sin(a) * r), 0.1 + 0.03 * rng.randf(), a, 2.0)
			elif v == 3:
				for i in 11:
					var a := TAU * float(i) / 11.0 + rng.randf() * 0.5
					_lblade(st, Vector3(cos(a) * 0.04, 0, sin(a) * 0.04), a, 0.12 + 0.14 * rng.randf(), 0.3 + 0.3 * rng.randf(), 0.045, 0.5, 1.0, 1.0)
			elif v == 4:
				_rosette(st, rng, 7, 0.38, 0.5, 0.08, 0.14, 0.13, 0.3, 0.5)
				for i in 2:
					var a := rng.randf() * TAU
					var base := Vector3(cos(a) * 0.1, 0, sin(a) * 0.1)
					var h := 0.4 + 0.15 * rng.randf()
					_blade(st, base, a, h, 0.014, 0.05, 0.0, false)
					_cp = float(P_BROWN)
					_head(st, base + Vector3(0, h, 0), 0.05, a, 2.0)
					_cp = -1.0
			else:
				for i in 9:
					var a := TAU * float(i) / 9.0 + rng.randf() * 0.6
					var r := 0.1 + 0.42 * sqrt(rng.randf())
					_leaf(st, Vector3(cos(a) * r, 0.05, sin(a) * r), a, 0.15 + 0.06 * rng.randf(), 0.15)
		TALL:
			if v == 0:
				for i in 13:
					var a := TAU * float(i) / 13.0 + rng.randf() * 0.4
					_lblade(st, Vector3(cos(a) * 0.05, 0, sin(a) * 0.05), a, 0.8 + 0.35 * rng.randf(), 0.7 + 0.35 * rng.randf(), 0.1, 0.55, 1.0, 1.0)
			elif v == 1:
				for i in 9:
					var a := TAU * float(i) / 9.0 + rng.randf() * 0.4
					_lblade(st, Vector3(cos(a) * 0.05, 0, sin(a) * 0.05), a, 0.7 + 0.3 * rng.randf(), 0.8 + 0.3 * rng.randf(), 0.22, 0.4, 1.0, 1.0)
				for i in 7:
					var a := TAU * float(i) / 7.0 + rng.randf()
					_lblade(st, Vector3(cos(a) * 0.03, 0, sin(a) * 0.03), a, 0.2 + 0.2 * rng.randf(), 0.5 + 0.35 * rng.randf(), 0.06, 0.45, 1.0, 1.0)
			else:
				for i in 10:
					var a := TAU * float(i) / 10.0 + rng.randf() * 0.4
					_lblade(st, Vector3(cos(a) * 0.04, 0, sin(a) * 0.04), a, 0.3 + 0.2 * rng.randf(), 1.1 + 0.4 * rng.randf(), 0.09, 0.3, 1.0, 1.0)
				for i in 3:
					var a := rng.randf() * TAU
					_cp = float(P_BROWN)
					_blade(st, Vector3(cos(a) * 0.1, 0, sin(a) * 0.1), a, 1.5 + 0.2 * rng.randf(), 0.05, 0.12, 2.0, false)
					_cp = -1.0
		FLOWER:
			_rosette(st, rng, 8, 0.6, 0.8, 0.2, 0.3, 0.2, 0.3, 0.0)
			var stems: int = [5, 6, 7][v]
			for i in stems:
				var a := TAU * float(i) / float(stems) + rng.randf() * 0.5
				var r := 0.15 + 0.45 * sqrt(rng.randf())
				var base := Vector3(cos(a) * r, 0, sin(a) * r)
				var h := 0.45 + 0.3 * rng.randf() + 0.06 * float(v)
				_blade(st, base, a, h, 0.02, 0.1, 0.0, false)
				_head(st, base + Vector3(0, h * 0.97, 0), 0.12 + 0.05 * rng.randf(), a, 2.0)
		FERN:
			var counts := [9, 7]
			for i in counts[v]:
				var a := TAU * float(i) / float(counts[v]) + rng.randf() * 0.4
				var fl: float = [0.55, 0.7][v] + 0.2 * rng.randf()
				_frond(st, a, fl, 0.5 + 0.3 * rng.randf(), 0.15 + 0.03 * rng.randf())
		SHRUB:
			if v == 3:
				_cp = float(P_JUNIPER)
				_cone(st, 0.55, 1.0, rng)
				_cp = -1.0
			else:
				var lobes: Array = [
					[Vector3(0, 0, 0), Vector3(0.5, 0, 0.18), Vector3(-0.42, 0, 0.3), Vector3(0.1, 0, -0.5), Vector3(-0.3, 0, -0.32)],
					[Vector3(0, 0, 0), Vector3(0.4, 0, 0.1), Vector3(-0.35, 0, -0.2)],
					[Vector3(0, 0, 0), Vector3(0.55, 0, -0.2), Vector3(-0.5, 0, 0.1), Vector3(0.05, 0, 0.55)],
				][v]
				var radii := [0.62, 0.46, 0.5, 0.48, 0.4]
				for i in lobes.size():
					_dome(st, lobes[i], radii[i] * (1.0 if v != 1 else 1.25), (0.72 if v != 2 else 0.55) + 0.2 * rng.randf(), rng)
		WEED:
			if v == 0:
				_blade(st, Vector3.ZERO, 0.0, 1.0, 0.035, 0.05, 0.0, false)
				for i in 9:
					var a := float(i) * 2.399 + rng.randf() * 0.4
					_leaf(st, Vector3(0, 0.18 + 0.7 * float(i) / 9.0, 0), a, 0.4 - 0.15 * float(i) / 9.0, 0.22 + 0.2 * rng.randf())
				_leaf(st, Vector3(0, 1.05, 0), 0.4, 0.2, 1.2)
			elif v == 1:
				for i in 6:
					var a := float(i) * 1.05 + rng.randf() * 0.3
					_leaf(st, Vector3(0, 0.12 + 0.05 * rng.randf(), 0), a, 0.65 + 0.15 * rng.randf(), 0.5)
				_blade(st, Vector3.ZERO, 0.0, 1.1, 0.03, 0.05, 0.0, false)
				_cp = float(P_THISTLE)
				_head(st, Vector3(0, 1.08, 0), 0.12, 0.0, 2.0)
				_cp = -1.0
			elif v == 3:
				_blade(st, Vector3.ZERO, 0.0, 1.0, 0.03, 0.05, 0.0, false)
				for i in 6:
					var a := float(i) * 2.0
					var hy := 0.2 + 0.13 * float(i)
					_leaf(st, Vector3(0, hy, 0), a, 0.3 - 0.02 * float(i), 0.3)
					_leaf(st, Vector3(0, hy, 0), a + PI, 0.3 - 0.02 * float(i), 0.3)
			else:
				_blade(st, Vector3.ZERO, 0.0, 0.95, 0.03, 0.05, 0.0, false)
				for i in 7:
					var a := float(i) * 2.399 + rng.randf() * 0.4
					_lblade(st, Vector3(0, 0.1 + 0.6 * float(i) / 7.0, 0), a, 0.4, 0.1, 0.12, 0.6, 1.0, 1.0)
				_cp = float(P_THISTLE)
				_head(st, Vector3(0, 0.97, 0), 0.1, 0.0, 2.0)
				_cp = -1.0
		SEDGE:
			var n: int = [14, 12][v]
			for i in n:
				var a := TAU * float(i) / float(n) + rng.randf() * 0.4
				_lblade(st, Vector3(cos(a) * 0.06, 0, sin(a) * 0.06), a, 0.8 + 0.4 * rng.randf(), 0.8 + 0.5 * rng.randf() + 0.2 * float(v), 0.1 + 0.03 * float(v), 0.6, 1.0, 1.0)
		BRAMBLE:
			var canes: int = [5, 6][v]
			for i in canes:
				var a := TAU * float(i) / float(canes) + rng.randf() * 0.5
				var dir := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-dir.z, 0, dir.x)
				var prev := Vector3(0, 0.05, 0)
				var cl := 0.8 + 0.4 * rng.randf()
				for s in 4:
					var t := float(s + 1) / 4.0
					var p := dir * (cl * t) + Vector3(0, 0.55 * sin(t * 2.4) + 0.05, 0)
					var hv := 0.3 + 0.25 * t
					_cp = float(P_BROWN)
					_v(st, prev, hv, 2.0, 0.0)
					_v(st, prev + side * 0.02, hv, 2.0, 0.0)
					_v(st, p, hv, 2.0, 0.0)
					_cp = -1.0
					_leaf_small(st, p, a + rng.randf_range(-1.2, 1.2), 0.3, hv)
					_leaf_small(st, (p + prev) * 0.5, a + rng.randf_range(-2.5, 2.5), 0.26, hv)
					prev = p
				if v != 1:
					_cp = float(P_BERRY)
					_head(st, prev + Vector3(0, 0.03, 0), 0.07, a, 2.0)
					_cp = -1.0
		SAPLING:
			var trunk_pal := float(P_BIRCH) if v != 2 else float(P_BROWN)
			var h: float = [1.6, 2.1, 1.7][v] + 0.3 * rng.randf()
			_cp = trunk_pal
			_blade(st, Vector3.ZERO, 0.0, h, 0.04, 0.04, 2.0, false)
			_cp = -1.0
			if v == 2:
				for i in 10:
					var a := TAU * float(i) / 10.0
					_lblade(st, Vector3(0, h * 0.78, 0), a, 0.9, 0.3, 0.1, 1.4, 1.0, 1.0)
			else:
				for i in 3:
					var a := TAU * float(i) / 3.0 + rng.randf()
					var off := Vector3(cos(a), 0, sin(a)) * 0.22
					_dome(st, off + Vector3(0, h * 0.62 + 0.15 * float(i), 0), 0.4 + 0.1 * rng.randf(), 0.8, rng)
		THISTLE:
			_rosette(st, rng, 7, 0.25, 0.48, 0.24, 0.42, 0.13, 0.27, 1.0)
			for i in 3:
				var a := i * TAU / 3.0
				var base := Vector3(cos(a) * 0.13, 0.0, sin(a) * 0.13)
				var h := 0.61 + i * 0.18
				_blade(st, base, a, h, 0.026, 0.0, 0.9, false)
				_leaf(st, base + Vector3.UP * h * 0.47, a, 0.25, 0.09)
				_cp = float(P_THISTLE)
				_head(st, base + Vector3.UP * h, 0.092, a, 2.0)
				_cp = -1.0
		MEADOW_DEBRIS:
			_dome(st, Vector3.ZERO, 0.33 if v == 0 else 0.22, 0.55 if v == 0 else 0.64, rng)
		MOSS:
			var lobes: int = [3, 5][v]
			for i in lobes:
				var a := rng.randf() * TAU
				var r := 0.5 * sqrt(rng.randf())
				_dome(st, Vector3(cos(a) * r, -0.02, sin(a) * r), 0.4 + 0.15 * rng.randf(), 0.22, rng)


static func _rosette(st: SurfaceTool, rng: RandomNumberGenerator, n: int, len_min: float, len_max: float, h_min: float, h_max: float, width: float, droop: float, vscale: float) -> void:
	var ph := rng.randf() * TAU
	for i in n:
		var a := ph + TAU * float(i) / float(n) + rng.randf() * 0.3
		var l := lerpf(len_min, len_max, rng.randf())
		var h := lerpf(h_min, h_max, rng.randf())
		_lblade(st, Vector3(cos(a) * 0.04, 0, sin(a) * 0.04), a, l, h, width, droop, vscale, 1.0)


static func _lblade(st: SurfaceTool, base: Vector3, yaw: float, length: float, height: float, width: float, droop: float, vscale: float, tint: float) -> void:
	var dir := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x)
	var p1 := base + dir * length * 0.5 + Vector3(0, height, 0)
	var p2 := base + dir * length + Vector3(0, height * (1.0 - droop), 0)
	var w0 := side * width * 0.5
	var w1 := side * width
	_v(st, base - w0, 0.05 * vscale, tint, 0.0)
	_v(st, base + w0, 0.05 * vscale, tint, 0.0)
	_v(st, p1 - w1, 0.5 * vscale, tint, 0.0)
	_v(st, base + w0, 0.05 * vscale, tint, 0.0)
	_v(st, p1 + w1, 0.5 * vscale, tint, 0.0)
	_v(st, p1 - w1, 0.5 * vscale, tint, 0.0)
	_v(st, p1 - w1, 0.5 * vscale, tint, 0.0)
	_v(st, p1 + w1, 0.5 * vscale, tint, 0.0)
	_v(st, p2, vscale, tint, 0.0)


static func _v(st: SurfaceTool, p: Vector3, h: float, tint: float, nk: float, n: Vector3 = Vector3.UP) -> void:
	st.set_color(Color(1, 1, 1, nk))
	st.set_uv(Vector2(h, tint))
	st.set_uv2(Vector2(_cv, _cp))
	st.set_normal(n)
	st.add_vertex(p)


static func _blade(st: SurfaceTool, base: Vector3, yaw: float, height: float, width: float, bend: float, tint: float, three_seg: bool) -> void:
	var dir := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x) * width
	var pts: Array[Vector3] = []
	var ws: Array[float] = []
	var segs := 3 if three_seg else 2
	for i in segs + 1:
		var t := float(i) / float(segs)
		pts.append(base + dir * (bend * height * t * t * 0.55) + Vector3(0, height * (1.0 - 0.18 * bend * t * t) * t, 0))
		ws.append(1.0 - t)
	for i in segs - 1:
		var a0 := pts[i]
		var a1 := pts[i + 1]
		var w0 := ws[i]
		var w1 := ws[i + 1]
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		_v(st, a0 - side * w0, t0, tint, 0.0)
		_v(st, a0 + side * w0, t0, tint, 0.0)
		_v(st, a1 - side * w1, t1, tint, 0.0)
		_v(st, a0 + side * w0, t0, tint, 0.0)
		_v(st, a1 + side * w1, t1, tint, 0.0)
		_v(st, a1 - side * w1, t1, tint, 0.0)
	var l := segs - 1
	var tl := float(l) / float(segs)
	_v(st, pts[l] - side * ws[l], tl, tint, 0.0)
	_v(st, pts[l] + side * ws[l], tl, tint, 0.0)
	_v(st, pts[segs], 1.0, tint, 0.0)


static func _head(st: SurfaceTool, c: Vector3, r: float, yaw: float, tint: float) -> void:
	var tilt := Vector3(cos(yaw), 0.0, sin(yaw)) * 0.25
	var n := (Vector3.UP + tilt).normalized()
	var sides := 6
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		_v(st, c + Vector3(0, 0.015, 0), 1.0, tint, 0.0, n)
		_v(st, c + Vector3(cos(a1) * r, 0, sin(a1) * r) + tilt * r, 1.0, tint, 0.0, n)
		_v(st, c + Vector3(cos(a0) * r, 0, sin(a0) * r) + tilt * r, 1.0, tint, 0.0, n)


static func _frond(st: SurfaceTool, yaw: float, length: float, arch: float, width: float) -> void:
	var dir := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x)
	var pts: Array[Vector3] = []
	var ws: Array[float] = []
	var segs := 4
	for i in segs + 1:
		var t := float(i) / float(segs)
		pts.append(dir * (length * t * 0.95) + Vector3(0, length * arch * (t * (1.0 - 0.55 * t)) + 0.04, 0))
		ws.append(width * (0.4 + 1.3 * sin(t * 2.6)) * (1.0 - t * 0.5))
	for i in segs - 1:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := pts[i]
		var a1 := pts[i + 1]
		var s0 := side * ws[i]
		var s1 := side * ws[i + 1]
		_v(st, a0 - s0, t0, 1.0, 0.0)
		_v(st, a0 + s0, t0, 1.0, 0.0)
		_v(st, a1 - s1, t1, 1.0, 0.0)
		_v(st, a0 + s0, t0, 1.0, 0.0)
		_v(st, a1 + s1, t1, 1.0, 0.0)
		_v(st, a1 - s1, t1, 1.0, 0.0)
	var l := segs - 1
	_v(st, pts[l] - side * ws[l], float(l) / float(segs), 1.0, 0.0)
	_v(st, pts[l] + side * ws[l], float(l) / float(segs), 1.0, 0.0)
	_v(st, pts[segs], 1.0, 1.0, 0.0)


static func _leaf(st: SurfaceTool, base: Vector3, yaw: float, length: float, droop: float) -> void:
	var dir := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x)
	var mid := base + dir * length * 0.55 + Vector3(0, length * 0.18, 0)
	var tip := base + dir * length + Vector3(0, -length * droop * 0.5, 0)
	var hw := length * 0.38
	var hb := base.y / 1.1
	_v(st, base, hb, 1.0, 0.0)
	_v(st, mid - side * hw, hb + 0.05, 1.0, 0.0)
	_v(st, mid + side * hw, hb + 0.05, 1.0, 0.0)
	_v(st, mid - side * hw, hb + 0.05, 1.0, 0.0)
	_v(st, tip, hb + 0.02, 1.0, 0.0)
	_v(st, mid + side * hw, hb + 0.05, 1.0, 0.0)


static func _leaf_small(st: SurfaceTool, base: Vector3, yaw: float, length: float, hv: float) -> void:
	var dir := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x)
	_v(st, base - side * length * 0.3, hv, 1.0, 0.0)
	_v(st, base + side * length * 0.3, hv, 1.0, 0.0)
	_v(st, base + dir * length + Vector3(0, -0.03, 0), hv, 1.0, 0.0)


static func _cone(st: SurfaceTool, r: float, h: float, rng: RandomNumberGenerator) -> void:
	var seg := 8
	var rings := 3
	var grid: Array = []
	for j in rings + 1:
		var t := float(j) / float(rings)
		var ring: Array[Vector3] = []
		for i in seg:
			var a := TAU * float(i) / float(seg)
			var rr := r * (1.0 - t) * (0.85 + 0.3 * rng.randf()) + 0.02
			ring.append(Vector3(cos(a) * rr, h * t * t * 0.3 + h * t * 0.7, sin(a) * rr))
		grid.append(ring)
	for j in rings:
		var lo: Array = grid[j]
		var hi: Array = grid[j + 1]
		for i in seg:
			var i2 := (i + 1) % seg
			var p00: Vector3 = lo[i]
			var p01: Vector3 = lo[i2]
			var p10: Vector3 = hi[i]
			var p11: Vector3 = hi[i2]
			var n := Vector3(p00.x + p01.x, 0.4, p00.z + p01.z).normalized()
			var hv0 := 0.55 - p00.y / h * 0.45
			var hv1 := 0.55 - p10.y / h * 0.45
			_v(st, p00, hv0, 2.0, 0.8, n)
			_v(st, p01, hv0, 2.0, 0.8, n)
			_v(st, p10, hv1, 2.0, 0.8, n)
			if j < rings - 1:
				_v(st, p01, hv0, 2.0, 0.8, n)
				_v(st, p11, hv1, 2.0, 0.8, n)
				_v(st, p10, hv1, 2.0, 0.8, n)


static func _dome(st: SurfaceTool, c: Vector3, r: float, ry: float, rng: RandomNumberGenerator) -> void:
	var seg := 8
	var rings := 3
	var ph := rng.randf() * TAU
	var lump := PackedFloat32Array()
	for i in seg:
		lump.append(0.88 + 0.24 * rng.randf())
	var grid: Array = []
	for j in rings + 1:
		var lat := (PI * 0.5) * float(j) / float(rings)
		var ring: Array[Vector3] = []
		for i in seg:
			var a := TAU * float(i) / float(seg) + ph
			var rr := r * cos(lat) * lump[i]
			ring.append(c + Vector3(cos(a) * rr, 0.04 + ry * r * sin(lat) * lump[i], sin(a) * rr))
		grid.append(ring)
	for j in rings:
		var lo: Array = grid[j]
		var hi: Array = grid[j + 1]
		for i in seg:
			var i2 := (i + 1) % seg
			var p00: Vector3 = lo[i]
			var p01: Vector3 = lo[i2]
			var p10: Vector3 = hi[i]
			var p11: Vector3 = hi[i2]
			_blob_tri(st, c, p00, p01, p10, r)
			if j < rings - 1:
				_blob_tri(st, c, p01, p11, p10, r)


static func _blob_tri(st: SurfaceTool, c: Vector3, a: Vector3, b: Vector3, d: Vector3, r: float) -> void:
	for p: Vector3 in [a, b, d]:
		var n: Vector3 = (p - c - Vector3(0, 0.04, 0)).normalized()
		var hv := 0.08 + clampf(Vector2(p.x - c.x, p.z - c.z).length() / r, 0.0, 1.0) * 0.45
		_v(st, p, hv, 1.0, 0.8, n)
