extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _old_peek(id: String, type: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	rng.randi()
	if rng.randf() >= InteriorLoot.CHANCE:
		return {}
	var money := rng.randi_range(2, 40)
	if rng.randf() < 0.05:
		money += rng.randi_range(60, 200)
	var out := {"money": money}
	if InteriorLoot.FINDS.has(type) and rng.randf() < 0.7:
		var picks: Array = InteriorLoot.FINDS[type]
		out["item"] = picks[mini(int(pow(rng.randf(), 1.4) * picks.size()), picks.size() - 1)]
		out["count"] = rng.randi_range(2, 6) if out["item"] == "ammo_lever" else 1
		out["money"] = 0
	return out


func _run() -> void:
	InputSetup.ensure()
	check(Growth.inst == null and not Growth.has("hotwire") and Growth.mod("crime") == 1.0 and Growth.mod("self_care", 0.25) == 0.25, "null defaults")
	check(Growth.skill("driving") == 0 and not Growth.shaking(), "null skill")
	Growth.gain("driving", 100.0)
	Growth.took_life()
	var g := Growth.new()
	root.add_child(g)

	g.add_xp(100.0)
	check(g.level == 2 and g.ability_picks == 1 and g.perk_picks == 0 and g.xp == 0.0, "level 2")
	g.add_xp(139.0)
	check(g.level == 2, "curve step")
	g.add_xp(1.0)
	check(g.level == 3 and g.perk_picks == 1, "level 3")
	g.add_xp(1000000.0)
	check(g.level == 20 and g.ability_picks == 10 and g.perk_picks == 9 and g.xp == 0.0, "cap and parity")

	check(not g.pick_perk("second_look"), "perk needs")
	g.add_skill("burglary", 100000.0)
	check(Growth.skill("burglary") == 100 and g.pick_perk("second_look") and not g.pick_perk("second_look") and g.perk_picks == 8, "perk pick")
	check(g.pick_ability("hotwire") and not g.pick_ability("hotwire") and Growth.has("hotwire") and g.ability_picks == 9, "ability pick")

	check(not g.choose_traits(["repo_man", "ex_paramedic"]), "one past")
	check(not g.choose_traits(["home_remedies", "night_owl", "sticky_fingers"]), "quirk limit")
	check(not g.choose_traits(["nothing"]), "unknown trait")
	check(g.choose_traits(["repo_man", "sticky_fingers"]), "valid traits")
	check(g.level == 1 and g.xp == 0.0 and Growth.skill("burglary") == 25 and Growth.has("hotwire") and Growth.has("always_find"), "trait start")
	check(Growth.mod("crime") == 1.5 and Growth.mod("fine") == 2.0 and Growth.mod("car_steer_rate") == 1.0, "trait mods")

	g.reset()
	g.add_skill("driving", 8.0)
	check(Growth.skill("driving") == 1 and g.xp == 10.0, "skill point gives xp")
	check(g.freshness("driving", "a") == 1.0 and absf(g.freshness("driving", "a") - 1.0 / 1.5) < 0.001, "freshness decays")
	check(absf(Growth.freshness_k(1000) - 0.1) < 0.001, "freshness floor")
	g.reset()
	g.drive(false, Vector2(1, 1), 100.0)
	g.drive(false, Vector2(2, 1), 100.0)
	check(absf(float(g.fraction["driving"]) - 2.0) < 0.001, "same cell keeps value")

	g.choose_traits(["ex_paramedic", "night_owl"])
	g.add_xp(240.0)
	g.add_skill("two_wheels", 300.0)
	g.pick_ability("lockpicking")
	g.freshness("burglary", "lock:5")
	var saved := g.to_dict()
	g.reset()
	g.from_dict(JSON.parse_string(JSON.stringify(saved)))
	check(JSON.stringify(g.to_dict()) == JSON.stringify(saved), "round trip")
	g.from_dict({"traits": ["nothing", "repo_man", "ex_paramedic", 4], "level": "x", "xp": [], "skills": {"driving": [true, 1]}, "perks": ["zzz", 3], "abilities": 7, "fresh": {"a": 1}, "ability_picks": -5})
	check(g.traits == (["repo_man"] as Array[String]) and g.level == 1 and g.perks.is_empty() and g.abilities.is_empty() and g.ability_picks == 0 and Growth.skill("driving") == 0, "garbage")
	g.from_dict(null)
	check(g.level == 1 and g.traits.is_empty(), "missing data")

	InteriorLoot.reset()
	var same := true
	var empty_id := ""
	for i in 200:
		var id := "1:0:%d" % i
		var want := _old_peek(id, "desk")
		same = same and InteriorLoot.peek(id, "desk") == want
		if want.is_empty():
			empty_id = id
	check(same, "loot unchanged")
	InteriorLoot.take("2:0:0", "desk")
	check(InteriorLoot.searched("2:0:0") and InteriorLoot.peek("2:0:0", "desk").is_empty(), "searched once")
	g.perks.append("second_look")
	check(not InteriorLoot.searched("2:0:0") and InteriorLoot.peek("2:0:0", "desk") == _old_peek("2:0:0:2", "desk"), "second look")
	InteriorLoot.take("2:0:0", "desk")
	check(InteriorLoot.searched("2:0:0") and InteriorLoot.taken.has("2:0:0:2"), "no third look")
	g.choose_traits(["sticky_fingers"])
	var found := InteriorLoot.peek(empty_id, "desk")
	check(not found.is_empty() and found == InteriorLoot.peek(empty_id, "desk") and int(found["money"]) <= 40, "always find")

	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	g.player = p
	g.choose_traits(["home_remedies"])
	p.inventory.add_item("bread", 1)
	p.inventory.add_item("bandage", 1)
	p.hp = 10.0
	check(p.bag_ui.use(0) and p.hp == 34.0, "food heals twice")
	check(p.bag_ui.use(0) and p.hp == 46.5, "medicine heals half")
	g.reset()
	g.ability_picks = 1
	g.pick_ability("repair_engine")
	check(p.inventory.count_of("wrench") == 1, "ability gives wrench")
	p.hp = 100.0
	g.perks.append("stuntman")
	p.take_damage(35.0, {"kind": "fall"})
	check(p.hp == 90.0, "fall cap")
	p.money = 100
	g.choose_traits(["sticky_fingers"])
	check(p.respawn(Vector3.ZERO, true) == 24 and p.money == 76, "double fine")

	g.reset()
	var rng := RandomNumberGenerator.new()
	var car := VehicleFactory.make("pickup", rng)
	root.add_child(car)
	car.set_physics_process(false)
	var sys := car.systems
	var front := Vector2(0, -car.length * 0.5)
	car.driver = p
	g.perks.append("bumper_cars")
	for i in 3:
		sys.crush(front, Vector2(0, 1), 0.0, car.length, 3.0)
	check(sys.hp[CarSystems.RADIATOR] == 1.0 and sys.hp[CarSystems.STEERING] == 1.0 and sys.hp[CarSystems.ENGINE] < 1.0, "bumper cars")
	car.driver = null
	sys.crush(front, Vector2(0, 1), 0.0, car.length, 3.0)
	check(sys.hp[CarSystems.RADIATOR] < 1.0, "guard is player only")

	sys.reset()
	sys.damage(CarSystems.STEERING, 0.8)
	car.repair_part(CarSystems.STEERING, 0.65)
	check(absf(sys.hp[CarSystems.STEERING] - 0.65) < 0.001 and sys.pull == 0.0, "repair steering")
	sys.damage(CarSystems.FUEL, 2.0)
	car._burn_t = 1.0
	car.repair_part(CarSystems.FUEL, 0.65)
	check(not sys.tank_ruptured and car._burn_t == 0.0, "rupture fire out")
	car._burn_t = 1.0
	car.hp = car.max_hp * 0.1
	car.repair_part(CarSystems.FUEL, 0.65)
	check(car._burn_t == 1.0, "hp fire stays")
	car._burn_t = 0.0
	car.hp = car.max_hp

	sys.reset()
	sys.damage(CarSystems.ENGINE, 2.0)
	car.fuel = 10.0
	car.driver = p
	check(not car.engine_running(), "dead engine")
	g.perks.append("limp_home")
	check(car.engine_running() and sys.power() == CarSystems.LIMP_POWER and sys.max_gear(5) == 1, "limp home")
	car.driver = null
	check(not car.engine_running() and sys.power() == 0.0, "limp is player only")

	g.ability_picks = 1
	g.pick_ability("repair_engine")
	check(FieldWork.worst_part(car) == CarSystems.ENGINE and FieldWork.part_item(CarSystems.ENGINE) == "wrench", "repair target")
	var work := FieldWork.new()
	work.repair(car, CarSystems.ENGINE)
	check(absf(sys.hp[CarSystems.ENGINE] - Growth.value("work", "repair_to")) < 0.001 and Growth.skill("mechanics") == 1 and FieldWork.worst_part(car) == -1, "field repair")
	work.free()

	sys.reset()
	car.driver = p
	g.perks.append("long_fuse")
	car.hp = car.max_hp * 0.05
	car._burn_t = 7.9
	for i in 200:
		car._update_damage(0.1)
	check(not car.wrecked and car.hp == 1.0 and car._burn_t == 7.9, "long fuse holds")
	car.driver = null
	car._update_damage(0.05)
	check(not car.wrecked, "countdown resumes")
	car._update_damage(0.2)
	check(car.wrecked, "explodes after leaving")

	car.free()
	check(not TraitScreen.wanted(), "no trait screen headless")
	g.reset()
	var traits := TraitScreen.new()
	root.add_child(traits)
	traits.show_screen()
	for id: String in ["ex_paramedic", "repo_man", "home_remedies", "night_owl", "sticky_fingers"]:
		(traits._toggles[id] as Button).button_pressed = true
	check(traits._picked == (["repo_man", "home_remedies", "night_owl"] as Array[String]), "screen limits")
	traits._confirm()
	check(not paused and g.traits.size() == 3, "screen confirm")
	var sheet := CharacterScreen.new()
	root.add_child(sheet)
	g.add_xp(240.0)
	g.perks.append("limp_home")
	sheet.show_screen()
	await process_frame
	sheet._take_ability("lockpicking")
	await process_frame
	sheet._raise("driving")
	await process_frame
	check(paused and Growth.skill("driving") == 10 and Growth.has("lockpicking"), "character screen")
	sheet.close()
	check(not paused, "screen unpauses")
	traits.free()
	sheet.free()
	p.free()
	g.free()
	InteriorLoot.reset()
	print("Growth failures: ", failures)
	quit(1 if failures else 0)
