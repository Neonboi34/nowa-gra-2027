extends SceneTree

const MODELS := ["brzdac", "bis", "beskid", "sport", "kant", "stratos", "tarpan", "polo", "szlak", "zar", "van", "box_truck", "bus", "tractor_old", "pickup"]

var failures := 0
var player: Player
var combat: Combat
var manager := PedestrianManager.new()
var play := StreetPlay.new()
var rng := RandomNumberGenerator.new()
var spots := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await physics_frame


func _car(id: String, at: Vector3, police := false) -> Vehicle:
	var v := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
	v.freeze = true
	v.position = at
	root.add_child(v)
	v.police = police
	var driver := TrafficDriver.new()
	v.add_child(driver)
	driver.vehicle = v
	driver.set_physics_process(false)
	v.driver = driver
	return v


func _driver_seat(v: Vehicle) -> CarOccupants.Seat:
	return v.occupants.seats[0]


func _actor(kind: String, at: Vector3) -> StreetPlay.Actor:
	spots += 1
	var spot := {"kind": kind, "pos": at, "yaw": 0.0, "id": spots}
	var actor := play._spawn(spot)
	play.actors[spots] = actor
	return actor


func _shoot(from: Vector3, at: Vector3, aim := false) -> void:
	player.global_position = Vector3(from.x, 0.0, from.z)
	await _frames(2)
	var d := at - from
	combat.fire(player, from, Vector2(d.x, d.z), WeaponDefs.LEVER, 1.0, "player", from, at if aim else Vector3.INF)


func _head(v: Vehicle) -> Vector3:
	return v.tilt_node().global_transform * _driver_seat(v).head


func _inside(v: Vehicle, seat: CarOccupants.Seat) -> String:
	var body := seat.body
	var skel := body.skel
	var s := body.look.body_scale()
	var k := body.scale.x
	var layout := v.cabin_layout()
	var roof := minf(float(layout["top"]), v.roof_height)
	var bad := ""
	for i in CharMesh.COUNT:
		var p := body.transform * skel.get_bone_global_pose(i).origin
		var up := (0.23 if i == CharMesh.HEAD else 0.09) * s * k
		var side := 0.06 * s * k
		if absf(p.x) + side > v.width * 0.5 or p.y + up > roof + 0.02 or p.y < 0.2 or absf(p.z) > v.length * 0.5:
			bad += " %s%s" % [CharMesh.NAMES[i], p]
	return bad


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 5
	var sfx := Sfx.new()
	root.add_child(sfx)
	combat = Combat.new()
	root.add_child(combat)
	manager.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(manager)
	player = Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.place_at(Vector3(60, 0, 60))
	combat.player = player
	combat.pedestrians = manager
	var life := StreetLife.new()
	root.add_child(play)
	play.setup(life)

	Vehicle.focus = Vector3.ZERO
	var seated := 0
	var outside := ""
	for id: String in MODELS:
		var v := _car(id, Vector3.ZERO)
		await _frames(30)
		if v.occupants != null and not v.occupants.seats.is_empty() and _driver_seat(v).body != null:
			seated += 1
			if v.occupants.seats.size() == 1 and id != "bus" and id != "tractor_old":
				var second := CarOccupants.Seat.new()
				second.side = 1.0
				v.occupants.seats.append(second)
				await _frames(30)
			for seat in v.occupants.seats:
				var bad := _inside(v, seat) if seat.body != null else " no body"
				if bad != "":
					outside += " [" + v.model + bad + "]"
		v.free()
	_check(seated >= 10, "drivers exist near (%d models)" % seated)
	_check(outside == "", "seated bodies stay inside the car box" + outside)
	var fleet: Array[Vehicle] = []
	for i in 20:
		fleet.append(_car("kant", Vector3((i % 10) * 5.0 - 25.0, 0, (i / 10) * 12.0 + 6.0)))
	await _frames(100)
	_check(CarOccupants.bodies <= CarOccupants.CAP and CarOccupants.bodies >= CarOccupants.CAP - 1, "body count is bounded (%d)" % CarOccupants.bodies)
	Vehicle.focus = Vector3(400, 0, 0)
	await _frames(12)
	_check(CarOccupants.bodies == 0, "occupants are freed when far (%d)" % CarOccupants.bodies)
	for v in fleet:
		v.free()
	fleet.clear()

	Vehicle.focus = Vector3.ZERO
	var car := _car("kant", Vector3.ZERO)
	await _frames(30)
	var seat := _driver_seat(car)
	var head := _head(car)
	var kills := combat.kills
	var hp := car.hp
	var door := Vector3(-car.width * 0.5, 0.55, head.z)
	await _shoot(Vector3(-8.0, 1.3, head.z), door, true)
	_check(seat.hp == CarOccupants.HP and not seat.dead and car.hp < hp, "a shot at the door panel only hits the car")
	await _frames(40)
	await _shoot(Vector3(-8.0, 1.3, head.z), head)
	_check(seat.dead and car.driver == null and combat.kills == kills + 1, "a shot through the window kills the driver and counts")
	await _frames(12)
	_check(seat.body != null and seat.body.dead, "the dead driver stays slumped in the seat")
	car.free()

	var truck := _car("box_truck", Vector3.ZERO)
	await _frames(30)
	seat = _driver_seat(truck)
	head = _head(truck)
	await _shoot(Vector3(-8.0, 1.3, head.z), head)
	_check(seat.dead, "a flat shot at a tall cab reaches the driver")
	truck.free()

	var jacked := _car("kant", Vector3.ZERO)
	await _frames(30)
	var look := _driver_seat(jacked).look
	var before := manager.peds.size()
	combat._rng.seed = 7
	combat.eject_driver(jacked, player, -1.0)
	var ejected: Pedestrian = manager.peds[-1] if manager.peds.size() > before else null
	_check(ejected == null or (ejected.body.look == look and ejected.body.get_parent() == ejected and ejected.body.scale.is_equal_approx(Vector3.ONE)), "the ejected driver keeps the same body")
	_check(jacked.occupants.seats.is_empty(), "the seat is empty after the ejection")
	player.place_at(Vector3(60, 0, 60))
	player._finish_enter(jacked)
	_check(not player.visible and jacked.occupants.seats.size() == 1 and _driver_seat(jacked).body != null and _driver_seat(jacked).look == player.body.look, "the player takes the seat on the same frame")
	_check(_inside(jacked, _driver_seat(jacked)) == "", "the player fits the cabin")
	player.vehicle = null
	player.visible = true
	jacked.free()
	for ped: Pedestrian in manager.peds.duplicate():
		manager.release_ped(ped)

	kills = combat.kills
	_check(not StreetPlay.HOURS.has("kid"), "no children among the street actors")
	var ages := RandomNumberGenerator.new()
	var youngest := 1.0
	for i in 2000:
		youngest = minf(youngest, CharLook.random(ages).age)
	_check(youngest >= CharLook.ADULT, "every random person is an adult")

	var guest := _actor("guest", Vector3(20, 0, -40))
	var chess := _actor("chess", Vector3(24, 0, -40))
	await _frames(5)
	await _shoot(Vector3(20, 1.3, -33), Vector3(20, 1.3, -40))
	_check(not play.actors.has(guest.spot["id"]) and guest.spot.has("gone") and combat.kills == kills + 1, "a cafe guest becomes a pedestrian and dies")
	_check(not play.actors.has(chess.spot["id"]) and manager.peds.size() == 2, "a neighbour within earshot flees as a pedestrian")
	for ped: Pedestrian in manager.peds.duplicate():
		manager.release_ped(ped)

	var sitter := Pedestrian.new()
	sitter.manager = manager
	manager.add_child(sitter)
	sitter.global_position = Vector3(-30, 0, -40)
	sitter.set_physics_process(false)
	sitter.mode = Pedestrian.Mode.SIT
	sitter.body.hold(CharBody.Gesture.SIT)
	manager.peds.append(sitter)
	await _frames(30)
	kills = combat.kills
	await _shoot(Vector3(-30, 1.3, -33), Vector3(-30, 1.3, -40))
	_check(sitter.state == Pedestrian.State.DOWN and combat.kills == kills + 1, "a pedestrian on a bench can be shot")

	print("FAILURES ", failures)
	life.free()
	quit(1 if failures > 0 else 0)
