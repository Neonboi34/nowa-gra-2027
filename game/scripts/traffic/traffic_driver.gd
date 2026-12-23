class_name TrafficDriver
extends Node

var net: RoadNetwork
var manager: TrafficManager
var vehicle: Vehicle
var enabled := true
var path := PackedVector2Array()
var cum := PackedFloat32Array()
var progress := 0.0
var events: Array = []
var limits: Array = []
var lane_marks: Array = []
var last_lane := -1
var dead_end := false
var wants_despawn := false
var rng := RandomNumberGenerator.new()
var aggression := 1.0
var response := preload("res://scripts/traffic/crash_response.gd").new()
var threat: RefCounted
var reason := ""
var blocked_by: Node3D = null
var stopped_t := 0.0
var hold_red := false
var _seg := 0
var _curve_t := 0.0
var _curve_want := INF
var _curve_at := 0.0
var _cls := 1
var _track_e := 0.0
var _track_a := 0.0
var _swing := 0.0
var _back_chk := 0.0
var _back_free := true

var _scan_t := 0.0
var _lead_gap := INF
var _lead_speed := 0.0
var _stuck_t := 0.0
var _recover_t := 0.0
var _recover_steer := 0.0
var _no_progress_t := 0.0
var _last_progress := 0.0
var _lead_obj: Node3D = null
var _lead_block_t := 0.0
var _waiting_for := 0
var _jack_honked := false
var _next_honk := 2.0
var _creep_until := -1.0
var _ignore: Dictionary = {}
var _bypass_from := -1.0
var _bypass_to := -1.0
var _bypass_by := 3.0
var _bypass_ramp := 8.0
var _evade_off := 0.0
var _astray_t := 0.0
var _evade_target := 0.0
var _evade_t := 0.0
var _yield_v := INF
var _yield_t := 0.0
var _yield_to: Node3D = null
var _still_anchor := Vector2(INF, INF)
var _hold_blk: Node3D = null
var _pass_until := 0.0
var _kr := 0.0
var _ot_state := 0
var _ot_off := 0.0
var _ot_target := 0.0
var _ot_lead_id := 0
var _ot_ls := 0.0
var _ot_lo := 0.0
var _ot_cool := 0.0
var _follow_id := 0
var _follow_t := 0.0
var _nudge := 0.0
var _nudge_target := 0.0
var _nudge_t := 0.0
var _pass_cap := INF
var _pass_cap_t := 0.0
var _polite := true
var _dash := 1.0
var _style_ready := false
var headway := 0.4
var boldness := 0.5
var overtake := 0.5
var pull_aside := false
var honk_rate := 1.0
var _meet_t := 0.0
static var _probe_shape: BoxShape3D
static var _probe: PhysicsShapeQueryParameters3D


func setup(v: Vehicle, n: RoadNetwork, m: TrafficManager, lane: int, start_d: float, seed_v: int) -> void:
	vehicle = v
	net = n
	manager = m
	rng.seed = seed_v
	aggression = rng.randf_range(0.85, 1.15)
	_polite = rng.randf() < 0.82
	v.auto_reverse = false
	_cls = TurnPaths.class_of(v)
	boldness = rng.randf()
	var cls := String(net.edges[lane >> 1]["cls"])
	var at: Vector2 = net.lane_points(lane)[0]
	var profile: RoadProfile = manager.profile_at(at, cls) if manager else RoadProfile.of("TOWN")
	headway = profile.headway
	overtake = profile.overtake if rng.randf() < 0.25 + profile.overtake else 0.0
	pull_aside = profile.pull_aside
	honk_rate = profile.honk
	aggression = lerpf(profile.temper.x, profile.temper.y, (aggression - 0.85) / 0.3)
	var pts := net.lane_points(lane)
	var sub := RoadNetwork.sub_line(pts, start_d, RoadNetwork.line_length(pts))
	_append(sub)
	limits.append([0.0, speed_limit_of(lane)])
	lane_marks.append([0.0, lane])
	last_lane = lane
	_add_event_for(lane)
	_extend()


func speed_limit_of(lane: int) -> float:
	return manager.lane_limit(lane, boldness) if manager else net.speed_of(lane >> 1)


var _posts: Array = []


func release() -> void:
	response.cancel()
	threat = null
	enabled = false
	for post in _posts:
		if is_instance_valid(post) and is_instance_valid(vehicle):
			vehicle.remove_collision_exception_with(post)
	_posts.clear()
	if manager:
		manager.release_all(self)


func _append(pts: PackedVector2Array) -> void:
	for p in pts:
		if path.size() > 0 and path[path.size() - 1].distance_to(p) < 0.2:
			continue
		var c := 0.0 if path.is_empty() else cum[cum.size() - 1] + path[path.size() - 1].distance_to(p)
		path.append(p)
		cum.append(c)


func pass_active() -> bool:
	return manager != null and _pass_until > manager.time


func grant_pass(ids: Array, secs: float) -> void:
	_pass_until = manager.time + secs
	for id in ids:
		_ignore[id] = _pass_until
	_lead_gap = INF
	_lead_obj = null
	_yield_t = 0.0


func request_reverse(secs: float) -> void:
	_recover_t = secs
	_recover_steer = 0.0


func stalled_for() -> float:
	return _no_progress_t


func total_len() -> float:
	return 0.0 if cum.is_empty() else cum[cum.size() - 1]


func _add_event_for(lane: int) -> void:
	var n := net.lane_to(lane)
	if not net.is_junction(n):
		return
	var sig: int = net.approach_signal.get(lane, -1)
	var minor := net.rank_of(lane >> 1) > net.node_rank[n]
	events.append({"d": total_len() - net.stop_deficit(lane), "node": net.cluster_of[n] if net.cluster_of[n] >= 0 else n, "lane": lane, "sig": sig, "minor": minor,
		"committed": false, "reserved": false, "wait": 0.0})


func _extend() -> void:
	var guard := 0
	while not dead_end and total_len() - progress < 120.0 and guard < 8:
		guard += 1
		var room := total_len() - progress - 1.5
		var plan := _pick_turn()
		if plan.is_empty():
			dead_end = true
			break
		var via: Array = plan["via"]
		var nxt: int = plan["to"]
		var turn_path: Dictionary = plan["turn"]
		if float(turn_path["a"]) > maxf(room, 0.0):
			turn_path = net.turns.turn(last_lane, via, nxt, _cls, maxf(room, 0.0))
		if not events.is_empty() and int(events[events.size() - 1]["lane"]) == last_lane:
			events[events.size() - 1]["turn"] = net.lane_end_dir(last_lane).angle_to(net.lane_start_dir(nxt))
		var da := net.lane_end_dir(last_lane)
		var npts := net.lane_points(nxt)
		var straight := da.dot(net.lane_start_dir(nxt))
		var junction_speed := 7.0 + 4.0 * maxf(straight, 0.0)
		var onward := speed_limit_of(nxt)
		if straight > 0.95 and onward > OPEN_ROAD and float(limits[limits.size() - 1][1]) > OPEN_ROAD:
			junction_speed = minf(onward, float(limits[limits.size() - 1][1])) * 0.85
		_trim_tail(float(turn_path["a"]))
		var d0 := total_len()
		limits.append([d0, junction_speed])
		_append(turn_path["pts"])
		_via_events(via, d0)
		limits.append([total_len(), onward])
		lane_marks.append([total_len(), nxt])
		_append(RoadNetwork.sub_line(npts, float(turn_path["b"]), RoadNetwork.line_length(npts)))
		last_lane = nxt
		_add_event_for(nxt)


func threaten(who: Player) -> void:
	if threat != null and (threat.act != threat.Act.DONE or threat.cool > 0.0):
		return
	threat = preload("res://scripts/traffic/threat_response.gd").new()
	threat.start(self, who)


func _can_repick() -> bool:
	return true


func _pick_turn() -> Dictionary:
	var best := {}
	var best_cost := INF
	for attempt in ((8 if _cls == 3 else 5) if _can_repick() else 1):
		var via: Array = []
		var cur := _choose_next(last_lane)
		var merged := 0.0
		while cur >= 0 and net.is_stub(cur) and via.size() < 4:
			merged += net.edge_len[cur >> 1]
			if merged > TurnPaths.MERGE_MAX and not via.is_empty():
				break
			var nn := _choose_next(cur)
			if nn < 0 or via.has(nn):
				break
			via.append(cur)
			cur = nn
		if cur < 0:
			continue
		var turn_path := net.turns.turn(last_lane, via, cur, _cls)
		var cost := float(turn_path["cost"])
		if cost < 3.0 and _cls >= 2 and not _turn_clear(turn_path):
			cost += 3.0
		if cost < best_cost:
			best_cost = cost
			best = {"via": via, "to": cur, "turn": turn_path}
		if best_cost < 0.3:
			break
	return best


func _turn_clear(turn_path: Dictionary) -> bool:
	var pts: PackedVector2Array = turn_path["pts"]
	var p := pts[pts.size() >> 1]
	if not vehicle.is_inside_tree() or manager == null or not manager.streamer.is_area_loaded(Vector3(p.x, 0.0, p.y)):
		return true
	return net.turns.clear_of(turn_path, _cls, vehicle.get_world_3d().direct_space_state)


func _trim_tail(a: float) -> void:
	if a <= 0.0:
		return
	var keep := total_len() - a
	while path.size() > 2 and cum[cum.size() - 2] >= keep:
		path.remove_at(path.size() - 1)
		cum.remove_at(cum.size() - 1)
	var n := path.size()
	var seg := cum[n - 1] - cum[n - 2]
	if seg > 0.0001:
		path[n - 1] = path[n - 2].lerp(path[n - 1], clampf((keep - cum[n - 2]) / seg, 0.0, 1.0))
		cum[n - 1] = cum[n - 2] + path[n - 2].distance_to(path[n - 1])


func _via_events(via: Array, d0: float) -> void:
	var at := net.cluster_of[net.lane_to(last_lane)]
	for lane in via:
		var n := net.lane_to(lane)
		if not net.is_junction(n) or net.cluster_of[n] == at:
			continue
		at = net.cluster_of[n]
		var pts := net.lane_points(lane)
		var e := pts[pts.size() - 1]
		var best := INF
		var d := d0
		for i in range(path.size() - 1, 0, -1):
			if cum[i] < d0:
				break
			var dd := path[i].distance_to(e)
			if dd < best:
				best = dd
				d = cum[i]
		if not events.is_empty():
			d = maxf(d, float(events[events.size() - 1]["d"]) + 0.5)
		events.append({"d": d, "node": at if at >= 0 else n, "lane": lane, "sig": int(net.approach_signal.get(lane, -1)), "minor": net.rank_of(lane >> 1) > net.node_rank[n],
			"committed": false, "reserved": false, "wait": 0.0})


func _choose_next(lane: int) -> int:
	return net.pick_next(lane, rng)


func resync() -> bool:
	if manager == null or manager.streamer == null:
		return false
	var rd := manager.streamer.nearest_road(vehicle.global_position, 40.0)
	if rd.is_empty() or not net.is_drivable(int(rd["index"])):
		return false
	var ei: int = rd["index"]
	var rdir: Vector2 = rd["dir"]
	var lane := ei * 2 + (0 if rdir.dot(heading()) >= 0.0 else 1)
	if not net.lane_allowed(lane):
		lane ^= 1
		if not net.lane_allowed(lane):
			return false
	manager.release_all(self)
	var pts := net.lane_points(lane)
	var p2 := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var d := 0.0
	var acc := 0.0
	var best := INF
	for i in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p2, pts[i], pts[i + 1])
		var dd := q.distance_to(p2)
		if dd < best:
			best = dd
			d = acc + pts[i].distance_to(q)
		acc += pts[i].distance_to(pts[i + 1])
	path = PackedVector2Array()
	cum = PackedFloat32Array()
	events.clear()
	limits.clear()
	lane_marks.clear()
	_ot_state = 0
	_ot_off = 0.0
	_ot_target = 0.0
	progress = 0.0
	_last_progress = 0.0
	_seg = 0
	dead_end = false
	wants_despawn = false
	_bypass_from = -1.0
	_bypass_to = -1.0
	_creep_until = -1.0
	_append(RoadNetwork.sub_line(pts, d, RoadNetwork.line_length(pts)))
	if path.size() < 2:
		_append(pts)
	limits.append([0.0, speed_limit_of(lane)])
	lane_marks.append([0.0, lane])
	last_lane = lane
	_add_event_for(lane)
	_extend()
	return true


func _rebase() -> void:
	if progress < 150.0:
		return
	var cut := 0
	while cut < cum.size() - 2 and cum[cut + 1] < progress - 30.0:
		cut += 1
	if cut <= 0:
		return
	var off := cum[cut]
	_seg = maxi(_seg - cut, 0)
	path = path.slice(cut)
	var nc := PackedFloat32Array()
	for i in range(cut, cum.size()):
		nc.append(cum[i] - off)
	cum = nc
	progress -= off
	_last_progress -= off
	_creep_until -= off
	_bypass_from -= off
	_bypass_to -= off
	for e in events:
		e["d"] -= off
	for l in limits:
		l[0] -= off
	while limits.size() > 1 and float(limits[1][0]) < progress - 10.0:
		limits.remove_at(0)
	for m in lane_marks:
		m[0] -= off
	while lane_marks.size() > 1 and float(lane_marks[1][0]) < progress - 10.0:
		lane_marks.remove_at(0)


func point_at(dist: float) -> Vector2:
	if path.size() < 2:
		return path[0] if path.size() == 1 else Vector2.ZERO
	dist = clampf(dist, 0.0, total_len())
	var hi := clampi(cum.bsearch(dist, false), 1, cum.size() - 1)
	var lo := hi - 1
	var seg := cum[hi] - cum[lo]
	var t := 0.0 if seg <= 0.0 else (dist - cum[lo]) / seg
	return path[lo].lerp(path[hi], t)


func _project(pos: Vector2, around: float) -> float:
	var n := path.size()
	var i0 := clampi(_seg - 2, 0, n - 2)
	var best := around
	var best_d := INF
	var i := i0
	while i < n - 1:
		if cum[i] > around + 9.0:
			break
		var a := path[i]
		var b := path[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(pos, a, b)
		var dd := q.distance_squared_to(pos)
		if dd < best_d:
			best_d = dd
			best = cum[i] + a.distance_to(q)
			_seg = i
		i += 1
	return best


func _limit_at(d: float) -> float:
	var v := 10.0
	for l in limits:
		if l[0] <= d:
			v = l[1]
		else:
			break
	return v


func heading() -> Vector2:
	var f := vehicle.forward()
	return Vector2(f.x, f.z).normalized()


const THINK_EVERY := 2
const OPEN_ROAD := 17.0
const PARKED_GAP := 0.14
const PARKED_STOP := 6.5

var _think_acc := 0.0
var _think_i := -1


func _physics_process(delta: float) -> void:
	if _think_i < 0:
		_think_i = int(get_instance_id() % THINK_EVERY)
	_think_acc += delta
	_think_i += 1
	var every := THINK_EVERY if vehicle == null else (5 if vehicle.settled() else THINK_EVERY + mini(vehicle.lod(), 3) - 1)
	if _think_i % every != 0 and _recover_t <= 0.0:
		return
	var t0 := Prof.t()
	_traffic_ai_step(_think_acc)
	_think_acc = 0.0
	Prof.add(&"traffic_ai", t0)


func _traffic_ai_step(delta: float) -> void:
	if vehicle == null or not enabled or vehicle.driver != self or path.size() < 2:
		return
	if vehicle.jack_active():
		_hold_for_jack()
		return
	_jack_honked = false
	if vehicle.jack_hint > 0.0:
		vehicle.jack_hint -= delta
		vehicle.set_controls(0.0, 0.7, 0.0, false)
		return
	if threat != null and threat.tick(self, delta):
		return
	if response.tick(self, delta):
		return
	var fwd := heading()
	var wb := vehicle.cg_to_front + vehicle.cg_to_rear
	var rear := Vector2(vehicle.global_position.x, vehicle.global_position.z) - fwd * vehicle.cg_to_rear
	progress = _project(rear, progress)
	if rear.distance_squared_to(point_at(progress)) > 49.0 and _can_repick():
		_astray_t += delta
		if _astray_t > 0.6:
			_astray_t = -2.0
			if resync():
				progress = _project(rear, progress)
	else:
		_astray_t = 0.0
	_extend()
	_rebase()
	var spd := vehicle.speed()
	var front_off := vehicle.cg_to_rear + vehicle.length * 0.5

	_update_signal(front_off)
	_ot_off = move_toward(_ot_off, _ot_target, 2.5 * delta)
	if _ot_state == 2 and absf(_ot_off) < 0.05:
		_ot_finish()
	_kr = move_toward(_kr, _kr_target(progress + wb + absf(spd) * 0.5), 1.2 * delta)
	_evade_t -= delta
	if _evade_t <= 0.0:
		_evade_target = 0.0
	_evade_off = move_toward(_evade_off, _evade_target, clampf(absf(spd) * 0.45, 0.2, 2.8) * delta)
	_nudge_t -= delta
	_pass_cap_t -= delta
	if _nudge_t <= 0.0:
		_nudge_target = 0.0
	_nudge = move_toward(_nudge, _nudge_target, 0.9 * delta)
	if not _style_ready:
		_read_style()
	if _cls >= 2:
		_swing = move_toward(_swing, _swing_target(), 0.22 * absf(spd) * delta)
	var steer_cmd := _steer_to_path(rear, fwd, wb, spd)

	if _recover_t > 0.0:
		_recover_t -= delta
		vehicle.auto_reverse = true
		_back_chk -= delta
		if _back_chk <= 0.0:
			_back_chk = 0.2
			_back_free = manager == null or manager.free_behind(vehicle, 1.6)
		if _back_free:
			vehicle.set_controls(0.0, 0.5 if spd > -2.4 else 0.0, _recover_steer, false)
		else:
			vehicle.set_controls(0.6 if spd < -0.2 else 0.0, 0.0, _recover_steer, true)
		if _recover_t <= 0.0:
			vehicle.auto_reverse = false
		return

	_curve_t -= delta
	if _curve_t <= 0.0:
		_curve_t = 0.1
		_curve_at = progress
		_curve_want = _curve_speed(spd, front_off)
	var want := minf(_curve_want, _vmax())
	if response.panic > 0.0:
		want *= 1.35
	if absf(_track_e) > 0.45 or absf(_track_a) > 0.3:
		want = minf(want, maxf(6.5 - 3.0 * absf(_track_e) - 3.0 * absf(_track_a), 2.2))
	if _ot_state == 1:
		want = maxf(want, minf(_ot_ls + 5.0, _curve_want))

	hold_red = false
	_hold_blk = null
	var ev := _event_limit(spd, front_off, delta)
	var rail_lim := RailNetwork.hold_limit(Vector2(vehicle.global_position.x, vehicle.global_position.z) + fwd * front_off, fwd, spd)
	ev = minf(ev, rail_lim)
	reason = "free"
	if ev < want:
		reason = "event"
	want = minf(want, ev)

	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = (0.1 if vehicle.lod() == 1 else 0.22) + rng.randf() * 0.04
		_scan_lead(front_off)
		_predict_conflicts(spd)
		_overtake_scan(front_off, spd)
	var empty_lead := is_empty_car(_lead_obj)
	if _wait_for_person(spd, front_off, delta):
		if _lead_gap < 3.0:
			want = 0.0
	elif empty_lead and _lead_gap < PARKED_STOP + 2.0 and absf(spd) < 0.4:
		_lead_block_t += delta
		if _lead_block_t > 1.2 and _pass_parked(_lead_obj as Vehicle, front_off, _lead_block_t > 9.0):
			_lead_block_t = 0.0
	elif _lead_gap < 4.0 and is_instance_valid(_lead_obj) and absf(spd) < 0.4:
		_lead_block_t += delta
		if _lead_block_t > 5.0 and is_instance_valid(_lead_obj):
			var oh := Vector2.ZERO
			if _lead_obj is Vehicle:
				var of3 := (_lead_obj as Vehicle).forward()
				oh = Vector2(of3.x, of3.z).normalized()
			var crossing := oh.dot(fwd) < 0.6
			if crossing and vehicle.get_instance_id() < _lead_obj.get_instance_id():
				_ignore[_lead_obj.get_instance_id()] = manager.time + 4.0
				_lead_block_t = 0.0
			elif not crossing and _lead_block_t > (8.0 if _is_jack_held(_lead_obj) else 6.0) and (_is_parked_obstacle(_lead_obj) or _is_jack_held(_lead_obj)):
				_start_bypass(front_off)
	else:
		_lead_block_t = 0.0
	_ot_cool -= delta
	var fl := _lead_vehicle()
	if _ot_state == 0 and fl != null and _lead_gap < 25.0 + maxf(spd, 0.0) * headway:
		if fl.get_instance_id() == _follow_id:
			_follow_t += delta
		else:
			_follow_id = fl.get_instance_id()
			_follow_t = 0.0
	elif _ot_state == 0:
		_follow_id = 0
		_follow_t = 0.0
	if _lead_gap < INF:
		var free := _lead_gap - (PARKED_STOP if empty_lead else 2.2) - maxf(spd, 0.0) * headway
		var v_allow := sqrt(maxf(0.0, 2.0 * 4.0 * free) + maxf(_lead_speed, 0.0) * maxf(_lead_speed, 0.0)) if free > 0.0 else 0.0
		if v_allow < want:
			reason = "lead %.1f" % _lead_gap
		want = minf(want, v_allow)

	if progress < _creep_until:
		want = minf(want, 1.65)
	if pass_active():
		want = minf(want, 3.0)
	_meet_t -= delta
	if _meet_t > 0.0:
		want = minf(want, maxf(_limit_at(progress) * 0.6, 7.0))
	_yield_t -= delta
	if _yield_t > 0.0 and _yield_v < want:
		want = _yield_v
		reason = "yield"
	if bypass_offset(progress + front_off) > 0.0:
		want = minf(want, 6.0 if _bypass_by < 1.5 or _bypass_by >= 3.0 else 5.0)
	if _pass_cap_t > 0.0:
		want = minf(want, _pass_cap)
	if dead_end and total_len() - progress - front_off < 6.0:
		want = 0.0
		wants_despawn = true
		reason = "dead_end"

	var t := 0.0
	var b := 0.0
	if spd < want - 0.3:
		t = 1.0 if response.panic > 0.0 and want - spd > 2.0 else clampf((want - spd) * 0.35, 0.12, 1.0)
	elif spd > want + 0.4:
		b = clampf((spd - want) * 0.35, 0.1, 1.0)
	if want < 0.3 and absf(spd) < 0.6:
		t = 0.0
		b = 0.4
	if rail_lim < INF and spd > rail_lim + 0.3 and rail_lim <= want + 0.01:
		t = 0.0
		b = maxf(b, clampf((spd - rail_lim) * 0.7, 0.3, 1.0))
	vehicle.set_controls(t, b, steer_cmd, false)

	var p2 := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	if p2.distance_to(_still_anchor) > 4.0:
		_still_anchor = p2
		stopped_t = 0.0
	else:
		stopped_t += delta
	blocked_by = null
	if (absf(spd) < 0.5 or stopped_t > 1.0) and want < 3.5:
		if _hold_blk != null and is_instance_valid(_hold_blk):
			blocked_by = _hold_blk
		elif _yield_t > 0.0 and _yield_v <= want + 0.1 and is_instance_valid(_yield_to):
			blocked_by = _yield_to
		elif _lead_gap < INF and is_instance_valid(_lead_obj) and _lead_obj is Vehicle:
			blocked_by = _lead_obj

	if want > 1.5 and absf(spd) < 0.3 and _lead_gap == INF:
		_stuck_t += delta
		if _stuck_t > 3.0:
			_stuck_t = 0.0
			_recover_t = 1.6
			_recover_steer = -steer_cmd
	else:
		_stuck_t = 0.0
	if progress - _last_progress > 2.0:
		_last_progress = progress
		_no_progress_t = 0.0
	else:
		_no_progress_t += delta
		if _no_progress_t > 25.0:
			wants_despawn = true


func _line_at(d: float) -> Vector2:
	var p := point_at(d)
	var off := _evade_off + _kr + _swing - _ot_off - bypass_offset(d) + _nudge
	if off == 0.0:
		return p
	var t := (point_at(d + 0.5) - point_at(d - 0.5)).normalized()
	return p + Vector2(-t.y, t.x) * off


func _swing_target() -> float:
	var fr := TurnPaths.FRONT[_cls]
	var s := progress + 2.5
	var a := (point_at(s + 1.0) - point_at(s - 1.0)).angle_to(point_at(s + fr + 1.0) - point_at(s + fr - 1.0))
	return clampf(a * fr * 0.25, -0.8, 0.3)


func _steer_to_path(rear: Vector2, fwd: Vector2, wb: float, spd: float) -> float:
	var v := absf(spd)
	var s := progress + v * 0.06
	var h0 := _line_at(s + 0.7) - _line_at(s - 0.7)
	var ahead := s + 0.9 + v * 0.12
	var h1 := _line_at(ahead + 0.9) - _line_at(ahead - 0.9)
	if h0.length_squared() < 0.01 or h1.length_squared() < 0.01:
		return clampf(fwd.angle_to(point_at(progress + 4.0) - rear) / vehicle.steer_max, -1.0, 1.0)
	var t := h0.normalized()
	var p := _line_at(progress)
	var e := (rear - p).dot(Vector2(-t.y, t.x))
	var psi := fwd.angle_to(t)
	var kff := h0.angle_to(h1) / (ahead - s)
	var g := 2.2 / (1.6 + wb * 0.25 + v * 0.32)
	_track_e = e
	_track_a = psi
	return steer_law(vehicle, e, psi, kff, g)


static func steer_law(v: Vehicle, e: float, psi: float, kff: float, g: float) -> float:
	var k := kff * maxf(cos(psi), 0.0) + g * wrapf(psi - clampf(atan(e * g * 0.28), -0.7, 0.7), -PI, PI)
	return clampf(atan((v.cg_to_front + v.cg_to_rear) * k) / maxf(v.steer_cap, 0.1), -1.0, 1.0)


func _curve_speed(spd: float, front_off: float) -> float:
	var ay := 2.0 if vehicle.heavy else 3.0
	if vehicle.two_wheel:
		ay *= clampf(_dash, 0.8, 1.5)
	var acc := 2.4 if vehicle.heavy else 3.0
	var lim := _limit_at(progress + front_off) * aggression
	var out := lim * lim
	var reach := clampf(spd * spd / (2.0 * acc) + 8.0, 10.0, 100.0)
	var k := -1.0
	var prev := point_at(maxf(progress + k - 2.0, 0.0))
	var cur := point_at(progress + k)
	while k < reach:
		var nxt := point_at(progress + k + 2.0)
		var room := 2.0 * acc * maxf(k - 1.5, 0.0)
		var u := cur - prev
		var w := nxt - cur
		if u.length_squared() > 0.04 and w.length_squared() > 0.04:
			var ang := absf(u.angle_to(w))
			if ang > 0.01:
				out = minf(out, ay * 2.0 / ang * aggression + room)
		prev = cur
		cur = nxt
		k += 2.0
	for l in limits:
		var kl := float(l[0]) - progress - front_off
		if kl > 0.0 and kl < reach + 4.0:
			out = minf(out, float(l[1]) * float(l[1]) + 2.0 * acc * kl)
	return sqrt(out)


func _lane_at(d: float) -> int:
	for i in range(lane_marks.size() - 1, -1, -1):
		if float(lane_marks[i][0]) <= d:
			return int(lane_marks[i][1])
	return int(lane_marks[0][1]) if not lane_marks.is_empty() else -1


func _kr_target(d: float) -> float:
	if _ot_state != 0 or vehicle == null:
		return 0.0
	var base := 0.35
	if vehicle.kind != "tractor":
		if not vehicle.two_wheel:
			return _aside(d)
		var lane := _lane_at(d)
		if lane < 0:
			return 0.0
		var e: Dictionary = net.edges[lane >> 1]
		if int(e.get("ow", 0)) != 0:
			base = clampf(float(e["w"]) * 0.5 - 1.0, 0.3, 1.5)
		else:
			base = clampf(net.lane_offset(lane) - 0.75, 0.3, 1.0)
			if absf(vehicle.speed()) < 3.0:
				base = clampf(net.lane_offset(lane) - 0.5, base, 1.25)
	var near := INF
	for ev in events:
		near = minf(near, absf(float(ev["d"]) - d))
	return base * smoothstep(8.0, 16.0, near)


func _aside(d: float) -> float:
	if _meet_t <= 0.0:
		return 0.0
	var lane := _lane_at(d)
	if lane < 0:
		return 0.0
	var e: Dictionary = net.edges[lane >> 1]
	if int(e.get("ow", 0)) != 0 or float(e["w"]) > 7.0:
		return 0.0
	for ev in events:
		if absf(float(ev["d"]) - d) < 14.0:
			return 0.0
	return clampf(float(e["w"]) * 0.5 - net.lane_offset(lane) - vehicle.width * 0.5 + 0.35, 0.0, 0.7)


func _update_signal(front_off: float) -> void:
	if vehicle.indicator == 2:
		return
	var want := 0
	if _ot_state == 1:
		want = -1
	elif _ot_state == 2:
		want = 1
	else:
		for e in events:
			if not e.has("turn"):
				continue
			var rel := float(e["d"]) - progress - front_off
			if rel < -22.0:
				continue
			if rel > 35.0:
				break
			var a := float(e["turn"])
			if absf(a) > 0.4:
				want = 1 if a > 0.0 else -1
			break
	vehicle.set_indicator(want)


func _lead_vehicle() -> Vehicle:
	if is_instance_valid(_lead_obj) and _lead_obj is Vehicle:
		return _lead_obj as Vehicle
	return null


func _ot_lead() -> Vehicle:
	var o := instance_from_id(_ot_lead_id)
	if o != null and is_instance_valid(o) and o is Vehicle:
		return o as Vehicle
	return null


func _ot_finish() -> void:
	_ignore.erase(_ot_lead_id)
	_ot_state = 0
	_ot_off = 0.0
	_ot_target = 0.0
	_ot_cool = 4.0
	_follow_id = 0
	_follow_t = 0.0


func _can_overtake(spd: float) -> bool:
	var v := vehicle
	if overtake <= 0.0 or v.heavy or v.kind == "tractor" or v.model == "bicycle" or v.model == "scooter":
		return false
	if spd < 3.0 or _ot_cool > 0.0 or _recover_t > 0.0 or pass_active() or hold_red or _yield_t > 0.0:
		return false
	return progress > _bypass_to


func _overtake_scan(front_off: float, spd: float) -> void:
	if _ot_state == 2:
		return
	if _ot_state == 1:
		_ot_continue()
		return
	if not _can_overtake(spd):
		return
	var lead := _lead_vehicle()
	if lead == null or _lead_gap >= 25.0 + maxf(spd, 0.0) * headway or _follow_t < lerpf(3.0, 0.8, overtake) or lead.get_instance_id() != _follow_id:
		return
	var fwd := heading()
	var of3 := lead.forward()
	if Vector2(of3.x, of3.z).normalized().dot(fwd) < 0.8:
		return
	var my_want := minf(_curve_want, _vmax())
	if _lead_speed <= 1.0 or my_want < _lead_speed + 2.0:
		return
	if not (lead.ai_vmax <= 12.0 or _lead_speed < lerpf(0.45, 0.85, overtake) * my_want):
		return
	var lane := _lane_at(progress)
	if lane < 0 or int(net.edges[lane >> 1].get("ow", 0)) != 0:
		return
	var lo := net.lane_offset(lane)
	if lo < 1.35:
		return
	var span := _lead_gap + lead.length + vehicle.length + 15.0 + (10.0 if lead.heavy else 0.0)
	var travel := clampf(span * my_want / maxf(my_want - _lead_speed, 1.0), span, 85.0)
	if total_len() - progress < travel:
		return
	for ev in events:
		var rel := float(ev["d"]) - progress - front_off
		if rel > -12.0 and rel < travel + 5.0:
			return
	var d0 := (point_at(progress + 4.0) - point_at(progress)).normalized()
	var k := 10.0
	while k <= travel + 10.0:
		var dk := (point_at(progress + k + 4.0) - point_at(progress + k)).normalized()
		if absf(d0.angle_to(dk)) > deg_to_rad(14.0):
			return
		k += 10.0
	var reach := minf(span + (spd + 26.0) * (span / maxf(my_want - _lead_speed, 2.0)), 340.0)
	if _corridor_blocked(lo, reach, lead):
		return
	_ot_state = 1
	_ot_lo = lo
	_ot_target = 2.0 * lo
	_ot_lead_id = lead.get_instance_id()
	_ot_ls = _lead_speed
	_ignore[_ot_lead_id] = manager.time + 2.5


func _ot_continue() -> void:
	var la := _lane_at(progress + 10.0)
	if la >= 0:
		_ot_target = minf(_ot_target, 2.0 * net.lane_offset(la))
	var lead := _ot_lead()
	if lead == null:
		_ot_state = 2
		_ot_target = 0.0
		return
	_ignore[_ot_lead_id] = manager.time + 2.5
	var fwd := heading()
	var rel := Vector2(lead.global_position.x, lead.global_position.z) - Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var ahead := rel.dot(fwd)
	_ot_ls = Vector2(lead.linear_velocity.x, lead.linear_velocity.z).dot(fwd)
	if -ahead > lead.length * 0.5 + vehicle.length * 0.5 + 4.0:
		_ot_state = 2
		_ot_target = 0.0
		return
	var front_past := vehicle.length * 0.5 > ahead - lead.length * 0.5 + 2.0
	if front_past:
		return
	var other := _lead_vehicle()
	var boxed := _lead_gap < 12.0 and other != null and other != lead
	if boxed or absf(vehicle.speed()) < 2.0 or _corridor_blocked(_ot_lo, 35.0, lead):
		_ot_state = 2
		_ot_target = 0.0
		_ignore.erase(_ot_lead_id)
		_ot_cool = 4.0
		_scan_t = 0.0


func _corridor_blocked(lo: float, reach: float, lead: Vehicle) -> bool:
	var fwd := heading()
	var left := Vector2(fwd.y, -fwd.x)
	var mp := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	for o in manager.near_obstacles(mp, reach + 10.0):
		if not is_instance_valid(o) or o == vehicle or o == lead or not (o is Vehicle):
			continue
		var ov := o as Vehicle
		var rel := Vector2(ov.global_position.x, ov.global_position.z) - mp
		var along := rel.dot(fwd)
		var lat := rel.dot(left) + _ot_off
		var hl := ov.length * 0.5
		var hw := ov.width * 0.5
		if along + hl < -vehicle.length * 0.5 or along - hl > reach:
			continue
		if lat + hw < 0.5 or lat - hw > 2.0 * lo + 1.5:
			continue
		return true
	return false


func bypass_offset(d: float) -> float:
	if d < _bypass_from or d > _bypass_to:
		return 0.0
	var k := smoothstep(_bypass_from, _bypass_from + _bypass_ramp, d) * (1.0 - smoothstep(_bypass_to - _bypass_ramp, _bypass_to, d))
	return _bypass_by * k


static func is_empty_car(o: Variant) -> bool:
	if not is_instance_valid(o) or not (o is Vehicle):
		return false
	var v := o as Vehicle
	return v.driver == null and not v.jack_active() and v.linear_velocity.length_squared() < 0.4


func _beside(car: Vehicle) -> Vector4:
	var at := Vector2(car.global_position.x, car.global_position.z)
	var me := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var s := progress + vehicle.cg_to_rear + (at - me).dot(heading())
	var t := Vector2.ZERO
	var off := 0.0
	for i in 3:
		s = maxf(s, 0.6)
		t = (point_at(s + 0.6) - point_at(s - 0.6)).normalized()
		off = (at - point_at(s)).dot(t)
		if i < 2:
			s += off
	if t == Vector2.ZERO or absf(off) > 0.6:
		return Vector4(INF, INF, INF, INF)
	var f3 := car.forward()
	var f := Vector2(f3.x, f3.z).normalized()
	var c := absf(f.dot(t))
	var x := absf(f.cross(t))
	var half := (car.width * c + car.length * x) * 0.5
	var along := (car.length * c + car.width * x) * 0.5
	var lat := (at - point_at(s)).dot(Vector2(-t.y, t.x))
	return Vector4(s - along, s + along, lat - half, lat + half)


func _side_room() -> Vector2:
	var lane := _lane_at(progress)
	if lane < 0:
		return Vector2.ZERO
	var e: Dictionary = net.edges[lane >> 1]
	var half := float(e["w"]) * 0.5 - vehicle.width * 0.5
	if int(e.get("ow", 0)) != 0:
		return Vector2.ONE * maxf(half - 0.1, 0.0)
	var lo := net.lane_offset(lane)
	return Vector2(maxf(lo - vehicle.width * 0.5 - 0.1, 0.0), maxf(half - lo, 0.0))


func _squeeze(box: Vector4, room: Vector2) -> float:
	var half := vehicle.width * 0.5 + PARKED_GAP
	if box.z >= half or box.w <= -half:
		return 0.0
	var left := half - box.z
	var right := half + box.w
	if left <= right:
		return -left if left <= room.x else INF
	return right if right <= room.y else INF


func _stretch_bypass(box: Vector4, front_off: float) -> bool:
	if box.x > _bypass_to or _bypass_to - progress < _bypass_ramp + 1.0:
		return false
	var by := vehicle.width * 0.5 + 0.3 - box.z
	if by > _bypass_by:
		by = minf(by, _bypass_by + 0.8)
		if by < vehicle.width * 0.5 + 0.1 - box.z:
			return false
		_bypass_by = by
	_bypass_to = maxf(_bypass_to, box.y + vehicle.length - front_off + 0.5 + _bypass_ramp)
	return true


func _oncoming(reach: float, lane: int) -> bool:
	if int((net.edges[lane >> 1] as Dictionary).get("ow", 0)) != 0:
		return false
	var fwd := heading()
	var left := Vector2(fwd.y, -fwd.x)
	var mp := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var span := 2.0 * net.lane_offset(lane) + 1.5
	for o in manager.near_obstacles(mp, reach):
		if not is_instance_valid(o) or o == vehicle or not (o is Vehicle):
			continue
		var ov := o as Vehicle
		if ov.driver == null:
			continue
		var rel := Vector2(ov.global_position.x, ov.global_position.z) - mp
		var along := rel.dot(fwd)
		var lat := rel.dot(left)
		if along < -2.0 or along > reach or lat < 0.4 or lat > span + along * 0.08:
			continue
		var f := ov.forward()
		if Vector2(f.x, f.z).dot(fwd) < 0.3:
			return true
	return false


func _pass_parked(car: Vehicle, front_off: float, force: bool) -> bool:
	var lane := _lane_at(progress)
	if lane < 0 or progress < _bypass_to or _ot_state != 0:
		return false
	var box := _beside(car)
	if not box.is_finite():
		if force:
			_start_bypass(front_off)
		return force
	var mine := vehicle.width * 0.5
	var e: Dictionary = net.edges[lane >> 1]
	var edge := float(e["w"]) * 0.5 - mine + 0.3
	if int(e.get("ow", 0)) == 0:
		edge += net.lane_offset(lane)
	var by := minf(mine + 0.32 - box.z, edge)
	if by <= 0.0 or by < mine + 0.1 - box.z:
		return false
	var ramp := clampf(by * 4.0, 5.0, 11.0) * clampf((vehicle.cg_to_front + vehicle.cg_to_rear) / 2.6, 1.0, 1.7)
	var from := box.x - front_off + 1.0 - ramp
	var to := box.y + vehicle.length - front_off + 0.5 + ramp
	if not force:
		for ev in events:
			var d := float(ev["d"])
			if d > progress and d < to:
				return false
		if _oncoming(to - progress + 30.0, lane):
			return false
	_bypass_by = by
	_bypass_ramp = ramp
	_bypass_from = from
	_bypass_to = to
	var short := progress - from
	if short > 1.2 and absf(vehicle.speed()) < 0.6:
		_recover_t = clampf(short / 1.7, 0.6, 2.4)
		_recover_steer = 0.0
	return true


func _is_parked_obstacle(o: Node3D) -> bool:
	if o is Vehicle:
		var drv: Node = (o as Vehicle).driver
		return drv == null or drv is Player
	return true


func _is_jack_held(o: Node3D) -> bool:
	var cur := o
	for i in 4:
		if not (cur is Vehicle):
			return false
		var v := cur as Vehicle
		if v.jack_active() or v.wrecked:
			return true
		var d := v.driver as TrafficDriver
		if d == null or d.stopped_t < 4.0 or not is_instance_valid(d.blocked_by):
			return false
		cur = d.blocked_by
	return false


func _start_bypass(front_off: float) -> void:
	var len_o := 4.5
	if _lead_obj is Vehicle:
		len_o = (_lead_obj as Vehicle).length
	_ignore[_lead_obj.get_instance_id()] = manager.time + 14.0
	_bypass_by = 3.0
	_bypass_ramp = 8.0
	_bypass_from = progress + 1.0
	_bypass_to = progress + front_off + _lead_gap + len_o + 16.0
	_recover_t = 0.9
	_recover_steer = 0.0
	_lead_block_t = 0.0


func _event_limit(spd: float, front_off: float, delta: float) -> float:
	var limit := INF
	var i := 0
	while i < events.size():
		var e: Dictionary = events[i]
		var dist: float = float(e["d"]) - progress - front_off - 0.4
		if dist < -25.0:
			if e["reserved"]:
				manager.release(int(e["node"]), self)
			events.remove_at(i)
			continue
		if _cls >= 2 and dist < 8.0 and int(e["sig"]) >= 0 and not e.has("posts"):
			e["posts"] = true
			_posts.append_array(manager.free_posts(int(e["sig"]), vehicle))
		if e["committed"] or dist < -1.0:
			e["committed"] = true
			i += 1
			continue
		if dist > maxf(60.0, spd * spd / 6.0 + 12.0):
			break
		var stop := false
		var sig: int = e["sig"]
		var box_full := _lead_gap < dist + 9.0 and _lead_speed < 1.5
		var held := false
		if dist < maxf(25.0, spd * spd / 8.0 + 10.0) and dist > spd * spd / 8.0 + 0.5 and not pass_active():
			held = _junction_hold(e, delta)
		if (box_full and dist < 16.0) or held:
			stop = true
			if e["reserved"]:
				manager.release(int(e["node"]), self)
				e["reserved"] = false
		elif sig >= 0:
			var st := net.signal_state(sig, int(e["lane"]), manager.time)
			if st == 2:
				stop = true
				hold_red = true
			elif st == 1 and dist > spd * spd / 8.0 + 1.0:
				stop = true
				hold_red = true
			elif float(e.get("turn", 0.0)) < -0.5 and dist < 10.0:
				manager.refuser = null
				if not manager.clear_to_cross(int(e["node"]), self, net.lane_end_dir(int(e["lane"]))):
					stop = true
					_hold_blk = manager.refuser
		elif dist < maxf(14.0, spd * spd / 7.0 + 4.0) and not pass_active():
			var h := net.lane_end_dir(int(e["lane"]))
			if not e["reserved"]:
				manager.refuser = null
				e["reserved"] = manager.reserve(int(e["node"]), self, h, bool(e["minor"]), float(e["wait"]))
			if not e["reserved"]:
				_hold_blk = manager.refuser
				e["wait"] = float(e["wait"]) + delta
				if float(e["wait"]) > 10.0:
					e["reserved"] = true
				else:
					stop = true
			if e["minor"] and dist > 1.5:
				limit = minf(limit, sqrt(16.0 + 2.0 * 3.0 * dist))
		if stop:
			limit = minf(limit, sqrt(2.0 * 3.5 * maxf(dist, 0.0)) if dist > 0.3 else 0.0)
			break
		if dist < 0.5 and spd > 0.5:
			e["committed"] = true
			if sig >= 0 and net.signal_state(sig, int(e["lane"]), manager.time) == 2:
				manager.red_runs += 1
		i += 1
	return limit


func _junction_hold(e: Dictionary, delta: float) -> bool:
	e["chk"] = float(e.get("chk", 0.0)) - delta
	if float(e["chk"]) > 0.0:
		return e.get("blk") != null and is_instance_valid(e["blk"]) and _hold_note(e)
	e["chk"] = 0.2 + rng.randf() * 0.05
	if not e.has("room_pts"):
		_event_samples(e)
	e["blk"] = null
	var half_w := vehicle.width * 0.5
	var blk: Vehicle = null
	if float(e.get("room_wait", 0.0)) < 12.0:
		blk = manager.room_blocked(e["room_pts"], half_w, vehicle)
		if blk != null:
			e["room_wait"] = float(e.get("room_wait", 0.0)) + 0.2
	if blk == null and float(e.get("box_wait", 0.0)) < 10.0:
		blk = manager.box_conflict(int(e["node"]), e["box_pts"], half_w, vehicle)
		if blk != null:
			e["box_wait"] = float(e.get("box_wait", 0.0)) + 0.2
	e["blk"] = blk
	return blk != null and _hold_note(e)


func _hold_note(e: Dictionary) -> bool:
	_hold_blk = e["blk"] if is_instance_valid(e["blk"]) else null
	return true


func _event_samples(e: Dictionary) -> void:
	var info := manager.box_info(int(e["node"]))
	var c: Vector2 = info[0]
	var r: float = float(info[1]) + 1.5
	var d0: float = e["d"]
	var lim := minf(d0 + 70.0, total_len())
	var d := d0
	var inside := false
	while d < lim:
		var dd := point_at(d).distance_to(c)
		if dd < r:
			inside = true
		elif inside:
			break
		d += 2.0
	if not inside:
		d = minf(d0 + 10.0, total_len())
	var box := PackedVector2Array()
	var k := d0
	while k < d:
		box.append(point_at(k))
		k += 2.0
	e["box_pts"] = box
	var room := PackedVector2Array()
	k = d
	while k <= d + vehicle.length + 2.5:
		room.append(point_at(k))
		k += 2.5
	e["room_pts"] = room


func debug_text() -> String:
	return "%s spd=%.1f ev=%s" % [reason, vehicle.speed(), _event_dbg()]


func _event_dbg() -> String:
	for e in events:
		if not e["committed"]:
			var st := -1
			if int(e["sig"]) >= 0:
				st = net.signal_state(int(e["sig"]), int(e["lane"]), manager.time)
			return "d=%.1f sig=%d st=%d res=%s minor=%s wait=%.1f" % [float(e["d"]) - progress, int(e["sig"]), st, str(e["reserved"]), str(e["minor"]), float(e["wait"])]
	return "-"


func _hold_for_jack() -> void:
	vehicle.set_controls(0.0, 1.0, 0.0, false)
	_lead_block_t = 0.0
	_waiting_for = 0
	_stuck_t = 0.0
	_no_progress_t = 0.0
	if not _jack_honked:
		_jack_honked = true
		response.honk(self)


func _wait_for_person(spd: float, front_off: float, delta: float) -> bool:
	if not is_instance_valid(_lead_obj) or not (_lead_obj is Pedestrian or _lead_obj is Player):
		if _waiting_for != 0:
			_lead_block_t = 0.0
			_waiting_for = 0
		return false
	var id := _lead_obj.get_instance_id()
	if id != _waiting_for or absf(spd) >= 0.4 or _lead_gap >= 4.0:
		_waiting_for = id
		_lead_block_t = 0.0
		_next_honk = 2.0
	if absf(spd) < 0.4 and _lead_gap < 4.0:
		_lead_block_t += delta
		if _lead_block_t >= _next_honk:
			response.honk(self)
			_next_honk += rng.randf_range(3.0, 5.0) / honk_rate
		if _lead_block_t >= 8.0 and progress >= _creep_until:
			_start_bypass(front_off)
			_creep_until = _bypass_to
			_bypass_from = progress - 2.0
			_ignore.erase(id)
	return true


func _vmax() -> float:
	return vehicle.ai_vmax * aggression * _dash


func _read_style() -> void:
	if not vehicle.two_wheel:
		_style_ready = true
		return
	var r := vehicle.rider
	if r == null or not is_instance_valid(r) or r.body == null or r.body.look == null:
		return
	_style_ready = true
	var lk: CharLook = r.body.look
	_dash = clampf(1.55 - lk.age * 1.1 + (lk.energy - 1.0) * 0.25, 0.7, 1.7)


func _bike_clear(bike: Vehicle, fwd: Vector2, ahead: float) -> bool:
	if not _polite or _ot_state != 0 or _recover_t > 0.0 or ahead < -2.0:
		return false
	var bf := bike.forward()
	var bfw := Vector2(bf.x, bf.z).normalized()
	if bfw.dot(fwd) < 0.7:
		return false
	var lane := _lane_at(progress)
	if lane < 0:
		return false
	var e: Dictionary = net.edges[lane >> 1]
	var lo := net.lane_offset(lane)
	var along := progress + vehicle.cg_to_rear + maxf(ahead, 0.0)
	var t := (point_at(along + 0.5) - point_at(along - 0.5)).normalized()
	var right := Vector2(-t.y, t.x)
	var bp := Vector2(bike.global_position.x, bike.global_position.z)
	var lat := (bp - point_at(along)).dot(right)
	if lat < -0.3:
		return false
	var clear := vehicle.width * 0.5 + bike.width * 0.5 + 0.55
	var need := minf(lat - clear, 0.0)
	var room := 0.8
	if int(e.get("ow", 0)) == 0:
		room = lo - vehicle.width * 0.5 - 0.1
		if absf(need) > room and not _corridor_blocked(lo, 40.0, bike):
			room += 0.45
	if -need > room:
		return false
	_nudge_target = need
	_nudge_t = 0.7
	var bike_speed := Vector2(bike.linear_velocity.x, bike.linear_velocity.z).dot(fwd)
	if ahead < 18.0:
		_pass_cap = maxf(bike_speed + 6.0, 3.0)
		_pass_cap_t = 0.7
	return ahead > 16.0 or absf(_nudge - need) < 0.3


func _scan_lead(front_off: float) -> void:
	_lead_gap = INF
	_lead_speed = 0.0
	_lead_obj = null
	var my_pos := vehicle.global_position
	var fwd := heading()
	var my_hw := vehicle.width * 0.5 + 0.32
	var look := clampf(vehicle.speed() * vehicle.speed() / 7.0 + 18.0, 46.0, 100.0)
	var passing := progress < _bypass_to
	var room := _side_room()
	var ease_l := 0.0
	var ease_r := 0.0
	for o in manager.near_obstacles(Vector2(my_pos.x, my_pos.z), look + 8.0):
		if o == vehicle or not is_instance_valid(o):
			continue
		if float(_ignore.get(o.get_instance_id(), -1.0)) > manager.time:
			continue
		var op: Vector3 = o.global_position
		var rel := Vector2(op.x - my_pos.x, op.z - my_pos.z)
		var ahead := rel.dot(fwd)
		if ahead < -2.0 or ahead > look or absf(rel.cross(fwd)) > 6.0 + minf(ahead, 46.0) * 0.45:
			continue
		if o is Vehicle and (o as Vehicle).two_wheel and ahead < 32.0 and _bike_clear(o as Vehicle, fwd, ahead):
			continue
		var half_w := 0.45
		var half_l := 0.4
		var ov := Vector2.ZERO
		var empty := is_empty_car(o)
		if empty:
			var box := _beside(o as Vehicle)
			if box.is_finite():
				var need := _squeeze(box, room)
				if need == 0.0 and not passing:
					continue
				if passing and need != 0.0 and _stretch_bypass(box, front_off):
					continue
				if not passing and is_finite(need):
					if box.x - progress - front_off > maxf(vehicle.speed() * 2.2, 10.0):
						continue
					ease_l = minf(ease_l, need)
					ease_r = maxf(ease_r, need)
					if absf(_nudge - need) < 0.2:
						continue
		if o is Vehicle:
			half_w = o.width * 0.5
			half_l = o.length * 0.5
			ov = Vector2(o.linear_velocity.x, o.linear_velocity.z)
			if pull_aside and ahead > 0.0 and ahead < 45.0 and ov.dot(fwd) < -2.0 and absf(rel.cross(fwd)) < 6.0:
				_meet_t = 1.0
		var o2 := Vector2(op.x, op.z)
		var o3 := o2 + ov * 0.8
		var ax := Vector2.ZERO
		if o is Vehicle:
			var of3 := (o as Vehicle).forward()
			ax = Vector2(of3.x, of3.z).normalized() * maxf(half_l - half_w, 0.0)
		var lim := half_w + (vehicle.width * 0.5 + 0.08 if empty else my_hw)
		var k := maxf(front_off, ahead - 8.0 - half_l)
		var k_end := minf(front_off + look - 4.0, ahead + 14.0)
		var moving := ov.length() > 1.0
		var slack := front_off + maxf(half_l, 0.7)
		while k < k_end and k - slack < _lead_gap:
			var p := _line_at(progress + k) if empty or progress < _creep_until else point_at(progress + k)
			var room_at := Geometry2D.get_closest_point_to_segment(p, o2 - ax, o2 + ax).distance_to(p) - lim
			var body := room_at < 0.0
			if moving:
				room_at = minf(room_at, p.distance_to(o3) - lim + 0.25)
			if room_at < 0.0:
				var gap := k - front_off - (half_l if not body else -0.3)
				if body and k > front_off:
					var p1 := point_at(progress + k - 1.0)
					if Geometry2D.get_closest_point_to_segment(p1, o2 - ax, o2 + ax).distance_to(p1) < lim:
						gap -= 1.0
				if gap < _lead_gap:
					_lead_gap = maxf(gap, 0.0)
					_lead_speed = ov.dot(fwd)
					_lead_obj = o
				break
			k += 2.0 * (floorf(room_at / 3.0) + 1.0)
	if ease_l != 0.0 or ease_r != 0.0:
		_nudge_target = ease_l + ease_r
		_nudge_t = 0.7
	if _lead_gap > 3.5 and _lead_gap < 26.0 and _recover_t <= 0.0 and is_empty_car(_lead_obj) and _pass_parked(_lead_obj as Vehicle, front_off, false):
		_lead_gap = INF
		_lead_speed = 0.0
		_lead_obj = null


func approach_to(node: int) -> Array:
	for e in events:
		if int(e["node"]) == node and not e["committed"]:
			return [float(e["d"]) - progress, bool(e["minor"]), bool(e["reserved"])]
	return []


func on_minor_approach() -> bool:
	for e in events:
		if not e["committed"]:
			return bool(e["minor"]) and float(e["d"]) - progress < 30.0
	return false


func _predict_conflicts(spd: float) -> void:
	var me := vehicle
	var mp := Vector2(me.global_position.x, me.global_position.z)
	var mv := maxf(spd, 0.0)
	var mvel := Vector2(me.linear_velocity.x, me.linear_velocity.z)
	var f3 := me.forward()
	var mf := Vector2(f3.x, f3.z).normalized()
	var mine := []
	var ml := me.length * 0.5 - me.width * 0.5
	for o in manager.near_obstacles(mp, 36.0):
		if not is_instance_valid(o) or not (o is Vehicle) or o == me:
			continue
		var ov := o as Vehicle
		if float(_ignore.get(ov.get_instance_id(), -1.0)) > manager.time or is_empty_car(ov):
			continue
		var op := Vector2(ov.global_position.x, ov.global_position.z)
		var rel := op - mp
		if rel.length_squared() > 1225.0:
			continue
		var ovel := Vector2(ov.linear_velocity.x, ov.linear_velocity.z)
		var lim := (me.width + ov.width) * 0.5 + 0.35
		if rel.dot(ovel - mvel) >= 0.0 and rel.length() > lim + 3.0:
			continue
		var of3 := ov.forward()
		var ofw := Vector2(of3.x, of3.z).normalized()
		if ofw.dot(mf) > 0.8 and absf(rel.cross(mf)) < 2.5:
			continue
		var odrv: Object = manager.driver_of(ov)
		var on_path: bool = odrv != null and odrv.enabled and odrv.path.size() >= 2
		if on_path and odrv is PoliceDriver and (odrv as PoliceDriver).active():
			on_path = false
		if mine.is_empty():
			for k in 6:
				var tk := 0.3 * float(k + 1)
				mine.append([tk, Vector2.ZERO, Vector2.ZERO])
				var md := progress + mv * tk
				var mdd := (point_at(md + 0.8) - point_at(md - 0.8)).normalized()
				mine[k][1] = _line_at(md) + mdd * me.cg_to_rear
				mine[k][2] = mdd
		var ol := ov.length * 0.5 - ov.width * 0.5
		var ospd := maxf(ov.speed(), 0.0)
		for smp in mine:
			var t: float = smp[0]
			var mc: Vector2 = smp[1]
			var mdir: Vector2 = smp[2]
			var oc: Vector2
			var odir: Vector2
			if on_path:
				var od: float = odrv.progress + ospd * t
				odir = (odrv.point_at(od + 0.8) - odrv.point_at(od - 0.8)).normalized()
				oc = odrv.point_at(od) + odir * ov.cg_to_rear
			else:
				oc = op + ovel * t
				odir = ofw
			var cp := Geometry2D.get_closest_points_between_segments(mc - mdir * ml, mc + mdir * ml, oc - odir * ol, oc + odir * ol)
			var d := cp[0].distance_to(cp[1])
			if d < lim:
				_on_conflict(ov, odrv if on_path else null, mc, mdir, cp[0], cp[1], lim - d, mv)
				return


func _on_conflict(ov: Vehicle, odrv: Object, mc: Vector2, mdir: Vector2, mine: Vector2, theirs: Vector2, need: float, mv: float) -> void:
	var me := vehicle
	var mp := Vector2(me.global_position.x, me.global_position.z)
	var op := Vector2(ov.global_position.x, ov.global_position.z)
	var of3 := ov.forward()
	var head_on := mdir.dot(Vector2(of3.x, of3.z).normalized()) < -0.3
	var i_yield := true
	if odrv != null:
		var my_minor := on_minor_approach()
		var their_minor: bool = odrv.on_minor_approach()
		if my_minor != their_minor:
			i_yield = my_minor
		else:
			var my_eta := mp.distance_to(mine) / maxf(mv, 1.0)
			var their_eta := op.distance_to(theirs) / maxf(ov.speed(), 1.0)
			if absf(my_eta - their_eta) > 0.3:
				i_yield = my_eta > their_eta
			else:
				i_yield = me.get_instance_id() > ov.get_instance_id()
	if i_yield and odrv != null and absf(ov.speed()) < 1.0 and manager.in_box(me) and not manager.in_box(ov):
		i_yield = false
	if i_yield:
		_yield_to = ov
		var gap := maxf(mp.distance_to(mine) - me.length * 0.5 - 2.5, 0.0)
		_yield_v = sqrt(2.0 * 4.5 * gap)
		_yield_t = 0.45
	if not head_on and odrv != null and not i_yield:
		return
	var right := Vector2(-mdir.y, mdir.x)
	var side := right.dot(theirs - mine)
	var away := -signf(side)
	if away == 0.0 or (head_on and side < 0.5):
		away = 1.0
	var amount := clampf(need + 0.5, 0.8, 2.8)
	var lane := _lane_at(progress)
	if lane >= 0:
		var hw := float(net.edges[lane >> 1]["w"]) * 0.5
		var lo := net.lane_offset(lane)
		amount = minf(amount, maxf(hw - lo - me.width * 0.5 + 0.3, 0.2) if away > 0.0 else maxf(lo, 0.4))
	for k in [1.0, 0.6]:
		var off: float = away * amount * k
		if _evade_free(mc + right * off, mdir, ov):
			if absf(off) > absf(_evade_target) or signf(off) != signf(_evade_target):
				_evade_target = off
			_evade_t = 1.3
			return


func _evade_free(c: Vector2, dir: Vector2, other: Vehicle) -> bool:
	var me := vehicle
	if _probe == null:
		_probe_shape = BoxShape3D.new()
		_probe = PhysicsShapeQueryParameters3D.new()
		_probe.shape = _probe_shape
		_probe.collision_mask = 1 | 2
	_probe_shape.size = Vector3(me.width + 0.3, 1.0, me.length + 0.6)
	_probe.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(c, 0.8))
	_probe.exclude = [me.get_rid(), other.get_rid()]
	if not me.get_world_3d().direct_space_state.intersect_shape(_probe, 1).is_empty():
		return false
	for o in manager.obstacles:
		if not is_instance_valid(o) or o is Vehicle:
			continue
		var p3: Vector3 = (o as Node3D).global_position
		if Vector2(p3.x, p3.z).distance_to(c) < me.length * 0.5 + 1.2:
			return false
	return true
