extends SceneTree

var failures := 0
var combat := Combat.new()
var player := Player.new()
var wanted := Wanted.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(label, " OK" if ok else " FAILED")
	if not ok:
		failures += 1


func _run() -> void:
	root.add_child(combat)
	root.add_child(player)
	root.add_child(wanted)
	player.set_physics_process(false)
	wanted.set_physics_process(false)
	combat.player = player
	wanted.player = player
	wanted.combat = combat
	var cop := combat.spawn_fighter("police", Vector3.ZERO, WeaponDefs.PISTOL, 70.0, 0.0)
	cop.set_physics_process(false)
	player.position = Vector3.BACK * 15.0
	for i in 12:
		cop._los = cop.vision.sample(combat, cop, player.position, 32.0, 0.15, 0.15)
	_check(not wanted.cop_sees_player(), "behind")
	player.position = Vector3.FORWARD * 15.0
	cop._fighter_step(0.1)
	_check(not wanted.cop_sees_player(), "suspicion delay")
	for i in 12:
		cop._fighter_step(0.1)
	_check(wanted.cop_sees_player(), "front")
	player.position = Vector3.BACK * 80.0
	cop._fighter_step(0.2)
	combat.noise(Vector3.RIGHT * 9.0, 24.0)
	for i in 150:
		await physics_frame
		cop._fighter_step(1.0 / Engine.physics_ticks_per_second)
	_check(cop.position.x > 2.0 and wanted.level == 0.0, "investigate gunshot")
	wanted.level = 1.0
	player.position = cop.position + Vector3.FORWARD * 4.0
	cop._fighter_step(0.1)
	_check(cop._los, "close awareness")
	player.position = Vector3.BACK * 80.0
	cop._fighter_step(0.2)
	var visited := false
	var searched := false
	for i in 1050:
		await physics_frame
		cop._fighter_step(1.0 / Engine.physics_ticks_per_second)
		if cop._look_time > 0.0 and cop._point_index == 0 and cop.position.distance_to(cop._last_seen) < 1.0:
			visited = true
		if visited and cop._point_index > 0 and cop._look_time > 0.0 and cop.position.distance_to(cop._last_seen) > 3.0:
			searched = true
			break
	_check(visited and searched, "last sighting then search")
	var pm := PedestrianManager.new()
	combat.pedestrians = pm
	pm.net.load_data({"nodes": [-6, 0, -4, 5, 4, 5, 6, 0], "edges": [
		[0, 1, 0, 20, [-6, 0, -4, 5]], [1, 2, 0, 20, [-4, 5, 4, 5]], [2, 3, 0, 20, [4, 5, 6, 0]]]})
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5, 5, 6)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	cop.position = Vector3.LEFT * 6.0
	var goal := Vector3.RIGHT * 6.0
	var routed := false
	for i in 820:
		await physics_frame
		cop._move(cop._navigate(goal, 1.0 / Engine.physics_ticks_per_second) * cop.speed, 1.0 / Engine.physics_ticks_per_second)
		routed = routed or (not cop._route_points.is_empty() and cop.position.z > 3.0)
		if cop.position.distance_to(goal) < 0.8:
			break
	_check(routed and cop.position.distance_to(goal) < 0.8, "route around box")
	combat.pedestrians = null
	pm.free()
	cop.queue_free()
	wall.queue_free()
	await _traffic()
	print("police AI OK" if failures == 0 else "police AI FAILED")
	quit(0 if failures == 0 else 1)


func _traffic() -> void:
	var tm := TrafficManager.new()
	root.add_child(tm)
	tm.set_process(false)
	var car := VehicleFactory.make("sedan", RandomNumberGenerator.new())
	root.add_child(car)
	car.freeze = false
	car.auto_reverse = false
	var driver := TrafficDriver.new()
	driver.vehicle = car
	driver.manager = tm
	driver.net = tm.net
	driver.path = PackedVector2Array([Vector2(0, 20), Vector2(0, -180)])
	driver.cum = PackedFloat32Array([0, 200])
	driver.progress = 20.0 - car.cg_to_rear
	car.add_child(driver)
	car.driver = driver
	var ped := Pedestrian.new()
	root.add_child(ped)
	ped.position = Vector3.FORWARD * 5.2
	tm.obstacles = [ped]
	tm._index_obstacles()
	CharEvents.events.clear()
	var first_honk := -1.0
	var repeats := 0
	var clearance := INF
	for i in 2700:
		await physics_frame
		if not CharEvents.events.is_empty() and CharEvents.events.back()[2] == CharEvents.Kind.HORN:
			if first_honk < 0.0:
				first_honk = tm.time
			repeats += 1
			CharEvents.events.clear()
		if absf(car.position.z - ped.position.z) < 1.5:
			clearance = minf(clearance, absf(car.position.x))
		if car.position.z < -9.0:
			break
	print("car ", car.position, " gap ", driver._lead_gap, " clearance ", clearance, " first horn ", first_honk, " horns ", repeats)
	_check(first_honk >= 1.9 and repeats >= 2 and car.position.z < -9.0 and clearance > car.width * 0.5 + 0.3, "honk and pass")
