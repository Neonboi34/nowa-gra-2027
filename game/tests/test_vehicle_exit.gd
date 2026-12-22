extends SceneTree

var failures := 0
var player: Player
var combat: Combat
var pedestrians: PedestrianManager
var rng := RandomNumberGenerator.new()
var fps := 60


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


func _spawn(id: String, x: float, frozen := true) -> Vehicle:
	var v := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
	v.freeze = frozen
	root.add_child(v)
	v.position = Vector3(x, 0, 0)
	return v


func _seat(car: Vehicle) -> void:
	player.vehicle = car
	car.driver = player
	player.visible = false
	player._set_collisions(false)
	player._seat_time = 1.0
	player.global_position = car.global_position


func _wall_at(p: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.35, 2.0, 3.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = p + Vector3(0.0, 1.0, 0.0)
	root.add_child(wall)
	return wall


func _reset(car: Vehicle) -> void:
	player.vehicle = null
	player.visible = true
	player._set_collisions(true)
	player._busy = false
	player._exit = null
	player.place_at(Vector3(300, 0, 300))
	car.queue_free()


func _run() -> void:
	InputSetup.ensure()
	fps = Engine.physics_ticks_per_second
	rng.seed = 5
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(2000, 1, 2000)
	ground_shape.shape = ground_box
	ground.add_child(ground_shape)
	ground.position = Vector3(0, -0.5, 0)
	root.add_child(ground)
	player = Player.new()
	root.add_child(player)
	combat = Combat.new()
	root.add_child(combat)
	pedestrians = PedestrianManager.new()
	root.add_child(pedestrians)
	pedestrians.set_physics_process(false)
	combat.player = player
	combat.pedestrians = pedestrians
	combat._rng.seed = 5

	await _test_approach_cancel()
	await _test_commit_and_buffer()
	await _test_slow_exit()
	await _test_blocked_side()
	await _test_both_blocked()
	await _test_dive()
	await _test_bike_exit("bicycle")
	await _test_bike_exit("moto_sport")

	player.queue_free()
	pedestrians.queue_free()
	combat.queue_free()
	await _frames(3)
	for task in LookPool._tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	LookPool._tasks.clear()
	print("Vehicle exit: %d failures" % failures)
	quit.call_deferred(1 if failures else 0)


func _test_approach_cancel() -> void:
	var car := _spawn("sedan", 0.0)
	player.place_at(Vector3(-(car.width * 0.5 + 3.0), 0, 0))
	await _frames(3)
	_press_entry()
	await _frames(4)
	_check(is_instance_valid(player._entry_car) and player._entry_time < 0.0, "Entry should start with the approach walk")
	Input.action_press("move_up")
	await _frames(3)
	Input.action_release("move_up")
	_check(not is_instance_valid(player._entry_car) and car.entry_user == null and car._door_angle == 0.0, "Movement during the approach must cancel the entry")
	car.queue_free()
	await _frames(2)


func _test_commit_and_buffer() -> void:
	var car := _spawn("sedan", 0.0)
	player.place_at(car.to_global(car.entry_stand(-1.0)))
	await _frames(3)
	_press_entry()
	var committed := false
	for i in 2 * fps:
		await physics_frame
		if player._entry_time > 0.3:
			committed = true
			break
	_check(committed, "Entry should reach the commit phase")
	Input.action_press("move_up")
	Input.action_press("move_left")
	await _frames(fps / 4)
	_check(is_instance_valid(player._entry_car) and not player._entry_reversing, "Movement must not cancel a committed entry")
	_press_entry()
	await _frames(fps / 4)
	_check(is_instance_valid(player._entry_car) and not player._entry_reversing, "The enter key must not cancel a committed entry")
	var seated := false
	var throttle_on_first_frame := 0.0
	for i in 4 * fps:
		await physics_frame
		if player.vehicle == car:
			seated = true
			throttle_on_first_frame = car.throttle
			break
	Input.action_release("move_up")
	Input.action_release("move_left")
	_check(seated, "A committed entry must finish while movement is held")
	_check(throttle_on_first_frame > 0.0, "Held throttle must apply on the first seated frame (%.2f)" % throttle_on_first_frame)
	_press_entry()
	await _frames(5)
	_check(player.vehicle == car and player._exit == null, "A double tap right after seating must not exit the car")
	car.driver = null
	_reset(car)
	await _frames(3)


func _test_slow_exit() -> void:
	var car := _spawn("sedan", 0.0)
	await _frames(3)
	_seat(car)
	_press_entry()
	await _frames(3)
	var e := player._exit
	_check(e != null and e.mode == VehicleExit.Mode.STEP and not e.done, "A stopped car should start a step-out")
	var inside := absf(car.to_local(player.global_position).x) < car.width * 0.5
	_check(inside, "The step-out should start inside the cabin")
	_check(player.vehicle == null and car.driver == null, "The driver slot must be released at the start of the exit")
	await _frames(fps * 6 / 10)
	_check(e != null and not e.done, "The exit must not finish instantly")
	await _frames(fps)
	var local := car.to_local(player.global_position)
	_check(player._exit == null and not player._busy and player.visible and player.body.visible, "The exit should end with a free, visible character")
	_check(absf(local.x) > car.width * 0.5 + 0.2, "The character should stand outside the hull (x %.2f)" % local.x)
	_check(not VehicleExit.spot_blocked(player, player.global_position), "The character must not stand inside collision")
	_check(car.entry_user == null and car._door_angle == 0.0 and not player.body._entry_active, "The door must be shut and the lock released")
	_reset(car)
	await _frames(3)


func _test_blocked_side() -> void:
	var car := _spawn("sedan", 0.0)
	var wall := _wall_at(car.to_global(car.entry_stand(-1.0)))
	await _frames(4)
	_seat(car)
	_press_entry()
	await _frames(3)
	var e := player._exit
	_check(e != null and e.mode == VehicleExit.Mode.STEP and e.side > 0.0, "A blocked driver side must use the other door")
	await _frames(2 * fps)
	_check(car.to_local(player.global_position).x > car.width * 0.5, "The character should end up on the free side")
	_check(not VehicleExit.spot_blocked(player, player.global_position), "The free side exit must end outside collision")
	wall.queue_free()
	_reset(car)
	await _frames(3)


func _test_both_blocked() -> void:
	var car := _spawn("sedan", 0.0)
	var wall_a := _wall_at(car.to_global(car.entry_stand(-1.0)))
	var wall_b := _wall_at(car.to_global(car.entry_stand(1.0)))
	await _frames(4)
	_seat(car)
	_press_entry()
	await _frames(2)
	_check(player._exit == null and not player._busy and player.visible, "With both sides blocked the exit must teleport at once")
	var local := car.to_local(player.global_position)
	var outside := absf(local.x) > car.width * 0.5 + 0.3 or absf(local.z) > car.length * 0.5 + 0.3
	_check(outside and not VehicleExit.spot_blocked(player, player.global_position), "The teleport must land on a free spot outside the car")
	var probe := VehicleExit.create(player.body, car, false, player)
	_check(VehicleExit.choose_side(player, car, false) == 0.0, "Both sides must report as blocked")
	probe.free()
	wall_a.queue_free()
	wall_b.queue_free()
	_reset(car)
	await _frames(3)


func _test_dive() -> void:
	var car := _spawn("sedan", 0.0, false)
	await _frames(30)
	_seat(car)
	car.linear_velocity = car.forward() * 9.0
	_press_entry()
	await _frames(2)
	var e := player._exit
	_check(e != null and e.mode == VehicleExit.Mode.DIVE, "A fast car should start a dive")
	await _frames(fps / 2)
	_check(player.body.is_ragdoll() or player.body.is_down(), "The diver should tumble")
	_check(car.driver == null and car.linear_velocity.length() > 2.0, "The car should keep rolling without a driver")
	await _frames(fps * 3)
	_check(car._door_angle == 0.0 and car.entry_user == null, "The door should swing shut after the dive")
	_check(not player._busy and player._exit == null, "The player must be free after the dive")
	_reset(car)
	await _frames(3)


func _test_bike_exit(id: String) -> void:
	var bike := _spawn(id, 0.0, false)
	await _frames(30)
	_seat(bike)
	await _frames(3)
	_press_entry()
	await _frames(3)
	var e := player._exit
	_check(e != null and e.mode == VehicleExit.Mode.STEP and not e.done, id + " should step off")
	await _frames(2 * fps)
	var local := bike.to_local(player.global_position)
	_check(player._exit == null and player.visible and not player._busy, id + " exit should end with a free character")
	_check(absf(local.x) > 0.3 and not VehicleExit.spot_blocked(player, player.global_position), id + " rider should stand beside the bike")
	_check(bike.driver == null and bike.entry_user == null, id + " should be released")
	_check(absf(bike.roll.phi) < 0.3, id + " should rest on its stand (%.2f)" % bike.roll.phi)
	bike.roll.crash(3.0, 0.5)
	await _frames(2 * fps)
	_check(absf(bike.roll.phi) > 1.0, id + " should fall over when hit (%.2f)" % bike.roll.phi)
	_reset(bike)
	await _frames(3)
