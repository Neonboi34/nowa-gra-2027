extends SceneTree

var fails := 0


func _init() -> void:
	var inv := Inventory.new()
	InteriorLoot.reset()
	var found := {}
	var known := true
	for i in 400:
		for type: String in InteriorLoot.FINDS:
			var id := "%d:0:%s" % [i, type]
			var seen := InteriorLoot.peek(id, type)
			known = known and seen == InteriorLoot.peek(id, type)
			if seen.has("item"):
				known = known and ItemDefs.has(seen["item"]) and int(seen["count"]) > 0
				found[seen["item"]] = true
			InteriorLoot.take(id, type)
			known = known and InteriorLoot.peek(id, type).is_empty()
	_check(known, "loot is stable, known and taken once")
	_check(found.size() >= 9, "containers give many kinds of items (%d)" % found.size())
	for id: String in found:
		_check(inv.add_item(id, 1) == 0, "bag takes " + id)
	var player := Player.new()
	player.inventory = inv
	player.money = 0
	var shop := ShopMenu.new()
	shop.player = player
	var value := int(shop._goods()["value"])
	var papers := inv.count_of("papers")
	root.add_child(player)
	shop.sell_goods()
	_check(value > 0 and player.money == value and int(shop._goods()["value"]) == 0, "shop buys valuables for %d" % value)
	_check(inv.count_of("papers") == papers and inv.count_of("ring") == 0, "selling keeps other items")
	InteriorLoot.reset()
	shop.free()
	player.free()
	print("PASS loot bag" if fails == 0 else "FAIL loot bag")
	quit(mini(fails, 1))


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		fails += 1
