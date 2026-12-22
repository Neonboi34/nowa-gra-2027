extends SceneTree

const HZ := 60

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: float) -> void:
	for i in int(seconds * HZ):
		await physics_frame


func _run() -> void:
	var scene: Node = load("res://scenes/testmap.tscn").instantiate()
	root.add_child(scene)
	await _settle(8.0)
	var streamer: WorldStreamer = scene.get("streamer")
	var player: Player = scene.get("player")
	var life: StreetLife = scene.get("street_life")
	var yard: YardAnimalManager = scene.get("yard_animals")
	var birds: BirdManager = scene.get("birds")
	var bins: BinManager = scene.get("bin_manager")
	var peds: PedestrianManager = scene.get("pedestrians")
	Atmosphere.hour = 12.0
	scene.call("_debug_teleport", Vector2(372, 300))
	await _settle(8.0)
	_check(life.cells.size() >= 4 and life.cells.size() <= 30, "street cells bounded (%d)" % life.cells.size())
	_check(life.toy_count() > 0, "toys placed (%d)" % life.toy_count())
	_check(life.actor_count() > 0 and life.actor_count() <= StreetPlay.MAX_ACTORS, "people bounded (%d)" % life.actor_count())
	var lines := 0
	for c: Variant in life.cells.values():
		lines += c.lines.size()
	_check(lines <= 6, "courtyard wash lines are rare (%d)" % lines)

	for i in 6:
		yard.spawn_wild(Vector2(372 + i * 3, 262), i % 2 == 0)
	var inside := 0
	var jumps := 0
	var last := {}
	var close := 0
	var pairs := 0
	for step in 60 * HZ:
		await physics_frame
		if step % (10 * HZ) == 0:
			scene.call("_debug_teleport", Vector2(372, 300) if (step / (10 * HZ)) % 2 == 0 else Vector2(322, 340))
			peds.lawn_chat(Vector2(player.global_position.x, player.global_position.z))
		if step % 6 != 0:
			continue
		for a: Variant in yard.animals():
			var p := Vector2(a.pos.x, a.pos.z)
			if Sight.inside_building(p):
				inside += 1
			if last.has(a) and (last[a] as Vector2).distance_to(p) > 1.6:
				jumps += 1
			last[a] = p
		if step % 60 != 0:
			continue
		var walkers: Array = []
		for o: Variant in peds.peds:
			var ped := o as Pedestrian
			if not is_instance_valid(ped) or ped.state == Pedestrian.State.DOWN or ped.state == Pedestrian.State.KNOCKED or ped.mode == Pedestrian.Mode.SIT:
				continue
			walkers.append(ped)
		for i in walkers.size():
			for j in range(i + 1, walkers.size()):
				var d: float = walkers[i].pos2().distance_to(walkers[j].pos2())
				if d < 2.0:
					pairs += 1
					if d < 0.45:
						close += 1
	_check(last.size() > 0, "animals about (%d seen, %d dogs, %d cats, %d wild)" % [last.size(), yard.dog_count(), yard.cat_count(), yard.wild_count()])
	_check(inside == 0, "animals never inside buildings (%d samples)" % inside)
	_check(jumps == 0, "animals never teleport (%d jumps)" % jumps)
	_check(yard.dog_count() <= YardAnimalManager.MAX_DOGS and yard.cat_count() <= YardAnimalManager.MAX_CATS and yard.wild_count() <= YardAnimalManager.MAX_WILD, "animal counts bounded")
	_check(close <= maxi(2, pairs / 50), "pedestrians do not merge (%d of %d near pairs)" % [close, pairs])

	var rng_fail := 0
	var tried := 0
	for i in 200:
		var p := Vector2(326.0 + randf_range(-60.0, 90.0), 320.0 + randf_range(-60.0, 60.0))
		if peds.talk_spot_ok(p):
			tried += 1
			var surface := String(streamer.surface_at(Vector3(p.x, 0.0, p.y)).get("name", ""))
			if peds.on_road(p) or surface == "field" or surface == "forest" or Sight.inside_building(p):
				rng_fail += 1
	_check(tried > 10 and rng_fail == 0, "allowed talk spots are pavement, yard or lawn (%d of %d bad)" % [rng_fail, tried])
	_check(not peds.talk_spot_ok(Vector2(320, 360)), "no talking on the road")
	var sent := false
	for i in 40:
		await _settle(0.5)
		if peds.lawn_chat(Vector2(player.global_position.x, player.global_position.z)):
			sent = true
			break
	_check(sent, "walkers are sent to a lawn for a chat")
	var targets := 0
	var off := 0
	for o: Variant in peds.peds:
		var ped := o as Pedestrian
		if is_instance_valid(ped) and ped.reaction == Pedestrian.Reaction.WATCH:
			targets += 1
			var spot: Vector2 = ped.get("_target")
			if peds.on_road(spot) or Sight.inside_building(spot):
				off += 1
	var spawned := 0
	var before := peds.peds.size()
	for i in 60:
		var hit := peds.net.nearest(Vector2(326.0 + randf_range(-60.0, 90.0), 320.0 + randf_range(-60.0, 60.0)), 20.0)
		if not hit.is_empty() and spawned < 6 and peds.call("_spawn_chat", hit[2]):
			spawned += 1
	for i in range(before, peds.peds.size()):
		var spot: Vector2 = (peds.peds[i] as Pedestrian).pos2()
		targets += 1
		if peds.on_road(spot) or Sight.inside_building(spot) or Terrain.water_depth(spot.x, spot.y) > 0.0:
			off += 1
	_check(spawned > 0 and targets > 1 and off == 0, "conversation places are never on roads or in walls (%d bad of %d)" % [off, targets])

	scene.call("_debug_teleport", Vector2(372, 300))
	await _settle(6.0)
	birds.set("_warm", 4.0)
	await _settle(6.0)
	var bird_hits := 0
	var flights := 0
	for round_i in 4:
		birds.flush_all(Vector2(player.global_position.x, player.global_position.z))
		flights += birds.bird_count()
		for step in 8 * HZ:
			await physics_frame
			for p: Vector3 in birds.positions():
				var flat := Vector2(p.x, p.z)
				if Sight.inside_building(flat) and p.y < WorldChunk.ground_height(p.x, p.z) + Sight.height_at(flat) - 0.05:
					bird_hits += 1
	_check(flights > 0, "birds flew (%d)" % flights)
	_check(bird_hits == 0, "birds never inside building boxes (%d samples)" % bird_hits)

	var bin: Breakables.Prop = null
	for prop: Breakables.Prop in Breakables.live_bins():
		if not prop.broken:
			bin = prop
			break
	_check(bin != null, "a bin to hit")
	if bin != null:
		scene.call("_debug_teleport", Vector2(bin.position.x + 6.0, bin.position.z))
		await _settle(3.0)
		bin = null
		var at := Vector2(player.global_position.x, player.global_position.z)
		for prop: Breakables.Prop in Breakables.live_bins():
			if not prop.broken and (bin == null or Vector2(prop.position.x, prop.position.z).distance_to(at) < Vector2(bin.position.x, bin.position.z).distance_to(at)):
				bin = prop
		bins.fill[bin] = 3
		_check(Breakables.strike(bin, 1.0e6, Vector3(5.0, 0.0, 1.0)), "bin tips when struck")
		await _settle(1.0)
		_check(bins.spills.size() == 1 and bins.spills[0].nodes.size() >= 5, "bin spills lid, bags and litter")
		bins.spills[0].age = BinManager.FORCE_AFTER + 1.0
		await _settle(0.3)
		_check(bins.spills.is_empty() and not bin.broken, "bin is picked up and stands again")

	scene.call("_debug_teleport", Vector2(365, 316))
	await _settle(5.0)
	var stand: Dictionary = {}
	for c: Variant in life.cells.values():
		for toy: Dictionary in c.toys:
			if toy["kind"] == "stand":
				stand = toy
	_check(not stand.is_empty(), "a shop stand exists")
	if not stand.is_empty():
		life.play.knock_stand(stand, (stand["pos"] as Vector2) + Vector2(0.0, 1.0))
		_check(bool(stand["down"]) and int(life.play.played.get("shout", 0)) > 0, "stand falls and the owner shouts")

	Atmosphere.hour = 19.6
	await _settle(2.0)
	_check(StreetLife.dusk_at(Atmosphere.hour) > 0.5 and StreetLife.group_open("eve", Atmosphere.hour, 0.0) and not StreetLife.group_open("day", Atmosphere.hour, 0.0), "evening swaps the day dressing")
	print("test_town_life: %d failures" % failures)
	quit(1 if failures > 0 else 0)
