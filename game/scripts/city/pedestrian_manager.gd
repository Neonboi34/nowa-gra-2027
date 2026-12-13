class_name PedestrianManager
extends Node3D

const CROSS_PEN := 10.0
const SKIRT_OFFS := [0.0, 0.8, 1.6, 2.4, 3.2, -0.8, -1.6]
const PLANS_PER_FRAME := 3
const PLAN_BUDGET_US := 1500

var streamer: WorldStreamer
var traffic: TrafficManager
var net := PedNetwork.new()
var net_ok := false
var focus: Node3D
var camera: Camera3D
var max_peds := 60
var spawn_max := 140.0
const PATH_SHARE := 0.4
var despawn_dist := 185.0
var enabled := true
var peds: Array = []

var _rng := RandomNumberGenerator.new()
var _tick := 0.0
var _clean_t := 0.0
var _near: Array = []
var _near_at := Vector2(INF, INF)
var _near_t := -INF
var _target := 0
var _time := 0.0
var _avoid_tick := 0.0
var _skip := false
var _skipped := 0.0
var _skirt_t := 0.0
var _crowd_t := 0.0
var _plan_queue: Array = []
var _cars: Array = []


func setup(s: WorldStreamer, t: TrafficManager, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	traffic = t
	focus = focus_node
	camera = cam
	_rng.seed = 2718
	LookPool.prime(LookPool.Mode.RANDOM)
	if streamer.world_pieces == null:
		net_ok = net.load_dir(streamer.region_dir, streamer.road_edits())
	else:
		net_ok = net.load_data(streamer.world_pieces.merge_walks(), streamer.road_edits())
	if not net_ok:
		push_warning("No walk network in " + streamer.region_dir)
	else:
		traffic.register_zebras(net)


func _focus_pos() -> Vector2:
	var p := focus.global_position
	if focus is Player and (focus as Player).vehicle:
		p = (focus as Player).vehicle.global_position
	return Vector2(p.x, p.z)


func _view_radius() -> float:
	var h := 40.0
	if camera:
		h = camera.global_position.y - Terrain.height(camera.global_position.x, camera.global_position.z)
	return clampf(h * 1.25, 55.0, 130.0)


func _physics_process(delta: float) -> void:
	var t0 := Prof.t()
	_peds_step(delta)
	Prof.add(&"peds_phys", t0)


func _peds_step(delta: float) -> void:
	if not enabled or focus == null:
		return
	_time += delta
	_skip = not _skip
	if _skip:
		_skipped += delta
		return
	delta += _skipped
	_skipped = 0.0
	var cars := _scan_cars()
	_skirt_t -= delta
	if _skirt_t <= 0.0:
		_skirt_t = 0.15
		_update_skirts()
		_update_crossers()
	_crowd_t -= delta
	if _crowd_t <= 0.0:
		_crowd_t = 0.1
		_update_crowd()
	_avoid_tick -= delta
	var check_avoid := _avoid_tick <= 0.0
	if check_avoid:
		_avoid_tick = 0.05
	for p in peds:
		var ped := p as Pedestrian
		if not is_instance_valid(ped):
			continue
		var step := delta
		if ped.sight_hidden and ped.state == Pedestrian.State.WALK:
			ped.sight_acc += delta
			ped.sight_n += 1
			if ped.sight_n % 4 != 0:
				continue
			step = ped.sight_acc
			ped.sight_acc = 0.0
		ped.tick(step)
		if ped.state != Pedestrian.State.DOWN and ped.state != Pedestrian.State.KNOCKED:
			_vehicle_check(ped, cars, check_avoid)


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_peds_spawn_step(delta)
	_run_plans()
	Prof.add(&"peds_spawn", t0)


func _peds_spawn_step(delta: float) -> void:
	if not enabled or focus == null:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.134
		_clean_t -= 0.134
		if _clean_t <= 0.0:
			_clean_t = 0.4
			_cleanup()
		_spawn_some()


func request_plan(ped: Pedestrian, keep_goal: bool, avoid := -1) -> void:
	if ped.plan_pending:
		return
	ped.plan_pending = true
	_plan_queue.append([ped, keep_goal, avoid])


func _run_plans() -> void:
	var budget := PLANS_PER_FRAME
	var t_end := Time.get_ticks_usec() + PLAN_BUDGET_US
	while budget > 0 and not _plan_queue.is_empty():
		var item: Array = _plan_queue.pop_front()
		if not is_instance_valid(item[0]):
			continue
		var ped := item[0] as Pedestrian
		if ped.state != Pedestrian.State.WALK or not net_ok:
			ped.plan_pending = false
			continue
		budget -= 1
		_plan(ped, bool(item[1]), int(item[2]))
		if Time.get_ticks_usec() >= t_end:
			break


func _plan(ped: Pedestrian, keep_goal: bool, avoid: int) -> void:
	var from := ped.step_end if ped.step_end >= 0 else ped.node
	if from < 0:
		ped.plan_pending = false
		rejoin(ped)
		return
	if keep_goal and ped.goal >= 0 and ped.goal != from:
		var st := net.route(from, ped.goal, ped.path_mult(), CROSS_PEN, avoid)
		if not st.is_empty():
			ped.set_route(st, ped.goal)
			return
	for attempt in 3:
		var g := net.random_goal(from, 45.0, 200.0, _rng, ped.stroller)
		if g < 0 or g == from:
			continue
		var st := net.route(from, g, ped.path_mult(), CROSS_PEN, avoid)
		if not st.is_empty():
			ped.set_route(st, g)
			return
	var opts := []
	for ei in net.adj[from]:
		if net.e_kind[ei] != PedNetwork.CROSSING and ei != avoid:
			opts.append(ei)
	if opts.is_empty():
		for ei in net.adj[from]:
			opts.append(ei)
	if opts.is_empty():
		ped.clear_route()
		return
	var pick: int = opts[_rng.randi() % opts.size()]
	ped.set_route(PackedInt32Array([pick * 2 + (0 if net.e_a[pick] == from else 1)]), -1)


func crossing_go(ped: Pedestrian) -> float:
	var ei := ped.cur_edge
	if ei < 0 or ped.path.size() < 2:
		return 1.0
	var a := ped.path[0]
	var b := ped.path[ped.path.size() - 1]
	var need := ped.path_len / maxf(ped.walk_speed() * 1.15, 0.6) + 1.5
	var rn := net.e_rnode[ei]
	var re := net.e_road[ei]
	var rnet := traffic.net
	if rn >= 0 and re >= 0 and rn < rnet.signal_of.size() and rnet.signal_of[rn] >= 0 and re < rnet.edges.size():
		var lane := rnet.lane_into(re, rn)
		if lane >= 0 and rnet.approach_signal.has(lane):
			var left := rnet.red_left(int(rnet.approach_signal[lane]), lane, traffic.time)
			if left >= 0.0:
				if left < need or not _corridor_free(a, b, 1.2):
					return 0.0
				return 1.15 if left > need + 4.0 else 1.4
	var horizon := 4.2
	if ped.wait_t > 15.0:
		horizon = 2.4
	elif ped.wait_t > 6.0:
		horizon = 3.2
	return 1.15 if _corridor_free(a, b, horizon, ped.wait_t > 3.0) else 0.0


func _corridor_free(a: Vector2, b: Vector2, horizon: float, skip_still := false) -> bool:
	var mid := (a + b) * 0.5
	var span := a.distance_to(b) * 0.5
	for c in _cars:
		var veh := c[0] as Vehicle
		if not is_instance_valid(veh):
			continue
		var cp: Vector2 = c[1]
		var cv: Vector2 = c[2]
		var spd := cv.length()
		var reach := span + veh.length * 0.5 + 2.0 + spd * horizon
		if cp.distance_squared_to(mid) > reach * reach:
			continue
		var f3 := veh.forward()
		var fw := Vector2(f3.x, f3.z).normalized()
		var hl := veh.length * 0.5
		if spd < 0.8:
			if skip_still and spd < 0.3:
				continue
			if _box_gap(cp, fw, hl, a, b) < veh.width * 0.5 + 0.5:
				return false
			continue
		var lim := veh.width * 0.5 + 0.9
		var t := 0.0
		while t <= horizon:
			if _box_gap(cp + cv * t, fw, hl, a, b) < lim:
				return false
			t += 0.3
	return true


func _box_gap(c: Vector2, fw: Vector2, hl: float, a: Vector2, b: Vector2) -> float:
	var cp := Geometry2D.get_closest_points_between_segments(c - fw * hl, c + fw * hl, a, b)
	return cp[0].distance_to(cp[1])


func _update_crowd() -> void:
	var list: Array[Pedestrian] = []
	for o in peds:
		var ped := o as Pedestrian
		if is_instance_valid(ped) and ped.state == Pedestrian.State.WALK:
			list.append(ped)
	var n := list.size()
	var pos := PackedVector2Array()
	pos.resize(n)
	var push := PackedVector2Array()
	push.resize(n)
	var caps := PackedFloat32Array()
	caps.resize(n)
	for i in n:
		pos[i] = list[i].pos2()
		caps[i] = INF
	for i in n:
		for j in range(i + 1, n):
			var rel := pos[j] - pos[i]
			var d2 := rel.length_squared()
			if d2 > 2.6:
				continue
			var dist := sqrt(d2)
			var ra := _react(list[i], list[j], rel, dist)
			var rb := _react(list[j], list[i], -rel, dist)
			push[i] += ra[0]
			push[j] += rb[0]
			caps[i] = minf(caps[i], ra[1])
			caps[j] = minf(caps[j], rb[1])
	for i in n:
		list[i].nudge_target = push[i].limit_length(0.7)
		list[i].cap = caps[i]


func _react(me: Pedestrian, other: Pedestrian, rel: Vector2, dist: float) -> Array:
	var push := Vector2.ZERO
	var cap := INF
	if not me.moving():
		if dist < 0.8:
			var away := -rel / dist if dist > 0.01 else Vector2.from_angle(_rng.randf() * TAU)
			push = away * (0.8 - dist) * 0.6
		return [push, cap]
	var h := me.heading()
	var right := Vector2(-h.y, h.x)
	var ahead := rel.dot(h)
	var lat := right.dot(rel)
	if ahead < -0.3 or ahead > 1.6 or absf(lat) >= 0.85:
		return [push, cap]
	var same := other.moving() and other.heading().dot(h) > 0.6
	var sgn := -signf(lat)
	if same and ahead > 0.0:
		sgn = -1.0
		if ahead < 0.9 and other.walk_speed() < me.walk_speed():
			cap = maxf(other.walk_speed() * 0.95, 0.25)
	elif absf(lat) < 0.05:
		sgn = 1.0
	push = right * sgn * (0.85 - absf(lat)) * clampf(1.6 - ahead, 0.3, 1.0)
	return [push, cap]


func _update_skirts() -> void:
	var still := []
	for c in _cars:
		var veh := c[0] as Vehicle
		if is_instance_valid(veh) and (c[2] as Vector2).length() < 1.5:
			still.append([veh.global_transform.affine_inverse(), c[1], veh.width * 0.5 + 0.45, veh.length * 0.5 + 0.45])
	for o in peds:
		var ped := o as Pedestrian
		if not is_instance_valid(ped) or ped.state != Pedestrian.State.WALK or ped.path.size() < 2:
			continue
		if ped.mode != Pedestrian.Mode.MOVE or ped.cur_kind == PedNetwork.CROSSING:
			ped.lat_target = 0.0
			continue
		var pp := ped.pos2()
		var near := []
		for c in still:
			if (c[1] as Vector2).distance_squared_to(pp) < 64.0:
				near.append(c)
		if near.is_empty():
			ped.lat_target = 0.0
			continue
		var samples := []
		for k in [0.0, 1.0, 2.0, 3.2]:
			samples.append(ped.path_point(ped.path_d + k))
		var outward := _outward_sign(samples[0][0], samples[0][1])
		var best := ped.lat_target
		if not _skirt_free(samples, best, near) or (best != 0.0 and _skirt_free(samples, 0.0, near)):
			best = 0.0
			for off in SKIRT_OFFS:
				if _skirt_free(samples, off * outward, near):
					best = off * outward
					break
		ped.lat_target = best


func _outward_sign(p: Vector2, dir: Vector2) -> float:
	var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 12.0)
	if rd.is_empty():
		return 1.0
	var q: Vector2 = rd["point"]
	return 1.0 if Vector2(-dir.y, dir.x).dot(p - q) >= 0.0 else -1.0


func _skirt_free(samples: Array, off: float, near: Array) -> bool:
	for smp in samples:
		var sp: Vector2 = smp[0]
		var sd: Vector2 = smp[1]
		var q := sp + Vector2(-sd.y, sd.x) * off
		for c in near:
			var local: Vector3 = (c[0] as Transform3D) * Vector3(q.x, 0.0, q.y)
			if absf(local.x) < c[2] and absf(local.z) < c[3]:
				return false
	return true


func _update_crossers() -> void:
	for o in peds:
		var ped := o as Pedestrian
		if not is_instance_valid(ped) or ped.state != Pedestrian.State.WALK or ped.mode != Pedestrian.Mode.MOVE:
			continue
		if ped.cur_kind != PedNetwork.CROSSING or ped.path.size() < 2 or not ped.detour.is_empty():
			continue
		ped.car_hold = false
		var look := minf(10.0, ped.path_len - ped.path_d)
		if look < 0.3:
			continue
		var q0: Vector2 = ped.path_point(ped.path_d)[0]
		var q1: Vector2 = ped.path_point(ped.path_d + look)[0]
		var blk := _blocking_car(q0, q1, look)
		if blk.is_empty():
			continue
		var veh: Vehicle = blk[0]
		if veh.linear_velocity.length() > 0.5:
			ped.car_hold = float(blk[1]) * look < 2.5
			continue
		var route := _detour_route(ped, veh, q0, q1, look, float(blk[1]), float(blk[2]))
		if route.is_empty():
			ped.car_hold = true
		else:
			ped.set_detour(route[0], float(route[1]))


func _car_frame(veh: Vehicle) -> Array:
	var f3 := veh.forward()
	var f := Vector2(f3.x, f3.z).normalized()
	return [Vector2(veh.global_position.x, veh.global_position.z), f, Vector2(-f.y, f.x)]


func _to_local(fr: Array, q: Vector2) -> Vector2:
	var d: Vector2 = q - fr[0]
	return Vector2(d.dot(fr[2]), d.dot(fr[1]))


func _to_world(fr: Array, l: Vector2) -> Vector2:
	return (fr[0] as Vector2) + (fr[2] as Vector2) * l.x + (fr[1] as Vector2) * l.y


func _clip_box(p0: Vector2, p1: Vector2, hw: float, hl: float) -> Vector2:
	var t0 := 0.0
	var t1 := 1.0
	var d := p1 - p0
	var ps := [-d.x, d.x, -d.y, d.y]
	var qs := [p0.x + hw, hw - p0.x, p0.y + hl, hl - p0.y]
	for k in 4:
		var p: float = ps[k]
		var q: float = qs[k]
		if absf(p) < 0.000001:
			if q < 0.0:
				return Vector2(-1.0, -1.0)
			continue
		var r := q / p
		if p < 0.0:
			t0 = maxf(t0, r)
		else:
			t1 = minf(t1, r)
	if t0 > t1:
		return Vector2(-1.0, -1.0)
	return Vector2(t0, t1)


func _blocking_car(q0: Vector2, q1: Vector2, look: float) -> Array:
	var best := []
	var best_t := INF
	var mid := (q0 + q1) * 0.5
	for c in _cars:
		var veh := c[0] as Vehicle
		if not is_instance_valid(veh):
			continue
		var reach := look * 0.5 + veh.length * 0.5 + 2.0
		if (c[1] as Vector2).distance_squared_to(mid) > reach * reach:
			continue
		var fr := _car_frame(veh)
		var hit := _clip_box(_to_local(fr, q0), _to_local(fr, q1), veh.width * 0.5 + 0.45, veh.length * 0.5 + 0.45)
		if hit.x < 0.0 or hit.x * look > 4.0:
			continue
		if hit.x < best_t:
			best_t = hit.x
			best = [veh, hit.x, hit.y]
	return best


func _perim_t(p: Vector2, hw: float, hl: float) -> float:
	if absf(absf(p.y) - hl) <= absf(absf(p.x) - hw):
		if p.y > 0.0:
			return clampf((hw - p.x) / (2.0 * hw), 0.0, 1.0)
		return 2.0 + clampf((p.x + hw) / (2.0 * hw), 0.0, 1.0)
	if p.x < 0.0:
		return 1.0 + clampf((hl - p.y) / (2.0 * hl), 0.0, 1.0)
	return 3.0 + clampf((p.y + hl) / (2.0 * hl), 0.0, 1.0)


func _detour_route(ped: Pedestrian, veh: Vehicle, q0: Vector2, q1: Vector2, look: float, t_in: float, t_out: float) -> Array:
	var fr := _car_frame(veh)
	var hw := veh.width * 0.5 + 0.7
	var hl := veh.length * 0.5 + 0.75
	var corners := [Vector2(hw, hl), Vector2(-hw, hl), Vector2(-hw, -hl), Vector2(hw, -hl)]
	var l0 := _to_local(fr, q0)
	var l1 := _to_local(fr, q1)
	var clip := _clip_box(l0, l1, hw, hl)
	if clip.x < 0.0:
		clip = Vector2(t_in, t_out)
	if clip.y >= 0.999:
		return []
	var te := _perim_t(l0.lerp(l1, clip.x), hw, hl)
	var tx := _perim_t(l0.lerp(l1, clip.y), hw, hl)
	var resume_d := ped.path_d + clip.y * look + 0.5
	var rp: Array = ped.path_point(resume_d)
	var rdir: Vector2 = rp[1]
	var rejoin: Vector2 = (rp[0] as Vector2) + Vector2(-rdir.y, rdir.x) * ped.keep * 0.6
	var fwd_c := []
	var hi := tx if tx > te else tx + 4.0
	var n := floori(te) + 1
	while float(n) < hi - 0.001:
		fwd_c.append(corners[posmod(n, 4)])
		n += 1
	var back_c := []
	var lo := tx if tx < te else tx - 4.0
	n = ceili(te) - 1
	while float(n) > lo + 0.001:
		back_c.append(corners[posmod(n, 4)])
		n -= 1
	var opts := []
	for cs in [fwd_c, back_c]:
		if cs.is_empty():
			continue
		var front := 0.0
		for l in cs:
			front += (l as Vector2).y
		var pts := PackedVector2Array()
		for l in cs:
			pts.append(_to_world(fr, l))
		pts.append(rejoin)
		opts.append([front / float(cs.size()), pts])
	opts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	for op in opts:
		var pts: PackedVector2Array = op[1]
		if _detour_free(ped.pos2(), pts, veh):
			return [pts, resume_d]
	return []


func _detour_free(start: Vector2, pts: PackedVector2Array, skip: Vehicle) -> bool:
	var a := start
	for b in pts:
		for c in _cars:
			var veh := c[0] as Vehicle
			if veh == skip or not is_instance_valid(veh):
				continue
			var cp: Vector2 = c[1]
			var reach := a.distance_to(b) + veh.length + 2.0
			if cp.distance_squared_to((a + b) * 0.5) > reach * reach:
				continue
			var f3 := veh.forward()
			var fw := Vector2(f3.x, f3.z).normalized()
			var hl := veh.length * 0.5
			var lim := veh.width * 0.5 + 0.35
			if _box_gap(cp, fw, hl, a, b) < lim:
				return false
			var cv: Vector2 = c[2]
			if cv.length() > 0.5 and _box_gap(cp + cv * 1.5, fw, hl, a, b) < lim + 0.5:
				return false
		a = b
	return true


func _scan_cars() -> Array:
	_cars.clear()
	var moving := []
	for veh in Vehicle.all:
		var vel := Vector2(veh.linear_velocity.x, veh.linear_velocity.z)
		var speed := vel.length()
		var reach := veh.length * 0.5 + speed * 1.8 + 2.0
		var entry := [veh, Vector2(veh.global_position.x, veh.global_position.z), vel, reach * reach]
		_cars.append(entry)
		if speed > 2.0:
			moving.append(entry)
	return moving


func _vehicle_check(ped: Pedestrian, cars: Array, avoid: bool) -> void:
	var pp := ped.pos2()
	var crossing := ped.state == Pedestrian.State.WALK and ped.mode == Pedestrian.Mode.MOVE and ped.cur_kind == PedNetwork.CROSSING
	for c in cars:
		var cp: Vector2 = c[1]
		var rel := pp - cp
		if rel.length_squared() > float(c[3]):
			continue
		var veh: Vehicle = c[0]
		var cv: Vector2 = c[2]
		var local := veh.global_transform.affine_inverse() * ped.global_position
		if absf(local.x) < veh.width * 0.5 + 0.3 and absf(local.z) < veh.length * 0.5 + 0.3:
			_hit(ped, veh, cv)
			return
		if not avoid:
			continue
		var v2 := cv.length_squared()
		var t := rel.dot(cv) / v2
		if t <= 0.0 or t > (1.0 if crossing else 1.6):
			continue
		var closest := rel - cv * t
		if closest.length() < veh.width * 0.5 + 1.0:
			var perp := Vector2(-cv.y, cv.x).normalized()
			if perp.dot(closest) < 0.0:
				perp = -perp
			ped.dodge(perp, 0.75)
			if cv.length() > 9.0:
				_panic_around(pp, 9.0, 3.0)


func _hit(ped: Pedestrian, veh: Vehicle, cv: Vector2) -> void:
	ped.knock(veh, cv)
	var dv := cv.length()
	veh.apply_central_impulse(-Vector3(cv.x, 0, cv.y).normalized() * minf(dv, 25.0) * 55.0)
	veh.impact.emit(clampf(dv * 0.25, 1.6, 6.0))
	_panic_around(ped.pos2(), 28.0, 6.0)


func panic_around(p: Vector2, r: float, dur: float) -> void:
	_panic_around(p, r, dur)


func call_witnesses(p: Vector2, r: float, sev: float) -> int:
	var n := 0
	for o in peds:
		var ped := o as Pedestrian
		if not is_instance_valid(ped) or ped.state == Pedestrian.State.DOWN or ped.called:
			continue
		if ped.pos2().distance_to(p) < r and _rng.randf() < 0.15:
			ped.start_call(sev)
			n += 1
	return n


func spawn_loose(p: Vector2, threat: Vector2, adopt: CharBody = null) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.manager = self
	ped.adopt_body = adopt
	add_child(ped)
	ped.global_position = Terrain.at2(p)
	ped.speed = _rng.randf_range(1.05, 1.6)
	peds.append(ped)
	ped.panic(threat, 6.0)
	return ped


func _panic_around(p: Vector2, r: float, dur: float) -> void:
	for o in peds:
		var ped := o as Pedestrian
		if is_instance_valid(ped) and ped.state != Pedestrian.State.DOWN and ped.pos2().distance_to(p) < r:
			ped.panic(p, dur * _rng.randf_range(0.8, 1.3))


func _reversed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = pts[pts.size() - 1 - i]
	return out


func _lead_along(ei: int, d: float, fwd: bool) -> PackedVector2Array:
	var pts := net.e_pts[ei]
	var ln := net.e_len[ei]
	if fwd:
		return RoadNetwork.sub_line(pts, d, ln)
	return _reversed(RoadNetwork.sub_line(pts, 0.0, d))


func rejoin(ped: Pedestrian) -> void:
	if not net_ok:
		ped.clear_route()
		return
	var pp := ped.pos2()
	var best := net.nearest(pp, 30.0)
	if not best.is_empty() and (best[2] as Vector2).distance_to(pp) > 1.0 and ped.ray_hit(pp, best[2]):
		var alt := net.nearest(pp, 30.0, int(best[0]))
		if not alt.is_empty() and not ped.ray_hit(pp, alt[2]):
			best = alt
	if best.is_empty():
		ped.clear_route()
		return
	var ei: int = best[0]
	var fwd := _rng.randf() < 0.5
	if ped.goal >= 0:
		var gp := net.nodes[ped.goal]
		fwd = net.nodes[net.e_b[ei]].distance_to(gp) < net.nodes[net.e_a[ei]].distance_to(gp)
	var lead := PackedVector2Array([pp])
	lead.append_array(_lead_along(ei, float(best[1]), fwd))
	ped.start_lead(lead, net.e_kind[ei], net.e_b[ei] if fwd else net.e_a[ei])
	request_plan(ped, ped.goal >= 0)


func _cleanup() -> void:
	var fp := _focus_pos()
	var vr := _view_radius()
	var keep := []
	for p in peds:
		if not is_instance_valid(p):
			continue
		var ped := p as Pedestrian
		var d := ped.pos2().distance_to(fp)
		var stale := ped.path.size() < 2 and ped.state == Pedestrian.State.WALK and not ped.plan_pending and d > vr
		var old_body := ped.state == Pedestrian.State.DOWN and ped.down_time > 45.0 and d > vr
		if d > despawn_dist or stale or old_body:
			ped.queue_free()
			continue
		keep.append(ped)
	peds = keep


func _refresh_near(fp: Vector2) -> void:
	if fp.distance_to(_near_at) < 30.0 and _time - _near_t < 2.0:
		return
	_near_at = fp
	_near_t = _time
	_near = []
	var metres := 0.0
	for ei in net.edges_near(fp, spawn_max):
		if net.e_kind[ei] == PedNetwork.CROSSING:
			continue
		var pts := net.e_pts[ei]
		if pts[pts.size() / 2].distance_to(fp) > spawn_max + 20.0:
			continue
		_near.append(ei)
		metres += net.e_len[ei] * (PATH_SHARE if net.e_kind[ei] == PedNetwork.PATH else 1.0)
	var k := traffic.density_at(fp) * (1.0 - 0.6 * Atmosphere.night) * (1.0 - 0.5 * Atmosphere.rain)
	_target = clampi(int(metres / 60.0 * k), 0, max_peds)


func _spawn_some() -> void:
	if not net_ok:
		return
	var fp := _focus_pos()
	_refresh_near(fp)
	var alive := 0
	for p in peds:
		if is_instance_valid(p) and (p as Pedestrian).state != Pedestrian.State.DOWN:
			alive += 1
	if alive >= _target or _near.is_empty() or not LookPool.available(LookPool.Mode.RANDOM):
		return
	var vr := _view_radius()
	var made := 0
	for attempt in 16:
		if made >= 1 or alive + made >= _target:
			break
		var ei: int = _near[_rng.randi() % _near.size()]
		var ln := net.e_len[ei]
		if ln < 4.0:
			continue
		if net.e_kind[ei] == PedNetwork.PATH and _rng.randf() > PATH_SHARE:
			continue
		var d := _rng.randf_range(0.5, ln - 0.5)
		var p := RoadNetwork.sub_line(net.e_pts[ei], d, d + 0.3)[0]
		var dist := p.distance_to(fp)
		if dist < vr * 0.9 or dist > spawn_max:
			continue
		var ped := Pedestrian.new()
		ped.manager = self
		add_child(ped)
		ped.global_position = Terrain.at2(p)
		ped.speed = _rng.randf_range(1.05, 1.6)
		ped.stroller = _rng.randf() < (0.4 if net.e_kind[ei] == PedNetwork.PATH else 0.18)
		var fwd := _rng.randf() < 0.5
		ped.start_lead(_lead_along(ei, d, fwd), net.e_kind[ei], net.e_b[ei] if fwd else net.e_a[ei])
		peds.append(ped)
		request_plan(ped, false)
		made += 1
