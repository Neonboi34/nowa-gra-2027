class_name PoliceDriver
extends TrafficDriver

var target: Player
var deployed := false

var _route: Array[int] = []
var _route_goal := Vector2(INF, INF)
var _route_t := 0.0
var _direct := false
var _was_active := false
var _los := false
var _los_t := 0.0
var _rev_t := 0.0
var _rev_steer := 0.0
var _stuck_c := 0.0
var _lost_t := 0.0


func active() -> bool:
	return enabled and not deployed and target != null and not target.dead and Wanted.inst != null and Wanted.inst.level > 0.0


func _choose_next(lane: int) -> int:
	if not active():
		return super(lane)
	var goal := _target2()
	if not _route.is_empty():
		var conts := net.continuations(lane)
		if conts.has(_route[0]):
			return _route.pop_front()
	_route = net.route(lane, goal)
	_route_goal = goal
	if not _route.is_empty():
		var conts2 := net.continuations(lane)
		if conts2.has(_route[0]):
			return _route.pop_front()
	var best := -1
	var best_d := INF
	for nxt in net.continuations(lane):
		if net.trapped.has(nxt):
			continue
		var d := net.nodes[net.lane_to(nxt)].distance_to(goal) + rng.randf() * 15.0
		if d < best_d:
			best_d = d
			best = nxt
	return best if best >= 0 else super(lane)


func _can_repick() -> bool:
	return not active()


func _target2() -> Vector2:
	var tp := target.target_position()
	return Vector2(tp.x, tp.z)


func _event_limit(spd: float, front_off: float, delta: float) -> float:
	if active():
		return INF
	return super(spd, front_off, delta)


func _is_parked_obstacle(o: Node3D) -> bool:
	if active():
		return true
	return super(o)


func _physics_process(delta: float) -> void:
	_think_acc += delta
	_think_i += 1
	var every := 2 if _direct or _rev_t > 0.0 else (THINK_EVERY if vehicle == null or vehicle.lod() == 1 else THINK_EVERY * 2)
	if _think_i % every != 0 and _recover_t <= 0.0:
		return
	var t0 := Prof.t()
	_police_ai_step(_think_acc)
	_think_acc = 0.0
	Prof.add(&"police_ai", t0)


func _police_ai_step(delta: float) -> void:
	if vehicle == null or not enabled or vehicle.driver != self or vehicle.wrecked:
		return
	var act := active()
	vehicle.siren = act
	if not act:
		if _was_active:
			_was_active = false
			_direct = false
			aggression = rng.randf_range(0.9, 1.1)
			vehicle.auto_reverse = false
			resync()
		_traffic_ai_step(delta)
		return
	if not _was_active:
		_was_active = true
		aggression = 1.55
		_route.clear()
	var tp := target.target_position()
	var me := vehicle.global_position
	var to := Vector2(tp.x - me.x, tp.z - me.z)
	var dist := to.length()
	_los_t -= delta
	if _los_t <= 0.0:
		_los_t = 0.3
		_los = dist < 40.0 and Combat.inst != null and Combat.inst.line_of_sight(me, tp, vehicle)
	if not _direct and dist < 30.0 and _los:
		_direct = true
	elif _direct and (dist > 46.0 or (not _los and dist > 18.0)):
		_lost_t += delta
		if _lost_t > 1.0:
			_direct = false
			_lost_t = 0.0
			vehicle.auto_reverse = false
			if not resync():
				wants_despawn = true
	else:
		_lost_t = 0.0
	if _direct:
		_drive_direct(delta, tp, dist)
		return
	_route_t -= delta
	if _route_t <= 0.0:
		_route_t = 2.5
		if _target2().distance_to(_route_goal) > 35.0:
			_route.clear()
	_traffic_ai_step(delta)


func _drive_direct(delta: float, tp: Vector3, dist: float) -> void:
	vehicle.auto_reverse = true
	var spd := vehicle.speed()
	if _rev_t > 0.0:
		_rev_t -= delta
		vehicle.set_controls(0.0, 0.8, _rev_steer, false)
		return
	var tv := Vector3.ZERO
	var on_foot := target.vehicle == null and target.riding == null
	if not on_foot:
		var car: Vehicle = target.vehicle if target.vehicle else target.riding
		tv = car.linear_velocity
	var aim := Vector2(tp.x + tv.x * 0.5, tp.z + tv.z * 0.5)
	var me := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var alpha := heading().angle_to(aim - me)
	var steer_cmd := clampf(alpha * 1.8, -1.0, 1.0)
	var want := 26.0
	if on_foot:
		want = clampf((dist - 7.0) * 1.3, 0.0, 15.0)
		if dist < 15.0 and absf(spd) < 2.5 and Wanted.inst:
			Wanted.inst.deploy(vehicle)
			deployed = true
			vehicle.clear_controls()
			vehicle.handbrake = true
			return
	if absf(alpha) > 2.0 and dist < 14.0 and absf(spd) < 4.0:
		_rev_t = 1.1
		_rev_steer = -signf(alpha)
		return
	var t := 0.0
	var b := 0.0
	if spd < want - 0.5:
		t = clampf((want - spd) * 0.3, 0.25, 1.0)
	elif spd > want + 1.0:
		b = clampf((spd - want) * 0.3, 0.1, 1.0)
	vehicle.set_controls(t, b, steer_cmd, absf(alpha) > 1.2 and spd > 9.0)
	if t > 0.5 and absf(spd) < 0.6:
		_stuck_c += delta
		if _stuck_c > 1.2:
			_stuck_c = 0.0
			_rev_t = 1.2
			_rev_steer = -steer_cmd
	else:
		_stuck_c = 0.0
