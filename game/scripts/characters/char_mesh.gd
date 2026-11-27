class_name CharMesh
extends RefCounted

enum { HIPS, SPINE, CHEST, NECK, HEAD, UARM_L, LARM_L, HAND_L, UARM_R, LARM_R, HAND_R, ULEG_L, LLEG_L, FOOT_L, ULEG_R, LLEG_R, FOOT_R, COUNT }

const NAMES := ["Hips", "Spine", "Chest", "Neck", "Head", "UpperArm.L", "LowerArm.L", "Hand.L", "UpperArm.R", "LowerArm.R", "Hand.R",
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]
const PARENT := [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15]
const CACHE_MAX := 160

static var _cache: Dictionary = {}
static var _mat: StandardMaterial3D

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.88
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


static func joints(l: CharLook) -> PackedVector3Array:
	var s := l.height / 1.75
	var sw := (0.17 + 0.025 * l.shoulders) * l.shoulders * s
	var hw := 0.088 * l.hips * s
	var p := PackedVector3Array()
	p.resize(COUNT)
	p[HIPS] = Vector3(0, 0.93, 0) * s
	p[SPINE] = Vector3(0, 1.03, 0) * s
	p[CHEST] = Vector3(0, 1.2, 0) * s
	p[NECK] = Vector3(0, 1.44, 0) * s
	p[HEAD] = Vector3(0, 1.52, 0) * s
	for side in [-1.0, 1.0]:
		var ua := UARM_L if side < 0.0 else UARM_R
		p[ua] = Vector3(side * sw, 1.4 * s, 0)
		p[ua + 1] = Vector3(side * (sw + 0.01 * s), 1.12 * s, 0)
		p[ua + 2] = Vector3(side * (sw + 0.015 * s), 0.87 * s, 0)
		var ul := ULEG_L if side < 0.0 else ULEG_R
		p[ul] = Vector3(side * hw, 0.93 * s, 0)
		p[ul + 1] = Vector3(side * hw, 0.5 * s, 0)
		p[ul + 2] = Vector3(side * hw, 0.08 * s, 0)
	return p


static func build_rig(l: CharLook) -> Skeleton3D:
	var sk := Skeleton3D.new()
	var jp := joints(l)
	for i in COUNT:
		sk.add_bone(NAMES[i])
	for i in COUNT:
		var par: int = PARENT[i]
		if par >= 0:
			sk.set_bone_parent(i, par)
		var local := jp[i] - (jp[par] if par >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis(), local))
	sk.reset_bone_poses()
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh(l)
	mi.material_override = material()
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	return sk


static func mesh(l: CharLook) -> ArrayMesh:
	var k := l.key()
	if _cache.has(k):
		return _cache[k]
	var cm := CharMesh.new()
	var m := cm._build(l)
	if _cache.size() >= CACHE_MAX:
		_cache.erase(_cache.keys()[0])
	_cache[k] = m
	return m


func _build(l: CharLook) -> ArrayMesh:
	var s := l.height / 1.75
	var jp := joints(l)
	var hs := l.head_size * 1.12
	var bel := l.belly
	var sh := l.shoulders
	var lt := l.limbs
	var arm_col := l.skin if l.short_sleeves else l.jacket
	_tube(HIPS, 0.0, [[0.85, 0.15 * l.hips, 0.1 + bel * 0.02, 0.0], [1.04, 0.15 * l.hips + bel * 0.02, 0.1 + bel * 0.05, 0.0]], 8, l.trousers, s)
	_tube(SPINE, 0.0, [[1.03, 0.148 * (sh + l.hips) * 0.5 + bel * 0.03, 0.1 + bel * 0.05, -bel * 0.02],
		[1.21, 0.16 * sh + bel * 0.03, 0.105 + bel * 0.07, -bel * 0.03]], 8, l.jacket, s)
	_tube(CHEST, 0.0, [[1.2, 0.165 * sh + bel * 0.03, 0.105 + bel * 0.06, -bel * 0.02], [1.38, 0.2 * sh, 0.11, 0.0],
		[1.44, 0.17 * sh, 0.095, 0.005]], 8, l.jacket, s)
	if l.backpack:
		_box(CHEST, Vector3(0, 1.26, 0.16 + bel * 0.05) * s, Vector3(0.27, 0.32, 0.12) * s, l.pack_color)
	_tube(NECK, 0.0, [[1.42, 0.045, 0.05, 0.0], [1.54, 0.043, 0.047, 0.0]], 6, l.skin, s)
	var hb := 1.51
	_tube(HEAD, 0.0, [[hb, 0.07 * hs, 0.08 * hs, 0.0], [hb + 0.09 * hs, 0.097 * hs, 0.108 * hs, 0.0],
		[hb + 0.2 * hs, 0.085 * hs, 0.095 * hs, 0.005], [hb + 0.235 * hs, 0.05 * hs, 0.06 * hs, 0.01]], 8, l.skin, s)
	_box(HEAD, Vector3(0, hb + 0.085 * hs, -0.112 * hs) * s, Vector3(0.035, 0.05, 0.045) * s, l.skin.darkened(0.12))
	_box(HEAD, Vector3(0, hb + 0.06 * hs, -0.085 * hs) * s, Vector3(0.07, 0.04, 0.03) * s, l.skin.darkened(0.06))
	var top := hb + 0.235 * hs
	match l.hair_style:
		CharLook.Hair.SHORT, CharLook.Hair.LONG, CharLook.Hair.BUN:
			_tube(HEAD, 0.0, [[hb + 0.11 * hs, 0.103 * hs, 0.108 * hs, 0.025 * hs], [hb + 0.2 * hs, 0.094 * hs, 0.1 * hs, 0.018 * hs],
				[top + 0.018, 0.056 * hs, 0.066 * hs, 0.02 * hs]], 8, l.hair, s)
			if l.hair_style == CharLook.Hair.LONG:
				_box(HEAD, Vector3(0, hb + 0.04 * hs, 0.085 * hs) * s, Vector3(0.18 * hs, 0.26 * hs, 0.07 * hs) * s, l.hair)
			elif l.hair_style == CharLook.Hair.BUN:
				_tube(HEAD, 0.0, [[top - 0.03, 0.045 * hs, 0.045 * hs, 0.085 * hs], [top + 0.04, 0.04 * hs, 0.04 * hs, 0.09 * hs]], 6, l.hair, s)
		CharLook.Hair.CAP:
			_tube(HEAD, 0.0, [[hb + 0.15 * hs, 0.104 * hs, 0.112 * hs, 0.01 * hs], [top + 0.02, 0.085 * hs, 0.095 * hs, 0.01 * hs]], 8, l.hat, s)
			_box(HEAD, Vector3(0, hb + 0.155 * hs, -0.15 * hs) * s, Vector3(0.17 * hs, 0.022, 0.11 * hs) * s, l.hat.darkened(0.2))
		CharLook.Hair.HAT:
			_tube(HEAD, 0.0, [[hb + 0.16 * hs, 0.19 * hs, 0.2 * hs, 0.0], [hb + 0.18 * hs, 0.19 * hs, 0.2 * hs, 0.0]], 10, l.hat.darkened(0.15), s)
			_tube(HEAD, 0.0, [[hb + 0.17 * hs, 0.1 * hs, 0.11 * hs, 0.0], [top + 0.06, 0.09 * hs, 0.1 * hs, 0.0]], 8, l.hat, s)
	for side in [-1.0, 1.0]:
		var ua := UARM_L if side < 0.0 else UARM_R
		var x: float = jp[ua].x / s
		_tube(ua, x, [[1.12, 0.048 * lt, 0.05 * lt, 0.0], [1.42, 0.06 * lt * sh, 0.062 * lt, 0.0]], 6, l.jacket, s)
		var x2: float = jp[ua + 1].x / s
		_tube(ua + 1, x2, [[0.87, 0.038 * lt, 0.04 * lt, 0.0], [1.13, 0.048 * lt, 0.05 * lt, 0.0]], 6, arm_col, s)
		var x3: float = jp[ua + 2].x / s
		_box(ua + 2, Vector3(x3, 0.82, -0.005) * s, Vector3(0.055, 0.1, 0.075) * s, l.skin)
		var ul := ULEG_L if side < 0.0 else ULEG_R
		var lx: float = jp[ul].x / s
		_tube(ul, lx, [[0.5, 0.058 * lt, 0.062 * lt, 0.0], [0.95, 0.078 * lt * l.hips, 0.08 * lt, 0.0]], 6, l.trousers, s)
		_tube(ul + 1, lx, [[0.09, 0.045 * lt, 0.048 * lt, 0.0], [0.51, 0.058 * lt, 0.062 * lt, 0.0]], 6, l.trousers, s)
		_box(ul + 2, Vector3(lx, 0.045, -0.045) * s, Vector3(0.095, 0.09, 0.26) * s, l.shoes)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_BONES] = _b
	arr[Mesh.ARRAY_WEIGHTS] = _w
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _vert(p: Vector3, n: Vector3, c: Color, bone: int) -> void:
	_v.append(p)
	_n.append(n)
	_c.append(c)
	_b.append_array(PackedInt32Array([bone, 0, 0, 0]))
	_w.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, bone: int, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	if n.dot(outward) < 0.0:
		n = -n
		_vert(a, n, ca, bone)
		_vert(c, n, cc, bone)
		_vert(b, n, cb, bone)
		return
	_vert(a, n, ca, bone)
	_vert(b, n, cb, bone)
	_vert(c, n, cc, bone)


func _tube(bone: int, cx: float, rings: Array, sides: int, col: Color, s: float) -> void:
	var pts: Array = []
	var cols: Array = []
	var centers: Array = []
	var nr := rings.size()
	for ri in nr:
		var r: Array = rings[ri]
		var ring := PackedVector3Array()
		var y := float(r[0]) * s
		var cz := float(r[3]) * s
		for i in sides:
			var a := TAU * (float(i) + 0.5) / float(sides)
			ring.append(Vector3(cx * s + cos(a) * float(r[1]) * s, y, cz + sin(a) * float(r[2]) * s))
		pts.append(ring)
		centers.append(Vector3(cx * s, y, cz))
		cols.append(col.darkened(0.14 * (1.0 - float(ri) / maxf(float(nr - 1), 1.0))))
	for ri in nr - 1:
		var r0: PackedVector3Array = pts[ri]
		var r1: PackedVector3Array = pts[ri + 1]
		var mid: Vector3 = (centers[ri] + centers[ri + 1]) * 0.5
		for i in sides:
			var j := (i + 1) % sides
			var q := (r0[i] + r0[j] + r1[i] + r1[j]) * 0.25
			var out := q - mid
			out.y = 0.0
			_tri(r0[i], r1[i], r1[j], cols[ri], cols[ri + 1], cols[ri + 1], bone, out)
			_tri(r0[i], r1[j], r0[j], cols[ri], cols[ri + 1], cols[ri], bone, out)
	var bot: PackedVector3Array = pts[0]
	var tp: PackedVector3Array = pts[nr - 1]
	for i in sides:
		var j := (i + 1) % sides
		_tri(centers[0], bot[i], bot[j], cols[0], cols[0], cols[0], bone, Vector3.DOWN)
		_tri(centers[nr - 1], tp[i], tp[j], cols[nr - 1], cols[nr - 1], cols[nr - 1], bone, Vector3.UP)


func _box(bone: int, c: Vector3, size: Vector3, col: Color) -> void:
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
		var du: Vector3 = f[1] * h
		var dv: Vector3 = f[2] * h
		var o := c + n * h
		var fc := col.darkened(0.1) if n.y < 0.0 else col
		_tri(o - du - dv, o + du - dv, o + du + dv, fc, fc, fc, bone, n)
		_tri(o - du - dv, o + du + dv, o - du + dv, fc, fc, fc, bone, n)
