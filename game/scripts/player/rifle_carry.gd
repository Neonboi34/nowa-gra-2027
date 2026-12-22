extends Node3D

const BACK_AT := Vector3(0.1, -0.16, 0.215)
const BACK_DIR := Vector3(-0.54, 0.84, 0.0)
const SAMPLES := [Vector3(0.0, -0.02, 0.43), Vector3(0.0, -0.01, 0.3), Vector3(0.0, 0.0, 0.15), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -0.15),
	Vector3(0.0, 0.0, -0.29), Vector3(0.0, 0.03, -0.45), Vector3(0.0, 0.05, -0.62), Vector3(0.0, 0.07, -0.83)]
const CLEAR := 0.004
const REACH_END := 0.24
const GRIP_WRIST := Vector3(0.07, 0.041, 0.106)
const GRIP_FINGERS := Vector3(-0.06, -0.35, -0.94)
const FORE_WRIST := Vector3(-0.04, -0.056, -0.27)
const FORE_SLIDE := 0.1
const ARM_REACH := 0.54
const FORE_FINGERS := Vector3(0.5, 0.06, -0.86)
const FEED_FINGERS := Vector3(-0.3, 0.2, -0.93)
const LEVER_HAND := 0.26
const STRAP := [Vector3(-0.19, 0.22, 0.2), Vector3(-0.15, 0.3, 0.07), Vector3(-0.12, 0.27, -0.08), Vector3(-0.05, 0.13, -0.138),
	Vector3(0.07, -0.04, -0.132), Vector3(0.17, -0.19, -0.095), Vector3(0.23, -0.29, 0.04), Vector3(0.24, -0.37, 0.18)]

var body: CharBody
var draw := 0.0
var aim := 0.0
var cycle_t := -1.0
var reloading := false
var one_hand_on := false
var blocked := 0.0
var overhead := false
var focus := 0.0
var focus_point := Vector3.ZERO
var shot_ready := Callable()
var shot_go := Callable()
var _due := false
var _one := 0.0
var _still := 1.0
var owned := false
var unit := 1.0
var model: Node3D
var strap: BoneAttachment3D
var _lever: Node3D
var _dot: Node3D
var _sling: Node3D
var _shell: MeshInstance3D
var _kick := 0.0
var _reload_w := 0.0
var _lag := Vector3.ZERO
var _lag_v := Vector3.ZERO
var _prev_motion := Vector3.ZERO
var _time := 0.0
var _posed := -10
var _lean := 0.0
var _lean_v := 0.0
var _last_draw := 0.0


static func torso_capsule(b: CharBody, scale_by: float) -> Array:
	var radius := 0.0
	for row: Array in CharMesh.torso_rows(b.look):
		if float(row[0]) >= 0.97:
			radius = maxf(radius, (float(row[2]) + float(row[3])) * 0.5)
	var low := b.skel.get_bone_global_pose(CharMesh.HIPS).origin / scale_by
	var chest := b.skel.get_bone_global_pose(CharMesh.CHEST)
	var high := chest.origin / scale_by + chest.basis.y.normalized() * 0.1
	return [low, high, radius]


static func clearance(points: PackedVector3Array, capsule: Array, margin: float) -> Vector3:
	var moved := Vector3.ZERO
	for pass_i in 8:
		var worst := 0.0
		var push := Vector3.ZERO
		for p in points:
			var q := p + moved
			var near := Geometry3D.get_closest_point_to_segment(q, capsule[0], capsule[1])
			var out := q - near
			var deep := float(capsule[2]) + margin - out.length()
			if deep > worst:
				worst = deep
				push = (out.normalized() if out.length() > 0.001 else Vector3.BACK) * deep
		if worst <= 0.0005:
			break
		moved += push
	return moved


static func lever_at(t: float) -> float:
	if t < 0.0:
		return 0.0
	return smoothstep(0.17, 0.34, t) * (1.0 - smoothstep(0.52, 0.72, t))


func setup(b: CharBody, mods: Dictionary = {}) -> void:
	body = b
	unit = body.look.body_scale()
	body.skel.add_child(self)
	body.pose_hook = pose
	strap = BoneAttachment3D.new()
	strap.bone_name = body.skel.get_bone_name(CharMesh.CHEST)
	body.skel.add_child(strap)
	strap.add_child(_strap_mesh())
	_shell = MeshInstance3D.new()
	var round_mesh := CylinderMesh.new()
	round_mesh.top_radius = 0.012
	round_mesh.bottom_radius = 0.012
	round_mesh.height = 0.075
	round_mesh.radial_segments = 8
	var brass := StandardMaterial3D.new()
	brass.albedo_color = RifleMesh.BRASS
	brass.metallic = 0.6
	brass.roughness = 0.3
	round_mesh.material = brass
	_shell.mesh = round_mesh
	_shell.rotation.x = PI * 0.5
	add_child(_shell)
	rebuild(mods)
	visible = false
	strap.visible = false
	_shell.visible = false


func rebuild(mods: Dictionary) -> void:
	if model:
		model.free()
	model = RifleMesh.make(mods)
	add_child(model)
	_lever = model.get_node("Lever")
	_dot = model.get_node_or_null("Optic/Dot")
	_sling = model.get_node_or_null("Sling")


func _strap_mesh() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(RifleMesh.LEATHER)
	for i in STRAP.size() - 1:
		var a: Vector3 = STRAP[i]
		var b: Vector3 = STRAP[i + 1]
		var side := (b - a).cross(Vector3(a.x, 0.0, a.z)).normalized() * 0.017
		var normal := side.cross(b - a).normalized()
		if normal.dot(Vector3(a.x, 0.0, a.z)) < 0.0:
			normal = -normal
		st.set_normal(normal)
		for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
			st.add_vertex(v)
	st.set_material(RifleMesh.material("leather"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.scale = Vector3.ONE * unit
	return mi


func kick() -> void:
	_kick = 1.0


func muzzle_xf() -> Transform3D:
	var xf := body.skel.get_global_transform_interpolated() * transform
	return Transform3D(xf.basis.orthonormalized(), xf * RifleMesh.MUZZLE)


func muzzle() -> Vector3:
	return muzzle_xf().origin


func steady() -> bool:
	return _reload_w < 0.05 and _one < 0.05 and blocked < 0.05


func port() -> Vector3:
	return body.skel.global_transform * (transform * RifleMesh.PORT)


func right_axis() -> Vector3:
	return (body.skel.global_transform.basis * transform.basis.x).normalized()


func set_state(has: bool, motion: Vector3, delta: float) -> void:
	owned = has
	visible = has
	strap.visible = has and draw < 0.35
	motion.y = 0.0
	_lag_v -= (motion - _prev_motion).limit_length(6.0) * 0.07
	_prev_motion = motion
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 0.01)
		_lag_v += (-_lag * 170.0 - _lag_v * 13.0) * dt
		_lag += _lag_v * dt
		left -= dt
	_kick *= exp(-9.0 * delta)


func _process(_delta: float) -> void:
	if not owned:
		_due = false
		return
	var unposed := Engine.get_process_frames() - _posed > 1
	if unposed:
		_place(_back(_bone(CharMesh.CHEST)))
	if unposed and not _due and shot_ready.is_valid() and shot_ready.call():
		kick()
		_due = true
	if _due:
		_due = false
		shot_go.call()


func _bone(i: int) -> Transform3D:
	var t := body.skel.get_bone_global_pose(i)
	t.origin /= unit
	return t


func _place(xf: Transform3D) -> void:
	transform = Transform3D(xf.basis.scaled(Vector3.ONE * unit), xf.origin * unit)


func _turn(i: int, q: Quaternion) -> void:
	body.skel.set_bone_pose_rotation(i, body.skel.get_bone_pose_rotation(i) * q)


func _back(chest: Transform3D) -> Transform3D:
	var z := -BACK_DIR.normalized()
	var x := Vector3(0.0, 0.0, -1.0)
	var basis := Basis(x, z.cross(x).normalized(), z)
	return chest * Transform3D(basis, BACK_AT + _lag * Vector3(1.0, 0.4, 0.6))


func _look(dir: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(dir.normalized()), at)


func _held(chest: Transform3D, s: float) -> Transform3D:
	var low := _look(chest.basis * Vector3(-0.5, -0.2, -0.85), chest * Vector3(0.13, -0.075, -0.22))
	if s <= 0.0:
		return low
	var shoulder := _bone(CharMesh.UARM_R).origin
	var head := _bone(CharMesh.HEAD)
	var eye := head * Vector3(0.0, 0.09, -0.08)
	var grip := Vector3(eye.x + 0.05, eye.y - RifleMesh.SIGHT_Y + 0.045, shoulder.z - 0.33)
	var turn := Basis(Vector3.UP, body._aim_yaw * 0.5) * Basis(Vector3.RIGHT, body._aim_pitch)
	var loose := 1.0 - 0.85 * focus
	var sway := Basis(Vector3.RIGHT, sin(_time * 1.7) * 0.012 * loose) * Basis(Vector3.UP, sin(_time * 1.1) * 0.008 * loose)
	var at := shoulder + turn * (grip - shoulder)
	var basis := turn * sway
	if focus > 0.0:
		var goal := body.skel.global_transform.affine_inverse() * focus_point / unit
		var exact := Basis.looking_at((goal - at - basis.y * RifleMesh.MUZZLE.y).normalized())
		basis = basis.slerp(exact, focus)
	return low.interpolate_with(Transform3D(basis, at), s)


func _stance(k: float) -> void:
	if k <= 0.01 or body.ledge_u >= 0.0 or body.crouch_level() > 0.05:
		return
	var skel := body.skel
	var feet: Array[Transform3D] = [skel.get_bone_global_pose(CharMesh.FOOT_L), skel.get_bone_global_pose(CharMesh.FOOT_R)]
	skel.set_bone_pose_position(CharMesh.HIPS, skel.get_bone_pose_position(CharMesh.HIPS) + Vector3.DOWN * 0.05 * unit * k)
	_turn(CharMesh.HIPS, Quaternion(Vector3.UP, -0.16 * k))
	_turn(CharMesh.SPINE, Quaternion(Vector3.RIGHT, -0.1 * k))
	_turn(CharMesh.CHEST, Quaternion(Vector3.RIGHT, -0.05 * k))
	_turn(CharMesh.HEAD, Quaternion(Vector3.UP, 0.16 * k) * Quaternion(Vector3.RIGHT, 0.06 * k))
	for i in 2:
		var side := i * 2.0 - 1.0
		var at := feet[i].origin + Vector3(side * 0.03, 0.0, -0.13 if i == 0 else 0.09) * unit * k * _still
		body._ik(CharMesh.ULEG_L if i == 0 else CharMesh.ULEG_R, at, Vector3(side * 0.15, 0.0, -1.0), feet[i].basis.get_rotation_quaternion(), false)


func _key(chest: Transform3D, at: Vector3, dir: Vector3, up: Vector3) -> Transform3D:
	return chest * Transform3D(Basis.looking_at(dir.normalized(), up), at)


func _path(chest: Transform3D, held: Transform3D) -> Transform3D:
	if draw <= REACH_END:
		return _back(chest)
	var keys: Array[Transform3D] = [_back(chest),
		_key(chest, Vector3(0.24, 0.06, 0.27), Vector3(-0.25, 1.0, 0.05), Vector3.BACK),
		_key(chest, Vector3(0.36, 0.24, 0.12), Vector3(0.05, 1.0, -0.15), Vector3.BACK),
		_key(chest, Vector3(0.36, 0.08, -0.18), Vector3(-0.15, 0.45, -0.9), Vector3.UP),
		held]
	var times := [REACH_END, 0.45, 0.64, 0.82, 1.0]
	var i := 0
	while i < 3 and draw > float(times[i + 1]):
		i += 1
	var u := clampf((draw - float(times[i])) / (float(times[i + 1]) - float(times[i])), 0.0, 1.0)
	if i == 0:
		u *= u
	var at := keys[i].origin.cubic_interpolate(keys[i + 1].origin, keys[maxi(i - 1, 0)].origin, keys[mini(i + 2, 4)].origin, u)
	var turn := keys[i].basis.get_rotation_quaternion().slerp(keys[i + 1].basis.get_rotation_quaternion(), u)
	return Transform3D(Basis(turn), at)


func _cleared(xf: Transform3D, capsule: Array) -> Transform3D:
	var points := PackedVector3Array()
	for p: Vector3 in SAMPLES:
		points.append(xf * p)
	xf.origin += clearance(points, capsule, CLEAR)
	return xf


func _weigh(dt: float) -> void:
	var goal := sin(PI * draw) if draw < 1.0 else 0.0
	var left := minf(dt, 0.1)
	while left > 0.0:
		var step := minf(left, 0.01)
		_lean_v += ((goal - _lean) * 130.0 - _lean_v * 11.0) * step
		_lean += _lean_v * step
		left -= step
	if draw >= 1.0 and _last_draw < 1.0:
		_lag_v += Vector3(0.0, -0.35, 0.1)
	_last_draw = draw
	_turn(CharMesh.SPINE, Quaternion(Vector3.BACK, 0.055 * _lean))
	_turn(CharMesh.CHEST, Quaternion(Vector3.BACK, 0.04 * _lean) * Quaternion(Vector3.UP, -0.12 * _lean))


func _hold(arm: int, basis: Basis, w: float) -> void:
	if w <= 0.0:
		return
	var skel := body.skel
	var fore := skel.get_bone_global_pose(arm + 1).basis.get_rotation_quaternion()
	var goal := fore.inverse() * basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(arm + 2, skel.get_bone_pose_rotation(arm + 2).slerp(goal, w))


func _fore_wrist(xf: Transform3D) -> Vector3:
	var from := xf.affine_inverse() * _bone(CharMesh.UARM_L).origin
	var at := FORE_WRIST
	var side := Vector2(at.x - from.x, at.y - from.y).length()
	var span := sqrt(maxf(ARM_REACH * ARM_REACH - side * side, 0.0))
	at.z = clampf(at.z, from.z - span, FORE_WRIST.z + FORE_SLIDE)
	return at


func _reach_hand(capsule: Array, chest: Transform3D, grip: Vector3) -> void:
	var from := _bone(CharMesh.HAND_R).origin
	var side := chest * Vector3(0.46, -0.06, 0.12)
	var k := smoothstep(0.0, REACH_END, draw)
	var at := grip
	if k < 1.0:
		at = from.lerp(side, k).lerp(side.lerp(grip, k), k)
		at += clearance(PackedVector3Array([at]), capsule, 0.0)
	var pole := Vector3(1.0, 0.2, 0.5).lerp(Vector3(1.0, -0.3, 0.4).lerp(Vector3(1.0, -0.05, 1.2), body.rifle_aim), smoothstep(0.65, 0.95, draw))
	body._ik(CharMesh.UARM_R, at * unit, pole, Quaternion.IDENTITY, true, smoothstep(0.0, 0.1, draw))


func pose(dt: float) -> void:
	if not owned:
		body.rifle_aim = 0.0
		return
	_posed = Engine.get_process_frames()
	_time += dt
	var s := smoothstep(0.0, 1.0, aim)
	body.rifle_aim = s
	var lever := lever_at(cycle_t)
	_reload_w = move_toward(_reload_w, 1.0 if reloading else 0.0, dt * 4.5)
	var rw := smoothstep(0.0, 1.0, _reload_w) * smoothstep(0.8, 1.0, draw)
	_lever.rotation.x = lever * 0.85
	if _dot:
		_dot.visible = s > 0.6 and draw >= 1.0
	if _sling:
		_sling.visible = draw >= 0.35
	_shell.visible = rw > 0.7
	if shot_ready.is_valid() and not _due and shot_ready.call():
		kick()
		_due = true
	_one = move_toward(_one, 1.0 if one_hand_on else 0.0, dt * 8.0)
	var one := smoothstep(0.0, 1.0, _one)
	_still = move_toward(_still, 1.0 - clampf(_prev_motion.length() / 0.8, 0.0, 1.0), dt * 4.0)
	_weigh(dt)
	var ready := s * (1.0 - rw) * (1.0 - one) * (1.0 - blocked)
	_stance(ready)
	var capsule := torso_capsule(body, unit)
	if draw <= 0.0:
		_place(_cleared(_back(_bone(CharMesh.CHEST)), capsule))
		return
	_turn(CharMesh.CHEST, Quaternion(Vector3.UP, -0.3 * ready))
	_turn(CharMesh.HEAD, Quaternion(Vector3.UP, 0.24 * ready) * Quaternion(Vector3.BACK, -0.22 * ready) * Quaternion(Vector3.RIGHT, -0.1 * ready))
	var chest := _bone(CharMesh.CHEST)
	var held := _held(chest, ready)
	held.origin += held.basis.z * 0.09 * _kick + Vector3(-0.03, 0.05, 0.03) * rw + _lag * 0.4
	held.basis = held.basis * Basis(Vector3.RIGHT, 0.3 * _kick + 0.12 * rw) * Basis(Vector3.BACK, 0.28 * lever + 0.55 * rw)
	if blocked > 0.0:
		var safe := _key(chest, Vector3(0.12, -0.2, -0.17), Vector3(-0.35, -0.9, -0.2), Vector3.FORWARD) if overhead else _key(chest, Vector3(0.1, -0.06, -0.23), Vector3(-0.55, 0.82, -0.1), Vector3.BACK)
		held = held.interpolate_with(safe, smoothstep(0.0, 1.0, blocked))
	if one > 0.0:
		held = held.interpolate_with(_key(chest, Vector3(0.33, -0.18, -0.08), Vector3(0.1, -0.2, -1.0), Vector3.UP), one)
	var xf := _cleared(_path(chest, held), capsule)
	_place(xf)
	if body.ledge_u >= 0.0:
		return
	var hold := smoothstep(0.4, 0.85, draw)
	var swing := Basis(Vector3.RIGHT, LEVER_HAND * lever)
	var wrist := Vector3(0.0, -0.02, 0.045).lerp(GRIP_WRIST, hold)
	wrist = RifleMesh.LEVER_PIVOT + swing * (wrist - RifleMesh.LEVER_PIVOT)
	var turn := swing * CharBody.hand_basis(GRIP_FINGERS, Vector3.RIGHT)
	if rw > 0.0:
		var feed := fposmod(_time * 1.8, 1.0)
		var in_hand := RifleMesh.GATE + Vector3(0.045, -0.05, 0.08).lerp(Vector3(0.0, 0.0, -0.02), feed)
		_shell.position = in_hand
		wrist = wrist.lerp(in_hand - FEED_FINGERS.normalized() * 0.15 + Vector3(0.035, 0.0, 0.0), rw)
		turn = Basis(turn.get_rotation_quaternion().slerp(CharBody.hand_basis(FEED_FINGERS, Vector3.RIGHT).get_rotation_quaternion(), rw))
	_reach_hand(capsule, chest, xf * wrist)
	_hold(CharMesh.UARM_R, xf.basis * turn, hold)
	var support := smoothstep(0.76, 1.0, draw) * (1.0 - one)
	if support > 0.0:
		body._ik(CharMesh.UARM_L, (xf * _fore_wrist(xf)) * unit, Vector3(-0.8, -1.0, 0.25).lerp(Vector3(-0.6, -1.0, 0.25), ready), Quaternion.IDENTITY, true, support)
		_hold(CharMesh.UARM_L, xf.basis * CharBody.hand_basis(FORE_FINGERS, Vector3.UP), support)
