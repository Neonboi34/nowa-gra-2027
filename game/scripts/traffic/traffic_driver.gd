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
var last_lane := -1
var dead_end := false
var wants_despawn := false
var rng := RandomNumberGenerator.new()
var aggression := 1.0
var reason := ""
var blocked_by: Node3D = null
var stopped_t := 0.0
var hold_red := false
var _seg := 0
var _curve_t := 0.0
var _curve_want := INF
var _curve_at := 0.0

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
var _ignore: Dictionary = {}
var _bypass_from := -1.0
var _bypass_to := -1.0
var _evade_off := 0.0
var _evade_target := 0.0
var _evade_t := 0.0
var _yield_v := INF
var _yield_t := 0.0
var _yield_to: Node3D = null
var _still_anchor := Vector2(INF, INF)
var _hold_blk: Node3D = null
var _pass_until := 0.0
static var _probe_shape: BoxShape3D
static var _probe: PhysicsShapeQueryParameters3D


func setup(v: Vehicle, n: RoadNetwork, m: TrafficManager, lane: int, start_d: float, seed_v: int) -> void:
	vehicle = v
	net = n
	manager = m
	rng.seed = seed_v
	aggression = rng.randf_range(0.85, 1.15)
	v.auto_reverse = false
	var pts := net.lane_points(lane)
	var sub := RoadNetwork.sub_line(pts, start_d, RoadNetwork.line_length(pts))
	_append(sub)
	limits.append([0.0, net.speed_of(lane >> 1)])
	last_lane = lane
	_add_event_for(lane)
	_extend()


func release() -> void:
	enabled = false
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
	while not dead_end and total_len() - progress < 90.0 and guard < 8:
		guard += 1
		var nxt := _choose_next(last_lane)
		if nxt < 0:
			dead_end = true
			break
		if not events.is_empty() and int(events[events.size() - 1]["lane"]) == last_lane:
			events[events.size() - 1]["turn"] = net.lane_end_dir(last_lane).angle_to(net.lane_start_dir(nxt))
		var a := path[path.size() - 1]
		var da := net.lane_end_dir(last_lane)
		var npts := net.lane_points(nxt)
		var conn := net.connector(a, da, npts[0], net.lane_start_dir(nxt))
		var junction_speed := 7.0 + 4.0 * maxf(da.dot(net.lane_start_dir(nxt)), 0.0)
		limits.append([total_len(), junction_speed])
		_append(conn)
		limits.append([total_len(), net.speed_of(nxt >> 1)])
		_append(npts)
		last_lane = nxt
		_add_event_for(nxt)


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
	progress = 0.0
	_last_progress = 0.0
	_seg = 0
	dead_end = false
	wants_despawn = false
	_bypass_from = -1.0
	_bypass_to = -1.0
	_append(RoadNetwork.sub_line(pts, d, RoadNetwork.line_length(pts)))
	if path.size() < 2:
		_append(pts)
	limits.append([0.0, net.speed_of(lane >> 1)])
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
	for e in events:
		e["d"] -= off
	for l in limits:
		l[0] -= off
	while limits.size() > 1 and float(limits[1][0]) < progress - 10.0:
		limits.remove_at(0)


func point_at(dist: float) -> Vector2:
	if path.size() < 2:
		return path[0] if path.size() == 1 else Vector2.ZERO
	dist = clampf(dist, 0.0, total_len())
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= dist:
			lo = mid
		else:
			hi = mid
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
		if cum[i] > around + 30.0:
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


const THINK_EVERY := 3

var _think_acc := 0.0
var _think_i := -1


func _physics_process(delta: float) -> void:
	if _think_i < 0:
		_think_i = int(get_instance_id() % THINK_EVERY)
	_think_acc += delta
	_think_i += 1
	var every := THINK_EVERY if vehicle == null or vehicle.lod() == 1 else THINK_EVERY * 2
	if _think_i % every != 0 and _recover_t <= 0.0:
		return
	var t0 := Prof.t()
	_traffic_ai_step(_think_acc)
	_think_acc = 0.0
	Prof.add(&"traffic_ai", t0)


func _traffic_ai_step(delta: float) -> void:
	if vehicle == null or not enabled or vehicle.driver != self or path.size() < 2:
		return
	var fwd := heading()
	var wb := vehicle.cg_to_front + vehicle.cg_to_rear
	var rear := Vector2(vehicle.global_position.x, vehicle.global_position.z) - fwd * vehicle.cg_to_rear
	progress = _project(rear, progress)
	_extend()
	_rebase()
	var spd := vehicle.speed()
	var front_off := vehicle.cg_to_rear + vehicle.length * 0.5

	var look := 3.5 + wb * 0.5 + absf(spd) * 0.5
	var aim := point_at(progress + look)
	var boff := bypass_offset(progress + look)
	if boff > 0.0:
		var dd := (point_at(progress + look + 1.0) - aim).normalized()
		aim += Vector2(dd.y, -dd.x) * boff
	_evade_t -= delta
	if _evade_t <= 0.0:
		_evade_target = 0.0
	_evade_off = move_toward(_evade_off, _evade_target, 2.8 * delta)
	if _evade_off != 0.0:
		var de := (point_at(progress + look + 1.0) - aim).normalized()
		aim += Vector2(-de.y, de.x) * _evade_off
	var to_t := aim - rear
	var alpha := fwd.angle_to(to_t)
	var steer_cmd := clampf(atan(2.0 * wb * sin(alpha) / maxf(to_t.length(), 1.0)) / vehicle.steer_max, -1.0, 1.0)

	if _recover_t > 0.0:
		_recover_t -= delta
		vehicle.auto_reverse = true
		vehicle.set_controls(0.0, 0.6, _recover_steer, false)
		if _recover_t <= 0.0:
			vehicle.auto_reverse = false
		return

	_curve_t -= delta
	if _curve_t <= 0.0:
		_curve_t = 0.1
		_curve_at = progress
		_curve_want = _limit_at(progress + front_off) * aggression
		for k in [6.0, 14.0, 22.0, 30.0, 40.0]:
			var a := point_at(progress + k - 5.0)
			var b := point_at(progress + k)
			var c := point_at(progress + k + 5.0)
			var ang := absf((b - a).angle_to(c - b))
			if ang > 0.02:
				var r := 5.0 / ang
				var vc := sqrt(3.2 * r)
				_curve_want = minf(_curve_want, sqrt(vc * vc + 2.0 * 3.0 * maxf(k - front_off, 0.0)))
			var lim := _limit_at(progress + k)
			_curve_want = minf(_curve_want, sqrt(lim * lim + 2.0 * 3.0 * maxf(k - front_off, 0.0)))
	var want := _curve_want

	hold_red = false
	_hold_blk = null
	var ev := _event_limit(spd, front_off, delta)
	reason = "free"
	if ev < want:
		reason = "event"
	want = minf(want, ev)

	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = (0.1 if vehicle.lod() == 1 else 0.22) + rng.randf() * 0.04
		_scan_lead(front_off)
		_predict_conflicts(spd)
	if _lead_gap < INF and _lead_obj != null and absf(spd) < 0.4 and _lead_gap < 4.0:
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
			elif not crossing and _lead_block_t > 6.0 and _is_parked_obstacle(_lead_obj):
				_start_bypass(front_off)
	else:
		_lead_block_t = 0.0
	if _lead_gap < INF:
		var free := _lead_gap - 2.2
		var v_allow := sqrt(maxf(0.0, 2.0 * 4.0 * free) + maxf(_lead_speed, 0.0) * maxf(_lead_speed, 0.0)) if free > 0.0 else 0.0
		if v_allow < want:
			reason = "lead %.1f" % _lead_gap
		want = minf(want, v_allow)

	if pass_active():
		want = minf(want, 3.0)
	_yield_t -= delta
	if _yield_t > 0.0 and _yield_v < want:
		want = _yield_v
		reason = "yield"
	if bypass_offset(progress + front_off) > 0.0:
		want = minf(want, 6.0)
	if dead_end and total_len() - progress - front_off < 6.0:
		want = 0.0
		wants_despawn = true
		reason = "dead_end"

	var t := 0.0
	var b := 0.0
	if spd < want - 0.3:
		t = clampf((want - spd) * 0.35, 0.12, 1.0)
	elif spd > want + 0.4:
		b = clampf((spd - want) * 0.35, 0.1, 1.0)
	if want < 0.3 and absf(spd) < 0.6:
		t = 0.0
		b = 0.4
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


func bypass_offset(d: float) -> float:
	if d < _bypass_from or d > _bypass_to:
		return 0.0
	var k := smoothstep(_bypass_from, _bypass_from + 8.0, d) * (1.0 - smoothstep(_bypass_to - 8.0, _bypass_to, d))
	return 3.0 * k


func _is_parked_obstacle(o: Node3D) -> bool:
	if o is Vehicle:
		var drv: Node = (o as Vehicle).driver
		return drv == null or drv is Player
	return true


func _start_bypass(front_off: float) -> void:
	var len_o := 4.5
	if _lead_obj is Vehicle:
		len_o = (_lead_obj as Vehicle).length
	_ignore[_lead_obj.get_instance_id()] = manager.time + 14.0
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
		if e["committed"] or dist < -1.0:
			e["committed"] = true
			i += 1
			continue
		if dist > 60.0:
			break
		var stop := false
		var sig: int = e["sig"]
		var box_full := _lead_gap < dist + 9.0 and _lead_speed < 1.5
		var held := false
		if dist < 25.0 and dist > spd * spd / 8.0 + 0.5 and not pass_active():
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
		elif dist < 14.0 and not pass_active():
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


func _scan_lead(front_off: float) -> void:
	_lead_gap = INF
	_lead_speed = 0.0
	_lead_obj = null
	var my_pos := vehicle.global_position
	var fwd := heading()
	for o in manager.near_obstacles(Vector2(my_pos.x, my_pos.z), 54.0):
		if o == vehicle or not is_instance_valid(o):
			continue
		if float(_ignore.get(o.get_instance_id(), -1.0)) > manager.time:
			continue
		var op: Vector3 = o.global_position
		var rel := Vector2(op.x - my_pos.x, op.z - my_pos.z)
		var ahead := rel.dot(fwd)
		if ahead < -2.0 or ahead > 46.0 or absf(rel.cross(fwd)) > 6.0 + ahead * 0.45:
			continue
		var half_w := 0.45
		var half_l := 0.4
		var ov := Vector2.ZERO
		if o is Vehicle:
			half_w = o.width * 0.5
			half_l = o.length * 0.5
			ov = Vector2(o.linear_velocity.x, o.linear_velocity.z)
		var o2 := Vector2(op.x, op.z)
		var o3 := o2 + ov * 0.8
		var k := maxf(front_off, ahead - 8.0)
		var k_end := minf(front_off + 42.0, ahead + 14.0)
		while k < k_end:
			var p := point_at(progress + k)
			if p.distance_to(o2) < half_w + 1.25 or (ov.length() > 1.0 and p.distance_to(o3) < half_w + 1.0):
				var gap := k - front_off - half_l
				if gap < _lead_gap:
					_lead_gap = maxf(gap, 0.0)
					_lead_speed = ov.dot(fwd)
					_lead_obj = o
				break
			k += 2.0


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
		if float(_ignore.get(ov.get_instance_id(), -1.0)) > manager.time:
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
				var md := progress + me.cg_to_rear + mv * tk
				var mcc := point_at(md)
				mine.append([tk, mcc, (point_at(md + 1.0) - mcc).normalized()])
		var ol := ov.length * 0.5 - ov.width * 0.5
		var ospd := maxf(ov.speed(), 0.0)
		for smp in mine:
			var t: float = smp[0]
			var mc: Vector2 = smp[1]
			var mdir: Vector2 = smp[2]
			var oc: Vector2
			var odir: Vector2
			if on_path:
				var od: float = odrv.progress + ov.cg_to_rear + ospd * t
				oc = odrv.point_at(od)
				odir = (odrv.point_at(od + 1.0) - oc).normalized()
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
