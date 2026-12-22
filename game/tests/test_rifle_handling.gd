extends SceneTree

var failures := 0
var player: Player
var combat: Combat
var inv: Inventory


class Probe:
	extends Node
	var player: Player
	var combat: Combat
	var seen := false
	var gap := INF
	var shown := false

	func _ready() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		var fx := combat.effects
		var on := fx != null and fx.flashing()
		if on and not shown:
			seen = true
			gap = fx.flash_position().distance_to(player.rifle.muzzle())
		shown = on


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _tap() -> void:
	await physics_frame
	Input.action_press("fire")
	await physics_frame
	await physics_frame
	await _frames(2)
	Input.action_release("fire")


func _reload_all() -> void:
	inv.mag[WeaponDefs.LEVER] = 5
	inv.cooldown = 0.0
	inv.reload_t = 0.0


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = at
	return wall


func _rounds() -> int:
	return inv.mag[WeaponDefs.LEVER]


func _run() -> void:
	InputSetup.ensure()
	var sfx := Sfx.new()
	root.add_child(sfx)
	combat = Combat.new()
	root.add_child(combat)
	player = Player.new()
	root.add_child(player)
	combat.player = player
	inv = player.inventory
	inv.give(WeaponDefs.LEVER, 60)
	inv.select(WeaponDefs.LEVER)
	await _wait(0.8)
	Input.action_press("aim")
	await _wait(0.6)

	Input.action_press("fire")
	await _wait(0.3)
	_check(_rounds() == 4, "holding fire shoots at once")
	await _wait(1.9)
	_check(_rounds() == 2, "holding fire keeps shooting at the full cycle (%d left)" % _rounds())
	Input.action_release("fire")
	await _wait(1.1)

	_reload_all()
	await _tap()
	await _wait(0.87 - 2.0 / 60.0)
	await _tap()
	_check(_rounds() == 3, "a fresh click is accepted before the full cycle")
	await _wait(1.1)
	_reload_all()
	await _tap()
	await _wait(0.73)
	await _tap()
	var early := _rounds()
	await _wait(0.25)
	_check(early == 4 and _rounds() == 3, "a click just before the cycle ends is buffered (%d, %d)" % [early, _rounds()])
	await _wait(1.1)

	inv.mag[WeaponDefs.LEVER] = 1
	inv.cooldown = 0.0
	Input.action_press("fire")
	await _wait(1.5)
	_check(_rounds() == 0 and inv.reload_t == 0.0 and not player._dry, "holding through the last round does not dry click or reload")
	Input.action_release("fire")
	await _wait(0.2)
	Input.action_press("fire")
	await _wait(1.6)
	_check(player._dry and _rounds() >= 1, "one dry click starts the reload and the held trigger stays quiet (%d)" % _rounds())
	Input.action_release("fire")
	await _wait(0.2)

	_reload_all()
	var probe := Probe.new()
	probe.player = player
	probe.combat = combat
	root.add_child(probe)
	Input.action_press("fire")
	for i in 40:
		await physics_frame
		player.rotation.y += 0.02
	Input.action_release("fire")
	_check(probe.seen and probe.gap < 0.03, "flash starts at the drawn muzzle (%.3f)" % probe.gap)
	probe.free()
	await _wait(1.1)

	Input.action_release("aim")
	await _wait(0.4)
	var wall := _box(player.global_position + Vector3(0, 2.0, -1.3), Vector3(4.0, 4.0, 0.2))
	var face := wall.global_position.z + 0.1
	await _wait(0.5)
	_check(player.rifle.blocked == 1.0, "a carried rifle moves out of the way of a wall")
	Input.action_press("aim")
	await _wait(0.8)
	_reload_all()
	await _tap()
	await _wait(0.2)
	_check(not player.aiming and player.target == null and _rounds() == 5, "no aim and no shot into a wall")
	var muzzle := player.rifle.muzzle()
	_check(muzzle.z > face and muzzle.y > 2.4, "muzzle points up and stays out of the wall (%s)" % muzzle)
	wall.free()
	await _wait(0.8)
	_check(player.aiming and player.rifle.blocked == 0.0, "aim returns when the wall is gone")
	var low := _box(player.global_position + Vector3(0, 0.6, -1.3), Vector3(4.0, 1.2, 0.2))
	await _wait(0.5)
	await _tap()
	_check(player.aiming and player.rifle.blocked == 0.0 and _rounds() == 4, "a low obstacle does not block")
	low.free()
	await _wait(1.1)

	var foe := combat.spawn_fighter("rage", player.global_position + Vector3(0.0, 0.0, -9.0), WeaponDefs.FISTS, 60.0, 0.0)
	foe.set_physics_process(false)
	var chest := foe.global_position + Vector3(0.0, 1.1 * CharLook.VIS, 0.0)
	player.aim_point = foe.global_position
	await _wait(0.4)
	var loose := player.shot_accuracy()
	var partial := player.focus
	_check(player.target != null and partial > 0.2 and partial < 0.7, "focus grows with time on a target (%.2f)" % partial)
	await _wait(0.8)
	var spread := float(WeaponDefs.get_def(WeaponDefs.LEVER)["spread"])
	var left := spread * (2.0 - player.shot_accuracy()) + (1.0 - player.shot_accuracy()) * 0.12
	_check(player.focus == 1.0 and player.shot_accuracy() > loose and absf(left) < 0.0001, "full focus removes the spread (%.4f)" % left)
	var xf := player.rifle.muzzle_xf()
	var off := rad_to_deg((-xf.basis.z).angle_to(chest - xf.origin))
	_check(off < 2.0, "the barrel points at the chest (%.1f deg)" % off)
	player.aim_point = foe.global_position + Vector3(6.0, 0.0, 0.0)
	await _wait(0.3)
	_check(player.focus == 0.0, "focus resets when the target is lost (%.2f)" % player.focus)
	foe.free()

	var lowest := 1.0
	player._vault_t = 0.0
	player._vault_dur = 0.6
	player._ledge = {}
	player._vault_from = player.global_position
	player._vault_to = player.global_position + Vector3(0.0, 0.0, -1.5)
	player._vault_lift = 0.6
	var held := 0.0
	while player._vault_t >= 0.0:
		await physics_frame
		lowest = minf(lowest, player.gun_draw)
		if player._vault_t > 0.3:
			var hand := player.body.skel.global_transform * player.body.skel.get_bone_global_pose(CharMesh.HAND_R).origin
			var grip := player.rifle.global_position
			held = maxf(held, hand.distance_to(grip))
	_check(lowest == 1.0, "the rifle stays drawn through a vault (%.2f)" % lowest)
	_check(held < 0.4, "the right hand keeps the rifle (%.2f)" % held)
	Input.action_release("aim")

	player.free()
	combat.free()
	sfx.free()
	print("Rifle handling failures: ", failures)
	quit(1 if failures else 0)
