class_name CharMesh
extends RefCounted

const SHOE_SOLE := Vector4(0.002, 0.049, 0.137, -0.055)
const SHOE_SIDES := 8

enum { HIPS, SPINE, CHEST, NECK, HEAD, CLAV_L, UARM_L, LARM_L, HAND_L, CLAV_R, UARM_R, LARM_R, HAND_R,
	ULEG_L, LLEG_L, FOOT_L, ULEG_R, LLEG_R, FOOT_R, COUNT }

const NAMES := ["Hips", "Spine", "Chest", "Neck", "Head", "Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L",
	"Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R", "UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]
const PARENT := [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]
const CACHE_MAX := 160
const CHAR_LAYER := 1 << 18
const BLEND := [
	[-1, 0.0, SPINE, 0.08], [HIPS, 0.07, CHEST, 0.07], [SPINE, 0.07, NECK, 0.04], [CHEST, 0.04, HEAD, 0.04], [-1, 0.0, -1, 0.0],
	[CHEST, 0.05, UARM_L, 0.05], [CLAV_L, 0.06, LARM_L, 0.07], [UARM_L, 0.07, HAND_L, 0.04], [LARM_L, 0.03, -1, 0.0],
	[CHEST, 0.05, UARM_R, 0.05], [CLAV_R, 0.06, LARM_R, 0.07], [UARM_R, 0.07, HAND_R, 0.04], [LARM_R, 0.03, -1, 0.0],
	[HIPS, 0.09, LLEG_L, 0.08], [ULEG_L, 0.08, FOOT_L, 0.04], [-1, 0.0, -1, 0.0],
	[HIPS, 0.09, LLEG_R, 0.08], [ULEG_R, 0.08, FOOT_R, 0.04], [-1, 0.0, -1, 0.0],
]
const END := [SPINE, CHEST, NECK, HEAD, -1, UARM_L, LARM_L, HAND_L, -1, UARM_R, LARM_R, HAND_R, -1, LLEG_L, FOOT_L, -1, LLEG_R, FOOT_R, -1]

static var _cache: Dictionary = {}
static var _mat: StandardMaterial3D
static var _outline_mat: ShaderMaterial
static var _entry_mat: ShaderMaterial
static var _hl_mat: ShaderMaterial
static var _ink_plain_mat: ShaderMaterial
static var _ink_chain_mat: ShaderMaterial
static var _ink_on := false
static var _ink_px := 2.0
static var _hl_px := 0.0

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _bone := PackedInt32Array()
var _flex := PackedByteArray()
var _flex_on := false
var _hs := 1.0


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.88
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.next_pass = _ink(false) if _ink_on else null
	return _mat


static func outline_material() -> ShaderMaterial:
	if _outline_mat == null:
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = preload("res://shaders/char_entry.gdshader")
		_outline_mat.next_pass = _tail()
	return _outline_mat


static func entry_material() -> ShaderMaterial:
	if _entry_mat == null:
		_entry_mat = ShaderMaterial.new()
		_entry_mat.shader = preload("res://shaders/char_entry.gdshader")
		_entry_mat.next_pass = _tail()
	return _entry_mat


static func _highlight() -> ShaderMaterial:
	if _hl_mat == null:
		_hl_mat = ShaderMaterial.new()
		_hl_mat.shader = load("res://shaders/char_outline.gdshader") as Shader
		_hl_mat.set_shader_parameter("px_width", _hl_px)
	return _hl_mat


static func _ink(chained: bool) -> ShaderMaterial:
	var cur := _ink_chain_mat if chained else _ink_plain_mat
	if cur == null:
		cur = ShaderMaterial.new()
		cur.shader = load("res://shaders/char_ink.gdshader") as Shader
		cur.set_shader_parameter("px_width", _ink_px)
		if chained:
			cur.next_pass = _highlight()
			_ink_chain_mat = cur
		else:
			_ink_plain_mat = cur
	return cur


static func _tail() -> Material:
	return _ink(true) if _ink_on else _highlight()


static func apply_ink(on: bool) -> void:
	_ink_on = on
	if _mat != null:
		_mat.next_pass = _ink(false) if on else null
	if _outline_mat != null:
		_outline_mat.next_pass = _tail()
	if _entry_mat != null:
		_entry_mat.next_pass = _tail()


static func set_ink_px(px: float, highlight_px: float) -> void:
	_ink_px = px
	_hl_px = highlight_px
	if _hl_mat != null:
		_hl_mat.set_shader_parameter("px_width", highlight_px)
	if _ink_plain_mat != null:
		_ink_plain_mat.set_shader_parameter("px_width", px)
	if _ink_chain_mat != null:
		_ink_chain_mat.set_shader_parameter("px_width", px)


static func set_outline(sk: Skeleton3D, a: float, tint := 0.0) -> void:
	var mi := sk.get_node_or_null("Mesh") as MeshInstance3D
	if mi == null:
		return
	if a <= 0.0:
		mi.material_override = material()
		return
	mi.material_override = outline_material()
	mi.set_instance_shader_parameter("outline_a", a)
	mi.set_instance_shader_parameter("tint_a", tint)


static func shoulder_x(l: CharLook) -> float:
	return 0.18 * l.shoulders


static func hip_x(l: CharLook) -> float:
	return 0.085 * l.hips


static func joints(l: CharLook) -> PackedVector3Array:
	var s := l.body_scale()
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
		p[ul + 1] = Vector3(side * hw, 0.5, -0.015) * s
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
	mi.layers = 1 | CHAR_LAYER
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	return sk


static func build_mesh(l: CharLook) -> ArrayMesh:
	return CharMesh.new()._build(l)


static func store(l: CharLook, m: ArrayMesh) -> void:
	var k := l.key()
	if _cache.has(k):
		return
	if _cache.size() >= CACHE_MAX:
		_cache.erase(_cache.keys()[0])
	_cache[k] = m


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
	var s := l.body_scale()
	var hs := l.head_size
	var b := l.belly
	var sh := l.shoulders
	var hp := l.hips
	var lt := l.limbs
	var f := 1.0 if l.fem else 0.0
	var top_col := l.jacket
	var arm_col := l.skin if l.short_sleeves else l.jacket
	var pelvis_col := l.jacket if l.lower == CharLook.Lower.COAT else l.trousers
	_flex_on = true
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
		_box(cl, Vector3(side * 0.115 * sh, 1.435, 0.0) * s, Vector3(0.13 * sh, 0.065, 0.115) * s, top_col)
	_tube(NECK, 0.0, [[1.43, 0.054 - f * 0.006, 0.057 - f * 0.005, 0.015], [1.56, 0.049 - f * 0.005, 0.052, 0.01]], 8, l.skin, s)
	_flex_on = false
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
		_flex_on = true
		_tube(ua, x, [[1.1, 0.034 * lt, 0.037 * lt, 0.0], [1.125, 0.046 * lt, 0.05 * lt, 0.0], [1.27, 0.053 * lt * (1.0 - f * 0.1), 0.057 * lt, 0.0],
			[1.39, 0.062 * lt * sh, 0.064 * lt, 0.0], [1.45, 0.05 * lt, 0.055 * lt, 0.0], [1.475, 0.03 * lt, 0.033 * lt, 0.0]], 8, top_col, s)
		var x2: float = jp[ua + 1].x / s
		_tube(ua + 1, x2, [[0.85, 0.026 * lt, 0.031 * lt, 0.0], [0.87, 0.032 * lt, 0.038 * lt, 0.0], [1.0, 0.042 * lt, 0.048 * lt, 0.0],
			[1.125, 0.044 * lt, 0.048 * lt, 0.0], [1.15, 0.031 * lt, 0.034 * lt, 0.0]], 8, arm_col, s)
		var x3: float = jp[ua + 2].x / s
		_box(ua + 2, Vector3(x3, 0.79, -0.005) * s, Vector3(0.038, 0.15, 0.076) * s, l.skin)
		_flex_on = false
		_box(ua + 2, Vector3(x3 - side * 0.014, 0.825, -0.044) * s, Vector3(0.026, 0.06, 0.028) * s, l.skin.darkened(0.05))
		if l.bag and side < 0.0:
			_box(ua + 2, Vector3(x3, 0.735, 0.0) * s, Vector3(0.006, 0.07, 0.12) * s, l.bag_color.darkened(0.3))
			_box(ua + 2, Vector3(x3, 0.58, 0.0) * s, Vector3(0.08, 0.24, 0.28) * s, l.bag_color)
		var ul := ULEG_L if side < 0.0 else ULEG_R
		var lx: float = jp[ul].x / s
		_flex_on = true
		var leg_col := l.skin if l.lower == CharLook.Lower.SKIRT else l.trousers
		_tube(ul, lx, [[0.083, 0.036 * lt, 0.041 * lt, 0.0], [0.16, 0.039 * lt, 0.044 * lt, 0.007],
			[0.31, 0.054 * lt, 0.061 * lt, 0.014], [0.43, 0.051 * lt, 0.052 * lt, -0.003],
			[0.50, 0.053 * lt, 0.055 * lt, -0.014], [0.56, 0.058 * lt, 0.059 * lt, -0.012],
			[0.71, 0.072 * lt * (1.0 + f * 0.08), 0.077 * lt, -0.006],
			[0.88, 0.08 * lt * hp, 0.084 * lt, 0.0], [0.97, 0.072 * lt, 0.079 * lt, 0.0]], 8, leg_col, s)
		_flex_on = false
		_tube(ul + 2, lx, [[SHOE_SOLE.x, SHOE_SOLE.y, SHOE_SOLE.z, SHOE_SOLE.w], [0.019, 0.052, 0.144, -0.055],
			[0.041, 0.05, 0.14, -0.054], [0.066, 0.045, 0.098, -0.032],
			[0.103, 0.038, 0.047, 0.002]], SHOE_SIDES, l.shoes, s)
	_skin(jp, s, l)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_TANGENT] = _smooth_dirs()
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_BONES] = _b
	arr[Mesh.ARRAY_WEIGHTS] = _w
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _smooth_dirs() -> PackedFloat32Array:
	var acc := {}
	var keys := []
	keys.resize(_v.size())
	for i in _v.size():
		var p := _v[i]
		var k := Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))
		keys[i] = k
		acc[k] = (acc[k] as Vector3) + _n[i] if acc.has(k) else _n[i]
	var t := PackedFloat32Array()
	t.resize(_v.size() * 4)
	for i in _v.size():
		var d: Vector3 = acc[keys[i]]
		d = d.normalized() if d.length_squared() > 1e-8 else _n[i]
		t[i * 4] = d.x
		t[i * 4 + 1] = d.y
		t[i * 4 + 2] = d.z
		t[i * 4 + 3] = 1.0
	return t


func _hy(y: float) -> float:
	return 1.52 + (y - 1.52) * _hs


func _vert(p: Vector3, n: Vector3, c: Color, bone: int) -> void:
	_v.append(p)
	_n.append(n)
	_c.append(c)
	_bone.append(bone)
	_flex.append(1 if _flex_on else 0)


func _skin(jp: PackedVector3Array, s: float, l: CharLook) -> void:
	var nv := _v.size()
	_b.resize(nv * 4)
	_w.resize(nv * 4)
	var drape := 0.42 if l.lower != CharLook.Lower.NONE else 0.22
	for i in nv:
		var bone := _bone[i]
		# Each leg is one surface. Choose the skinning region at the knee.
		if (bone == ULEG_L or bone == ULEG_R) and _v[i].y < jp[bone + 1].y:
			bone += 1
		var ids := PackedInt32Array([bone, 0, 0, 0])
		var ws := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
		if _flex[i] == 1:
			var p := _v[i]
			var rule: Array = BLEND[bone]
			var a := jp[bone]
			var e: int = END[bone]
			var ax := Vector3.DOWN if e < 0 else (jp[e] - a)
			var ln := ax.length()
			ax /= maxf(ln, 0.0001)
			var d := (p - a).dot(ax)
			var n := 1
			var own := 1.0
			if int(rule[0]) >= 0 and float(rule[1]) > 0.0:
				var wp := clampf(0.5 - d / (2.0 * float(rule[1]) * s), 0.0, 1.0)
				if wp > 0.001:
					ids[n] = int(rule[0])
					ws[n] = wp
					own -= wp
					n += 1
			if int(rule[2]) >= 0 and float(rule[3]) > 0.0:
				var wc := clampf(0.5 - (ln - d) / (2.0 * float(rule[3]) * s), 0.0, own)
				if wc > 0.001:
					ids[n] = int(rule[2])
					ws[n] = wc
					own -= wc
					n += 1
			if bone == HIPS and n < 4:
				var side_k := clampf(absf(p.x) / (0.07 * s), 0.0, 1.0)
				var wl := clampf((0.9 * s - p.y) / (0.28 * s), 0.0, 1.0) * drape * side_k * own
				if wl > 0.001:
					ids[n] = ULEG_L if p.x < 0.0 else ULEG_R
					ws[n] = wl
					own -= wl
					n += 1
			ws[0] = own
		for k in 4:
			for j in 3 - k:
				if ws[j + 1] > ws[j]:
					var tw := ws[j]
					ws[j] = ws[j + 1]
					ws[j + 1] = tw
					var ti := ids[j]
					ids[j] = ids[j + 1]
					ids[j + 1] = ti
		for k in 4:
			_b[i * 4 + k] = ids[k]
			_w[i * 4 + k] = ws[k]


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
