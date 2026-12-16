extends SceneTree

const DT := 1.0 / 60.0

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _make(seed_value: int) -> CharBody:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var body := CharBody.new()
	body.setup(CharLook.random(rng))
	root.add_child(body)
	body.set_process(false)
	body.auto_idle = false
	body.auto_attention = false
	return body


func _step(body: CharBody, seconds: float) -> void:
	for i in int(seconds / DT):
		body._motion(DT, body.global_position)
		body._animate(DT)


func _hand_y(body: CharBody) -> float:
	return body.skel.get_bone_global_pose(CharMesh.HAND_R).origin.y


func _run() -> void:
	_check_aim(false)
	_check_aim(true)
	_check_stagger()
	_check_getup(true)
	_check_getup(false)
	_check_crouch()
	_check_swim()
	print("Anim actions ", "OK" if _fails == 0 else "FAILED")
	quit(0 if _fails == 0 else 1)


func _check_aim(rifle: bool) -> void:
	var label := "rifle" if rifle else "pistol"
	var body := _make(3)
	body.set_aim(true, rifle)
	body.set_aim_target(Vector3(0.0, 5.0, -6.0))
	_step(body, 0.8)
	var up_pitch := body.aim_pitch()
	var up_hand := _hand_y(body)
	body.set_aim_target(Vector3(0.0, -3.0, -6.0))
	_step(body, 0.8)
	var down_pitch := body.aim_pitch()
	var down_hand := _hand_y(body)
	_check(up_pitch > 0.3, label + " pitch positive for a target above")
	_check(down_pitch < -0.15, label + " pitch negative for a target below")
	_check(up_hand > down_hand + 0.1, label + " hand rises with the target")
	if rifle:
		var support := body.skel.get_bone_global_pose(CharMesh.HAND_L).origin
		var grip := body.skel.get_bone_global_pose(CharMesh.HAND_R).origin
		_check(support.distance_to(grip) < 0.6, "rifle support hand stays near the weapon")
	body.clear_aim_target()
	_step(body, 0.8)
	_check(absf(body.aim_pitch()) < 0.05, label + " pitch relaxes after clearing the target")
	body.queue_free()


func _check_stagger() -> void:
	var body := _make(4)
	_step(body, 0.5)
	var base := body._hip_off
	body.stagger(Vector3(0.0, 0.0, 1.0), 0.8)
	_check(body.is_staggering(), "stagger starts")
	_step(body, 0.3)
	var peak := body._hip_off.distance_to(base)
	_check(peak > 0.05, "hips are knocked during the stagger")
	_step(body, 1.2)
	_check(not body.is_staggering(), "stagger over within 1.5 s")
	_step(body, 0.2)
	_check(body._hip_off.distance_to(base) < peak * 0.3, "hips back to standing after the stagger")
	body.queue_free()


func _lowest(body: CharBody) -> float:
	var low := INF
	for b in CharMesh.COUNT:
		low = minf(low, body.skel.get_bone_global_pose(b).origin.y)
	return low


func _check_getup(face_up: bool) -> void:
	var label := "face-up" if face_up else "face-down"
	var body := _make(5)
	_step(body, 0.2)
	body.skel.set_bone_pose_rotation(CharMesh.HIPS, Quaternion.from_euler(Vector3(1.5708 if face_up else -1.5708, 0, 0)))
	body.skel.set_bone_pose_position(CharMesh.HIPS, Vector3(0, 0.14, 0))
	body._down = true
	body._begin_getup()
	_check(body._getup_up == face_up, label + " path chosen from the chest direction")
	var low := INF
	var frames := 0
	while body._down and frames < 400:
		body._animate(DT)
		low = minf(low, _lowest(body))
		frames += 1
	_check(not body._down, label + " get-up finishes")
	_check(low > -0.04, label + " no bone below the ground (lowest %.3f)" % low)
	_step(body, 0.5)
	var chest := body.skel.get_bone_global_pose(CharMesh.CHEST)
	_check(chest.basis.y.y > 0.9, label + " ends standing upright")
	body.queue_free()


func _check_crouch() -> void:
	var body := _make(6)
	_step(body, 0.5)
	var stand := body.skel.get_bone_global_pose(CharMesh.HIPS).origin.y
	body.set_crouch(1.0)
	_step(body, 1.0)
	var low := body.skel.get_bone_global_pose(CharMesh.HIPS).origin.y
	_check(low < stand - 0.12, "crouch lowers the hips")
	body.queue_free()


func _check_swim() -> void:
	var saved_data := Terrain.data
	var saved_water := Terrain.water
	Terrain.w = 6
	Terrain.h = 6
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = 4.0
	Terrain.data = PackedFloat32Array()
	Terrain.water = PackedFloat32Array()
	Terrain.data.resize(36)
	Terrain.water.resize(36)
	Terrain.water.fill(Terrain.NO_WATER)
	for iz in 6:
		for ix in 6:
			Terrain.data[iz * 6 + ix] = 10.0 - (1.8 if ix >= 2 and ix <= 4 else 0.0) - (0.6 if ix == 1 or ix == 5 else 0.0)
			if ix >= 1 and ix <= 5:
				Terrain.water[iz * 6 + ix] = 10.0
	var wet := _make(7)
	wet.position = Vector3(12.0, 8.2, 8.0)
	var dry := _make(8)
	dry.position = Vector3(0.0, 10.0, 8.0)
	_step(wet, 1.5)
	_step(dry, 1.5)
	var pitch := wet.skel.get_bone_pose_rotation(CharMesh.HIPS).get_euler().x
	_check(wet.is_swimming(), "swim pose active in deep water")
	_check(pitch < -0.8, "swimmer torso pitched forward")
	_check(not dry.is_swimming(), "no swim pose on dry land")
	wet.queue_free()
	dry.queue_free()
	Terrain.data = saved_data
	Terrain.water = saved_water
	Terrain.w = 0
	Terrain.h = 0
