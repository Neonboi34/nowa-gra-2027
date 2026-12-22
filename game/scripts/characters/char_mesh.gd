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
static var _mat: ShaderMaterial
static var _outline_mat: ShaderMaterial
static var _entry_mat: ShaderMaterial
static var _ink_plain_mat: ShaderMaterial
static var _ink_on := false
static var ringed: Array[Skeleton3D] = []
static var _ink_px := 2.0
static var _ring_px := 0.0
static var _fill := 0.0
static var _rim := 0.0
static var _vivid := 0.0
static var _inside := false

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _bone := PackedInt32Array()
var _flex := PackedByteArray()
var _flex_on := false
var _scale := 1.0


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/char_entry.gdshader")
		_mat.next_pass = _ink() if _ink_on else null
		_push_fill(_mat)
	return _mat


static func _push_fill(m: ShaderMaterial) -> void:
	m.set_shader_parameter("fill", _fill * (0.12 if _inside else 1.0))
	m.set_shader_parameter("rim", 0.0 if _inside else _rim)
	m.set_shader_parameter("vivid", _vivid * (0.45 if _inside else 1.0))


static func set_fill(fill: float, rim: float, vivid := 0.0) -> void:
	_fill = fill
	_rim = rim
	_vivid = vivid
	for m in [_mat, _outline_mat, _entry_mat]:
		if m != null:
			_push_fill(m)


static func set_inside(on: bool) -> void:
	_inside = on
	set_fill(_fill, _rim, _vivid)


static func outline_material() -> ShaderMaterial:
	if _outline_mat == null:
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = preload("res://shaders/char_entry.gdshader")
		_outline_mat.next_pass = _tail()
		_push_fill(_outline_mat)
	return _outline_mat


static func entry_material() -> ShaderMaterial:
	if _entry_mat == null:
		_entry_mat = ShaderMaterial.new()
		_entry_mat.shader = preload("res://shaders/char_entry.gdshader")
		_entry_mat.next_pass = _tail()
		_push_fill(_entry_mat)
	return _entry_mat


static func _ink() -> ShaderMaterial:
	if _ink_plain_mat == null:
		_ink_plain_mat = ShaderMaterial.new()
		_ink_plain_mat.shader = load("res://shaders/char_ink.gdshader") as Shader
		_ink_plain_mat.set_shader_parameter("px_width", _ink_px)
	return _ink_plain_mat


static func _tail() -> Material:
	return _ink() if _ink_on else null


static func apply_ink(on: bool) -> void:
	_ink_on = on
	if _mat != null:
		_mat.next_pass = _ink() if on else null
	if _outline_mat != null:
		_outline_mat.next_pass = _tail()
	if _entry_mat != null:
		_entry_mat.next_pass = _tail()


static func set_ink_px(px: float, ring_px: float) -> void:
	_ink_px = px
	_ring_px = ring_px
	if _ink_plain_mat != null:
		_ink_plain_mat.set_shader_parameter("px_width", px)


static func ink_px() -> float:
	return _ink_px


static func ring_px() -> float:
	return _ring_px


static func set_outline(sk: Skeleton3D, a: float, tint := 0.0) -> void:
	var mi := sk.get_node_or_null("Mesh") as MeshInstance3D
	if mi == null:
		return
	if a > 0.35:
		if not ringed.has(sk):
			ringed.append(sk)
	else:
		ringed.erase(sk)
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
	_scale = s
	var jp := joints(l)
	_outfit(l)
	_portrait(l)
	for side: int in [-1, 1]:
		_limbs(l, side)
		if l.carry != CharLook.Carry.NONE and (side < 0 or l.carry == CharLook.Carry.TWO):
			var hand := HAND_L if side < 0 else HAND_R
			_item(l, hand, jp[hand].x / s, s)
	_clothing(l, s)
	_head_details(l, s * l.head_size)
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


func _item(l: CharLook, bone: int, x: float, s: float) -> void:
	var c := l.bag_color
	match l.carry:
		CharLook.Carry.CANE:
			_box(bone, Vector3(x, 0.396, -0.02) * s, Vector3(0.029, 0.78, 0.029) * s, Color("75452c"))
			_box(bone, Vector3(x, 0.79, 0) * s, Vector3(0.036, 0.036, 0.135) * s, Color("392922"))
		CharLook.Carry.PHONE:
			_box(bone, Vector3(x, 0.743, -0.047) * s, Vector3(0.084, 0.152, 0.022) * s, Color("242433"))
			_box(bone, Vector3(x, 0.743, -0.034) * s, Vector3(0.067, 0.13, 0.007) * s, Color("87b7c8"))
		CharLook.Carry.CAN:
			_tube(bone, x, [[0.716, 0.039, 0.039, -0.035], [0.85, 0.039, 0.039, -0.035], [0.867, 0.033, 0.033, -0.035]], 8, Color("b18b36"), s)
			_box(bone, Vector3(x, 0.867, -0.035) * s, Vector3(0.052, 0.009, 0.052) * s, Color.SILVER)
		CharLook.Carry.FLOWERS:
			for i in 3:
				var z := (i - 1) * 0.073
				_tube(bone, x, [[0.68, 0.009, 0.009, 0], [1.01, 0.012, 0.012, z]], 5, Color("537334"), s)
				_box(bone, Vector3(x, 1.01, z) * s, Vector3.ONE * 0.079 * s, Color("b93d54") if i != 1 else Color("efc36a"))
		CharLook.Carry.BAG, CharLook.Carry.TWO, CharLook.Carry.NET, CharLook.Carry.CASE:
			var brief := l.carry == CharLook.Carry.CASE
			if brief:
				c = Color("583f33")
			for z: float in [-0.048, 0.048]:
				_box(bone, Vector3(x, 0.734, z) * s, Vector3(0.021, 0.106, 0.019) * s, c.darkened(0.28))
			if brief:
				_box(bone, Vector3(x, 0.57, 0) * s, Vector3(0.093, 0.243, 0.366) * s, c)
				_box(bone, Vector3(x, 0.625, 0) * s, Vector3(0.099, 0.024, 0.37) * s, c.lightened(0.31))
			else:
				_tube(bone, x, [[0.45, 0.054, 0.107, 0], [0.555, 0.077, 0.15, 0], [0.69, 0.047, 0.098, 0]], 8, c, s)
				if l.carry == CharLook.Carry.NET:
					for i in 3:
						_box(bone, Vector3(x, 0.55, (i - 1) * 0.073) * s, Vector3(0.149, 0.185, 0.012) * s, c.darkened(0.43))
						_box(bone, Vector3(x, 0.49 + i * 0.066, 0) * s, Vector3(0.15, 0.012, 0.232) * s, c.darkened(0.43))


func _trim(l: CharLook) -> Color:
	return Color("e2dcc7") if l.jacket.get_luminance() < 0.52 else Color("313442")


func _clothing(l: CharLook, s: float) -> void:
	var c := _trim(l)
	var w := l.shoulders
	var b := l.belly
	match l.outfit:
		CharLook.Outfit.HOODIE, CharLook.Outfit.FUR, CharLook.Outfit.LEATHER:
			var fur := l.outfit == CharLook.Outfit.FUR
			var hood := l.outfit == CharLook.Outfit.HOODIE
			var z := 0.079 if hood else 0.0
			_tube(CHEST, 0, [[1.38, 0.148 * w, 0.111, z], [1.476, 0.12 * w, 0.096, z]], 8, Color("d5bd98") if fur else l.jacket.lightened(0.17), s)
			if not hood:
				_box(CHEST, Vector3(0, 1.327, -0.121) * s, Vector3(0.019, 0.184, 0.05) * s, c)
		CharLook.Outfit.PUFFER, CharLook.Outfit.KNIT, CharLook.Outfit.WORK:
			var puff := l.outfit == CharLook.Outfit.PUFFER
			for i in 3:
				var y := 1.142 + i * 0.106
				var d := 0.132 + (2 - i) * b * 0.045
				var r := (0.157 * w + (2 - i) * b * 0.022) if i > 0 else 0.147 + b * 0.052
				var t := 0.044 if puff else 0.018
				_tube(SPINE if i == 0 else CHEST, 0, [[y - t, r, d, -0.016], [y + t, r, d, -0.016]], 8, l.jacket.lightened(0.1) if puff else (Color("e2e2cd") if l.outfit == CharLook.Outfit.WORK else c), s)
		CharLook.Outfit.APRON:
			_box(CHEST, Vector3(0, 1.29, -0.126) * s, Vector3(0.182, 0.223, 0.048) * s, c)
			_box(HIPS, Vector3(0, 0.962, -0.138 - b * 0.074) * s, Vector3(0.255, 0.46, 0.056) * s, c)
		CharLook.Outfit.CARDIGAN, CharLook.Outfit.SUIT:
			_box(CHEST, Vector3(0, 1.329, -0.114) * s, Vector3(0.11, 0.19, 0.061) * s, c)
			if l.outfit == CharLook.Outfit.SUIT:
				_box(CHEST, Vector3(0, 1.318, -0.151) * s, Vector3(0.042, 0.207, 0.019) * s, Color("8c343d"))
			else:
				for i in 3:
					_box(CHEST, Vector3(0.057, 1.264 + i * 0.06, -0.139) * s, Vector3.ONE * 0.024 * s, l.jacket.darkened(0.4))


func _head_details(l: CharLook, s: float) -> void:
	var h := l.hair_style
	var y := (1.52 + 0.12 * l.head_size) / l.head_size
	var ink := Color("29252a")
	var c := l.hat if h >= CharLook.Hair.BEANIE else l.hair
	if h >= CharLook.Hair.MOHAWK:
		var high := 0.145
		var width := 0.092
		var front := 0.01
		match h:
			CharLook.Hair.MOHAWK:
				width = 0.027
				high = 0.19
			CharLook.Hair.CURLS:
				width = 0.124
				high = 0.174
			CharLook.Hair.BUZZ:
				width = 0.079
				high = 0.114
				c = c.lerp(l.skin, 0.35)
			CharLook.Hair.COMB:
				front = 0.068
			CharLook.Hair.FLAT:
				high = 0.121
				front = -0.024
				width = 0.104
			CharLook.Hair.BEANIE, CharLook.Hair.USHANKA:
				high = 0.17
				width = 0.101
		_tube(HEAD, 0, [[y + 0.008, width, 0.108, front], [y + 0.073, width, 0.105, front], [y + high, width * 0.69, 0.078, front]], 8, c, s)
		match h:
			CharLook.Hair.PONY:
				_tube(HEAD, 0, [[y - 0.155, 0.035, 0.033, 0.164], [y + 0.036, 0.047, 0.052, 0.128], [y + 0.085, 0.023, 0.03, 0.089]], 6, c, s)
			CharLook.Hair.BRAID, CharLook.Hair.CURLS, CharLook.Hair.LOCKS:
				for i in 6:
					var a := float(i) * TAU / 6.0
					var p := Vector3(cos(a) * 0.087, y + 0.08, sin(a) * 0.088)
					var size := Vector3(0.074, 0.119, 0.073)
					if h == CharLook.Hair.BRAID:
						p = Vector3(0.012 * cos(i * PI), y + 0.033 - i * 0.048, 0.116)
						size = Vector3(0.048, 0.056, 0.049)
					elif h == CharLook.Hair.LOCKS:
						p = Vector3((i - 2.5) * 0.032, y - 0.06, 0.109 - absf(i - 2.5) * 0.014)
						size = Vector3(0.027, 0.26 + 0.04 * cos(i * PI), 0.042)
					_box(HEAD, p * s, size * s, c.lightened(0.07 * (i % 2)))
			CharLook.Hair.MULLET, CharLook.Hair.STRAIGHT, CharLook.Hair.HOOD, CharLook.Hair.SCARF:
				var length := 0.335 if h == CharLook.Hair.STRAIGHT else 0.245
				var w := 0.112 if h == CharLook.Hair.MULLET else 0.181
				_box(HEAD, Vector3(0, y + 0.065 - length * 0.5, 0.09) * s, Vector3(w, length, 0.061) * s, c)
				if h == CharLook.Hair.SCARF:
					_box(HEAD, Vector3(0, y - 0.123, -0.069) * s, Vector3(0.071, 0.063, 0.052) * s, c.lightened(0.25))
			CharLook.Hair.BACKWARD, CharLook.Hair.FLAT:
				var z := 0.134 if h == CharLook.Hair.BACKWARD else -0.106
				_box(HEAD, Vector3(0, y + 0.026, z) * s, Vector3(0.143, 0.018, 0.1) * s, c.darkened(0.18))
			CharLook.Hair.BEANIE, CharLook.Hair.HARD, CharLook.Hair.BUCKET, CharLook.Hair.USHANKA:
				var r := 0.145 if h == CharLook.Hair.BUCKET else (0.12 if h == CharLook.Hair.HARD else 0.106)
				_tube(HEAD, 0, [[y + 0.009, r, r + 0.014, 0], [y + 0.049, 0.104, 0.118, 0]], 10, c.darkened(0.22), s)
				if h == CharLook.Hair.HARD:
					_box(HEAD, Vector3(0, y + 0.135, 0) * s, Vector3(0.036, 0.048, 0.166) * s, c.lightened(0.23))
	for side: float in [-1.0, 1.0]:
		if h in [CharLook.Hair.SCARF, CharLook.Hair.HOOD, CharLook.Hair.USHANKA]:
			_box(HEAD, Vector3(side * 0.078, y - 0.039, 0.0) * s, Vector3(0.045, 0.17, 0.14) * s, c)
			if h == CharLook.Hair.SCARF:
				_box(HEAD, Vector3(side * 0.048, y - 0.101, -0.046) * s, Vector3(0.055, 0.048, 0.066) * s, c)
		if l.specs != CharLook.Specs.NONE:
			_box(HEAD, Vector3(side * 0.037, y, -0.095) * s, Vector3(0.067, 0.043, 0.024) * s, ink)
			if l.specs == CharLook.Specs.CLEAR:
				_box(HEAD, Vector3(side * 0.037, y, -0.108) * s, Vector3(0.046, 0.026, 0.006) * s, Color("afc5ce"))
	if l.beard == CharLook.Beard.MOUSTACHE:
		_box(HEAD, Vector3(0, y - 0.056, -0.097) * s, Vector3(0.096, 0.026, 0.026) * s, l.hair)
	elif l.beard != CharLook.Beard.NONE:
		var full := l.beard == CharLook.Beard.FULL
		_tube(HEAD, 0, [[y - (0.166 if full else 0.123), 0.052, 0.071, -0.026], [y - 0.053, 0.078, 0.103, -0.006]], 8, l.hair if full else l.skin.lerp(l.hair, 0.43), s)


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
	var drape := 0.97 if l.lower != CharLook.Lower.NONE else 0.22
	for i in nv:
		var bone := _bone[i]
		# Each leg is one surface. Choose the skinning region at the knee.
		if (bone == ULEG_L or bone == ULEG_R) and _v[i].y < jp[bone + 1].y:
			bone += 1
		if bone == SPINE:
			if _v[i].y > jp[CHEST].y:
				bone = CHEST
			elif _v[i].y < jp[SPINE].y:
				bone = HIPS
		if bone == UARM_L or bone == UARM_R:
			if _v[i].y < jp[bone + 1].y:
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
				var side_k := clampf(absf(p.x) / (0.045 * s), 0.0, 1.0)
				var wl := clampf((0.94 * s - p.y) / (0.167 * s), 0.0, 1.0) * drape * side_k * own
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


func _tri_n(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, bone: int, outward: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot(outward) < 0.0:
		_vert(a, na, ca, bone)
		_vert(c, nc, cc, bone)
		_vert(b, nb, cb, bone)
		return
	_vert(a, na, ca, bone)
	_vert(b, nb, cb, bone)
	_vert(c, nc, cc, bone)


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
	var norms: Array = []
	for ri in nr:
		var ring: PackedVector3Array = pts[ri]
		var rn := PackedVector3Array()
		for i in sides:
			var radial: Vector3 = ring[i] - (centers[ri] as Vector3)
			radial.y = 0.0
			var rx := float((rings[ri] as Array)[1])
			var rz := float((rings[ri] as Array)[2])
			var flat := Vector3(radial.x / maxf(rx * rx, 1e-6), 0.0, radial.z / maxf(rz * rz, 1e-6)).normalized()
			var up_i := ri + 1 if ri < nr - 1 else ri
			var dn_i := ri - 1 if ri > 0 else ri
			var dy: float = (centers[up_i] as Vector3).y - (centers[dn_i] as Vector3).y
			var dr := (float((rings[up_i] as Array)[1]) - float((rings[dn_i] as Array)[1]) + float((rings[up_i] as Array)[2]) - float((rings[dn_i] as Array)[2])) * 0.5 * s
			var tilt := -dr / dy if absf(dy) > 1e-4 else 0.0
			var nn := Vector3(flat.x, clampf(tilt, -1.5, 1.5), flat.z)
			rn.append(nn.normalized())
		norms.append(rn)
	for ri in nr - 1:
		var r0: PackedVector3Array = pts[ri]
		var r1: PackedVector3Array = pts[ri + 1]
		var n0: PackedVector3Array = norms[ri]
		var n1: PackedVector3Array = norms[ri + 1]
		var mid: Vector3 = (centers[ri] + centers[ri + 1]) * 0.5
		for i in sides:
			var j := (i + 1) % sides
			var q := (r0[i] + r0[j] + r1[i] + r1[j]) * 0.25
			var out := q - mid
			out.y = 0.0
			_tri_n(r0[i], r1[i], r1[j], cols[ri], cols[ri + 1], cols[ri + 1], bone, out, n0[i], n1[i], n1[j])
			_tri_n(r0[i], r1[j], r0[j], cols[ri], cols[ri + 1], cols[ri], bone, out, n0[i], n1[j], n0[j])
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

func _profile(bone: int, x: float, rows: Array, color: Color, count := 8, flat := 1.0) -> void:
	count += 4 if count >= 8 else 2
	var prev := PackedVector3Array()
	var prev_n := PackedVector3Array()
	var prev_tint := color
	for k in rows.size():
		var row: Array = rows[k]
		var center := Vector3(x + (float(row[4]) if row.size() > 4 else 0.0), row[0], (row[3] - row[2]) * 0.5)
		var radius := Vector3(row[1], 0, (row[3] + row[2]) * 0.5)
		var ring := PackedVector3Array()
		var ring_n := PackedVector3Array()
		var lo: Array = rows[maxi(k - 1, 0)]
		var hi: Array = rows[mini(k + 1, rows.size() - 1)]
		var dy := float(hi[0]) - float(lo[0])
		var slope := 0.0 if absf(dy) < 1e-4 else clampf(-(float(hi[1]) + float(hi[2]) + float(hi[3]) - float(lo[1]) - float(lo[2]) - float(lo[3])) * 0.5 / dy, -0.9, 0.9)
		for j in count:
			var a := TAU * (j + 0.5) / count
			var u := cos(a)
			var v := sin(a)
			var unit := Vector3(signf(u) * pow(absf(u), flat), 0, signf(v) * pow(absf(v), flat))
			ring.append((center + radius * unit) * _scale)
			var flat_n := Vector3(unit.x / maxf(radius.x, 0.004), 0, unit.z / maxf(radius.z, 0.004)).normalized()
			ring_n.append(Vector3(flat_n.x, slope, flat_n.z).normalized())
		center *= _scale
		var tint := color.darkened(0.08 * (1.0 - float(k) / rows.size()))
		for j in count:
			var h := (j + 1) % count
			if k == 0 or k == rows.size() - 1:
				_tri(center, ring[j], ring[h], tint, tint, tint, bone, Vector3.DOWN if k == 0 else Vector3.UP)
			if k > 0:
				var normal := ring[j] + ring[h] - center * 2.0
				_tri_n(prev[j], ring[j], ring[h], prev_tint, tint, tint, bone, normal, prev_n[j], ring_n[j], ring_n[h])
				_tri_n(prev[j], ring[h], prev[h], prev_tint, tint, prev_tint, bone, normal, prev_n[j], ring_n[h], prev_n[h])
		prev = ring
		prev_n = ring_n
		prev_tint = tint


func _detail(bone: int, pos: Vector3, size: Vector3, color: Color, flat := 0.75) -> void:
	var r := size * 0.5
	_profile(bone, pos.x, [[pos.y-r.y, r.x*0.68, r.z*0.72-pos.z, r.z*0.72+pos.z],
		[pos.y, r.x, r.z-pos.z, r.z+pos.z],
		[pos.y+r.y, r.x*0.74, r.z*0.78-pos.z, r.z*0.78+pos.z]], color, 6, flat)


static func torso_rows(l: CharLook) -> Array:
	var waist := 0.149 + l.belly * 0.046 - (0.016 if l.fem else 0.0)
	var hip := l.hips * 0.166
	var shoulder := l.shoulders * 0.192
	var front := 0.116 + l.belly * 0.108
	var coat := l.lower == CharLook.Lower.COAT
	var width := maxf(hip+0.034, hip_x(l)+0.097*l.limbs) if coat else hip+0.011
	var depth := front+0.039 if coat else front+0.012
	return [[0.751 if coat else 0.996, width, depth, 0.161 if coat else 0.122],
		[0.937 if coat else 1.021, hip+0.024 if coat else waist+0.018, depth, 0.153 if coat else 0.119],
		[1.044, waist+0.016, front+0.012, 0.116], [1.107, waist, front, 0.098],
		[1.187, waist+0.006, front*0.95, 0.105], [1.316, shoulder*0.91, 0.144 if l.fem else 0.129, 0.117],
		[1.398, shoulder, 0.109, 0.111], [1.442, shoulder*0.9, 0.08, 0.092],
		[1.466, shoulder*0.62, 0.07, 0.086], [1.494, 0.08, 0.063, 0.074]]


func _outfit(l: CharLook) -> void:
	_flex_on = true
	var waist := 0.149 + l.belly * 0.046 - (0.016 if l.fem else 0.0)
	var hip := l.hips * 0.166
	var front := 0.116 + l.belly * 0.108
	var coat := l.lower == CharLook.Lower.COAT
	var hem := 0.751 if coat else 0.996
	var width := maxf(hip+0.034, hip_x(l)+0.097*l.limbs) if coat else hip+0.011
	var depth := front+0.039 if coat else front+0.012
	_profile(HIPS, 0, [[0.855, hip*0.86, 0.083, 0.105], [0.935, hip, 0.099, 0.132],
		[1.055, waist, front*0.94, 0.098]], l.trousers, 10)
	if l.lower == CharLook.Lower.SKIRT:
		_profile(HIPS, 0, [[0.587, 0.214, 0.18, 0.167], [0.78, hip+0.026, 0.137, 0.16],
			[0.948, hip+0.01, 0.11, 0.141], [1.046, waist, front, 0.099]], l.trousers, 12)
	var torso := torso_rows(l)
	_profile(SPINE, 0, torso, l.jacket, 12)
	_profile(SPINE, 0, [[hem-0.009, width+0.001, depth+0.002, 0.163 if coat else 0.124],
		[hem+0.019, width+0.002, depth+0.003, 0.164 if coat else 0.125]], l.jacket.darkened(0.24), 12)
	if coat:
		var chest_depth := 0.144 if l.fem else 0.129
		for side: int in [-1,1]:
			_profile(SPINE, 0, [[1.179,0.006,front*0.99,-front*0.87,side*0.009],
				[1.316,0.023,chest_depth+0.005,-chest_depth+0.021,side*0.039],
				[1.393,0.033,0.111,-0.072,side*0.061], [1.441,0.021,0.088,-0.048,side*0.074],
				[1.479,0.016,0.068,-0.036,side*0.058]], l.jacket.lightened(0.124), 6, 0.5)
		for y: float in [1.153,1.079,1.006]:
			_detail(SPINE,Vector3(0.015,y,-front*(0.924 if y>1.1 else 1.018)),Vector3(0.016,0.016,0.024),l.jacket.darkened(0.56))
	_profile(NECK, 0, [[1.429, 0.072, 0.063, 0.081], [1.516, 0.051, 0.054, 0.056],
		[1.584, 0.057, 0.074, 0.048]], l.skin)
	_profile(CHEST, 0, [[1.455, 0.112, 0.085, 0.083], [1.487, 0.082, 0.076, 0.078],
		[1.501, 0.075, 0.063, 0.07]], l.jacket.darkened(0.26), 10)
	for side: int in [-1,1]:
		if l.lower != CharLook.Lower.SKIRT:
			_box(HIPS, Vector3(side*0.062, 0.93, 0.12) * _scale, (Vector3(0.07, 0.012, 0.008) if coat else Vector3(0.068, 0.07, 0.008)) * _scale, l.trousers.darkened(0.2))
		_box(SPINE, Vector3(side*(width*0.52), 1.02, -(front+0.014 if coat else front-0.008)) * _scale, Vector3(0.064, 0.017, 0.014) * _scale, l.jacket.darkened(0.3))
	if not coat:
		_profile(HIPS, 0, [[0.978, hip*0.97+0.008, front*0.93+0.006, 0.122], [1.0, hip*0.95+0.008, front*0.93+0.008, 0.12]], l.trousers.darkened(0.45), 12)
	if l.backpack:
		_detail(CHEST, Vector3(0,1.276,0.158), Vector3(0.316,0.388,0.181), l.pack_color, 0.48)
		_detail(CHEST, Vector3(0,1.221,0.239), Vector3(0.232,0.152,0.066), l.pack_color.darkened(0.18))
		for side in [-1,1]:
			_profile(CHEST, side*0.113, [[1.174,0.017,0.09,-0.056], [1.329,0.02,0.121,-0.086],
				[1.426,0.021,0.092,-0.048], [1.479,0.019,0.046,0.063]], l.pack_color.darkened(0.32), 6)


func _limbs(l: CharLook, side: int) -> void:
	var leg := ULEG_L if side < 0 else ULEG_R
	var arm := UARM_L if side < 0 else UARM_R
	var x := hip_x(l)*side
	var t := l.limbs
	var fabric := l.trousers if l.lower != CharLook.Lower.SKIRT else l.skin
	_flex_on = true
	_profile(leg,x,[[0.079,0.05*t,0.047,0.058], [0.141,0.054*t,0.047,0.066],
		[0.209,0.053*t,0.047,0.068], [0.355,0.064*t,0.048,0.092,side*0.005],
		[0.454,0.059*t,0.066,0.052], [0.511,0.061*t,0.082,0.047],
		[0.574,0.066*t,0.08,0.064], [0.758,0.082*t,0.099,0.088],
		[0.857,0.079*t,0.08,0.096], [0.907,0.064*t,0.06,0.077]],fabric)
	_profile(leg,x,[[0.086,0.054*t,0.051,0.062], [0.118,0.056*t,0.051,0.068]],fabric.darkened(0.18))
	_flex_on = false
	_profile(leg+2,x,[[SHOE_SOLE.x,SHOE_SOLE.y,0.192,0.082], [0.024,0.054,0.194,0.083]],
		l.shoes.lightened(0.13),SHOE_SIDES,0.74)
	_profile(leg+2,x,[[0.022,0.053,0.193,0.081], [0.054,0.052,0.184,0.077],
		[0.072,0.048,0.121,0.069], [0.112,0.044,0.048,0.057]],l.shoes,8,0.76)
	var a := side*shoulder_x(l)
	var wrist := side*0.017
	_flex_on = true
	var sleeve := 1.265 if l.short_sleeves else 0.893
	var bare := [[0.832,0.025*t,0.033,0.029,wrist], [0.921,0.033*t,0.041,0.035,wrist]]
	if l.short_sleeves:
		bare.append_array([[1.062,0.045*t,0.046,0.049,side*0.011], [1.121,0.04*t,0.034,0.054,side*0.01],
			[1.244,0.047*t,0.052,0.053], [1.339,0.046*t,0.051,0.055]])
	_profile(arm,a,bare,l.skin)
	var rows := [[sleeve,0.055*t if l.short_sleeves else 0.039*t,0.052,0.05,side*0.012]]
	if not l.short_sleeves:
		rows.append_array([[1.05,0.05*t,0.051,0.056,side*0.012], [1.126,0.048*t,0.044,0.066,side*0.01]])
	rows.append_array([[1.31,0.056*t,0.069,0.063], [1.397,0.067*t,0.076,0.079],
		[1.437,0.054*t,0.062,0.067,-side*0.012], [1.455,0.032*t,0.041,0.046,-side*0.038]])
	_profile(arm,a,rows,l.jacket)
	_profile(arm,a+side*0.012,[[sleeve-0.014,rows[0][1],0.053,0.051],
		[sleeve+0.015,rows[0][1]+0.003,0.056,0.054]],l.jacket.darkened(0.22))
	_profile(arm+2,a+wrist,[[0.705,0.013,0.046,-0.014,-side*0.022], [0.735,0.019,0.05,0.008,-side*0.012],
		[0.79,0.025,0.05,0.036,-side*0.002], [0.822,0.023,0.038,0.034], [0.852,0.022,0.031,0.03]],l.skin,8,0.76)
	_flex_on = false
	_detail(arm+2,Vector3(a+wrist-side*0.012,0.793,-0.047),Vector3(0.026,0.05,0.03),l.skin)
	_detail(arm+2,Vector3(a+wrist-side*0.02,0.758,-0.055),Vector3(0.02,0.042,0.022),l.skin.darkened(0.05))
	if l.bag and l.carry == CharLook.Carry.NONE and side < 0:
		_detail(arm+2,Vector3(a,0.609,0),Vector3(0.089,0.247,0.271),l.bag_color,0.43)
		_detail(arm+2,Vector3(a,0.733,0),Vector3(0.015,0.101,0.128),l.bag_color.darkened(0.31))


func _portrait(l: CharLook) -> void:
	_flex_on = false
	var base := Vector3(0,1.526,-0.014)
	var h := l.head_size
	var jaw := 0.052 if l.fem else 0.062
	var rows := [[0,0.034,0.094,-0.024], [0.032,jaw,0.107,0.043], [0.093,0.081,0.111,0.081],
		[0.137,0.083,0.108,0.096], [0.192,0.077,0.099,0.088], [0.222,0.046,0.064,0.061]]
	for row: Array in rows:
		row[0] = base.y + row[0]*h
		row[1] *= h
		row[2] = row[2]*h-base.z
		row[3] = row[3]*h+base.z
	_profile(HEAD,0,rows,l.skin,12,0.86)
	for side in [-1,1]:
		_detail(HEAD,base+Vector3(side*0.081,0.103,-0.002)*h,Vector3(0.024,0.058,0.034)*h,l.skin.darkened(0.08))
		_detail(HEAD,base+Vector3(side*0.032,0.112,-0.101)*h,Vector3(0.021,0.011,0.016)*h,l.skin.darkened(0.78))
		_detail(HEAD,base+Vector3(side*0.033,0.13,-0.1)*h,Vector3(0.037,0.008,0.017)*h,l.hair.darkened(0.25))
	_detail(HEAD,base+Vector3(0,0.088,-0.109)*h,Vector3(0.026,0.056,0.034)*h,l.skin.darkened(0.06))
	_detail(HEAD,base+Vector3(0,0.047,-0.107)*h,Vector3(0.041,0.007,0.011)*h,l.skin.darkened(0.35))
	if l.hair_style == CharLook.Hair.BALD:
		return
	var covered := l.hair_style in [CharLook.Hair.HAT,CharLook.Hair.CAP]
	var color := l.hat if covered else l.hair
	_profile(HEAD,0,[[base.y+0.084*h,0.082*h,0.028*h,0.099*h],
		[base.y+0.159*h,0.091*h,0.129*h,0.102*h], [base.y+0.209*h,0.085*h,0.113*h,0.095*h],
		[base.y+0.231*h,0.067*h,0.089*h,0.071*h,-0.007*h],
		[base.y+0.249*h,0.034*h,0.057*h,0.045*h,-0.012*h]],color,12)
	if not covered:
		_detail(HEAD,base+Vector3(-0.02,0.194,-0.079)*h,Vector3(0.139,0.092,0.109)*h,l.hair,0.94)
		_detail(HEAD,base+Vector3(0.045,0.178,-0.077)*h,Vector3(0.083,0.076,0.09)*h,l.hair.lightened(0.028))
	match l.hair_style:
		CharLook.Hair.LONG:
			_detail(HEAD,base+Vector3(0,0.031,0.082)*h,Vector3(0.184,0.292,0.102)*h,l.hair)
		CharLook.Hair.BUN:
			_detail(HEAD,base+Vector3(0,0.176,0.113)*h,Vector3(0.108,0.096,0.095)*h,l.hair)
		CharLook.Hair.CAP:
			_detail(HEAD,base+Vector3(0,0.158,-0.138)*h,Vector3(0.176,0.015,0.111)*h,color)
		CharLook.Hair.HAT:
			_detail(HEAD,base+Vector3(0,0.163,0)*h,Vector3(0.341,0.021,0.382)*h,color.darkened(0.18))
