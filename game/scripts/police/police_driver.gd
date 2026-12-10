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
var _pa_t := 0.0
var _pa_gap := INF
var _pa_speed := 0.0
var _pa_still := false
var _pa_idle := false
var _blk_t := 0.0
var _pstop_t := 0.0
var _direct_cd := 0.0
var _leave_direct := false


static func on_car(v: Vehicle) -> PoliceDriver:
	return v.get_node_or_null("Driver") as PoliceDriver


static func follow_gap(stars: int, tspeed: float) -> float:
	if stars >= 4:
		return clampf(3.0 + tspeed * 0.35, 3.0, 8.0)
	return clampf(6.0 + tspeed * 0.35, 6.0, 16.0)


static func follow_speed(gap: float, tspeed: float, stars: int) -> float:
	return clampf(tspeed + (gap - follow_gap(stars, tspeed)) * 0.8, 0.0, 26.0)


static func brake_decel(spd: float, tspeed: float, gap: float) -> float:
	var closing := spd - tspeed
	if closing <= 0.0:
		return 0.0
	return closing * closing / (2.0 * maxf(gap - 3.0, 0.5))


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
	_direct_cd -= delta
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
		_route.clear()
	var tp := target.target_position()
	var me := vehicle.global_position
	var to := Vector2(tp.x - me.x, tp.z - me.z)
	var dist := to.length()
	_los_t -= delta
	if _los_t <= 0.0:
		_los_t = 0.3
		aggression = 1.55 * Wanted.inst.director.aggression()
		_los = dist < 40.0 and Combat.inst != null and Combat.inst.line_of_sight(me, tp, vehicle)
	if not _direct and dist < 30.0 and _los and _direct_cd <= 0.0:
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


func resume() -> void:
	deployed = false
	enabled = true
	vehicle.driver = self
	vehicle.handbrake = false
	vehicle.clear_controls()
	_direct = false
	_leave_direct = false
	_rev_t = 0.0
	_blk_t = 0.0
	_pstop_t = 0.0
	_route.clear()
	_route_goal = Vector2(INF, INF)
	if resync():
		return
	var tp := target.target_position() if target != null else Vector3(INF, 0.0, INF)
	if active() and Vector2(tp.x - vehicle.global_position.x, tp.z - vehicle.global_position.z).length() < 40.0:
		_direct = true
	else:
		wants_despawn = true


func _deploy_here() -> bool:
	if Wanted.inst == null:
		return false
	Wanted.inst.deploy(vehicle)
	deployed = true
	vehicle.clear_controls()
	vehicle.handbrake = true
	return true


func _scan_ahead(delta: float, spd: float) -> void:
	_pa_t -= delta
	if _pa_t > 0.0:
		return
	_pa_t = 0.2
	_pa_gap = INF
	_pa_speed = 0.0
	_pa_still = false
	_pa_idle = false
	var fwd := heading()
	var me := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	for n in vehicle.get_tree().get_nodes_in_group("police_cars"):
		var o := n as Vehicle
		if o == vehicle or o.wrecked:
			continue
		var rel := Vector2(o.global_position.x, o.global_position.z) - me
		var along := rel.dot(fwd)
		var halves := (vehicle.length + o.length) * 0.5
		if along <= 0.0 or along > 4.0 + maxf(spd, 0.0) * 0.9 + halves:
			continue
		if absf(rel.cross(fwd)) > (vehicle.width + o.width) * 0.5 + 0.4:
			continue
		var g := along - halves
		if g < _pa_gap:
			var odrv := o.driver as PoliceDriver
			_pa_gap = g
			_pa_speed = Vector2(o.linear_velocity.x, o.linear_velocity.z).dot(fwd)
			_pa_still = absf(o.speed()) < 1.0
			_pa_idle = o.driver == null or (odrv != null and odrv.deployed)


func _drive_direct(delta: float, tp: Vector3, dist: float) -> void:
	vehicle.auto_reverse = true
	var spd := vehicle.speed()
	if _rev_t > 0.0:
		_rev_t -= delta
		vehicle.set_controls(0.0, 0.8, _rev_steer, false)
		if _rev_t <= 0.0 and _leave_direct:
			_leave_direct = false
			_direct = false
			_direct_cd = 4.0
			vehicle.auto_reverse = false
			if not resync():
				wants_despawn = true
		return
	_scan_ahead(delta, spd)
	var car: Vehicle = target.vehicle if target.vehicle else target.riding
	var me := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var aim := Vector2(tp.x, tp.z)
	var want := 26.0
	var gap := INF
	var ts := 0.0
	if car == null:
		_pstop_t = 0.0
		want = clampf((dist - 7.0) * 1.3, 0.0, 15.0)
		if absf(spd) < 3.0 and ((dist < 15.0 and absf(spd) < 2.5) or (_pa_idle and _pa_gap < INF and dist < 30.0)) and _deploy_here():
			return
	else:
		var cv := Vector2(car.linear_velocity.x, car.linear_velocity.z)
		ts = maxf(cv.dot((aim - me) / maxf(dist, 0.01)), 0.0)
		gap = dist - (vehicle.length + car.length) * 0.5
		want = follow_speed(gap, ts, Wanted.inst.stars())
		aim += cv * clampf((dist - 10.0) / 30.0, 0.0, 1.0) * 0.5
		_pstop_t = _pstop_t + delta if cv.length() < 1.5 else 0.0
		if _pstop_t > 2.5 and dist < 16.0 and absf(spd) < 3.0 and _deploy_here():
			return
	if _pa_gap < INF:
		_pa_gap = maxf(_pa_gap - (spd - _pa_speed) * delta, 0.0)
		var free := _pa_gap - 2.5
		var allow := sqrt(maxf(10.0 * free, 0.0) + maxf(_pa_speed, 0.0) * maxf(_pa_speed, 0.0)) if free > 0.0 else 0.0
		want = minf(want, allow)
		if car != null and _pa_still and _pa_gap < 3.5 and absf(spd) < 1.0:
			_blk_t += delta
			if _blk_t > 1.5:
				_blk_t = 0.0
				_rev_t = 1.3
				_rev_steer = 1.0 if rng.randf() < 0.5 else -1.0
				_leave_direct = true
				return
		else:
			_blk_t = 0.0
	else:
		_blk_t = 0.0
	var alpha := heading().angle_to(aim - me)
	var steer_cmd := clampf(alpha * 1.8, -1.0, 1.0)
	if absf(alpha) > 2.0 and dist < 14.0 and absf(spd) < 4.0:
		_rev_t = 1.1
		_rev_steer = -signf(alpha)
		return
	var t := 0.0
	var b := 0.0
	var hold := want < 0.3 and absf(spd) < 0.8
	if brake_decel(spd, ts, gap) > 6.0:
		b = 1.0
	elif spd < want - 0.5:
		t = clampf((want - spd) * 0.3, 0.25, 1.0)
	elif spd > want + 1.0:
		b = clampf((spd - want) * 0.3, 0.1, 1.0)
	if hold:
		t = 0.0
		b = maxf(b, 0.4)
	vehicle.set_controls(t, b, steer_cmd, hold or (absf(alpha) > 1.2 and spd > 9.0))
	if t > 0.5 and absf(spd) < 0.6:
		_stuck_c += delta
		if _stuck_c > 1.2:
			_stuck_c = 0.0
			_rev_t = 1.2
			_rev_steer = -steer_cmd
	else:
		_stuck_c = 0.0
