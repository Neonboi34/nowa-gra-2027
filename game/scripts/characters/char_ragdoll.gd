class_name CharRagdoll
extends Node3D

signal settled

const LAYER := 16
const GROUND_LAYER := 32
const MAX_ACTIVE := 10
const FLEX_PAIRS := [[P_ULEG_L, P_LLEG_L, 0.8, 1.0], [P_ULEG_R, P_LLEG_R, 0.7, 1.0], [P_UARM_L, P_LARM_L, 0.5, -1.0], [P_UARM_R, P_LARM_R, 0.6, -1.0]]
const SPLAY_PAIRS := [[P_CHEST, P_UARM_L, -1.0, 0.8], [P_CHEST, P_UARM_R, 1.0, 0.8], [P_PELVIS, P_ULEG_L, -1.0, 0.18], [P_PELVIS, P_ULEG_R, 1.0, 0.18]]
const MAX_SPIN := 12.0
const MAX_SPEED := 22.0
const PART_DAMP := [2.0, 2.0, 3.0, 3.5, 4.0, 3.5, 4.0, 3.0, 3.5, 3.0, 3.5]
const GRID := 17
const BEND_SIGN := 1.0

enum { P_PELVIS, P_CHEST, P_HEAD, P_UARM_L, P_LARM_L, P_UARM_R, P_LARM_R, P_ULEG_L, P_LLEG_L, P_ULEG_R, P_LLEG_R, P_COUNT }

const PART_BONE := [CharMesh.HIPS, CharMesh.CHEST, CharMesh.HEAD, CharMesh.UARM_L, CharMesh.LARM_L, CharMesh.UARM_R, CharMesh.LARM_R,
	CharMesh.ULEG_L, CharMesh.LLEG_L, CharMesh.ULEG_R, CharMesh.LLEG_R]
const BONE_PART := [P_PELVIS, P_PELVIS, P_CHEST, P_HEAD, P_HEAD, P_CHEST, P_UARM_L, P_LARM_L, P_LARM_L, P_CHEST, P_UARM_R, P_LARM_R, P_LARM_R,
	P_ULEG_L, P_LLEG_L, P_LLEG_L, P_ULEG_R, P_LLEG_R, P_LLEG_R]
const MASS := [14.0, 18.0, 5.0, 2.5, 2.0, 2.5, 2.0, 8.0, 5.0, 8.0, 5.0]
const JOINTS := [
	[P_PELVIS, P_CHEST, CharMesh.CHEST, -0.9, 0.3, -0.5, 0.5, -0.4, 0.4],
	[P_CHEST, P_HEAD, CharMesh.NECK, -0.8, 0.6, -1.1, 1.1, -0.5, 0.5],
	[P_CHEST, P_UARM_L, CharMesh.UARM_L, -0.9, 2.8, -0.9, 0.9, -2.6, 0.3],
	[P_UARM_L, P_LARM_L, CharMesh.LARM_L, 0.0, 2.4, -0.03, 0.03, -0.03, 0.03],
	[P_CHEST, P_UARM_R, CharMesh.UARM_R, -0.9, 2.8, -0.9, 0.9, -0.3, 2.6],
	[P_UARM_R, P_LARM_R, CharMesh.LARM_R, 0.0, 2.4, -0.03, 0.03, -0.03, 0.03],
	[P_PELVIS, P_ULEG_L, CharMesh.ULEG_L, -0.4, 1.7, -0.35, 0.35, -0.8, 0.15],
	[P_ULEG_L, P_LLEG_L, CharMesh.LLEG_L, -2.3, 0.0, -0.03, 0.03, -0.03, 0.03],
	[P_PELVIS, P_ULEG_R, CharMesh.ULEG_R, -0.4, 1.7, -0.35, 0.35, -0.15, 0.8],
	[P_ULEG_R, P_LLEG_R, CharMesh.LLEG_R, -2.3, 0.0, -0.03, 0.03, -0.03, 0.03],
]

static var active: Array = []
static var _pmat: PhysicsMaterial

var parts: Array[RigidBody3D] = []
var t0 := Transform3D.IDENTITY
var age := 0.0
var done := false

var _off: Array[Transform3D] = []
var _g: Array[Transform3D] = []
var _calm := 0.0
var _ground: StaticBody3D
var _hmap: HeightMapShape3D
var _ground_c := Vector2(INF, INF)
var _ignore: PhysicsBody3D
var _ignore_t := 0.0
var _rails: Array[StaticBody3D] = []


static func create(body: CharBody, vel: Vector3, push: Vector3, hit_y: float, lift: float, ignore: PhysicsBody3D) -> CharRagdoll:
	while active.size() >= MAX_ACTIVE:
		var old: Variant = active.pop_front()
		if is_instance_valid(old):
			(old as CharRagdoll).finish()
	var r := CharRagdoll.new()
	r.top_level = true
	body.add_child(r)
	r.global_transform = Transform3D.IDENTITY
	r._build(body, vel, push, hit_y, lift, ignore)
	active.append(r)
	return r


static func _mat() -> PhysicsMaterial:
	if _pmat == null:
		_pmat = PhysicsMaterial.new()
		_pmat.friction = 1.2
		_pmat.bounce = 0.0
	return _pmat


func _exit_tree() -> void:
	active.erase(self)


func _shape_for(p: int, l: CharLook, s: float) -> Array:
	var hs := l.head_size
	match p:
		P_PELVIS:
			var b := BoxShape3D.new()
			b.size = Vector3(0.31 * l.hips, 0.2, 0.19 + l.belly * 0.05) * s
			return [b, Vector3(0, 0.0, 0) * s]
		P_CHEST:
			var b2 := BoxShape3D.new()
			b2.size = Vector3(0.31 * l.shoulders, 0.25, 0.21 + l.belly * 0.07) * s
			return [b2, Vector3(0, 0.11, 0) * s]
		P_HEAD:
			var sp := SphereShape3D.new()
			sp.radius = 0.095 * hs * s
			return [sp, Vector3(0, 0.095 * hs, 0) * s]
	var c := CapsuleShape3D.new()
	var ln := 0.3
	var rad := 0.048
	match p:
		P_LARM_L, P_LARM_R:
			ln = 0.4
			rad = 0.038
		P_ULEG_L, P_ULEG_R:
			ln = 0.43
			rad = 0.07
		P_LLEG_L, P_LLEG_R:
			ln = 0.425
			rad = 0.048
	c.radius = rad * s * l.limbs
	c.height = maxf(ln * s, c.radius * 2.0 + 0.01)
	return [c, Vector3(0, -ln * 0.5, 0) * s]


func _build(body: CharBody, vel: Vector3, push: Vector3, hit_y: float, lift: float, ignore: PhysicsBody3D) -> void:
	var sk := body.skel
	t0 = sk.global_transform
	var l := body.look
	var s := l.body_scale()
	var jp := CharMesh.joints(l)
	_g.resize(CharMesh.COUNT)
	var cur: Array[Transform3D] = []
	cur.resize(CharMesh.COUNT)
	for b in CharMesh.COUNT:
		cur[b] = t0 * sk.get_bone_global_pose(b)
	for p in P_COUNT:
		var bone: int = PART_BONE[p]
		var rb := RigidBody3D.new()
		rb.mass = MASS[p] * s * s
		rb.collision_layer = LAYER
		rb.collision_mask = 1 | 2 | GROUND_LAYER
		rb.physics_material_override = _mat()
		rb.linear_damp = 0.15
		rb.angular_damp = 1.2
		var sh := _shape_for(p, l, s)
		var cs := CollisionShape3D.new()
		cs.shape = sh[0]
		cs.position = sh[1]
		rb.add_child(cs)
		add_child(rb)
		rb.global_transform = Transform3D(t0.basis, t0 * jp[bone])
		parts.append(rb)
	for j in JOINTS:
		var jt := Generic6DOFJoint3D.new()
		add_child(jt)
		jt.global_transform = Transform3D(t0.basis, t0 * jp[int(j[2])])
		var bend := BEND_SIGN if int(j[1]) in [P_LARM_L, P_LARM_R, P_LLEG_L, P_LLEG_R] else 1.0
		var lo_x := float(j[3]) * bend
		var hi_x := float(j[4]) * bend
		jt.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
		jt.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
		jt.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
		jt.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, minf(lo_x, hi_x))
		jt.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, maxf(lo_x, hi_x))
		jt.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, float(j[5]))
		jt.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, float(j[6]))
		jt.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, float(j[7]))
		jt.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, float(j[8]))
		jt.node_a = jt.get_path_to(parts[int(j[0])])
		jt.node_b = jt.get_path_to(parts[int(j[1])])
	var foot_y := t0.origin.y
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for p in P_COUNT:
		var bone: int = PART_BONE[p]
		var rb := parts[p]
		rb.global_transform = cur[bone]
		var h := cur[bone].origin.y - foot_y
		var w := clampf(1.0 - absf(h / CharLook.VIS - hit_y) / 0.9, 0.3, 1.0)
		if p == P_PELVIS or p == P_CHEST:
			w = maxf(w, 0.85)
		elif p == P_HEAD or p >= P_ULEG_L:
			w *= 0.8
		var up := lift * clampf(1.15 - h / (1.8 * s), 0.2, 1.0)
		rb.linear_velocity = vel + push * w + Vector3.UP * up
		var tumble := Vector3.UP.cross(push) * (0.5 if p == P_CHEST else 0.3) * (1.0 if hit_y > 0.45 else -0.6)
		rb.angular_velocity = tumble + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.5
	_off.resize(CharMesh.COUNT)
	for b in CharMesh.COUNT:
		var p: int = BONE_PART[b]
		_off[b] = cur[PART_BONE[p]].affine_inverse() * cur[b]
	if ignore and is_instance_valid(ignore):
		_ignore = ignore
		_ignore_t = 0.25
		for rb in parts:
			rb.add_collision_exception_with(ignore)
	if ignore is Vehicle and (ignore as Vehicle).two_wheel:
		for node in get_tree().get_nodes_in_group(&"thin_rails"):
			var rail := node as StaticBody3D
			if rail.get_world_3d() == get_world_3d():
				_rails.append(rail)
				for rb in parts:
					rb.add_collision_exception_with(rail)
	_ground = StaticBody3D.new()
	_ground.collision_layer = GROUND_LAYER
	_ground.collision_mask = 0
	_hmap = HeightMapShape3D.new()
	_hmap.map_width = GRID
	_hmap.map_depth = GRID
	var gcs := CollisionShape3D.new()
	gcs.shape = _hmap
	_ground.add_child(gcs)
	add_child(_ground)
	_update_ground()


func _update_ground() -> void:
	var pp := pelvis_pos()
	var c := Vector2(roundf(pp.x), roundf(pp.z))
	if c.distance_to(_ground_c) < 4.0:
		return
	_ground_c = c
	var half := (GRID - 1) / 2
	var data := _hmap.map_data
	data.resize(GRID * GRID)
	for j in GRID:
		for i in GRID:
			data[j * GRID + i] = InteriorState.ground(c.x + float(i - half), c.y + float(j - half)) + 0.04
	_hmap.map_data = data
	_ground.global_position = Vector3(c.x, 0, c.y)


func pelvis_pos() -> Vector3:
	if parts.is_empty():
		return global_position
	return parts[P_PELVIS].global_position


func pelvis_xform() -> Transform3D:
	return parts[P_PELVIS].global_transform


func kick(push: Vector3, hit_y: float) -> void:
	if done:
		return
	var foot_y := t0.origin.y
	for rb in parts:
		var h := rb.global_position.y - foot_y
		var w := clampf(1.0 - absf(h / CharLook.VIS - hit_y) / 0.9, 0.3, 1.0)
		rb.linear_velocity += push * w
		rb.sleeping = false
	_calm = 0.0
	age = minf(age, 5.0)


func apply_pose(sk: Skeleton3D) -> void:
	if done or parts.is_empty():
		return
	var inv := t0.affine_inverse()
	for b in CharMesh.COUNT:
		var p: int = BONE_PART[b]
		var g := inv * (parts[p].global_transform * _off[b])
		_g[b] = g
		var par: int = CharMesh.PARENT[b]
		var local := g if par < 0 else _g[par].affine_inverse() * g
		sk.set_bone_pose_position(b, local.origin)
		sk.set_bone_pose_rotation(b, local.basis.orthonormalized().get_rotation_quaternion())


func _physics_process(delta: float) -> void:
	if done:
		return
	age += delta
	if _ignore_t > 0.0:
		_ignore_t -= delta
		if _ignore_t <= 0.0 and is_instance_valid(_ignore):
			for rb in parts:
				rb.remove_collision_exception_with(_ignore)
	if age >= 1.25 and not _rails.is_empty():
		for rail in _rails:
			if is_instance_valid(rail):
				for rb in parts:
					rb.remove_collision_exception_with(rail)
		_rails.clear()
	if age > 0.25:
		for fp in FLEX_PAIRS:
			var up_p := parts[int(fp[0])]
			var lo_p := parts[int(fp[1])]
			var flex := up_p.global_basis.y.angle_to(lo_p.global_basis.y)
			var tq: Vector3 = up_p.global_basis.x * (float(fp[3]) * clampf(float(fp[2]) - flex, -0.5, 0.5) * lo_p.mass * (14.0 if fp[3] > 0.0 else 8.0))
			lo_p.apply_torque(tq)
			up_p.apply_torque(-tq)
		for sp in SPLAY_PAIRS:
			var par := parts[int(sp[0])]
			var ch := parts[int(sp[1])]
			var ang := float(sp[3])
			var want_dir: Vector3 = par.global_basis * Vector3(float(sp[2]) * sin(ang), -cos(ang), 0.0)
			var tq2: Vector3 = (-ch.global_basis.y).cross(want_dir) * ch.mass * 12.0
			ch.apply_torque(tq2)
			par.apply_torque(-tq2)
	var vmax := 0.0
	var late := age > 1.0
	for rb in parts:
		var lv := rb.linear_velocity
		if lv.length() > MAX_SPEED:
			rb.linear_velocity = lv.limit_length(MAX_SPEED)
		var av := rb.angular_velocity
		if av.length() > MAX_SPIN:
			rb.angular_velocity = av.limit_length(MAX_SPIN)
		if late and lv.length() < 1.2:
			rb.angular_velocity = rb.angular_velocity * (1.0 - minf(delta * 3.0, 0.5))
			rb.linear_velocity = rb.linear_velocity * (1.0 - minf(delta * 1.5, 0.5))
		vmax = maxf(vmax, lv.length() + rb.angular_velocity.length() * 0.1)
	_calm = _calm + delta if vmax < 0.3 else 0.0
	var pp := pelvis_pos()
	if pp.y < InteriorState.ground(pp.x, pp.z) - 1.5:
		finish()
		return
	_update_ground()
	if (_calm > 0.6 and age > 0.8) or age > 8.0:
		finish()


func finish() -> void:
	if done:
		return
	var sk := (get_parent() as CharBody).skel if get_parent() is CharBody else null
	if sk:
		apply_pose(sk)
	done = true
	active.erase(self)
	settled.emit()
	queue_free()
