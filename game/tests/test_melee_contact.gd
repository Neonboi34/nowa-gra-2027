extends SceneTree

const Close := preload("res://scripts/combat/close_combat.gd")
const Crash := preload("res://scripts/traffic/crash_response.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	var combat := Combat.new()
	combat.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(combat)
	var player := Player.new()
	combat.add_child(player)
	combat.player = player
	var npc := combat.spawn_fighter("rage", Vector3.FORWARD * 1.2, WeaponDefs.FISTS, 60.0, 0.0)
	npc.give_up = 10.0
	npc.rotation.y = PI
	var move := player.duel
	move.start(Close.Strike.JAB, WeaponDefs.FISTS, 0.1, player.body)
	for frame in 24:
		if move.advance(0.01, player.body):
			move.connected = combat.melee(player, move.weapon, "player", move)
	_check(npc.hp == 60.0, "No damage during anticipation")
	for frame in 20:
		if move.advance(0.01, player.body):
			move.connected = combat.melee(player, move.weapon, "player", move)
	_check(npc.hp == 48.0 and npc.duel.stun > 0.0 and npc._push.z < -2.0, "One contact applies damage, stagger and force")
	npc.duel.guard = 0.5
	_check(combat.melee(player, move.weapon, "player", move) and npc.hp == 48.0, "Facing guard absorbs contact")
	var car := Vehicle.new()
	combat.add_child(car)
	car.position = Vector3(12, 0, 0)
	var driver := TrafficDriver.new()
	car.add_child(driver)
	car.driver = driver
	driver.vehicle = car
	driver.rng.seed = 7
	driver.response.impact(driver, 10.0, true, player)
	_check(car.indicator == 2 and car.brake > 0.9 and driver.response.tick(driver, 0.5), "Crash brakes and holds hazards")
	driver.response.action = Crash.Action.STOP
	for frame in 100:
		driver.response.tick(driver, 0.1)
	_check(car.driver == driver and car.indicator == 0 and not car.handbrake, "Stopped driver resumes")
	driver.response.impact(driver, 10.0, true, player)
	driver.response.action = Crash.Action.INSPECT
	for frame in 50:
		driver.response.tick(driver, 0.1)
	_check(car.driver == null and car.handbrake and get_nodes_in_group("fighters").size() == 2, "One inspector exits the stopped car")
	combat.free()
	quit(1 if failures else 0)
