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
static var _hl_mat: ShaderMaterial
static var _ink_plain_mat: ShaderMaterial
static var _ink_chain_mat: ShaderMaterial
static var _ink_on := false
static var _ink_px := 2.0
static var _hl_px := 0.0
static var _fill := 0.0
static var _rim := 0.0
static var _vivid := 0.0

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _bone := PackedInt32Array()
var _flex := PackedByteArray()
var _flex_on := false
var _hs := 1.0


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/char_entry.gdshader")
		_mat.next_pass = _ink(false) if _ink_on else null
		_push_fill(_mat)
	return _mat


static func _push_fill(m: ShaderMaterial) -> void:
	m.set_shader_parameter("fill", _fill)
	m.set_shader_parameter("rim", _rim)
	m.set_shader_parameter("vivid", _vivid)


static func set_fill(fill: float, rim: float, vivid := 0.0) -> void:
	_fill = fill
	_rim = rim
	_vivid = vivid
	for m in [_mat, _outline_mat, _entry_mat]:
		if m != null:
			_push_fill(m)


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
	_clothing(l, s)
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
	_head_details(l, s * hs)
	var jp := joints(l)
	for side in [-1.0, 1.0]:
		var cl := CLAV_L if side < 0.0 else CLAV_R
		var ua := cl + 1
		var x: float = jp[ua].x / s
		_flex_on = true
		_tube(ua, x, [[1.1, 0.034 * lt, 0.037 * lt, 0.0], [1.125, 0.046 * lt, 0.05 * lt, 0.0], [1.27, 0.053 * lt * (1.0 - f * 0.1), 0.057 * lt, 0.0],
			[1.39, 0.062 * lt * sh, 0.064 * lt, 0.0], [1.45, 0.05 * lt, 0.055 * lt, 0.0], [1.475, 0.03 * lt, 0.033 * lt, 0.0]], 8, l.skin if l.outfit == CharLook.Outfit.TANK else top_col, s)
		if l.outfit == CharLook.Outfit.TRACK:
			_box(ua, Vector3(x + side * 0.051 * lt, 1.28, 0) * s, Vector3(0.019, 0.313, 0.036) * s, _trim(l))
		var x2: float = jp[ua + 1].x / s
		_tube(ua + 1, x2, [[0.85, 0.026 * lt, 0.031 * lt, 0.0], [0.87, 0.032 * lt, 0.038 * lt, 0.0], [1.0, 0.042 * lt, 0.048 * lt, 0.0],
			[1.125, 0.044 * lt, 0.048 * lt, 0.0], [1.15, 0.031 * lt, 0.034 * lt, 0.0]], 8, arm_col, s)
		var x3: float = jp[ua + 2].x / s
		_box(ua + 2, Vector3(x3, 0.79, -0.005) * s, Vector3(0.038, 0.15, 0.076) * s, l.skin)
		_flex_on = false
		_box(ua + 2, Vector3(x3 - side * 0.014, 0.825, -0.044) * s, Vector3(0.026, 0.06, 0.028) * s, l.skin.darkened(0.05))
		if l.carry != CharLook.Carry.NONE and (side < 0 or l.carry == CharLook.Carry.TWO):
			_item(l, ua + 2, x3, s)
		var ul := ULEG_L if side < 0.0 else ULEG_R
		var lx: float = jp[ul].x / s
		_flex_on = true
		var leg_col := l.skin if l.lower == CharLook.Lower.SKIRT or l.shorts else l.trousers
		if l.shorts:
			_tube(ul, lx, [[0.59, 0.072 * lt, 0.073 * lt, -0.01], [0.72, 0.082 * lt, 0.083 * lt, -0.006], [0.96, 0.086 * lt * hp, 0.091 * lt, 0]], 8, l.trousers, s)
		if l.outfit == CharLook.Outfit.TRACK:
			_box(ul, Vector3(lx + side * 0.066 * lt, 0.721, 0) * s, Vector3(0.025, 0.355, 0.041) * s, _trim(l))
			_box(ul + 1, Vector3(lx + side * 0.046 * lt, 0.315, 0) * s, Vector3(0.018, 0.35, 0.034) * s, _trim(l))
		_tube(ul, lx, [[0.083, 0.036 * lt, 0.041 * lt, 0.0], [0.16, 0.039 * lt, 0.044 * lt, 0.007],
			[0.31, 0.054 * lt, 0.061 * lt, 0.014], [0.43, 0.051 * lt, 0.052 * lt, -0.003],
			[0.50, 0.053 * lt, 0.055 * lt, -0.014], [0.56, 0.058 * lt, 0.059 * lt, -0.012],
			[0.71, 0.072 * lt * (1.0 + f * 0.08), 0.077 * lt, -0.006],
			[0.88, 0.08 * lt * hp, 0.084 * lt, 0.0], [0.97, 0.072 * lt, 0.079 * lt, 0.0]], 8, leg_col, s)
		_flex_on = false
		var sock := Color("ddd9cc")
		if l.foot == CharLook.Foot.BOOTS:
			_tube(ul, lx, [[0.067, 0.047 * lt, 0.059 * lt, 0], [0.33, 0.064 * lt, 0.072 * lt, 0.013]], 8, l.shoes, s)
		elif l.foot == CharLook.Foot.SANDALS:
			_tube(ul, lx, [[0.065, 0.043 * lt, 0.05 * lt, 0], [0.206, 0.049 * lt, 0.057 * lt, 0.01]], 8, sock, s)
			for z: float in [-0.125, -0.052]:
				_box(ul + 2, Vector3(lx, 0.043, z) * s, Vector3(0.104, 0.06, 0.034) * s, Color("65442f"))
		elif l.foot == CharLook.Foot.HEELS:
			_box(ul + 2, Vector3(lx, 0.048, 0.048) * s, Vector3(0.034, 0.096, 0.036) * s, l.shoes)
			_tube(ul + 2, lx, [[0, 0.044, 0.068, -0.119], [0.048, 0.05, 0.125, -0.062], [0.109, 0.041, 0.06, 0]], 8, l.shoes, s)
			continue
		_tube(ul + 2, lx, [[SHOE_SOLE.x, SHOE_SOLE.y, SHOE_SOLE.z, SHOE_SOLE.w], [0.019, 0.052, 0.144, -0.055],
			[0.041, 0.05, 0.14, -0.054], [0.066, 0.045, 0.098, -0.032],
			[0.103, 0.038, 0.047, 0.002]], SHOE_SIDES, sock if l.foot == CharLook.Foot.SANDALS else l.shoes, s)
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
	var y := _hy(1.64) / l.head_size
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
