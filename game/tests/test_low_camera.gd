extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _clear(cam: TopDownCamera, actor: Vector3) -> bool:
	for i in range(1, 101):
		var q := actor.lerp(cam.global_position, i * 0.01)
		if Sight.height_at(Vector2(q.x, q.z)) > q.y - Terrain.height(q.x, q.z):
			return false
	return true


func _run() -> void:
	_check(TopDownCamera.low_block_for(20.0, 35.0, 58.0) == 0.0, "a low house behind the player does not block")
	_check(TopDownCamera.low_block_for(58.0, 35.0, 58.0) == 1.0 and TopDownCamera.low_block_for(80.0, 35.0, 58.0) == 1.0, "a tall one restores the normal pitch")
	Settings.iso_auto_rotate = false
	var main := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	main.set("start_at_track", false)
	root.add_child(main)
	Settings.iso_tilt = 0.0
	Settings.iso_auto_tilt = true
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	var cam: TopDownCamera = main.get("cam")
	_check(player.inventory.rounds_left(WeaponDefs.LEVER) == 9999, "work build starts with 9999 rounds (%d)" % player.inventory.rounds_left(WeaponDefs.LEVER))
	_check(CharMesh.ring_px() == 0.0, "no white ring")
	player.place_at(Terrain.at2(Vector2(323.0, 384.0)))
	for i in 6000:
		await physics_frame
		if i > 300 and streamer.ready_at(Vector2(323.0, 384.0)):
			break
	cam.set_mode(Settings.CamMode.CHASE, true)
	cam._yaw = 0.0
	cam._yaw_goal = 0.0
	cam.zoom = 1.0
	await _wait(2.5)
	var far_pitch := cam.rotation_degrees.x
	_check(cam.low_amount() < 0.01 and absf(far_pitch + 58.0) < 4.0, "normal zoom keeps the pitch (%.1f)" % far_pitch)
	cam.zoom = cam.zoom_min
	cam.set_process(false)
	var last := cam.rotation_degrees.x
	var jump := 0.0
	var lifted := 0.0
	for i in 180:
		cam._camera_step(1.0 / 60.0)
		jump = maxf(jump, absf(cam.rotation_degrees.x - last) * 60.0)
		last = cam.rotation_degrees.x
		lifted = maxf(lifted, cam._roof_lift)
	cam.set_process(true)
	_check(lifted < 0.5, "zooming in does not bounce the camera up (%.1f m)" % lifted)
	await _wait(2.0)
	_check(cam.rotation_degrees.x > -40.0 and cam.rotation_degrees.x < -30.0, "close zoom drops the camera (%.1f)" % cam.rotation_degrees.x)
	_check(jump < 60.0, "the drop is smooth (%.0f deg/s)" % jump)
	var h := cam.global_position.y - player.global_position.y
	_check(h < 10.0, "camera is low (%.1f m)" % h)
	var ahead := cam.project_ray_normal(Vector2(root.get_visible_rect().size.x * 0.5, 0.0))
	_check(ahead.y < -0.16, "the horizon stays out of view (%.2f)" % ahead.y)
	var reach := h / -ahead.y * Vector2(ahead.x, ahead.z).length() - Vector2(cam.global_position.x - player.global_position.x, cam.global_position.z - player.global_position.z).length()
	_check(reach > 18.0, "sees well ahead (%.1f m)" % reach)
	Settings.iso_tilt = 1.0
	await _wait(3.0)
	_check(cam.low_amount() < 0.05, "full manual tilt still looks straight down (%.1f)" % cam.rotation_degrees.x)
	Settings.iso_tilt = 0.0
	player.place_at(Vector3(282.28, 0.0, 329.82))
	cam._yaw = 64.7
	cam._yaw_goal = 64.7
	cam.snap()
	for yaw in [0.0, 64.7, 90.0, 180.0, 270.0]:
		cam._yaw = yaw
		cam._yaw_goal = yaw
		await _wait(3.0)
		_check(_clear(cam, player.global_position + Vector3.UP), "facade does not hide the player at yaw %.0f (pitch %.1f, low %.2f)" % [yaw, cam.rotation_degrees.x, cam.low_amount()])
	var car := VehicleFactory.make("sedan", RandomNumberGenerator.new(), "", Color.CORAL, 0)
	main.add_child(car)
	car.global_position = Terrain.at2(Vector2(323.0, 384.0)) + Vector3.UP
	player._finish_enter(car)
	await _wait(2.5)
	_check(cam.low_amount() < 0.01, "driving keeps its own camera")
	print("Low camera failures: ", failures)
	quit(1 if failures else 0)
