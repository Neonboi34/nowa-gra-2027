extends SceneTree

const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var passed := _check_reversal()
	passed = _check_analog_heading() and passed
	passed = _check_accel_and_stop() and passed
	passed = _check_player_reversal() and passed
	passed = _check_stand_turn() and passed
	passed = _check_arm_swing() and passed
	passed = _check_traits() and passed
	print("Character locomotion ", "OK" if passed else "FAILED")
	quit(0 if passed else 1)


func _check_reversal() -> bool:
	var loco := CharLoco.player()
	loco.snap(0.0, Vector2(0.0, -7.5))
	var max_jump := 0.0
	var min_speed := INF
	var done := -1.0
	var prev := loco.heading
	for frame in 180:
		var flow := loco.step(Vector2(0.0, 1.0), 7.5, DT)
		max_jump = maxf(max_jump, absf(angle_difference(prev, loco.heading)))
		prev = loco.heading
		min_speed = minf(min_speed, flow.length())
		if done < 0.0 and flow.y > 7.0 and absf(angle_difference(loco.heading, PI)) < 0.1:
			done = float(frame + 1) * DT
	var passed := done > 0.35 and done < 1.4 and max_jump < 0.3 and min_speed < 1.0
	print("Run reversal: %s (%.2f s to full speed the other way, max heading step %.3f rad, slowest %.2f m/s)"
		% ["OK" if passed else "FAILED", done, max_jump, min_speed])
	return passed


func _check_analog_heading() -> bool:
	var loco := CharLoco.player()
	loco.snap(0.0)
	var angle := 0.0
	var max_jump := 0.0
	var max_lag := 0.0
	var near_octant := 0
	var samples := 0
	var prev := 0.0
	for frame in 480:
		angle += 0.35 * DT
		var dir := Vector2(sin(angle), -cos(angle))
		loco.step(dir, 4.2, DT)
		var heading := loco.heading
		max_jump = maxf(max_jump, absf(angle_difference(prev, heading)))
		prev = heading
		if frame > 60:
			max_lag = maxf(max_lag, absf(angle_difference(heading, -angle)))
			samples += 1
			var octant := fposmod(heading, PI * 0.25)
			if minf(octant, PI * 0.25 - octant) < 0.02:
				near_octant += 1
	var share := float(near_octant) / samples
	var passed := max_jump < 0.05 and max_lag < 0.5 and share < 0.15
	print("Analog heading: %s (max step %.4f rad, max lag %.2f rad, %.0f%% of samples within 1 degree of a 45 degree direction)"
		% ["OK" if passed else "FAILED", max_jump, max_lag, share * 100.0])
	return passed


func _check_accel_and_stop() -> bool:
	var loco := CharLoco.player()
	loco.snap(0.0)
	var start := -1.0
	for frame in 120:
		var flow := loco.step(Vector2(1.0, 0.0), 7.5, DT)
		if start < 0.0 and flow.length() > 7.4:
			start = float(frame + 1) * DT
	var stop_frames := 0
	var slide := 0.0
	while loco.vel.length() > 0.01 and stop_frames < 240:
		slide += loco.vel.length() * DT
		loco.step(Vector2.ZERO, 0.0, DT)
		stop_frames += 1
	var stop := float(stop_frames) * DT
	var passed := start > 0.15 and start < 0.8 and stop > 0.1 and stop < 0.8 and slide > 0.3 and slide < 2.0
	print("Accel and stop: %s (full speed in %.2f s, stop in %.2f s, slide %.2f m)" % ["OK" if passed else "FAILED", start, stop, slide])
	return passed


func _check_player_reversal() -> bool:
	InputSetup.ensure()
	var player := Player.new()
	root.add_child(player)
	player.set_physics_process(false)
	player.position = Vector3(500.0, 0.0, 500.0)
	Input.action_press("move_up")
	Input.action_press("run")
	var prev := player.rotation.y
	var max_jump := 0.0
	var reached := 0.0
	var turned := -1.0
	for frame in 240:
		if frame == 90:
			Input.action_release("move_up")
			Input.action_press("move_down")
		player._move_on_foot(DT)
		if frame == 89:
			reached = player.velocity.length()
		max_jump = maxf(max_jump, absf(angle_difference(prev, player.rotation.y)))
		prev = player.rotation.y
		if frame > 90 and turned < 0.0 and absf(angle_difference(player.rotation.y, PI)) < 0.1 and player.velocity.z > 6.0:
			turned = float(frame - 90) * DT
	Input.action_release("move_down")
	Input.action_release("run")
	var passed := reached > 7.0 and turned > 0.3 and turned < 1.4 and max_jump < 0.3
	print("Player run reversal: %s (speed before %.2f m/s, %.2f s to run back, max heading step %.3f rad)"
		% ["OK" if passed else "FAILED", reached, turned, max_jump])
	player.free()
	return passed


func _check_stand_turn() -> bool:
	var owner := Node3D.new()
	root.add_child(owner)
	var body := CharBody.new()
	body.setup(CharLook.hero())
	owner.add_child(body)
	body.set_process(false)
	body.auto_idle = false
	for frame in 90:
		body._motion(DT, body.global_position)
		body._animate(DT)
	owner.rotation.y = 0.4
	var calm := true
	for frame in 60:
		body._motion(DT, body.global_position)
		body._animate(DT)
		calm = calm and not body._stepturn
	var held := absf(angle_difference(body.global_rotation.y, 0.0)) < 0.05
	owner.rotation.y = 1.8
	body._motion(DT, body.global_position)
	body._animate(DT)
	var prev := body.global_rotation.y
	var max_jump := 0.0
	var stepped := false
	var settled := -1.0
	for frame in 150:
		body._motion(DT, body.global_position)
		body._animate(DT)
		var yaw := body.global_rotation.y
		max_jump = maxf(max_jump, absf(angle_difference(prev, yaw)))
		prev = yaw
		stepped = stepped or body._turn_w > 0.5
		if settled < 0.0 and absf(angle_difference(yaw, 1.8)) < 0.06:
			settled = float(frame + 1) * DT
	var passed := calm and held and stepped and max_jump < 0.12 and settled > 0.2 and settled < 1.5
	print("Standing turn: %s (small turn held %s, big turn stepped %s, max yaw step %.3f rad, aligned after %.2f s)"
		% ["OK" if passed else "FAILED", held, stepped, max_jump, settled])
	owner.free()
	return passed


func _arm_swing(look: CharLook, speed: float) -> float:
	var body := CharBody.new()
	body.setup(look)
	root.add_child(body)
	body.set_process(false)
	body.auto_idle = false
	var low := INF
	var high := -INF
	for frame in 300:
		body.position += Vector3.FORWARD * speed * DT
		body._motion(DT, body.global_position)
		body._animate(DT)
		if frame < 120:
			continue
		var shoulder := body.skel.get_bone_global_pose(CharMesh.UARM_L).origin
		var elbow := body.skel.get_bone_global_pose(CharMesh.UARM_L + 1).origin
		var swing := rad_to_deg(atan2(-(elbow - shoulder).z, -(elbow - shoulder).y))
		low = minf(low, swing)
		high = maxf(high, swing)
	body.free()
	return (high - low) * 0.5


func _check_arm_swing() -> bool:
	var hero := CharLook.hero()
	var walk := _arm_swing(hero, 1.5)
	var brisk := _arm_swing(hero, 4.2)
	var run := _arm_swing(hero, 7.5)
	var passed := walk > 5.0 and walk < 13.0 and brisk > 15.0 and brisk < 28.0 and run > 24.0 and run < 38.0 and walk < brisk and brisk < run
	print("Arm swing half amplitude: %s (walk %.1f, brisk %.1f, run %.1f degrees)" % ["OK" if passed else "FAILED", walk, brisk, run])
	return passed


func _check_traits() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen := {}
	var same := true
	var min_asym := INF
	var max_asym := -INF
	var min_pace := INF
	var max_pace := -INF
	for i in 40:
		var look := CharLook.random(rng)
		var asym := look.asym
		var pace := look.pace
		look.derive_traits()
		same = same and is_equal_approx(asym, look.asym) and is_equal_approx(pace, look.pace)
		seen[snappedf(asym, 0.001)] = true
		min_asym = minf(min_asym, asym)
		max_asym = maxf(max_asym, asym)
		min_pace = minf(min_pace, pace)
		max_pace = maxf(max_pace, pace)
	var passed := same and seen.size() > 20 and min_asym >= -0.121 and max_asym <= 0.121 and min_pace >= 0.83 and max_pace <= 1.081
	print("Per-character traits: %s (deterministic %s, %d distinct asymmetries, pace %.2f to %.2f)" % ["OK" if passed else "FAILED", same, seen.size(), min_pace, max_pace])
	return passed
