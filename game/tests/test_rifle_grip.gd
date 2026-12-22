extends SceneTree

const DT := 1.0 / 60.0
const HAND_TOL := 0.012
const ARM_TOL := 0.012
const BEND_MAX := 75.0
const STOCK := [Vector2(0.015, 0.078), Vector2(0.13, 0.05), Vector2(0.24, 0.047), Vector2(0.405, 0.04), Vector2(0.41, -0.135), Vector2(0.37, -0.128),
	Vector2(0.21, -0.058), Vector2(0.135, -0.056), Vector2(0.1, -0.075), Vector2(0.068, -0.062), Vector2(0.06, -0.022), Vector2(0.015, -0.006)]
const FORE := [Vector2(-0.215, 0.062), Vector2(-0.215, -0.012), Vector2(-0.3, -0.022), Vector2(-0.455, 0.002), Vector2(-0.47, 0.018), Vector2(-0.47, 0.062)]
const RECEIVER := [Vector2(0.02, 0.086), Vector2(-0.02, 0.102), Vector2(-0.215, 0.102), Vector2(-0.215, -0.006), Vector2(-0.02, -0.006), Vector2(0.02, 0.004)]
const BARREL := [Vector2(-0.215, 0.098), Vector2(-0.83, 0.098), Vector2(-0.83, 0.003), Vector2(-0.215, 0.003)]

var failures := 0
var player: Player
var verts := PackedVector3Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var per := 4
var solids: Array = []
var hand_r := 0.0
var hand_l := 0.0
var arm := 0.0
var gap_r := 0.0
var gap_l := 0.0
var bend := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _depth(p: Vector3) -> float:
	var worst := -1.0
	var q := Vector2(p.z, p.y)
	for s: Array in solids:
		var poly: PackedVector2Array = s[0]
		var side := float(s[1]) - absf(p.x)
		var edge := INF
		for i in poly.size():
			edge = minf(edge, q.distance_to(Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()])))
		if not Geometry2D.is_point_in_polygon(q, poly):
			edge = -edge
		var d := minf(side, edge)
		if side < 0.0 and edge < 0.0:
			d = -Vector2(side, edge).length()
		worst = maxf(worst, d)
	return worst


func _measure() -> void:
	var skel := player.body.skel
	var skin := (skel.get_node("Mesh") as MeshInstance3D).skin
	var pose: Array[Transform3D] = []
	for b in CharMesh.COUNT:
		pose.append(skel.get_bone_global_pose(b) * skin.get_bind_pose(b))
	var inv: Transform3D = player.rifle.transform.affine_inverse()
	var near := {CharMesh.HAND_R: -1.0, CharMesh.HAND_L: -1.0}
	for i in verts.size():
		var main := bones[i * per]
		var top := weights[i * per]
		for k in range(1, per):
			if weights[i * per + k] > top:
				top = weights[i * per + k]
				main = bones[i * per + k]
		if main != CharMesh.HAND_L and main != CharMesh.HAND_R and main != CharMesh.LARM_L and main != CharMesh.LARM_R:
			continue
		var at := Vector3.ZERO
		for k in per:
			at += pose[bones[i * per + k]] * verts[i] * weights[i * per + k]
		var d := _depth(inv * at)
		if near.has(main):
			near[main] = maxf(near[main], d)
		else:
			arm = maxf(arm, d)
	hand_r = maxf(hand_r, near[CharMesh.HAND_R])
	hand_l = maxf(hand_l, near[CharMesh.HAND_L])
	gap_r = maxf(gap_r, -near[CharMesh.HAND_R])
	gap_l = maxf(gap_l, -near[CharMesh.HAND_L])


func _wrist() -> float:
	var skel := player.body.skel
	var worst := 0.0
	for arm_root: int in [CharMesh.UARM_L, CharMesh.UARM_R]:
		var hand := skel.get_bone_global_pose(arm_root + 2)
		worst = maxf(worst, rad_to_deg((hand.origin - skel.get_bone_global_pose(arm_root + 1).origin).angle_to(-hand.basis.y)))
	return worst


func _frame(motion: Vector3, turn := 0.0) -> void:
	player.rotation.y += turn * DT
	player.velocity = motion
	player.body._vel = player.global_basis * motion
	player._update_rifle(DT)
	player.body._animate(DT)


func _phase(label: String, seconds: float, motion: Vector3, turn := 0.0, held := true) -> void:
	hand_r = 0.0
	hand_l = 0.0
	arm = 0.0
	gap_r = 0.0
	gap_l = 0.0
	bend = 0.0
	for i in ceili(seconds / DT):
		_frame(motion, turn)
		if i % 4 == 0:
			_measure()
			bend = maxf(bend, _wrist())
	_check(hand_r <= HAND_TOL, "%s: right hand stays out of the rifle (%.3f)" % [label, hand_r])
	_check(hand_l <= HAND_TOL, "%s: left hand stays out of the rifle (%.3f)" % [label, hand_l])
	_check(arm <= ARM_TOL, "%s: forearms stay out of the rifle (%.3f)" % [label, arm])
	_check(bend <= BEND_MAX, "%s: wrists bend no more than a person can (%.0f)" % [label, bend])
	if held:
		_check(gap_r <= 0.02 and gap_l <= 0.02, "%s: both hands touch the rifle (%.3f, %.3f)" % [label, gap_r, gap_l])


func _run() -> void:
	InputSetup.ensure()
	solids = [[PackedVector2Array(STOCK), 0.034], [PackedVector2Array(FORE), 0.04], [PackedVector2Array(RECEIVER), 0.037], [PackedVector2Array(BARREL), 0.026]]
	player = Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.body.set_process(false)
	await process_frame
	var mesh := (player.body.skel.get_node("Mesh") as MeshInstance3D).mesh
	var arr := mesh.surface_get_arrays(0)
	verts = arr[Mesh.ARRAY_VERTEX]
	bones = arr[Mesh.ARRAY_BONES]
	weights = arr[Mesh.ARRAY_WEIGHTS]
	per = bones.size() / verts.size()
	var inv := player.inventory
	inv.give(WeaponDefs.LEVER, 60)
	inv.select(WeaponDefs.LEVER)
	for i in 60:
		_frame(Vector3.ZERO)
	_phase("held", 0.6, Vector3.ZERO)
	_phase("held walk", 1.0, Vector3.FORWARD * 1.6)
	_phase("held run", 1.0, Vector3.FORWARD * 5.0)
	player.body.set_crouch(1.0)
	_phase("crouch", 0.8, Vector3.ZERO)
	player.body.set_crouch(0.0)
	player.aiming = true
	player.body.set_aim(true, true)
	for i in 40:
		_frame(Vector3.ZERO)
	_phase("aim", 0.5, Vector3.ZERO)
	for yaw: float in [-0.5, 0.5]:
		player.body.set_aim_target(player.global_position + Vector3(sin(yaw) * 8.0, 1.0, -cos(yaw) * 8.0))
		for i in 30:
			_frame(Vector3.ZERO)
		_phase("aim yaw %.1f" % yaw, 0.3, Vector3.ZERO)
	player.body.clear_aim_target()
	_phase("aim strafe", 0.8, Vector3.RIGHT * 1.5, 2.0)
	player._cycle = 0.0
	_phase("lever", 0.9, Vector3.ZERO, 0.0, false)
	player.aiming = false
	player.body.set_aim(false)
	inv.mag[WeaponDefs.LEVER] = 0
	inv.start_reload()
	inv.reload_t = 1000.0
	_phase("reload", 1.4, Vector3.ZERO, 0.0, false)
	player.free()
	print("Rifle grip failures: ", failures)
	quit(1 if failures else 0)
