extends SceneTree

const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hero := _sample(CharLook.hero(), Vector3.FORWARD * 7.5)
	var civilian := _sample(CharLook.random(rng), Vector3.FORWARD * 1.3)
	var runner := _sample(CharLook.random(rng), Vector3.FORWARD * 4.6)
	var strafe := _sample(CharLook.uniform(Color.NAVY_BLUE, Color.BLACK, rng), Vector3.RIGHT * 1.8)
	var passed := hero.x > 1.4 and hero.y - hero.z > 0.20
	passed = passed and civilian.x > 0.5 and civilian.y - civilian.z > 0.05
	passed = passed and runner.x > 1.1 and runner.y - runner.z > 0.15
	passed = passed and strafe.x > 0.5 and strafe.y - strafe.z > 0.05
	for gait in [hero, civilian, runner, strafe]:
		passed = passed and absf(gait.z - 0.075) < 0.025
	print("Character gait ", "OK" if passed else "FAILED")
	quit(0 if passed else 1)


func _sample(look: CharLook, velocity: Vector3) -> Vector3:
	var body := CharBody.new()
	body.setup(look)
	root.add_child(body)
	body.set_process(false)
	body.auto_idle = false
	body._phase = 0.0
	var max_bend := 0.0
	var max_ankle := 0.0
	var min_ankle := INF
	for frame in 180:
		body.position += velocity * DT
		body._motion(DT, body.global_position)
		body._animate(DT)
		if frame < 60:
			continue
		for leg in [CharMesh.ULEG_L, CharMesh.ULEG_R]:
			var hip := body.skel.get_bone_global_pose(leg).origin
			var knee := body.skel.get_bone_global_pose(leg + 1).origin
			var ankle := body.skel.get_bone_global_pose(leg + 2).origin
			max_bend = maxf(max_bend, (knee - hip).angle_to(ankle - knee))
			max_ankle = maxf(max_ankle, ankle.y / look.body_scale())
			min_ankle = minf(min_ankle, ankle.y / look.body_scale())
	body.free()
	print("Speed %.1f, knee flexion %.0f degrees, normalized ankle height %.3f to %.3f"
		% [velocity.length(), rad_to_deg(max_bend), min_ankle, max_ankle])
	return Vector3(max_bend, max_ankle, min_ankle)
