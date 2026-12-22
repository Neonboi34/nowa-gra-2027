class_name CharMesh
extends RefCounted

const SHOE_SOLE := Vector4(0.002, 0.049, 0.137, -0.055)
const SHOE_SIDES := 8
const LID_A := 0.2
const HEM_A := 0.8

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
	_hairdo(l)
	for side: int in [-1, 1]:
		_limbs(l, side)
		if l.carry != CharLook.Carry.NONE and (side < 0 or l.carry == CharLook.Carry.TWO):
			var hand := HAND_L if side < 0 else HAND_R
			_item(l, hand, jp[hand].x / s, s)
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
			_box(bone, Vector3(x, 0.792, -0.032) * s, Vector3(0.032, 0.03, 0.09) * s, Color("392922"))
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


static func _hem_tag(c: Color) -> Color:
	return Color(c.r, c.g, c.b, HEM_A)


func _profile(bone: int, x: float, rows: Array, color: Color, count := 8, flat := 1.0, warp := Callable()) -> void:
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
			var point := center + radius * unit
			if warp.is_valid():
				point = warp.call(point, unit, k)
			ring.append(point * _scale)
			var flat_n := Vector3(unit.x / maxf(radius.x, 0.004), 0, unit.z / maxf(radius.z, 0.004)).normalized()
			ring_n.append(Vector3(flat_n.x, slope, flat_n.z).normalized())
		center *= _scale
		var tint := color.darkened(0.06 * (1.0 - float(k) / rows.size()))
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
		[pos.y+r.y, r.x*0.74, r.z*0.78-pos.z, r.z*0.78+pos.z]], color, 4, flat)


func _slab(bone: int, pos: Vector3, size: Vector3, color: Color) -> void:
	_box(bone, pos * _scale, size * _scale, color)


static func _shape(l: CharLook) -> Dictionary:
	var teen := l.age < 0.14
	var old := l.age > 0.72
	var belly := l.belly
	var thin := l.limbs < 0.85
	var shoulder := l.shoulders * (0.19 if l.fem else 0.212) * (0.94 if teen or old else 1.0)
	var chest := l.shoulders * (0.156 if l.fem else 0.174) + belly * 0.012
	var waist := (0.108 if l.fem else 0.136) + belly * 0.072 + (l.limbs - 1.0) * 0.05
	var hip := l.hips * (0.172 if l.fem else 0.152) + belly * 0.02 - (0.012 if teen else 0.0)
	var chest_front := (0.138 if l.fem and not teen else 0.116) + belly * 0.02 - (0.012 if thin else 0.0)
	var belly_front := (0.084 if l.fem else 0.094) + belly * 0.13
	var butt := (0.152 if l.fem else 0.128) + belly * 0.025 - (0.022 if old or thin else 0.0)
	var back := 0.102 + (0.04 if old else 0.0) + belly * 0.02
	return {"shoulder": shoulder, "chest": chest, "waist": waist, "hip": hip, "chest_front": chest_front,
		"belly": belly_front, "butt": butt, "back": back}


static func torso_rows(l: CharLook) -> Array:
	var m := _shape(l)
	var shoulder: float = m["shoulder"]
	var chest: float = m["chest"]
	var waist: float = m["waist"]
	var hip: float = m["hip"]
	var front: float = m["chest_front"]
	var belly: float = m["belly"]
	var back: float = m["back"]
	var coat := l.lower == CharLook.Lower.COAT
	var fur := l.outfit == CharLook.Outfit.FUR or l.outfit == CharLook.Outfit.PUFFER
	var puff := 0.014 if fur else 0.0
	var width := maxf(hip + 0.04, hip_x(l) + 0.1 * l.limbs) if coat else hip + 0.008
	var seat: float = m["butt"]
	var low := [0.67 if coat else 0.975, width, maxf(belly, 0.11) + (0.03 if coat else 0.008), seat + (0.02 if coat else 0.004)]
	var mid := [0.81, hip + 0.03, maxf(belly, 0.11) + 0.028, seat + 0.024] if coat else [0.99, hip + 0.004, belly + 0.014, seat + 0.008]
	return [low, mid,
		[0.91 if coat else 1.01, hip + (0.024 if coat else -0.004), belly + 0.02 + puff, seat * 0.97 + 0.008],
		[1.055, waist + 0.008 + puff, belly + 0.006 + puff, back * 0.86 + puff],
		[1.13, waist + puff, belly * 0.55 + front * 0.42 + puff, back * 0.86 + puff],
		[1.215, lerpf(waist, chest, 0.6) + puff, front * 0.9 + belly * 0.12 + puff, back + puff],
		[1.305, chest + puff, front + puff, back * 1.12 + puff],
		[1.385, shoulder * 0.91 + puff, front * 0.8 + puff, back * 1.06 + puff],
		[1.43, shoulder * 0.8, 0.078, 0.096],
		[1.466, shoulder * 0.54, 0.066, 0.084],
		[1.494, 0.072, 0.062, 0.072]]


static func _surface_z(rows: Array, x: float, y: float) -> float:
	var row: Array = rows[0]
	for i in range(1, rows.size()):
		var hi: Array = rows[i]
		if y <= float(hi[0]) or i == rows.size() - 1:
			var lo: Array = rows[i - 1]
			var t := clampf((y - float(lo[0])) / (float(hi[0]) - float(lo[0])), 0.0, 1.0)
			row = [y, lerpf(lo[1], hi[1], t), lerpf(lo[2], hi[2], t), lerpf(lo[3], hi[3], t)]
			break
	var rz := (float(row[2]) + float(row[3])) * 0.5
	var u := clampf(absf(x) / maxf(float(row[1]), 0.01), 0.0, 0.95)
	return (float(row[3]) - float(row[2])) * 0.5 - rz * pow(1.0 - pow(u, 2.0 / 0.92), 0.46)


func _panel(rows: Array, strip: Array, color: Color, lift := 0.007, bone := SPINE) -> void:
	for i in range(1, strip.size()):
		var a: Array = strip[i - 1]
		var b: Array = strip[i]
		var steps := maxi(1, ceili(absf(float(b[0]) - float(a[0])) / 0.035))
		for k in steps:
			var t0 := float(k) / steps
			var t1 := float(k + 1) / steps
			for part: int in 3:
				var p := PackedVector3Array()
				for q: Vector2 in [Vector2(part / 3.0, t0), Vector2((part + 1) / 3.0, t0), Vector2((part + 1) / 3.0, t1), Vector2(part / 3.0, t1)]:
					var y := lerpf(a[0], b[0], q.y)
					var x := lerpf(lerpf(a[1], a[2], q.x), lerpf(b[1], b[2], q.x), q.y)
					p.append(Vector3(x, y, _surface_z(rows, x, y) - lift) * _scale)
				_tri(p[0], p[1], p[2], color, color, color, bone, Vector3.FORWARD)
				_tri(p[0], p[2], p[3], color, color, color, bone, Vector3.FORWARD)


func _outfit(l: CharLook) -> void:
	_flex_on = true
	var m := _shape(l)
	var waist: float = m["waist"]
	var hip: float = m["hip"]
	var belly: float = m["belly"]
	var seat: float = m["butt"]
	var coat := l.lower == CharLook.Lower.COAT
	var skirt := l.lower == CharLook.Lower.SKIRT
	var under := 0.86 if coat else 1.0
	hip *= under
	belly *= under
	seat *= under
	waist *= under
	_profile(HIPS, 0, [[0.845, hip * 0.62, 0.07, seat * 0.66], [0.885, hip * 0.93, 0.088, seat * 0.96],
		[0.95, hip, maxf(belly, 0.094), seat], [1.01, hip * 0.92, belly, seat * 0.82],
		[1.065, waist * 0.98, belly * 0.96, 0.094 * under]], l.jacket if coat else l.trousers, 12)
	if skirt:
		var dress := l.outfit == CharLook.Outfit.DRESS
		var drape := func(p: Vector3, unit: Vector3, k: int) -> Vector3:
			if k > 1:
				return p
			var wave := sin(atan2(unit.z, unit.x) * 7.0 + l.face * 1.7)
			var out := 1.0 + wave * (0.11 if k == 0 else 0.06)
			return Vector3(p.x * out, p.y + (wave * 0.022 - unit.x * 0.02 if k == 0 else 0.0), p.z * out)
		_profile(HIPS, 0, [[0.54 if dress else 0.6, 0.212, 0.17, 0.168], [0.71, hip + 0.04, 0.14, seat + 0.012],
			[0.93, hip + 0.012, maxf(belly, 0.1) + 0.01, seat + 0.008], [1.055, waist + 0.006, belly + 0.006, 0.1]],
			_hem_tag(l.trousers), 16, 1.0, drape)
	var torso := torso_rows(l)
	var open := coat and (l.extra & CharLook.EXTRA_OPEN) != 0
	var lean := float(l.face % 3 - 1) * 0.012
	var hem := func(p: Vector3, unit: Vector3, k: int) -> Vector3:
		if k > 2 or k == 1:
			return p
		var wave := sin(atan2(unit.z, unit.x) * 5.0 + l.face)
		p.y += (wave * 0.014 + unit.x * lean * 2.0) * (1.0 if k == 0 else 0.3)
		if open and unit.z < -0.72 and absf(unit.x) < 0.3:
			p.z = lerpf(p.z, 0.0, 0.42 if k == 0 else 0.1)
			p.y += 0.02 if k == 0 else 0.0
		return p
	_profile(SPINE, 0, torso, _hem_tag(l.jacket) if coat else l.jacket, 12, 0.92, hem)
	_profile(NECK, 0, [[1.43, 0.062 if l.fem else 0.075, 0.056, 0.078], [1.5, 0.043 if l.fem else 0.056, 0.046, 0.056],
		[1.585, 0.05 if l.fem else 0.062, 0.07, 0.046]], l.skin)
	_clothes(l, torso, m)
	if l.backpack:
		_detail(CHEST, Vector3(0, 1.276, 0.17), Vector3(0.316, 0.388, 0.181), l.pack_color, 0.48)
		_detail(CHEST, Vector3(0, 1.221, 0.251), Vector3(0.232, 0.152, 0.066), l.pack_color.darkened(0.18))
		for side in [-1, 1]:
			_profile(CHEST, side * 0.113, [[1.174, 0.017, 0.096, -0.056], [1.329, 0.02, 0.134, -0.09],
				[1.426, 0.021, 0.1, -0.052], [1.479, 0.019, 0.05, 0.063]], l.pack_color.darkened(0.32), 6)


func _clothes(l: CharLook, rows: Array, m: Dictionary) -> void:
	var waist: float = m["waist"]
	var hip: float = m["hip"]
	var coat := l.lower == CharLook.Lower.COAT
	var jacket := l.jacket
	var trim := _trim(l)
	var dark := jacket.darkened(0.3)
	var low: float = (rows[0] as Array)[0] + 0.03
	var open := (l.extra & CharLook.EXTRA_OPEN) != 0
	var side := 1.0 if l.face % 2 == 0 else -1.0
	match l.outfit:
		CharLook.Outfit.HOODIE:
			_panel(rows, [[1.06, -0.085, 0.085], [1.13, -0.065, 0.065]], dark)
			for x: float in [-0.028, 0.03]:
				_panel(rows, [[1.3 + x, x - 0.005, x + 0.005], [1.45, x - 0.005, x + 0.005]], trim, 0.011, CHEST)
		CharLook.Outfit.PUFFER:
			for y: float in [1.1, 1.2, 1.3]:
				_panel(rows, [[y, -0.11, 0.11], [y + 0.012, -0.11, 0.11]], dark, 0.008)
			_panel(rows, [[low, -0.007, 0.007], [1.2, -0.007, 0.007], [1.45, -0.007, 0.007]], trim, 0.011)
		CharLook.Outfit.APRON:
			var cloth := trim
			_panel(rows, [[1.16, -0.085, 0.085], [1.36, -0.05, 0.05]], cloth, 0.009, CHEST)
			_panel(rows, [[0.76, -0.1, 0.1], [0.98, -0.12, 0.12], [1.12, -0.09, 0.09]], cloth, 0.028, HIPS)
		CharLook.Outfit.WORK:
			for y: float in [1.12, 1.25]:
				_panel(rows, [[y, -0.14, 0.14], [y + 0.035, -0.14, 0.14]], Color("e2e2cd"), 0.008)
		CharLook.Outfit.TRACK:
			_panel(rows, [[low, -0.006, 0.006], [1.3, -0.006, 0.006], [1.47, -0.006, 0.006]], trim, 0.009)
		CharLook.Outfit.TANK, CharLook.Outfit.DRESS:
			_panel(rows, [[1.33, -0.012, 0.012], [1.45, -0.05, 0.05]], l.skin, 0.008, CHEST)
		CharLook.Outfit.KNIT:
			_profile(CHEST, 0, [[1.45, 0.082, 0.08, 0.09], [1.515, 0.064, 0.066, 0.074]], jacket.lightened(0.1), 10)
		_:
			var shirt := trim if l.outfit == CharLook.Outfit.SUIT or l.lower == CharLook.Lower.COAT else Color("d9d3c4").lerp(l.pack_color, 0.45)
			if open or l.outfit == CharLook.Outfit.SUIT:
				var bottom := 1.2 if l.outfit == CharLook.Outfit.SUIT else maxf(low, 1.0)
				_panel(rows, [[bottom, -0.02 - lean_of(l), 0.026], [bottom + 0.03, -0.024, 0.03], [1.2, -0.04, 0.04], [1.33, -0.062, 0.062], [1.455, -0.05, 0.05]], shirt, 0.008)
				for edge: float in [-1.0, 1.0]:
					_panel(rows, [[1.2, edge * 0.038, edge * 0.048], [1.33, edge * 0.058, edge * 0.104], [1.4, edge * 0.056, edge * 0.078], [1.47, edge * 0.042, edge * 0.074]], jacket.lightened(0.1), 0.012)
				if l.outfit == CharLook.Outfit.SUIT:
					_panel(rows, [[1.2, -0.012, 0.012], [1.34, -0.022, 0.022], [1.43, -0.01, 0.01]], Color("8c343d"), 0.016, CHEST)
				elif not coat:
					_panel(rows, [[low, 0.03, 0.04], [1.19, 0.04, 0.05]], dark, 0.011)
			else:
				_panel(rows, [[low, -0.006, 0.006], [1.18, -0.006, 0.006], [1.44, -0.006, 0.006]], dark, 0.009)
				for y: float in [1.09, 1.2, 1.31]:
					_slab(SPINE, Vector3(0.022, y, _surface_z(rows, 0.022, y) - 0.012), Vector3(0.018, 0.018, 0.012), trim)
	for edge: float in [-1.0, 1.0]:
		var x := edge * (waist * 0.62)
		_panel(rows, [[1.045, x - 0.034, x + 0.034], [1.062, x - 0.034, x + 0.034]], dark, 0.009)
	if l.outfit == CharLook.Outfit.HOODIE or l.outfit == CharLook.Outfit.PUFFER and l.hair_style != CharLook.Hair.HOOD:
		if l.hair_style != CharLook.Hair.HOOD:
			_profile(CHEST, 0, [[1.3, 0.05, -0.1, 0.15], [1.385, 0.11, -0.08, 0.18], [1.47, 0.12, -0.05, 0.158], [1.5, 0.08, -0.02, 0.11]], jacket.darkened(0.08), 10)
			_profile(CHEST, 0, [[1.34, 0.008, -0.17, 0.184], [1.46, 0.011, -0.15, 0.168]], dark, 4)
	elif l.outfit == CharLook.Outfit.FUR:
		_profile(CHEST, 0, [[1.41, 0.13, 0.104, 0.11], [1.475, 0.116, 0.092, 0.11], [1.515, 0.074, 0.066, 0.078]], Color("d5bd98"), 10)
	else:
		_profile(CHEST, 0, [[1.462, 0.09, 0.077, 0.088], [1.508, 0.062, 0.058, 0.072]], dark, 10)
	if not coat and l.lower != CharLook.Lower.SKIRT:
		_profile(HIPS, 0, [[0.978, hip * 0.95 + 0.006, m["belly"] + 0.008, float(m["butt"]) * 0.82 + 0.014], [1.0, hip * 0.93 + 0.006, m["belly"] + 0.008, float(m["butt"]) * 0.8 + 0.014]], l.trousers.darkened(0.45), 12)
	if (l.extra & CharLook.EXTRA_SCARF) != 0:
		var wool := l.hat.lightened(0.22)
		_profile(CHEST, 0, [[1.448, 0.086, 0.092, 0.098], [1.488, 0.092, 0.098, 0.1], [1.53, 0.064, 0.072, 0.074]], wool, 10)
		_panel(rows, [[1.19, side * 0.026, side * 0.086], [1.33, side * 0.03, side * 0.082], [1.47, side * 0.02, side * 0.07]], wool.darkened(0.1), 0.022, CHEST)


static func lean_of(l: CharLook) -> float:
	return float(l.face % 3) * 0.008


func _limbs(l: CharLook, side: int) -> void:
	var leg := ULEG_L if side < 0 else ULEG_R
	var arm := UARM_L if side < 0 else UARM_R
	var m := _shape(l)
	var x := hip_x(l) * side
	var t := l.limbs
	var heavy := l.belly * 0.012
	var bare_legs := l.lower == CharLook.Lower.SKIRT or l.shorts
	var fabric := l.skin if bare_legs else l.trousers
	_flex_on = true
	var butt: float = m["butt"]
	var thigh := (0.083 if l.fem else 0.079) * t + heavy
	var rows := [[0.072, 0.03 * t, 0.032, 0.038],
		[0.13, 0.033 * t, 0.033, 0.042],
		[0.235, 0.044 * t, 0.038, 0.07, side * 0.004],
		[0.335, 0.057 * t, 0.042, 0.092, side * 0.008],
		[0.43, 0.047 * t, 0.046, 0.054, side * 0.003],
		[0.5, 0.044 * t + heavy, 0.062, 0.038],
		[0.56, 0.05 * t + heavy, 0.056, 0.05],
		[0.68, 0.066 * t + heavy, 0.082, 0.07, side * 0.002],
		[0.8, thigh, 0.092, 0.09, side * 0.006],
		[0.875, thigh * 0.98, 0.08, butt * 0.8, side * 0.004],
		[0.93, 0.064 * t, 0.06, butt * 0.62]]
	if not bare_legs:
		var loose := 0.009 if l.outfit != CharLook.Outfit.TRACK else 0.016
		for row: Array in rows:
			row[1] += loose if float(row[0]) < 0.6 else 0.004
			row[2] += loose * 0.6
			row[3] += loose * 0.5
	_profile(leg, x, rows, fabric)
	if l.shorts:
		_profile(leg, x, [[0.56, 0.064 * t + heavy, 0.072, 0.064], [0.6, 0.07 * t + heavy, 0.08, 0.072],
			[0.8, thigh + 0.008, 0.1, 0.098, side * 0.006], [0.875, thigh + 0.004, 0.088, butt * 0.8 + 0.006, side * 0.004],
			[0.93, 0.066 * t, 0.064, butt * 0.64]], l.trousers)
	elif not bare_legs:
		var gather := func(p: Vector3, unit: Vector3, k: int) -> Vector3:
			p.y += sin(atan2(unit.z, unit.x) * 3.0 + side * 1.3 + k * 2.1) * 0.009
			return p
		_profile(leg, x, [[0.068, 0.047 * t, 0.05, 0.05], [0.102, 0.055 * t, 0.058, 0.062], [0.126, 0.043 * t, 0.044, 0.05],
			[0.152, 0.05 * t, 0.05, 0.058], [0.185, 0.044 * t, 0.044, 0.056]], l.trousers.darkened(0.08), 8, 1.0, gather)
	_flex_on = false
	_shoe(l, leg + 2, x, side)
	var a := side * shoulder_x(l)
	var wrist := side * 0.017
	_flex_on = true
	var arm_t := t + l.belly * 0.12 - (0.08 if l.fem else 0.0)
	var rolled := (l.extra & CharLook.EXTRA_ROLLED) != 0 and not l.short_sleeves
	var cuff := 1.262 if l.short_sleeves else (1.1 if rolled else 0.9)
	var skin := [[0.838, 0.021 * arm_t, 0.026, 0.022, wrist], [0.93, 0.029 * arm_t, 0.036, 0.03, wrist]]
	if l.short_sleeves or rolled:
		skin.append_array([[1.035, 0.041 * arm_t, 0.044, 0.042, side * 0.013], [1.11, 0.032 * arm_t, 0.031, 0.044, side * 0.01],
			[1.19, 0.039 * arm_t, 0.042, 0.043], [1.3, 0.046 * arm_t, 0.049, 0.05]])
	_profile(arm, a, skin, l.skin)
	var sleeve := []
	if cuff < 1.0:
		sleeve.append_array([[cuff, 0.032 * arm_t, 0.036, 0.034, wrist], [0.99, 0.045 * arm_t, 0.047, 0.047, side * 0.014]])
	if cuff < 1.2:
		sleeve.append_array([[maxf(cuff, 1.085), 0.044 * arm_t, 0.042, 0.06, side * 0.01], [1.135, 0.042 * arm_t, 0.04, 0.062, side * 0.01]])
	sleeve.append_array([[maxf(cuff, 1.21), 0.047 * arm_t, 0.05, 0.052], [1.3, 0.056 * arm_t, 0.062, 0.058, side * 0.004],
		[1.37, 0.062 * arm_t, 0.068, 0.068, side * 0.002], [1.42, 0.053 * arm_t, 0.06, 0.064, -side * 0.012],
		[1.452, 0.038 * arm_t, 0.044, 0.05, -side * 0.038]])
	_profile(arm, a, sleeve, l.jacket)
	var end: Array = sleeve[0]
	_profile(arm, a + (float(end[4]) if end.size() > 4 else 0.0), [[cuff - 0.012, float(end[1]) + 0.004, float(end[2]) + 0.004, float(end[3]) + 0.003],
		[cuff + 0.022, float(end[1]) + 0.006, float(end[2]) + 0.006, float(end[3]) + 0.005]], l.jacket.darkened(0.25 if not rolled else 0.08))
	_hand(l, arm + 2, a + wrist, side)
	if l.bag and l.carry == CharLook.Carry.NONE and side < 0:
		_detail(arm + 2, Vector3(a, 0.609, 0), Vector3(0.089, 0.247, 0.271), l.bag_color, 0.43)
		_detail(arm + 2, Vector3(a, 0.733, 0), Vector3(0.015, 0.101, 0.128), l.bag_color.darkened(0.31))


func _hand(l: CharLook, bone: int, x: float, side: int) -> void:
	var k := 0.93 if l.fem else 1.08
	var skin := l.skin
	_flex_on = true
	_profile(bone, x, [[0.775, 0.017 * k, 0.046 * k, 0.026 * k, -side * 0.004], [0.81, 0.022 * k, 0.038 * k, 0.034 * k],
		[0.853, 0.019 * k, 0.025, 0.025]], skin, 8, 0.72)
	_flex_on = false
	for i in 3:
		var z := -0.028 + i * 0.024
		var short := 0.012 * absi(i - 1)
		_profile(bone, x - side * 0.006, [[0.712 + short + i * 0.004, 0.008 * k, 0.009 - z, 0.009 + z, -side * 0.022],
			[0.742 + short * 0.5, 0.011 * k, 0.011 - z, 0.011 + z, -side * 0.01], [0.78, 0.012 * k, 0.012 - z, 0.012 + z]], skin.darkened(0.03 * i), 4)
	_profile(bone, x - side * 0.012, [[0.754, 0.009 * k, 0.07, -0.05], [0.79, 0.013 * k, 0.064, -0.036], [0.825, 0.015 * k, 0.042, -0.012]], skin, 4)


func _shoe(l: CharLook, bone: int, x: float, side: int) -> void:
	var boots := l.foot == CharLook.Foot.BOOTS
	var sandals := l.foot == CharLook.Foot.SANDALS
	var sole := l.shoes.darkened(0.5) if l.shoes.get_luminance() > 0.4 else l.shoes.lightened(0.3)
	_profile(bone, x, [[SHOE_SOLE.x, SHOE_SOLE.y, 0.192, 0.082], [0.026, 0.054, 0.194, 0.083]],
		sole, SHOE_SIDES, 0.74)
	_profile(bone, x, [[0.024, 0.048, 0.184, 0.075], [0.05, 0.047, 0.17, 0.072], [0.07, 0.044, 0.102, 0.064], [0.096, 0.039, 0.044, 0.056]],
		l.skin if sandals else l.shoes, 8, 0.82)
	if sandals:
		for y: float in [-0.12, -0.02]:
			_slab(bone, Vector3(x, 0.058, y), Vector3(0.1, 0.018, 0.026), l.shoes)
	else:
		_profile(bone, x, [[0.024, 0.049, 0.187, -0.12], [0.056, 0.043, 0.166, -0.11]], l.shoes.lightened(0.16), 8, 0.8)
		_slab(bone, Vector3(x, 0.082, -0.066), Vector3(0.036, 0.008, 0.05), sole)
	if boots or l.foot == CharLook.Foot.HEELS:
		_profile(bone, x, [[0.08, 0.052, 0.052, 0.062], [0.17 if boots else 0.1, 0.05 if boots else 0.035, 0.05, 0.062]], l.shoes, 8)


const FACES := [
	[0.064, 0.082, 0.0, 0.0, 1.0, 1.0, 0.0],
	[0.076, 0.086, 0.006, 0.01, 0.9, 1.25, 0.006],
	[0.05, 0.078, 0.012, 0.004, 1.2, 0.85, 0.0],
	[0.07, 0.094, -0.01, -0.006, 0.8, 1.15, -0.002],
	[0.058, 0.076, 0.016, 0.012, 1.3, 1.0, 0.01],
	[0.052, 0.086, -0.006, -0.008, 0.85, 0.9, -0.004],
]


func _at(l: CharLook, x: float, y: float, z: float) -> Vector3:
	return Vector3(x * l.head_size, 1.526 + y * l.head_size, -0.014 + z * l.head_size)


func _ring(l: CharLook, y: float, rx: float, front: float, back: float) -> Array:
	var h := l.head_size
	return [1.526 + y * h, rx * h, front * h + 0.014, back * h - 0.014]


func _bit(l: CharLook, x: float, y: float, z: float, size: Vector3, color: Color) -> void:
	_slab(HEAD, _at(l, x, y, z), size * l.head_size, color)


func _portrait(l: CharLook) -> void:
	_flex_on = false
	var f: Array = FACES[l.face % FACES.size()]
	var jaw: float = f[0] * (0.88 if l.fem else 1.06)
	var cheek: float = f[1] * (0.96 if l.fem else 1.0) + l.belly * 0.006
	var drop: float = f[2]
	var chin: float = f[3]
	var brow: float = f[6]
	var heavy := l.belly * 0.012
	_profile(HEAD, 0, [_ring(l, -drop, 0.022 + heavy, 0.092 + chin, -0.03), _ring(l, 0.018, jaw * 0.8 + heavy, 0.102 + chin, 0.02 + heavy),
		_ring(l, 0.045, jaw + heavy, 0.098, 0.062), _ring(l, 0.082, cheek * 0.95, 0.096, 0.086),
		_ring(l, 0.114, cheek, 0.088, 0.1), _ring(l, 0.142, 0.079, 0.102 + brow, 0.1),
		_ring(l, 0.185, 0.078, 0.092 + brow * 0.5, 0.094), _ring(l, 0.218, 0.058, 0.07, 0.072), _ring(l, 0.234, 0.026, 0.034, 0.038)], l.skin, 12, 0.9)
	var long: float = f[4]
	var wide: float = f[5]
	_profile(HEAD, 0, [_ring(l, 0.064, 0.015 * wide, 0.112 + chin * 0.3, -0.07), _ring(l, 0.079, 0.012 * wide, 0.092 + 0.028 * long, -0.07),
		_ring(l, 0.12, 0.006, 0.104, -0.07)], l.skin.darkened(0.05), 6)
	var iris := Color("33302e") if l.skin.get_luminance() < 0.5 or l.face % 3 == 0 else (Color("46688c") if l.face % 3 == 1 else Color("5a4a30"))
	var lid := Color(l.skin.r * 0.93, l.skin.g * 0.9, l.skin.b * 0.88, LID_A)
	var lip := l.skin.darkened(0.3).lerp(Color("a8544c"), 0.55 if l.fem else 0.2)
	var brows := l.hair.darkened(0.25) if l.age < 0.72 else l.hair.darkened(0.05)
	for side: float in [-1.0, 1.0]:
		_bit(l, side * 0.033, 0.115, -0.097, Vector3(0.024, 0.013, 0.008), Color("d6d0c6"))
		_bit(l, side * 0.031, 0.114, -0.1015, Vector3(0.011, 0.012, 0.005), iris)
		_bit(l, side * 0.033, 0.1262, -0.1015, Vector3(0.028, 0.007, 0.01), lid)
		_bit(l, side * 0.035, 0.14 + side * 0.001 * (l.face - 2), -0.104 - brow, Vector3(0.036, 0.0075 if l.fem else 0.011, 0.012), brows)
		_profile(HEAD, side * (cheek + 0.004) * l.head_size, [_ring(l, 0.078, 0.006, 0.004, 0.022), _ring(l, 0.106, 0.012, 0.012, 0.032), _ring(l, 0.134, 0.009, 0.002, 0.034)], l.skin.darkened(0.07), 6)
	var mouth := (l.face % 3 - 1) * 0.003
	_bit(l, 0, 0.043, -0.1 - chin * 0.5, Vector3(0.038 + mouth * 2.0, 0.007, 0.008), lip.darkened(0.2))
	_bit(l, mouth, 0.034, -0.099 - chin * 0.6, Vector3(0.028, 0.008, 0.008), lip)
	var hair := l.hair
	if l.beard == CharLook.Beard.MOUSTACHE:
		for side: float in [-1.0, 1.0]:
			_bit(l, side * 0.018, 0.054 - (0.008 if l.face % 2 == 0 else 0.0) * absf(side), -0.108 - chin * 0.4, Vector3(0.036, 0.014, 0.012), hair)
		if l.face % 2 == 0:
			for side: float in [-1.0, 1.0]:
				_bit(l, side * 0.033, 0.036, -0.103, Vector3(0.011, 0.03, 0.01), hair)
	elif l.beard == CharLook.Beard.FULL:
		var drop_beard := 0.01 + 0.01 * float(l.face % 3)
		_profile(HEAD, 0, [_ring(l, -drop - drop_beard, 0.026, 0.09, -0.05), _ring(l, 0.006, jaw * 0.86, 0.114 + chin, 0.0),
			_ring(l, 0.03, jaw + 0.008, 0.105, 0.05), _ring(l, 0.05, jaw + 0.004, 0.06, 0.066)], hair, 10)
		_bit(l, 0, 0.054, -0.106, Vector3(0.062, 0.013, 0.014), hair.darkened(0.08))
		_bit(l, 0, 0.036, -0.112 - chin, Vector3(0.026, 0.007, 0.006), lip)
	elif l.beard == CharLook.Beard.STUBBLE:
		_profile(HEAD, 0, [_ring(l, -drop + 0.001, 0.025, 0.094 + chin, -0.028), _ring(l, 0.02, jaw * 0.8 + 0.002, 0.104 + chin, 0.022),
			_ring(l, 0.033, jaw * 0.9, 0.101, 0.04)], l.skin.lerp(hair, 0.3), 12, 0.9)
	if l.age > 0.72:
		for side: float in [-1.0, 1.0]:
			_bit(l, side * 0.033, 0.058, -0.096, Vector3(0.005, 0.024, 0.004), l.skin.darkened(0.1))
	if l.specs != CharLook.Specs.NONE:
		var frame := Color("29252a") if l.face % 2 == 0 else Color("7a5a3a")
		var tall := 0.024 if l.face % 3 == 0 else 0.032
		for side: float in [-1.0, 1.0]:
			if l.specs == CharLook.Specs.DARK:
				_bit(l, side * 0.034, 0.115, -0.112, Vector3(0.046, tall, 0.006), Color("1c1e26"))
			for y: float in [-0.5, 0.5]:
				_bit(l, side * 0.034, 0.115 + y * tall, -0.114, Vector3(0.05, 0.005, 0.006), frame)
			for edge: float in [-0.024, 0.024]:
				_bit(l, side * 0.034 + edge, 0.115, -0.114, Vector3(0.005, tall, 0.006), frame)
			_bit(l, side * (cheek + 0.001), 0.118, -0.05, Vector3(0.005, 0.006, 0.115), frame)
		_bit(l, 0, 0.122, -0.115, Vector3(0.022, 0.005, 0.005), frame)


func _scalp(l: CharLook, color: Color, grow: float, hairline: float, sides: float, nape: float, part := 0.0, top := 0.0, mess := 0.0) -> void:
	var f: Array = FACES[l.face % FACES.size()]
	var cheek: float = f[1] * (0.96 if l.fem else 1.0) + l.belly * 0.006
	var h := l.head_size
	var rows := [_ring(l, nape, cheek * 0.9 + grow, 0.05, 0.088 + grow), _ring(l, 0.09, cheek + grow, 0.085 + grow, 0.102 + grow),
		_ring(l, 0.142, 0.079 + grow, 0.104 + grow, 0.102 + grow), _ring(l, 0.186, 0.079 + grow, 0.094 + grow, 0.096 + grow),
		_ring(l, 0.222 + top * 0.5, 0.062 + grow, 0.076 + grow, 0.078 + grow), _ring(l, 0.244 + grow * 0.6 + top, 0.028, 0.034, 0.042)]
	var cut := func(p: Vector3, unit: Vector3, k: int) -> Vector3:
		var rel := (p.y - 1.526) / h
		var front := clampf(-unit.z, 0.0, 1.0)
		var line := lerpf(nape, sides, clampf(1.0 - unit.z, 0.0, 1.0))
		line = lerpf(line, hairline + unit.x * part, smoothstep(0.35, 0.82, front))
		if rel < line and unit.z < 0.55:
			p.y = 1.526 + line * h
			var tuck := 0.86
			p.x *= tuck
			p.z = lerpf(p.z, -0.014, 0.1)
		if mess > 0.0:
			var bump := 1.0 + mess * sin(atan2(unit.z, unit.x) * 6.0 + k * 2.4)
			p.x *= bump
			p.z *= bump
			p.y += mess * 0.09 * sin(unit.x * 9.0 + unit.z * 7.0 + k)
		return p
	_profile(HEAD, 0, rows, color, 14 if mess > 0.0 else 12, 0.9, cut)


func _hang(l: CharLook, color: Color, bottom: float, width: float, depth: float) -> void:
	var wave := func(p: Vector3, unit: Vector3, k: int) -> Vector3:
		if k == 0:
			p.y += sin(atan2(unit.z, unit.x) * 5.0 + l.face) * 0.018
		if unit.z < -0.05:
			p.z = lerpf(p.z, 0.03, 0.9)
		return p
	_profile(HEAD, 0, [_ring(l, bottom, width, 0.02, depth + 0.012), _ring(l, bottom * 0.4, width * 0.94, 0.03, depth + 0.026),
		_ring(l, 0.08, 0.098, 0.04, depth + 0.02), _ring(l, 0.18, 0.09, 0.05, 0.105)], color, 12, 0.85, wave)


func _hairdo(l: CharLook) -> void:
	_flex_on = false
	var h := l.hair_style
	var c := l.hair
	var hat := l.hat
	var part := 0.03 * (1.0 if l.face % 2 == 0 else -1.0)
	var balding := h == CharLook.Hair.BALD
	if balding:
		if l.age > 0.35 or l.face % 2 == 0:
			var ring := func(p: Vector3, unit: Vector3, k: int) -> Vector3:
				if unit.z < -0.25:
					p.x *= 0.82
					p.z = lerpf(p.z, -0.014, 0.35)
				return p
			_profile(HEAD, 0, [_ring(l, 0.07, 0.084, 0.06, 0.102), _ring(l, 0.12, 0.09, 0.08, 0.112), _ring(l, 0.158, 0.082, 0.07, 0.106)], c, 12, 0.9, ring)
		return
	var covered := h >= CharLook.Hair.BEANIE or h == CharLook.Hair.CAP or h == CharLook.Hair.HAT
	if covered:
		if h != CharLook.Hair.HOOD and h != CharLook.Hair.SCARF:
			_scalp(l, c, 0.004, 0.165, 0.095, 0.045, part)
			if l.fem:
				_hang(l, c, -0.05 - 0.03 * float(l.face % 3), 0.102, 0.1)
	else:
		match h:
			CharLook.Hair.SHORT:
				_scalp(l, c, 0.011, 0.19 + 0.004 * float(l.face % 3), 0.11, 0.05, part, 0.008, 0.015)
			CharLook.Hair.BUZZ:
				_scalp(l, c.lerp(l.skin, 0.4), 0.0025, 0.19, 0.11, 0.055)
			CharLook.Hair.COMB:
				_scalp(l, c, 0.01, 0.205, 0.108, 0.05, 0.0, 0.035)
			CharLook.Hair.MOHAWK:
				_scalp(l, c.lerp(l.skin, 0.5), 0.0025, 0.19, 0.12, 0.07)
				for i in 6:
					var a := -0.95 + i * 0.42
					_detail(HEAD, _at(l, 0, 0.1 + cos(a) * 0.17, sin(a) * 0.12), Vector3(0.028, 0.09, 0.062) * l.head_size, c)
			CharLook.Hair.CURLS:
				_scalp(l, c, 0.03, 0.17, 0.08, 0.03, part, 0.02, 0.11)
			CharLook.Hair.LONG, CharLook.Hair.STRAIGHT:
				_scalp(l, c, 0.014, 0.172, 0.07, 0.04, part * 1.6, 0.008)
				_hang(l, c, -0.11 if h == CharLook.Hair.LONG else -0.17, 0.118, 0.09)
				for side: float in [-1.0, 1.0]:
					_profile(HEAD, side * 0.088 * l.head_size, [_ring(l, -0.05, 0.012, 0.02, 0.03), _ring(l, 0.08, 0.016, 0.036, 0.05), _ring(l, 0.16, 0.012, 0.045, 0.05)], c, 6)
			CharLook.Hair.MULLET:
				_scalp(l, c, 0.012, 0.19, 0.12, 0.03, part, 0.01, 0.02)
				_hang(l, c, -0.07, 0.07, 0.09)
			CharLook.Hair.BUN:
				_scalp(l, c, 0.009, 0.19, 0.095, 0.05, part)
				_profile(HEAD, 0, [_ring(l, 0.14, 0.03, -0.09, 0.14), _ring(l, 0.176, 0.056, -0.07, 0.17), _ring(l, 0.214, 0.052, -0.072, 0.166), _ring(l, 0.24, 0.024, -0.09, 0.13)], c.darkened(0.06), 10)
			CharLook.Hair.PONY:
				_scalp(l, c, 0.009, 0.19, 0.095, 0.05, part)
				_profile(HEAD, 0, [_ring(l, -0.09, 0.012, -0.15, 0.17), _ring(l, 0.0, 0.034, -0.13, 0.19), _ring(l, 0.09, 0.042, -0.11, 0.19),
					_ring(l, 0.165, 0.026, -0.09, 0.14)], c, 8)
				_bit(l, 0, 0.165, 0.116, Vector3(0.05, 0.024, 0.04), hat)
			CharLook.Hair.BRAID:
				_scalp(l, c, 0.012, 0.185, 0.08, 0.05, part)
				for i in 7:
					_detail(HEAD, _at(l, 0.014 * cos(i * PI), 0.07 - i * 0.042, 0.12 + 0.008 * i), Vector3(0.052 - i * 0.003, 0.056, 0.044) * l.head_size, c.lightened(0.06 * (i % 2)))
			CharLook.Hair.LOCKS:
				_scalp(l, c, 0.016, 0.175, 0.09, 0.05, 0.0, 0.015, 0.08)
				for i in 9:
					var a := -0.35 + i * 0.46
					_profile(HEAD, cos(a) * 0.092 * l.head_size, [_ring(l, -0.1 + 0.03 * (i % 3), 0.012, -sin(a) * 0.09 + 0.012, sin(a) * 0.09 + 0.012),
						_ring(l, 0.13, 0.017, -sin(a) * 0.09 + 0.017, sin(a) * 0.09 + 0.017)], c.lightened(0.06 * (i % 2)), 4)
		return
	match h:
		CharLook.Hair.CAP, CharLook.Hair.BACKWARD:
			var z := -1.0 if h == CharLook.Hair.CAP else 1.0
			_profile(HEAD, 0, [_ring(l, 0.156, 0.092, 0.112, 0.112), _ring(l, 0.2, 0.089, 0.104, 0.106), _ring(l, 0.242, 0.066, 0.076, 0.08), _ring(l, 0.262, 0.02, 0.026, 0.03)], hat, 12)
			_profile(HEAD, 0, [_ring(l, 0.156, 0.058, -z * 0.09 + (0.0 if z > 0 else 0.078), z * 0.09 + (0.078 if z > 0 else 0.0)),
				_ring(l, 0.166, 0.058, -z * 0.09 + (0.0 if z > 0 else 0.074), z * 0.09 + (0.074 if z > 0 else 0.0))], hat.darkened(0.2), 8)
		CharLook.Hair.HAT:
			_profile(HEAD, 0, [_ring(l, 0.17, 0.135, 0.16, 0.15), _ring(l, 0.178, 0.13, 0.152, 0.144)], hat.darkened(0.18), 14)
			_profile(HEAD, 0, [_ring(l, 0.176, 0.091, 0.11, 0.11), _ring(l, 0.19, 0.089, 0.108, 0.108)], hat.darkened(0.4), 12)
			_profile(HEAD, 0, [_ring(l, 0.188, 0.087, 0.105, 0.105), _ring(l, 0.25, 0.072, 0.084, 0.09), _ring(l, 0.262, 0.036, 0.04, 0.044)], hat, 12)
		CharLook.Hair.BEANIE:
			_profile(HEAD, 0, [_ring(l, 0.148, 0.093, 0.114, 0.114), _ring(l, 0.174, 0.094, 0.115, 0.115)], hat.darkened(0.14), 12)
			_profile(HEAD, 0, [_ring(l, 0.172, 0.088, 0.108, 0.108), _ring(l, 0.22, 0.078, 0.09, 0.098), _ring(l, 0.254, 0.048, 0.05, 0.078), _ring(l, 0.268, 0.016, 0.01, 0.06)], hat, 12)
		CharLook.Hair.FLAT:
			_profile(HEAD, 0, [_ring(l, 0.162, 0.091, 0.11, 0.11), _ring(l, 0.196, 0.104, 0.132, 0.11), _ring(l, 0.222, 0.082, 0.11, 0.086), _ring(l, 0.232, 0.03, 0.05, 0.03)], hat, 12)
			_profile(HEAD, 0, [_ring(l, 0.165, 0.058, 0.152, -0.07), _ring(l, 0.176, 0.056, 0.148, -0.07)], hat.darkened(0.25), 8)
		CharLook.Hair.BUCKET:
			_profile(HEAD, 0, [_ring(l, 0.142, 0.124, 0.144, 0.142), _ring(l, 0.182, 0.092, 0.11, 0.11)], hat.darkened(0.15), 14)
			_profile(HEAD, 0, [_ring(l, 0.178, 0.09, 0.108, 0.108), _ring(l, 0.23, 0.078, 0.092, 0.094), _ring(l, 0.248, 0.04, 0.046, 0.048)], hat, 12)
		CharLook.Hair.HARD:
			_profile(HEAD, 0, [_ring(l, 0.166, 0.112, 0.138, 0.13), _ring(l, 0.178, 0.108, 0.132, 0.124)], hat, 14)
			_profile(HEAD, 0, [_ring(l, 0.176, 0.096, 0.114, 0.114), _ring(l, 0.226, 0.086, 0.1, 0.102), _ring(l, 0.262, 0.05, 0.062, 0.064), _ring(l, 0.272, 0.016, 0.022, 0.022)], hat, 12)
			_bit(l, 0, 0.262, 0, Vector3(0.026, 0.022, 0.13), hat.lightened(0.25))
		CharLook.Hair.USHANKA:
			_profile(HEAD, 0, [_ring(l, 0.152, 0.102, 0.12, 0.12), _ring(l, 0.21, 0.108, 0.124, 0.126), _ring(l, 0.246, 0.07, 0.08, 0.082)], hat, 12)
			_bit(l, 0, 0.178, -0.12, Vector3(0.13, 0.05, 0.02), hat.lightened(0.3))
			for side: float in [-1.0, 1.0]:
				_profile(HEAD, side * 0.092 * l.head_size, [_ring(l, 0.035, 0.014, 0.02, 0.028), _ring(l, 0.165, 0.022, 0.05, 0.056)], hat.lightened(0.2), 8)
		CharLook.Hair.HOOD, CharLook.Hair.SCARF:
			var tied := h == CharLook.Hair.SCARF
			var room := 0.0 if tied else 0.014
			var cowl := func(p: Vector3, unit: Vector3, k: int) -> Vector3:
				if unit.z < -0.3 and k < 4:
					p.z = lerpf(p.z, 0.02, 0.88)
					p.x *= 1.04
				return p
			_profile(HEAD, 0, [_ring(l, -0.05 if tied else -0.08, 0.07, 0.07, 0.09), _ring(l, 0.04, 0.1 + room, 0.09, 0.118 + room),
				_ring(l, 0.13, 0.102 + room, 0.11, 0.126 + room), _ring(l, 0.196, 0.094 + room, 0.116, 0.116 + room),
				_ring(l, 0.244 + room, 0.066, 0.084, 0.09), _ring(l, 0.262 + room, 0.02, 0.03, 0.05 + room * 3.0)], hat, 14, 0.9, cowl)
			if tied:
				_detail(HEAD, _at(l, 0, -0.035, -0.082), Vector3(0.056, 0.036, 0.036), hat.lightened(0.2))
				for side: float in [-1.0, 1.0]:
					_bit(l, side * 0.022, -0.068, -0.084, Vector3(0.018, 0.05, 0.014), hat)
			else:
				_scalp(l, c, 0.006, 0.19, 0.1, 0.07, part)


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

