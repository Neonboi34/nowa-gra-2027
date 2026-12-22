extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var subject := CharBody.new()
	var passer := CharBody.new()
	for body in [subject, passer]:
		body.setup(CharLook.hero())
		root.add_child(body)
		body.set_process(false)
		body.auto_idle = false
	var ok := true
	for side: float in [-1.0, 1.0]:
		passer.position = Vector3(side * 0.48, 0, -1.2)
		passer._vel = Vector3.BACK * 3.0
		subject._sense_pass()
		for frame in 15:
			subject._animate(1.0 / 60.0)
		var bend := subject._eul[CharMesh.LARM_R].x - subject._eul[CharMesh.LARM_L].x
		ok = ok and bend * side > 0.18 and subject._eul[CharMesh.CHEST].y * side < -0.12
		passer.position.z = 2.0
		subject._sense_pass()
		for frame in 60:
			subject._animate(1.0 / 60.0)
		ok = ok and absf(subject._pass) < 0.01
	passer.position = Vector3(0.5, 0, 0)
	passer._vel = Vector3.ZERO
	subject._sense_pass()
	ok = ok and is_zero_approx(subject._pass_target)
	print("Passing response ", "OK" if ok else "FAILED")
	for fps: int in [30, 60, 120]:
		for speed: float in [1.35, 5.5]:
			ok = _support_test(subject, fps, speed) and ok
	subject.free()
	passer.free()
	quit(0 if ok else 1)


func _support_test(body: CharBody, fps: int, speed: float) -> bool:
	body.reset()
	body.position = Vector3.ZERO
	body._phase = 0.0
	body._rng.seed = 7
	var dt := 1.0 / fps
	var contacts := PackedVector3Array([Vector3.INF, Vector3.INF])
	var drift := 0.0
	var samples := 0
	for frame in fps * 4:
		body.position.z -= speed * dt
		body._motion(dt, body.global_position)
		body._animate(dt)
		if frame < fps:
			continue
		for i in 2:
			var cycle := fposmod(body._phase / TAU + 0.5 * i, 1.0)
			# Only measure the flat part of support, between heel roll and push-off.
			var progress := cycle / (0.615 if speed < 2.0 else 0.346)
			if progress < 0.23 or progress > 0.63:
				contacts[i] = Vector3.INF
				continue
			var foot := CharMesh.FOOT_L if i == 0 else CharMesh.FOOT_R
			var ankle := body.skel.global_transform * body.skel.get_bone_global_pose(foot).origin
			if not contacts[i].is_finite():
				contacts[i] = ankle
			else:
				samples += 1
				drift = maxf(drift, contacts[i].distance_to(ankle))
	print("Foot drift at %d fps, %.2f m/s = %.5f m (%d samples)" % [fps, speed, drift, samples])
	return samples > 0 and drift < 0.01
