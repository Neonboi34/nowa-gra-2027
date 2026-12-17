extends SceneTree

var failures := 0
var player: Player
var combat: Combat
var pedestrians: PedestrianManager
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL ", message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press_entry() -> void:
	var event := InputEventAction.new()
	event.action = &"enter_vehicle"
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(body)


func _traffic_car(x: float, speed: float) -> Array:
	var car := VehicleFactory.make("sedan", rng, "", Color.CORAL, 0)
	car.position = Vector3(x, 0.2, 0.0)
	root.add_child(car)
	var driver := TrafficDriver.new()
	car.add_child(driver)
	driver.set_physics_process(false)
	car.driver = driver
	car.linear_velocity = car.forward() * speed
	return [car, driver]


func _drive_like_traffic(car: Vehicle, frames: int) -> void:
	for i in frames:
		if is_instance_valid(car.driver) and car.driver is TrafficDriver:
			car.set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
		if player.vehicle == car:
			return


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 7
	_floor()
	player = Player.new()
	root.add_child(player)
	combat = Combat.new()
	root.add_child(combat)
	pedestrians = PedestrianManager.new()
	root.add_child(pedestrians)
	pedestrians.set_physics_process(false)
	combat.player = player
	combat.pedestrians = pedestrians
	combat._rng.seed = 7

	var pair := _traffic_car(0.0, 3.0)
	var car: Vehicle = pair[0]
	var driver: TrafficDriver = pair[1]
	player.place_at(Vector3(-(car.width * 0.5 + 0.9), 0.0, 0.0))
	await _frames(3)
	_check(player.jackable(car), "A slow traffic car must be jackable")
	_press_entry()
	await _frames(2)
	_check(car.jack_claim == player and is_instance_valid(player.entry_target()), "Entry request must claim a slow traffic car")
	var stopped_at := -1
	var moved_after_stop := 0.0
	var anchor := Vector3.ZERO
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		car.set_controls(1.0, 0.0, 0.0, false)
		if stopped_at < 0 and car.linear_velocity.length() < 0.3:
			stopped_at = i
			anchor = car.global_position
		if stopped_at >= 0:
			moved_after_stop = maxf(moved_after_stop, car.global_position.distance_to(anchor))
		if player.vehicle == car:
			break
	_check(stopped_at >= 0, "A claimed car must brake to a stop")
	_check(moved_after_stop < 0.6, "A claimed car must stay stopped (%.2f m)" % moved_after_stop)
	await _frames(4 * Engine.physics_ticks_per_second)
	_check(player.vehicle == car and car.driver == player, "Player must end up driving the jacked car")
	_check(car.jack_claim == null, "The claim must be released after a successful jack")
	_check(not driver.enabled, "The ejected driver must be switched off")
	player.place_at(Vector3(30.0, 0.0, 30.0))
	car.queue_free()
	await _frames(4)

	var fast := _traffic_car(60.0, 12.0)
	var fast_car: Vehicle = fast[0]
	player.place_at(Vector3(60.0 - (fast_car.width * 0.5 + 0.9), 0.0, 0.0))
	await _frames(2)
	_check(not player.jackable(fast_car), "A fast car must not be jackable")
	_press_entry()
	await _frames(3)
	_check(fast_car.jack_claim == null and player.entry_target() == null, "A fast car must refuse the entry request")
	player.place_at(Vector3(30.0, 0.0, 30.0))
	fast_car.queue_free()
	await _frames(4)

	var cancel := _traffic_car(-60.0, 2.0)
	var cancel_car: Vehicle = cancel[0]
	player.place_at(Vector3(-60.0 - (cancel_car.width * 0.5 + 0.9), 0.0, 0.0))
	await _frames(2)
	_press_entry()
	await _frames(3)
	_check(cancel_car.jack_claim == player, "Second request must claim the car")
	_press_entry()
	await _frames(Engine.physics_ticks_per_second)
	_check(player.entry_target() == null and cancel_car.jack_claim == null, "Cancelling must release the claim")
	_check(cancel_car.driver == cancel[1], "Cancelling must leave the driver in the car")
	player.place_at(Vector3(-60.0 - (cancel_car.width * 0.5 + 0.9), 0.0, 0.0))
	_press_entry()
	await _frames(3)
	_check(cancel_car.jack_claim == player, "Car must be claimable again")
	player.place_at(Vector3(-60.0, 0.0, 30.0))
	await _frames(Engine.physics_ticks_per_second)
	_check(cancel_car.jack_claim == null and player.entry_target() == null, "Walking away must release the claim")
	cancel_car.queue_free()
	await _frames(2)
	var brisk := _traffic_car(-120.0, 6.5)
	var brisk_car: Vehicle = brisk[0]
	_check(player.jackable(brisk_car), "A car at 6.5 m/s must be jackable")
	brisk_car.linear_velocity = brisk_car.forward() * 7.5
	_check(not player.jackable(brisk_car), "A car at 7.5 m/s must not be jackable")
	brisk_car.linear_velocity = brisk_car.forward() * 4.0
	player.place_at(Vector3(-120.0 - 6.0, 0.0, 0.0))
	player.velocity = Vector3(4.0, 0.0, 0.0)
	player._hint_t = 0.0
	player._jack_hint_scan(0.2)
	_check(brisk_car.jack_hint > 0.0, "Walking toward a slow traffic car must make it brake")
	player.velocity = Vector3(-4.0, 0.0, 0.0)
	brisk_car.jack_hint = 0.0
	player._hint_t = 0.0
	player._jack_hint_scan(0.2)
	_check(brisk_car.jack_hint == 0.0, "Walking away must not make a car brake")
	brisk_car.queue_free()
	player.queue_free()
	pedestrians.queue_free()
	combat.queue_free()
	await _frames(3)
	for task in LookPool._tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	LookPool._tasks.clear()
	if failures == 0:
		print("Vehicle jack OK")
	quit.call_deferred(1 if failures else 0)
