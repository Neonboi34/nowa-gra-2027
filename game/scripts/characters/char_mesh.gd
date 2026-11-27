class_name CharMesh
extends RefCounted

enum { HIPS, SPINE, CHEST, NECK, HEAD, CLAV_L, UARM_L, LARM_L, HAND_L, CLAV_R, UARM_R, LARM_R, HAND_R,
	ULEG_L, LLEG_L, FOOT_L, ULEG_R, LLEG_R, FOOT_R, COUNT }

const NAMES := ["Hips", "Spine", "Chest", "Neck", "Head", "Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
	"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R", "UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]
const PARENT := [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]
const CACHE_MAX := 160

static var _cache: Dictionary = {}
static var _mat: StandardMaterial3D

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _hs := 1.0


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.88
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


static func shoulder_x(l: CharLook) -> float:
	return 0.18 * l.shoulders


static func hip_x(l: CharLook) -> float:
	return 0.085 * l.hips


static func joints(l: CharLook) -> PackedVector3Array:
	var s := l.height / 1.75
	var sw := shoulder_x(l)
	var hw := hip_x(l)
	var p := PackedVector3Array()
	p.resize(COUNT)
	p[HIPS] = Vector3(0, 0.94, 0) * s
	p[SPINE] = Vector3(0, 1.05, 0) * s
	p[CHEST] = Vector3(0, 1.22, 0) * s
	p[NECK] = Vector3(0, 1.47, 0.005) * s
	p[HEAD] = Vector3(0, 1.54, 0.005) * s
	for side in [-1.0, 1.0]:
		var cl := CLAV_L if side < 0.0 else CLAV_R
		p[cl] = Vector3(side * 0.02, 1.43, -0.015) * s
		p[cl + 1] = Vector3(side * sw, 1.415, 0) * s
		p[cl + 2] = Vector3(side * (sw + 0.01), 1.115, 0.01) * s
		p[cl + 3] = Vector3(side * (sw + 0.015), 0.86, 0.0) * s
		var ul := ULEG_L if side < 0.0 else ULEG_R
		p[ul] = Vector3(side * hw, 0.93, 0) * s
		p[ul + 1] = Vector3(side * hw, 0.5, 0.005) * s
		p[ul + 2] = Vector3(side * hw, 0.075, 0) * s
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
	var hs := l.head_size
	var b := l.belly
	var sh := l.shoulders
	var hp := l.hips
	var lt := l.limbs
	var f := 1.0 if l.fem else 0.0
	var top_col := l.jacket
	var arm_col := l.skin if l.short_sleeves else l.jacket
	var pelvis_col := l.jacket if l.lower == CharLook.Lower.COAT else l.trousers
	_tube(HIPS, 0.0, [[0.84, 0.125 * hp, 0.09, 0.01], [0.92, 0.158 * hp, 0.1 + f * 0.005, 0.005],
		[1.0, 0.148 * hp + b * 0.02, 0.098 + b * 0.03, -b * 0.01], [1.07, 0.135 + b * 0.03, 0.094 + b * 0.04, -b * 0.015]], 8, pelvis_col, s)
	if l.lower == CharLook.Lower.SKIRT:
		_tube(HIPS, 0.0, [[0.6, 0.2 * hp, 0.17, 0.0], [0.8, 0.175 * hp, 0.13, 0.0], [0.95, 0.158 * hp, 0.105, 0.0]], 10, l.trousers, s)
	elif l.lower == CharLook.Lower.COAT:
		_tube(HIPS, 0.0, [[0.7, 0.185 * hp + b * 0.02, 0.15 + b * 0.02, 0.0], [0.86, 0.17 * hp + b * 0.02, 0.12 + b * 0.03, -b * 0.01],
			[0.98, 0.16 * hp + b * 0.02, 0.105 + b * 0.03, -b * 0.01]], 10, top_col, s)
	_tube(SPINE, 0.0, [[1.05, 0.137 + b * 0.03 - f * 0.012, 0.094 + b * 0.04, -b * 0.02], [1.14, 0.133 + b * 0.05 - f * 0.015, 0.098 + b * 0.075, -b * 0.045],
		[1.235, 0.143 * sh + b * 0.035, 0.104 + b * 0.055, -b * 0.025]], 8, top_col, s)
	_tube(CHEST, 0.0, [[1.22, 0.146 * sh + b * 0.025, 0.104 + b * 0.045, -0.005 - b * 0.02], [1.31, 0.158 * sh, 0.114 + f * 0.012, -0.012 - f * 0.012],
		[1.4, 0.152 * sh, 0.104, 0.0], [1.47, 0.085, 0.065, 0.012]], 8, top_col, s)
	if l.backpack:
		_box(CHEST, Vector3(0, 1.28, 0.15 + b * 0.05) * s, Vector3(0.27, 0.34, 0.12) * s, l.pack_color)
	for side in [-1.0, 1.0]:
		var cl := CLAV_L if side < 0.0 else CLAV_R
		_box(cl, Vector3(side * 0.115 * sh, 1.435, 0.0) * s, Vector3(0.13 * sh, 0.06, 0.11) * s, top_col)
	_tube(NECK, 0.0, [[1.43, 0.052 - f * 0.006, 0.055 - f * 0.005, 0.015], [1.56, 0.047 - f * 0.005, 0.05, 0.01]], 6, l.skin, s)
	_hs = hs
	_tube(HEAD, 0.0, [[_hy(1.52), 0.05 * hs, 0.06 * hs, -0.02], [_hy(1.57), 0.071 * hs, 0.09 * hs, -0.005],
		[_hy(1.64), 0.078 * hs, 0.1 * hs, 0.0], [_hy(1.705), 0.075 * hs, 0.097 * hs, 0.005], [_hy(1.75), 0.048 * hs, 0.062 * hs, 0.01]], 8, l.skin, s)
	_box(HEAD, Vector3(0, _hy(1.615), -0.1 * hs) * s, Vector3(0.024, 0.042, 0.03) * s, l.skin.darkened(0.1))
	for side in [-1.0, 1.0]:
		_box(HEAD, Vector3(side * 0.078 * hs, _hy(1.63), 0.008) * s, Vector3(0.016, 0.05, 0.03) * s, l.skin.darkened(0.06))
	var top: float = _hy(1.75)
	match l.hair_style:
		CharLook.Hair.SHORT, CharLook.Hair.LONG, CharLook.Hair.BUN:
			_tube(HEAD, 0.0, [[_hy(1.635), 0.083 * hs, 0.1 * hs, 0.016], [_hy(1.71), 0.081 * hs, 0.101 * hs, 0.014],
				[top + 0.018, 0.055 * hs, 0.07 * hs, 0.016]], 8, l.hair, s)
			if l.hair_style == CharLook.Hair.LONG:
				var ln := 1.44 if l.fem else 1.52
				_box(HEAD, Vector3(0, (ln + _hy(1.68)) * 0.5, 0.075 * hs) * s, Vector3(0.15 * hs, _hy(1.68) - ln, 0.06 * hs) * s, l.hair)
			elif l.hair_style == CharLook.Hair.BUN:
				_tube(HEAD, 0.0, [[top - 0.035, 0.04 * hs, 0.04 * hs, 0.085 * hs], [top + 0.025, 0.036 * hs, 0.036 * hs, 0.09 * hs]], 6, l.hair, s)
		CharLook.Hair.CAP:
			_tube(HEAD, 0.0, [[_hy(1.665), 0.085 * hs, 0.104 * hs, 0.008], [top + 0.02, 0.058 * hs, 0.074 * hs, 0.01]], 8, l.hat, s)
			_box(HEAD, Vector3(0, _hy(1.668), -0.128 * hs) * s, Vector3(0.15 * hs, 0.016, 0.09 * hs) * s, l.hat.darkened(0.2))
		CharLook.Hair.HAT:
			_tube(HEAD, 0.0, [[_hy(1.69), 0.16 * hs, 0.17 * hs, 0.0], [_hy(1.705), 0.16 * hs, 0.17 * hs, 0.0]], 10, l.hat.darkened(0.15), s)
			_tube(HEAD, 0.0, [[_hy(1.7), 0.085 * hs, 0.1 * hs, 0.0], [top + 0.06, 0.078 * hs, 0.09 * hs, 0.0]], 8, l.hat, s)
	var jp := joints(l)
	for side in [-1.0, 1.0]:
		var cl := CLAV_L if side < 0.0 else CLAV_R
		var ua := cl + 1
		var x: float = jp[ua].x / s
		_tube(ua, x, [[1.12, 0.039 * lt, 0.042 * lt, 0.0], [1.27, 0.045 * lt * (1.0 - f * 0.1), 0.049 * lt, 0.0],
			[1.39, 0.054 * lt * sh, 0.057 * lt, 0.0], [1.45, 0.042 * lt, 0.048 * lt, 0.0]], 6, top_col, s)
		var x2: float = jp[ua + 1].x / s
		_tube(ua + 1, x2, [[0.865, 0.027 * lt, 0.033 * lt, 0.0], [1.0, 0.035 * lt, 0.041 * lt, 0.0], [1.125, 0.037 * lt, 0.041 * lt, 0.0]], 6, arm_col, s)
		var x3: float = jp[ua + 2].x / s
		_box(ua + 2, Vector3(x3, 0.79, -0.005) * s, Vector3(0.032, 0.15, 0.07) * s, l.skin)
		_box(ua + 2, Vector3(x3 - side * 0.012, 0.825, -0.04) * s, Vector3(0.022, 0.06, 0.025) * s, l.skin.darkened(0.05))
		if l.bag and side < 0.0:
			_box(ua + 2, Vector3(x3, 0.735, 0.0) * s, Vector3(0.006, 0.07, 0.12) * s, l.bag_color.darkened(0.3))
			_box(ua + 2, Vector3(x3, 0.58, 0.0) * s, Vector3(0.08, 0.24, 0.28) * s, l.bag_color)
		var ul := ULEG_L if side < 0.0 else ULEG_R
		var lx: float = jp[ul].x / s
		_tube(ul, lx, [[0.5, 0.048 * lt, 0.05 * lt, 0.0], [0.7, 0.064 * lt * (1.0 + f * 0.08), 0.068 * lt, 0.0],
			[0.88, 0.074 * lt * hp, 0.078 * lt, 0.0], [0.97, 0.068 * lt, 0.074 * lt, 0.0]], 6, l.trousers, s)
		_tube(ul + 1, lx, [[0.085, 0.032 * lt, 0.035 * lt, 0.0], [0.27, 0.043 * lt, 0.048 * lt, 0.008], [0.4, 0.046 * lt, 0.05 * lt, 0.006],
			[0.52, 0.048 * lt, 0.05 * lt, 0.0]], 6, l.skin if l.lower == CharLook.Lower.SKIRT else l.trousers, s)
		_box(ul + 2, Vector3(lx, 0.033, -0.05) * s, Vector3(0.085, 0.066, 0.25) * s, l.shoes)
		_box(ul + 2, Vector3(lx, 0.07, 0.0) * s, Vector3(0.07, 0.05, 0.09) * s, l.shoes.lightened(0.05))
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


func _hy(y: float) -> float:
	return 1.52 + (y - 1.52) * _hs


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
		cols.append(col.darkened(0.12 * (1.0 - float(ri) / maxf(float(nr - 1), 1.0))))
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
	for fc in faces:
		var n: Vector3 = fc[0]
		var du: Vector3 = fc[1] * h
		var dv: Vector3 = fc[2] * h
		var o := c + n * h
		var col2 := col.darkened(0.1) if n.y < 0.0 else col
		_tri(o - du - dv, o + du - dv, o + du + dv, col2, col2, col2, bone, n)
		_tri(o - du - dv, o + du + dv, o - du + dv, col2, col2, col2, bone, n)
