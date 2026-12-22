extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	InputSetup.ensure()
	var player := Player.new()
	root.add_child(player)
	var inv := player.inventory
	var pistol := WeaponDefs.PISTOL
	inv.give(pistol, 15)
	inv.give(WeaponDefs.GRENADE, 1)
	inv.select(WeaponDefs.GRENADE)
	player._roll_t = 0.2
	player.get_busted()
	player.respawn(Vector3.ZERO, true)
	_check(not player.rolling(), "arrest interrupts dodge")
	_check(inv.rounds_left(pistol) == 7 and inv.mag[pistol] == 7, "arrest counts loaded rounds")
	_check(inv.current == pistol, "empty grenades switch to a usable weapon")
	inv.give(pistol, 10)
	for i in 7:
		inv.tick(1.0)
		_check(inv.try_use(), "fire loaded rounds")
	inv.give(pistol, 2)
	_check(inv.mag[pistol] == 0 and inv.reload_t > 0, "pickup respects active reload")
	inv.tick(2.0)
	_check(inv.mag[pistol] == 12 and inv.ammo[pistol] == 0, "reload conserves rounds")
	player.stamina = 14
	player._exhausted = true
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"player": player.to_dict()}))
	_check(SaveGame.valid_player(saved), "valid save survives JSON round trip")
	_check(not SaveGame.valid_player({"player": {"pos": [1]}}), "reject incomplete coordinates")
	player.interact = PlayerInteract.new()
	player.add_child(player.interact)
	player.interact.player = player
	player.interact._state = PlayerInteract.State.SIT
	player.place_at(Vector3(5, 0, 7))
	_check(not player.interact.holding(), "teleport releases seat")
	inv.cooldown = 1.0
	player.stamina = 99
	player.from_dict(saved.player)
	_check(player.stamina == 14 and player._exhausted and inv.cooldown == 0, "restore fatigue and clear cooldown")
	player.from_dict({})
	_check(player.stamina == 100 and not player._exhausted, "legacy stamina defaults")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 20, 0)
	cam.rotation.x = -PI * 0.5
	player.camera = cam
	Input.action_press("aim_right")
	player._update_aim(0.01)
	Input.action_release("aim_right")
	player._update_aim(0.01)
	_check(player._aim_dir.is_equal_approx(Vector2.RIGHT), "stick release preserves aim")
	player._input(InputEventMouseMotion.new())
	_check(not player._stick_aim, "mouse resumes aiming")
	player.aiming = true
	player._aim_dir = Vector2.UP
	player.stamina = 100.0
	Input.action_press("run")
	Input.action_press("move_down")
	for frame in 30:
		player._move_on_foot(1.0 / 60.0)
	Input.action_release("move_down")
	Input.action_release("run")
	_check(player.velocity.z > 3.9 and absf(player.rotation.y) < 0.01, "backpedal at aim speed while facing forward")
	_check(player.stamina == 100.0, "holding sprint while aiming costs no stamina")
	player.free()
	cam.free()
	print("Player action failures: ", failures)
	quit(1 if failures else 0)
