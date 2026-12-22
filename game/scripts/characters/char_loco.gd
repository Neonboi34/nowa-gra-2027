class_name CharLoco
extends RefCounted

var heading := 0.0
var omega := 0.0
var vel := Vector2.ZERO
var accel := 20.0
var brake := 30.0
var turn_idle := 15.0
var turn_run := 6.5
var turn_acc := 80.0
var run_ref := 7.5
var align_full := 0.6
var align_zero := 1.9
var start_floor := 0.35
var curve := 0.0
var turn_drag := 0.0


static func player() -> CharLoco:
	var l := CharLoco.new()
	l.accel = 24.0
	l.brake = 36.0
	l.curve = 0.45
	l.turn_drag = 0.2
	l.turn_idle = 16.0
	l.turn_run = 9.0
	l.turn_acc = 135.0
	l.start_floor = 0.55
	l.align_full = 0.9
	l.align_zero = 2.45
	return l


static func npc() -> CharLoco:
	var l := CharLoco.new()
	l.accel = 12.0
	l.brake = 18.0
	l.turn_idle = 9.0
	l.turn_run = 5.0
	l.turn_acc = 40.0
	l.run_ref = 5.5
	return l


func snap(yaw: float, v := Vector2.ZERO) -> void:
	heading = yaw
	omega = 0.0
	vel = v


func turn_toward(target: float, speed: float, dt: float) -> void:
	dt = maxf(dt, 0.0001)
	var err := angle_difference(heading, target)
	var wmax := lerpf(turn_idle, turn_run, clampf(speed / run_ref, 0.0, 1.0))
	var stop := sqrt(2.0 * turn_acc * 0.55 * absf(err))
	var want := signf(err) * minf(minf(wmax, stop), absf(err) / dt * 0.5)
	omega = move_toward(omega, want, turn_acc * dt)
	if absf(err) < 0.006 and absf(omega) < 0.8:
		heading = target
		omega = 0.0
	else:
		heading = wrapf(heading + omega * dt, -PI, PI)


func approach(desired: Vector2, dt: float) -> Vector2:
	var cur := vel.length()
	var des := desired.length()
	var rate := accel
	if des < cur - 0.05 or (cur > 0.3 and desired.dot(vel) < cur * cur * 0.7):
		rate = brake
	elif curve > 0.0:
		rate *= lerpf(1.0 + curve, 1.0 - curve, clampf(cur / maxf(des, 0.1), 0.0, 1.0))
	vel = vel.move_toward(desired, rate * dt)
	return vel


func step(want_dir: Vector2, want_speed: float, dt: float, strafe := false) -> Vector2:
	var sp := vel.length()
	var desired := Vector2.ZERO
	if want_dir.length_squared() > 0.0001 and want_speed > 0.01:
		var dir := want_dir.normalized()
		if strafe:
			return approach(dir * want_speed, dt)
		var target := atan2(-dir.x, -dir.y)
		turn_toward(target, sp, dt)
		var err := absf(angle_difference(heading, target))
		var floor_k := start_floor * (1.0 - clampf(sp / (run_ref * 0.5), 0.0, 1.0))
		var align := maxf(1.0 - smoothstep(align_full, align_zero, err), floor_k)
		var drag := 1.0 - turn_drag * clampf(absf(omega) / turn_run, 0.0, 1.0) * smoothstep(2.0, 5.0, sp)
		desired = dir * want_speed * align * drag
	return approach(desired, dt)
