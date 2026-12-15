extends SceneTree

const IDS := ["bicycle", "scooter", "moto_old", "moto_sport"]
const EJECT := {"bicycle": 3.0, "scooter": 4.0, "moto_old": 5.0, "moto_sport": 6.0}

var fails: Array[String] = []
var idx := 0
var phase := 0
var t := 0.0
var wait_start := 0
var bike: Vehicle
var drv: Node
var wall: StaticBody3D
var rng := RandomNumberGenerator.new()
var yaw0 := 0.0
var lean_max := 0.0
var started := false


func _initialize() -> void:
	rng.seed = 7
	LookPool.prime(LookPool.Mode.RANDOM)
	wait_start = Time.get_ticks_msec()


func _fail(msg: String) -> void:
	fails.append(msg)
	print("FAIL ", msg)


func _spawn(id: String, z: float) -> void:
	bike = VehicleFactory.make(id, rng)
	root.add_child(bike)
	bike.position = Vector3(0, 0, z)
	drv = Node.new()
	root.add_child(drv)
	bike.driver = drv
	bike.freeze = false
	t = 0.0
	phase += 1


func _check_size(id: String) -> void:
	var targets := {"bicycle": Vector2(0.68, 1.75), "scooter": Vector2(0.55, 1.85),
		"moto_old": Vector2(0.62, 2.1), "moto_sport": Vector2(0.62, 2.1)}
	var target: Vector2 = targets[id]
	var spec := VehicleModels.spec(id)
	var scale_factor := CharLook.VIS
	var axles: Array = spec["axles"]
	for axle: Dictionary in axles:
		if absf(2.0 * float(axle["r"]) / scale_factor / target.x - 1.0) > 0.15:
			_fail(id + " wheel diameter")
	var span := float(axles[1]["z"]) - float(axles[0]["z"]) + float(axles[0]["r"]) + float(axles[1]["r"])
	for size: float in [span, bike.length]:
		if absf(size / scale_factor / target.y - 1.0) > 0.15:
			_fail(id + " length")
	var seat: Array = spec["ride"]["seat"]
	var surface := -INF
	for block: Dictionary in spec["blocks"]:
		if block["z"][0] <= seat[1] and block["z"][1] >= seat[1] and block["x"][0] <= 0.0 and block["x"][1] >= 0.0:
			surface = maxf(surface, block["y"][1])
	var skel := bike.rider.body.skel
	var hip := bike.rider.to_local(skel.to_global(skel.get_bone_global_pose(CharMesh.HIPS).origin))
	if hip.distance_to(Vector3(0.0, surface, seat[1])) > 0.05:
		_fail(id + " hip off seat")


func _cleanup() -> void:
	if is_instance_valid(wall):
		wall.queue_free()
	if is_instance_valid(bike):
		bike.queue_free()
	if is_instance_valid(drv):
		drv.queue_free()


func _physics_process(delta: float) -> bool:
	if not started:
		if not LookPool.available(LookPool.Mode.RANDOM):
			if Time.get_ticks_msec() - wait_start > 40000:
				_fail("look pool never filled")
				return _finish()
			return false
		started = true
	if idx >= IDS.size():
		return _finish()
	var id: String = IDS[idx]
	t += delta
	match phase:
		0:
			_spawn(id, 0.0)
		1:
			bike.set_controls(1.0, 0.0, 0.0, false)
			if t > 1.0 and (bike.rider == null or not is_instance_valid(bike.rider)):
				LookPool.prime(LookPool.Mode.RANDOM)
			if bike.speed() > 4.5 or t > 14.0:
				if bike.rider == null or not is_instance_valid(bike.rider):
					_fail("%s: no rider" % id)
				elif bike.rider.body == null or not bike.rider.body.is_riding():
					_fail("%s: rider body not in ride mode" % id)
				else:
					_check_size(id)
				yaw0 = bike.rotation.y
				lean_max = 0.0
				t = 0.0
				phase += 1
		2:
			bike.set_controls(0.5, 0.0, 1.0, false)
			if absf(bike.roll.phi) > absf(lean_max):
				lean_max = bike.roll.phi
			if t > 1.6:
				var dyaw := angle_difference(yaw0, bike.rotation.y)
				print("%s steer right: dyaw=%.2f lean=%.3f speed=%.1f" % [id, dyaw, lean_max, bike.speed()])
				if dyaw >= -0.1:
					_fail("%s: right steer did not turn right (dyaw %.2f)" % [id, dyaw])
				if lean_max < 0.04 or lean_max > 0.71:
					_fail("%s: lean toward turn centre expected positive 0.04..0.7, got %.3f" % [id, lean_max])
				t = 0.0
				phase += 1
		3:
			bike.set_controls(0.0, 1.0 if bike.speed() > 0.3 else 0.0, 0.0, false)
			if bike.linear_velocity.length() < 0.2 and t > 1.0:
				t = 0.0
				phase += 1
			elif t > 15.0:
				_fail("%s: did not stop v=%s av=%.2f fwd=%.2f" % [id, bike.linear_velocity, bike.angular_velocity.length(), bike.speed()])
				t = 0.0
				phase += 1
		4:
			bike.set_controls(0.0, 0.0, 0.0, false)
			if t > 1.5:
				print("%s stopped: phi=%.3f" % [id, bike.roll.phi])
				if absf(bike.roll.phi + 0.1) > 0.05:
					_fail("%s: foot-down lean expected -0.1, got %.3f" % [id, bike.roll.phi])
				var body: CharBody = bike.rider.body
				var ft := body.skel.get_bone_global_pose(CharMesh.FOOT_L).origin.y
				if ft > 0.3:
					_fail("%s: left foot not lowered (y %.2f)" % [id, ft])
				bike.driver = null
				drv.queue_free()
				t = 0.0
				phase += 1
		5:
			if t > 1.6:
				print("%s driverless: phi=%.3f wheels_down=%d" % [id, bike.roll.phi, bike.roll.wheels_down])
				if absf(bike.roll.phi) < 1.2 or bike.roll.wheels_down != 0:
					_fail("%s: bike did not lie down" % id)
				if bike.rider != null and is_instance_valid(bike.rider) and not bike.rider.is_queued_for_deletion():
					_fail("%s: rider still present without driver" % id)
				_cleanup()
				t = 0.0
				phase += 1
		6:
			if t > 0.2:
				_spawn(id, 0.0)
				wall = StaticBody3D.new()
				wall.collision_layer = 1
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(6.0, 3.0, 1.0)
				cs.shape = bs
				wall.add_child(cs)
				root.add_child(wall)
				wall.position = Vector3(0, 1.5, -30.0)
				bike.rotation.y = 0.0
		7:
			bike.set_controls(1.0, 0.0, 0.0, false)
			if bike.driver == null:
				print("%s thrown at speed %.1f (eject_dv %.1f), t=%.1f" % [id, bike.linear_velocity.length(), EJECT[id], t])
				_cleanup()
				idx += 1
				phase = 0
			elif t > 25.0:
				_fail("%s: rider not thrown by wall (speed %.1f)" % [id, bike.linear_velocity.length()])
				_cleanup()
				idx += 1
				phase = 0
	return false


func _finish() -> bool:
	if fails.is_empty():
		print("two_wheel OK")
		quit(0)
	else:
		print("two_wheel FAILED: ", fails.size())
		quit(1)
	return true
