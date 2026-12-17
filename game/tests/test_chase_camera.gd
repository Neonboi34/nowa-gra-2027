extends SceneTree

const BOOT_FRAMES := 300
const MAX_WAIT_FRAMES := 6000

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait_s(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame


func _run() -> void:
	_test_math()
	await _test_boot()
	print("PASS chase camera" if failures == 0 else "FAIL chase camera (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _test_math() -> void:
	_check(Settings.migrated_cam_mode(1, Settings.CamMode.TOP) == Settings.CamMode.CHASE, "old saves migrate to chase")
	_check(Settings.migrated_cam_mode(0, Settings.CamMode.ISO) == Settings.CamMode.CHASE, "unversioned saves migrate to chase")
	_check(Settings.migrated_cam_mode(Settings.CAM_REV, Settings.CamMode.ISO) == Settings.CamMode.ISO, "current saves keep their mode")
	var g := 30.0
	var cur := 0.0
	var fwd := TopDownCamera.chase_goal_for(Vector2(0.0, -5.0), Vector2.ZERO, cur, g, false, false)
	_check(is_equal_approx(fwd, 0.0), "walking straight ahead keeps the goal on the camera yaw (%.2f)" % fwd)
	var slight := TopDownCamera.chase_goal_for(Vector2(-1.5, -5.0), Vector2.ZERO, cur, g, false, false)
	_check(slight > 0.0 and slight < 17.0, "slight veer pulls the yaw (%.2f)" % slight)
	_check(TopDownCamera.chase_goal_for(Vector2(-5.0, -5.0), Vector2.ZERO, cur, g, false, false) == g, "45 degree diagonal holds the goal")
	_check(TopDownCamera.chase_goal_for(Vector2(-5.0, 0.0), Vector2.ZERO, cur, g, false, false) == g, "strafing holds the goal")
	_check(TopDownCamera.chase_goal_for(Vector2(0.0, 5.0), Vector2.ZERO, cur, g, false, false) == g, "walking backwards holds the goal")
	_check(TopDownCamera.chase_goal_for(Vector2(0.0, 0.2), Vector2.ZERO, cur, g, false, false) == g, "standing holds the goal")
	_check(TopDownCamera.chase_goal_for(Vector2(-5.0, -5.0), Vector2.ZERO, cur, g, false, true) == g, "aiming holds the goal")
	var fv := Vector2(-1.0, 0.0)
	var vg := TopDownCamera.chase_goal_for(fv * 12.0, fv, 0.0, 0.0, true, false)
	_check(absf(vg - 90.0) < 0.01, "vehicle goal is its heading (%.2f)" % vg)
	_check(TopDownCamera.chase_goal_for(-fv * 6.0, fv, 0.0, 12.0, true, false) == 12.0, "reversing holds the goal")
	var s := Vector2(0.0, 0.0)
	for i in 600:
		s = TopDownCamera.spring_angle(s.x, s.y, 90.0, 2.2, 1.0 / 60.0)
	_check(absf(s.x - 90.0) < 0.5 and s.x < 90.5, "spring settles without overshoot (%.2f)" % s.x)


func _test_boot() -> void:
	Settings.cam_mode = Settings.CamMode.CHASE
	Settings.iso_auto_rotate = false
	var packed := load("res://scenes/testmap.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	var cam: TopDownCamera = main.get("cam")
	for i in BOOT_FRAMES:
		await physics_frame
	var waited := 0
	while waited < MAX_WAIT_FRAMES and not streamer.ready_at(Vector2(player.global_position.x, player.global_position.z)):
		await physics_frame
		waited += 1
	_check(Settings.CamMode.CHASE == Settings.cam_mode and cam.is_chase(), "game starts in chase mode")
	await _frames(60)
	_check(cam.rotation_degrees.x < -50.0 and cam.rotation_degrees.x > -70.0, "chase pitch is steep (%.1f)" % cam.rotation_degrees.x)
	var z0 := cam.zoom
	cam.zoom = z0 * 1.5
	await _wait_s(1.5)
	_check(absf(cam.rotation_degrees.x - (-58.0)) < 6.0, "zoom keeps the pitch (%.1f)" % cam.rotation_degrees.x)
	cam.zoom = z0
	_check(not cam.rotate_view(1), "manual rotation is ignored in chase")
	cam.set_mode(Settings.CamMode.ISO)
	await _wait_s(1.0)
	_check(cam.mode() == Settings.CamMode.ISO and absf(cam.rotation_degrees.x + 38.0) < 1.0, "iso mode still reachable")
	cam.set_mode(Settings.CamMode.TOP)
	await _wait_s(1.0)
	_check(cam.mode() == Settings.CamMode.TOP and absf(cam.rotation_degrees.x + 90.0) < 0.5, "top-down mode still reachable")
	cam.set_mode(Settings.CamMode.CHASE, true)
	await _frames(30)

	var yaw_start := cam.yaw_deg()
	var p0 := player.global_position
	Input.action_press("move_left")
	await _wait_s(2.0)
	Input.action_release("move_left")
	_check(player.global_position.distance_to(p0) > 2.0, "player actually strafed (%.1f m)" % player.global_position.distance_to(p0))
	_check(absf(angle_difference(deg_to_rad(cam.yaw_deg()), deg_to_rad(yaw_start))) < deg_to_rad(3.0), "yaw holds while strafing on foot (%.1f -> %.1f)" % [yaw_start, cam.yaw_deg()])
	await _wait_s(0.5)
	var car := VehicleFactory.make("sedan", RandomNumberGenerator.new(), "", Color.CORAL, 0)
	main.add_child(car)
	car.global_position = player.global_position + Vector3(0.0, 1.0, 0.0)
	car.rotation.y = deg_to_rad(120.0)
	player._finish_enter(car)
	player.visible = false
	cam.snap()
	await _frames(20)
	var heading := cam.chase_heading_deg(car)
	await _drive(car, 10.0, 5.0)
	var d1 := absf(angle_difference(deg_to_rad(cam.yaw_deg()), deg_to_rad(heading)))
	_check(d1 < deg_to_rad(8.0), "yaw settles behind a moving car (diff %.1f deg)" % rad_to_deg(d1))
	car.rotation.y += deg_to_rad(-80.0)
	var heading2 := cam.chase_heading_deg(car)
	await _drive(car, 10.0, 0.4)
	var early := absf(angle_difference(deg_to_rad(cam.yaw_deg()), deg_to_rad(heading2)))
	_check(early > deg_to_rad(5.0), "yaw lags a sharp turn instead of snapping (%.1f deg)" % rad_to_deg(early))
	await _drive(car, 10.0, 5.0)
	var d2 := absf(angle_difference(deg_to_rad(cam.yaw_deg()), deg_to_rad(cam.chase_heading_deg(car))))
	_check(d2 < deg_to_rad(8.0), "yaw follows the new heading within 5 s (diff %.1f deg)" % rad_to_deg(d2))
	await _drive(car, 10.0, 2.0)
	await _drive(car, -6.0, 0.5)
	var held := cam.yaw_deg()
	car.rotation.y += deg_to_rad(40.0)
	await _drive(car, -6.0, 2.0)
	_check(absf(angle_difference(deg_to_rad(cam.yaw_deg()), deg_to_rad(held))) < deg_to_rad(3.0), "yaw holds while reversing")


func _drive(car: Vehicle, speed: float, sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await physics_frame
		car.linear_velocity = -car.global_basis.z * speed
		car.angular_velocity = Vector3.ZERO
