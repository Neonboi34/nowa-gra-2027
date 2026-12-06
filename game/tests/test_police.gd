extends SceneTree

var fails: Array[String] = []
var rng := RandomNumberGenerator.new()
var wanted: Wanted
var combat: Combat
var player: Player
var nodes: Array[Node] = []


func _initialize() -> void:
	rng.seed = 11
	_run.call_deferred()


func _fail(msg: String) -> void:
	fails.append(msg)
	print("FAIL ", msg)


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_fail(msg)


func _run() -> void:
	_test_pure()
	_world()
	await _test_follow()
	await _test_standing_ahead()
	await _test_reboard()
	if fails.is_empty():
		print("police ALL OK")
		quit(0)
	else:
		print("police FAILED: ", fails.size())
		quit(1)


func _test_pure() -> void:
	_check(PoliceDriver.follow_speed(3.0, 10.0, 2) <= 10.0, "no acceleration below desired gap")
	_check(PoliceDriver.follow_speed(2.0, 0.0, 2) == 0.0, "stopped target, close gap")
	_check(PoliceDriver.follow_speed(6.0, 0.0, 2) == 0.0, "stopped target, desired gap")
	_check(PoliceDriver.follow_speed(60.0, 5.0, 2) > 25.9, "catches up when far")
	_check(PoliceDriver.follow_speed(20.0, 10.0, 2) > 10.0, "catches up when above desired gap")
	_check(PoliceDriver.follow_gap(4, 10.0) < PoliceDriver.follow_gap(2, 10.0), "tighter gap at four stars")
	_check(PoliceDriver.follow_gap(2, 0.0) >= 6.0 and PoliceDriver.follow_gap(2, 100.0) <= 16.0, "gap bounds")
	_check(PoliceDriver.brake_decel(20.0, 0.0, 5.0) > 6.0, "hard braking when closing fast")
	_check(PoliceDriver.brake_decel(5.0, 5.0, 3.0) == 0.0, "no braking at equal speed")
	_check(PoliceDriver.brake_decel(3.0, 0.0, INF) == 0.0, "no braking without a target")
	print("pure logic done")


func _world() -> void:
	combat = Combat.new()
	root.add_child(combat)
	player = Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	combat.player = player
	wanted = Wanted.new()
	root.add_child(wanted)
	wanted.player = player
	wanted.combat = combat
	wanted.set_physics_process(false)
	wanted.level = 2.0


func _car(z: float, speed_v: float, police: bool) -> Vehicle:
	var v := VehicleFactory.police_car("sedan") if police else VehicleFactory.make("sedan", rng)
	root.add_child(v)
	v.position = Vector3(0, 0, z)
	v.linear_velocity = Vector3(0, 0, -speed_v)
	nodes.append(v)
	return v


func _drive_police(pc: Vehicle) -> PoliceDriver:
	var drv := PoliceDriver.new()
	drv.name = "Driver"
	drv.target = player
	drv.vehicle = pc
	pc.add_child(drv)
	pc.driver = drv
	pc.freeze = false
	drv._direct = true
	drv._los = true
	return drv


func _lead(v: Vehicle, target_speed: float) -> void:
	player.vehicle = v
	v.driver = player
	v.freeze = false
	v.set_controls(clampf((target_speed - v.speed()) * 0.5, 0.0, 1.0), 0.0, 0.0, false)


func _gap(a: Vehicle, b: Vehicle) -> float:
	return a.global_position.distance_to(b.global_position) - (a.length + b.length) * 0.5


func _clear_all() -> void:
	player.vehicle = null
	for n in nodes:
		if is_instance_valid(n):
			n.queue_free()
	nodes.clear()
	await physics_frame
	await physics_frame


func _test_follow() -> void:
	var lead := _car(0.0, 15.0, false)
	var pc := _car(26.0, 15.0, true)
	var drv := _drive_police(pc)
	var min_gap := INF
	var gap_end := 0.0
	var frames := 0
	while frames < 1500:
		await physics_frame
		frames += 1
		_lead(lead, 15.0)
		var g := _gap(pc, lead)
		min_gap = minf(min_gap, g)
		gap_end = g
		if not is_instance_valid(drv) or drv.deployed:
			_fail("follow: police deployed or lost")
			break
	print("follow: min bumper gap %.2f end gap %.2f end speed %.1f" % [min_gap, gap_end, pc.speed()])
	_check(min_gap > 3.0, "follow: bumper gap fell to %.2f" % min_gap)
	_check(absf(pc.speed() - lead.speed()) < 4.0, "follow: speed not matched")
	await _clear_all()


func _test_standing_ahead() -> void:
	var far_car := _car(-52.0, 0.0, false)
	var blocker := _car(-35.0, 0.0, true)
	blocker.handbrake = true
	var pc := _car(-10.0, 8.0, true)
	var drv := _drive_police(pc)
	var min_gap := INF
	var stopped := false
	var frames := 0
	while frames < 900:
		await physics_frame
		frames += 1
		_lead(far_car, 0.0)
		far_car.set_controls(0.0, 0.0, 0.0, true)
		blocker.set_controls(0.0, 0.0, 0.0, true)
		var g := _gap(pc, blocker)
		min_gap = minf(min_gap, g)
		if absf(pc.speed()) < 0.5 and g < 6.0:
			stopped = true
	print("standing: min gap %.2f stopped %s" % [min_gap, str(stopped)])
	_check(min_gap > 0.3, "standing: contact with the parked police car (%.2f)" % min_gap)
	_check(stopped, "standing: did not stop behind the parked police car")
	_check(is_instance_valid(drv), "standing: driver lost")
	await _clear_all()


func _test_reboard() -> void:
	var lead := _car(-18.0, 5.0, false)
	var pc := _car(0.0, 0.0, true)
	var drv := _drive_police(pc)
	drv._direct = false
	drv.deployed = true
	wanted.deploy(pc)
	pc.handbrake = true
	var cops := 0
	for n in get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f.home_car == pc:
			cops += 1
	_check(pc.driver == null, "reboard: deploy left a driver")
	_check(cops >= 1, "reboard: no cops remember the car")
	var boarded := false
	var frames := 0
	while frames < 600:
		await physics_frame
		frames += 1
		_lead(lead, 5.0)
		if pc.driver == drv:
			boarded = true
			break
	print("reboard: boarded %s after %d frames, deployed %s, direct %s, despawn %s" % [str(boarded), frames, str(drv.deployed), str(drv._direct), str(drv.wants_despawn)])
	_check(boarded, "reboard: car was not given back")
	_check(not drv.deployed, "reboard: still marked deployed")
	_check(not pc.handbrake, "reboard: handbrake still on")
	_check(drv._direct or drv.wants_despawn, "reboard: no mode after resume")
	await _clear_all()
	for n in get_nodes_in_group("fighters"):
		n.queue_free()
