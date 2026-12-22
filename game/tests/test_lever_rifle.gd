extends SceneTree

var failures := 0
var player: Player
var combat: Combat
var manager := PedestrianManager.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _tap(action: String) -> void:
	await physics_frame
	Input.action_press(action)
	await physics_frame
	await physics_frame
	await process_frame
	await process_frame
	Input.action_release(action)


func _lights(node: Node) -> int:
	var n := 1 if node is OmniLight3D else 0
	for child in node.get_children():
		n += _lights(child)
	return n


func _ped(at: Vector2) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.manager = manager
	manager.add_child(ped)
	ped.reseed(40 + manager.peds.size())
	ped.global_position = Vector3(at.x, 0, at.y)
	ped.set_physics_process(false)
	manager.peds.append(ped)
	return ped


func _run() -> void:
	InputSetup.ensure()
	var sfx := Sfx.new()
	root.add_child(sfx)
	_check(Sfx.stream("lever_shot0") != null and Sfx.stream("tail_room") != null and Sfx.stream("lever_open") != null, "rifle sounds are synthesised")
	combat = Combat.new()
	root.add_child(combat)
	manager.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(manager)
	player = Player.new()
	root.add_child(player)
	combat.player = player
	var inv := player.inventory
	_check(not player.rifle.visible, "no rifle before it is owned")
	inv.give(WeaponDefs.LEVER, 15)
	await _wait(0.2)
	_check(inv.current == WeaponDefs.FISTS and inv.mag[WeaponDefs.LEVER] == 5 and inv.ammo[WeaponDefs.LEVER] == 10, "rifle arrives slung with 15 rounds")
	var muzzle := player.to_local(player.rifle.muzzle())
	_check(player.rifle.visible and player.rifle.strap.visible and muzzle.z > 0.15 and muzzle.y > 1.6, "rifle is mounted across the back (%s)" % muzzle)
	_check(inv.slots.is_empty() and not inv.fits(WeaponDefs.LEVER, Rect2i(0, 0, 4, 1)), "a large weapon is not in the bag")
	inv.give(WeaponDefs.LEVER, 0)
	inv.give(WeaponDefs.PISTOL, 30)
	inv.give(WeaponDefs.RIFLE, 30)
	_check(inv.holder(WeaponDefs.LARGE) == WeaponDefs.LEVER and inv.owned.count(true) == 2, "one large weapon, NPC arms are refused")

	inv.select(WeaponDefs.LEVER)
	await _wait(0.3)
	_check(player.gun_draw > 0.1 and player.gun_draw < 1.0, "drawing takes time")
	await _wait(0.6)
	_check(player.gun_draw == 1.0 and not player.rifle.strap.visible, "rifle is in both hands")
	await _tap("fire")
	_check(inv.mag[WeaponDefs.LEVER] == 5, "no unaimed fire")
	Input.action_press("aim")
	await _wait(0.05)
	await _tap("fire")
	_check(player.aiming and inv.mag[WeaponDefs.LEVER] == 5, "no fire while the aim settles")
	await _wait(0.4)

	var target := combat.spawn_fighter("rage", Vector3(0, 0, -9), WeaponDefs.FISTS, 60.0, 0.0)
	target.set_physics_process(false)
	await _wait(0.1)
	var started := player.global_position
	await _tap("fire")
	_check(inv.mag[WeaponDefs.LEVER] == 4, "aimed shot fires")
	_check(not target.alive, "one hit kills an ordinary target")
	var fx := combat.effects
	_check(fx != null and fx.lights.size() == 3 and fx.lights[0].visible and fx.lights[0].shadow_enabled, "the shot lights the scene")
	await _wait(0.35)
	_check(player.global_position.distance_to(started) > 0.15, "the shot pushes the shooter back")
	_check(fx.brass_alive() == 1, "the lever throws out one case")
	_check(not fx.lights[0].visible, "the light decays")
	await _tap("fire")
	_check(inv.mag[WeaponDefs.LEVER] == 4, "lever cycle blocks the next shot")
	await _wait(0.6)
	await _tap("fire")
	_check(inv.mag[WeaponDefs.LEVER] == 3, "ready again after about 0.95 s")

	await _wait(1.0)
	var near := _ped(Vector2(player.global_position.x, player.global_position.z - 7.0))
	var far := _ped(Vector2(player.global_position.x, player.global_position.z - 9.5))
	await _tap("fire")
	_check(near.state == Pedestrian.State.DOWN and far.state == Pedestrian.State.DOWN, "the round passes through to a second target")
	for i in 2:
		await _wait(1.0)
		await _tap("fire")
	_check(inv.mag[WeaponDefs.LEVER] == 0 and combat.effects.lights.size() == 3 and _lights(combat) == 3, "lights are pooled")
	await _wait(1.0)
	_check(inv.reload_t == 0.0, "an empty rifle waits for the shooter")
	Input.action_release("aim")

	var press := InputEventAction.new()
	press.action = "reload"
	press.pressed = true
	player._unhandled_input(press)
	await _wait(0.6)
	_check(inv.mag[WeaponDefs.LEVER] == 1 and inv.ammo[WeaponDefs.LEVER] == 9 and inv.reload_t > 0.0, "shells load one at a time")
	await _wait(0.55)
	_check(inv.mag[WeaponDefs.LEVER] == 2, "second shell")
	Input.action_press("aim")
	await _wait(0.45)
	var loaded: int = inv.mag[WeaponDefs.LEVER]
	await _tap("fire")
	_check(inv.mag[WeaponDefs.LEVER] == loaded - 1 and inv.reload_t == 0.0, "firing interrupts the reload")
	Input.action_release("aim")
	await _wait(1.0)
	inv.start_reload()
	inv.select(WeaponDefs.FISTS)
	_check(inv.reload_t == 0.0, "holstering interrupts the reload")
	await _wait(0.3)
	_check(player.gun_draw > 0.0, "holstering takes time")
	await _wait(0.5)
	_check(player.gun_draw == 0.0 and player.rifle.strap.visible, "rifle is back on the back")

	var saved: Dictionary = JSON.parse_string(JSON.stringify({"player": player.to_dict()}))
	var copy := Inventory.new()
	copy.from_dict(saved["player"]["inventory"])
	_check(SaveGame.valid_player(saved) and copy.owned[WeaponDefs.LEVER] and copy.rounds_left(WeaponDefs.LEVER) == inv.rounds_left(WeaponDefs.LEVER), "save round trip")
	var old := {"owned": [true, true, true, true, true, true, true], "ammo": [0, 0, 30, 90, 12, 60, 3], "mag": [0, 0, 12, 32, 6, 30, 1],
		"current": 5, "layout": {"2": [0, 0, 2, 2], "5": [0, 2, 5, 2]}}
	_check(SaveGame.valid_player({"player": {"pos": [0, 0], "inventory": old}}), "old save is accepted")
	copy.from_dict(old)
	_check(copy.current == WeaponDefs.FISTS and copy.owned.count(true) == 1 and copy.slots.is_empty(), "removed weapons load as nothing")

	player.water_state = WaterState.SWIM
	inv.select(WeaponDefs.LEVER)
	player._update_rifle(0.1)
	_check(inv.current == WeaponDefs.FISTS and player.gun_draw == 0.0, "no rifle while swimming")
	player.water_state = WaterState.DRY
	player.free()
	combat.free()
	manager.free()
	sfx.free()
	print("Lever rifle failures: ", failures)
	quit(1 if failures else 0)
