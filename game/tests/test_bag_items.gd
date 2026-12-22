extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)


func _run() -> void:
	InputSetup.ensure()
	var inv := Inventory.new()
	check(inv.add_item("bandage", 7) == 0 and inv.items.size() == 2 and inv.count_of("bandage") == 7, "stacking")
	check(inv.add_item("nothing", 2) == 2, "unknown id")
	check(inv.add_item("medkit", 20) > 0, "overflow is returned")
	check(inv.add_item("ring", 100) > 0, "grid fills up")
	for i in inv.items.size():
		var r := inv.item_rect(inv.items[i])
		check(Rect2i(Vector2i.ZERO, Inventory.GRID).encloses(r), "inside grid")
		for j in i:
			check(not r.intersects(inv.item_rect(inv.items[j])), "no overlap")
	inv = Inventory.new()
	inv.add_item("wrench", 1)
	check(inv.move_item(0, Vector2i(2, 4), true) and inv.item_rect(inv.items[0]).size == Vector2i(3, 1), "rotate and move")
	check(not inv.move_item(0, Vector2i(7, 4), true), "bounds")
	inv.add_item("bread", 2)
	inv.add_item("watch", 1)
	check(absf(inv.weight() - 2.7) < 0.001, "weight")
	inv.quick_stack()
	check(inv.count_of("bread") == 2 and inv.count_of("wrench") == 1 and inv.count_of("watch") == 1, "quick stack keeps everything")
	var copy := Inventory.new()
	copy.from_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	check(copy.items.size() == inv.items.size() and copy.count_of("bread") == 2, "save and load")
	copy.from_dict({"weapons": {}, "equipped": "fists"})
	check(copy.items.is_empty(), "old save loads")
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	var bag := p.inventory
	var ui := p.bag_ui
	bag.add_item("bandage", 2)
	p.hp = 10.0
	check(ui.use(0) and p.hp == 35.0 and bag.count_of("bandage") == 1, "heal")
	bag.add_item("cash_roll", 1)
	var money := p.money
	check(ui.use(bag.items.size() - 1) and p.money == money + 100, "money roll")
	bag.add_item("ammo_lever", 12)
	check(not ui.use(bag.items.size() - 1), "rounds need the rifle")
	bag.give(WeaponDefs.LEVER, 0)
	bag.select(WeaponDefs.LEVER)
	bag.ammo[WeaponDefs.LEVER] = 0
	bag.mag[WeaponDefs.LEVER] = 0
	bag.start_reload()
	check(bag.reload_t > 0.0 and bag.ammo[WeaponDefs.LEVER] > 0 and bag.count_of("ammo_lever") < 12, "reload draws from the bag")
	p.free()
	print("Bag item failures: ", failures)
	quit(1 if failures else 0)
