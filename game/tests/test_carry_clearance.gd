extends SceneTree

const Carry := preload("res://scripts/player/rifle_carry.gd")
const DT := 1.0 / 60.0
const TOL := 0.02

var failures := 0
var player: Player
var rifle_deep := 0.0
var bag_deep := 0.0
var jump := 0.0
var last := Vector3.INF


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _deep(points: PackedVector3Array, capsule: Array) -> float:
	var worst := 0.0
	for p in points:
		var near := Geometry3D.get_closest_point_to_segment(p, capsule[0], capsule[1])
		worst = maxf(worst, float(capsule[2]) - p.distance_to(near))
	return worst


func _frame(motion: Vector3, turn := 0.0) -> void:
	player.rotation.y += turn * DT
	player.velocity = motion
	player.body._vel = player.global_basis * motion
	player._update_rifle(DT)
	player.body._animate(DT)
	player.bag.update_pose(player.body, motion, false, DT)
	var unit := player.rifle.unit as float
	var capsule := Carry.torso_capsule(player.body, unit)
	var gun := PackedVector3Array()
	for i in Carry.SAMPLES.size() - 1:
		for k in 3:
			var p: Vector3 = (Carry.SAMPLES[i] as Vector3).lerp(Carry.SAMPLES[i + 1], k / 3.0)
			gun.append(player.rifle.transform * p / unit)
	rifle_deep = maxf(rifle_deep, _deep(gun, capsule))
	var chest := player.body.skel.get_bone_global_pose(CharMesh.CHEST)
	chest.origin /= unit
	var bag := player.bag.samples()
	for i in bag.size():
		bag[i] = chest * bag[i]
	bag_deep = maxf(bag_deep, _deep(bag, capsule))
	var at: Vector3 = player.rifle.transform.origin
	if last != Vector3.INF:
		jump = maxf(jump, at.distance_to(last))
	last = at


func _phase(label: String, seconds: float, motion: Vector3, turn := 0.0) -> void:
	rifle_deep = 0.0
	bag_deep = 0.0
	jump = 0.0
	for i in ceili(seconds / DT):
		_frame(motion, turn)
	_check(rifle_deep <= TOL, "%s: rifle stays outside the torso (%.3f)" % [label, rifle_deep])
	_check(bag_deep <= TOL, "%s: bag stays outside the torso (%.3f)" % [label, bag_deep])
	_check(jump < 0.16, "%s: rifle moves continuously (%.3f)" % [label, jump])


func _timed(goal: float) -> float:
	var n := 0
	while player.gun_draw != goal and n < 120:
		_frame(Vector3.ZERO)
		n += 1
	return n * DT


func _run() -> void:
	InputSetup.ensure()
	player = Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.body.set_process(false)
	await process_frame
	var inv := player.inventory
	inv.give(WeaponDefs.LEVER, 15)
	_phase("slung", 0.5, Vector3.ZERO)
	_phase("slung run", 1.0, Vector3.FORWARD * 6.0, 2.5)

	inv.select(WeaponDefs.LEVER)
	var draw := _timed(1.0)
	_check(draw >= 0.55 and draw <= 0.75, "draw takes %.2f s" % draw)
	inv.select(WeaponDefs.FISTS)
	var stow := _timed(0.0)
	_check(stow >= 0.7 and stow <= 0.9, "stow takes %.2f s" % stow)

	inv.select(WeaponDefs.LEVER)
	_phase("draw", 0.9, Vector3.ZERO)
	_phase("held walk", 1.0, Vector3.FORWARD * 1.6)
	_phase("held run", 1.0, Vector3.FORWARD * 5.0)
	_phase("held turn", 1.0, Vector3.ZERO, 3.0)
	player.body.set_crouch(1.0)
	_phase("crouch", 0.8, Vector3.ZERO)
	player.body.set_crouch(0.0)
	player.aiming = true
	player.body.set_aim(true, true)
	_phase("aim", 1.0, Vector3.ZERO)
	_phase("aim strafe", 1.0, Vector3.RIGHT * 1.5, 2.0)
	var aside: float = player.bag.aside
	_check(aside > 0.9, "bag swings behind while aiming (%.2f)" % aside)
	player.aiming = false
	player.body.set_aim(false)
	inv.select(WeaponDefs.FISTS)
	_phase("stow", 1.0, Vector3.ZERO)
	inv.select(WeaponDefs.LEVER)
	_phase("draw running", 1.0, Vector3.FORWARD * 5.0, 1.5)
	inv.select(WeaponDefs.FISTS)
	_phase("stow running", 1.0, Vector3.FORWARD * 5.0, -1.5)

	Input.action_press("aim")
	inv.select(WeaponDefs.LEVER)
	var n := 0
	while not (player.gun_aim >= 1.0 and player.gun_draw >= 1.0) and n < 120:
		player.aiming = player.gun_draw >= Player.AIM_FROM
		_frame(Vector3.ZERO)
		n += 1
	Input.action_release("aim")
	_check(n * DT <= 0.62, "aim to ready from the back takes %.2f s" % (n * DT))

	player.free()
	print("PASS carry clearance" if failures == 0 else "FAIL carry clearance (%d)" % failures)
	quit(0 if failures == 0 else 1)
