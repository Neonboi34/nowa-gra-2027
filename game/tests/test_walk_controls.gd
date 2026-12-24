extends SceneTree

const KEYS: Array[String] = ["move_left", "move_right", "move_up", "move_down", "run"]
const VIEWS: Array[int] = [Settings.CamMode.CHASE, Settings.CamMode.ISO, Settings.CamMode.TOP]

var failures := 0
var player: Player
var cam: TopDownCamera


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _hold(keys: Array, ticks: int) -> Vector2:
	for k in KEYS:
		if k in keys:
			Input.action_press(k)
		else:
			Input.action_release(k)
	var from := player.global_position
	for i in ticks:
		await physics_frame
	var moved := player.global_position - from
	return Vector2(moved.x, moved.z)


func _off(a: Vector2, b: Vector2) -> float:
	return absf(rad_to_deg(a.angle_to(b)))


func _run() -> void:
	Settings.cam_mode = Settings.CamMode.CHASE
	Settings.walk_mode = Settings.WalkMode.STEADY
	Settings.iso_auto_rotate = false
	var main := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	main.set("start_at_track", false)
	root.add_child(main)
	player = main.get("player")
	cam = main.get("cam")
	for i in 240:
		await physics_frame
	var home := player.global_position
	await _steady(home)
	await _car(main, home)
	await _character(home)
	await _hold([], 1)
	Settings.walk_mode = Settings.WalkMode.STEADY
	main.queue_free()
	await process_frame
	print("PASS walk controls" if failures == 0 else "FAIL walk controls (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _steady(home: Vector3) -> void:
	var yaw := cam.input_yaw()
	var first := Vector2.ZERO
	for view in VIEWS:
		cam.set_mode(view)
		for press in 3:
			player.place_at(home)
			await _hold([], 12)
			var went := await _hold(["move_left"], 30)
			if first == Vector2.ZERO:
				first = went
			_check(went.length() > 1.0 and _off(first, went) < 4.0, "left goes the same way in view %d, press %d (%.1f deg)" % [view, press + 1, _off(first, went)])
	player.place_at(home)
	await _hold([], 12)
	var before := await _hold(["move_up"], 24)
	cam.set_mode(Settings.CamMode.CHASE)
	var during := await _hold(["move_up"], 24)
	await _hold([], 10)
	var after := await _hold(["move_up"], 24)
	_check(_off(before, during) < 4.0 and _off(before, after) < 4.0, "changing the view never redirects a key")
	_check(is_equal_approx(yaw, cam.input_yaw()), "no view change or walk turns the view")


func _car(main: Node, home: Vector3) -> void:
	player.place_at(home)
	await _hold([], 20)
	var car := VehicleFactory.make("sedan", RandomNumberGenerator.new(), "", Color.CORAL, 0)
	main.add_child(car)
	car.global_position = home + Vector3(0.0, 1.0, 0.0)
	car.rotation.y = cam.input_yaw() + 1.2
	player._finish_enter(car)
	var low := INF
	var high := -INF
	for i in 130:
		await physics_frame
		car.linear_velocity = -car.global_basis.z * minf(i * 0.1, 9.0)
		if i > 90:
			low = minf(low, cam._base_pitch())
			high = maxf(high, cam._base_pitch())
	_check(high - low < 1.0, "speeding up keeps the viewing angle (%.2f deg)" % (high - low))
	_check(absf(angle_difference(cam.input_yaw(), car.rotation.y)) < 0.2, "the view follows the car")
	car.linear_velocity = Vector3.ZERO
	await physics_frame
	player._exit_vehicle()
	for i in 90:
		await physics_frame
	var left := cam.input_yaw()
	await _hold(["move_right"], 40)
	_check(player.vehicle == null and is_equal_approx(left, cam.input_yaw()), "the view stays where the car left it")
	car.queue_free()


func _character(home: Vector3) -> void:
	Settings.walk_mode = Settings.WalkMode.CHARACTER
	for view in VIEWS:
		cam.set_mode(view)
		player.place_at(home)
		await _hold([], 30)
		var facing := player.rotation.y
		await _hold(["move_left"], 20)
		_check(angle_difference(facing, player.rotation.y) > 0.4, "left turns the character in view %d" % view)
		await _hold([], 100)
		_check(absf(angle_difference(player.rotation.y, cam.input_yaw())) < 0.1, "the view ends behind the character in view %d" % view)
		var ahead := Vector2.UP.rotated(-player.rotation.y)
		var went := await _hold(["move_up"], 30)
		_check(_off(cam.view_forward(), ahead) < 6.0, "the minimap arrow points where the view looks in view %d" % view)
		_check(went.length() > 1.0 and _off(ahead, went) < 4.0, "forward follows the character in view %d (%.1f deg)" % [view, _off(ahead, went)])
	await _hold([], 60)
	cam.set_mode(Settings.CamMode.CHASE)
	await _hold([], 60)
	var held := cam.input_yaw()
	player.set_physics_process(false)
	player.aiming = true
	for i in 60:
		player.rotation.y += 0.05
		await physics_frame
	_check(absf(angle_difference(held, cam.input_yaw())) < 0.001, "aiming around never spins the view")
	player.aiming = false
	player.set_physics_process(true)
