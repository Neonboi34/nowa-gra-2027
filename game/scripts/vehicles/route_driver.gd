class_name RouteDriver
extends Node

@export var cruise_speed := 12.0
@export var stop_wait := 5.0
@export var lane_offset := 2.2

var vehicle: Vehicle
var route_name := ""
var path := PackedVector2Array()
var cum := PackedFloat32Array()
var total_len := 0.0
var stops: Array = []
var progress := 0.0
var next_stop := 0
var waiting := 0.0
var current_stop_name := ""
var enabled := true
var traffic: TrafficManager
var signal_stops: Array = []
var junctions: Array = []
var blocked_by: Node3D = null
var stopped_t := 0.0
var _still_anchor := Vector2(INF, INF)
var hold_red := false
var _hold_blk: Node3D = null
var _pass_until := 0.0
var _ignore: Dictionary = {}
var _stuck_t := 0.0
var _recover_t := 0.0
var _recover_steer := 0.0
var _block_t := 0.0
var _bypass_from := -1.0
var _bypass_to := -1.0
var _bypass_rid := RID()


func setup(v: Vehicle, route: Dictionary) -> void:
	vehicle = v
	v.auto_reverse = false
	route_name = route.get("name", "")
	var raw := PackedVector2Array()
	for p in route["pts"]:
		raw.append(Vector2(p[0], p[1]))
	var offs := PackedFloat32Array()
	var ws: Array = route.get("w", [])
	for i in raw.size():
		var w: float = float(ws[i]) if i < ws.size() else 8.0
		offs.append(clampf(w * 0.5 - v.width * 0.5 - 0.3, -lane_offset, lane_offset))
	path = _offset_path(raw, offs)
	cum.resize(path.size())
	cum[0] = 0.0
	for i in range(1, path.size()):
		cum[i] = cum[i - 1] + path[i].distance_to(path[i - 1])
	total_len = cum[cum.size() - 1]
	var base_len := 0.0
	for i in range(1, raw.size()):
		base_len += raw[i].distance_to(raw[i - 1])
	var ratio := total_len / maxf(base_len, 1.0)
	for s in route.get("stops", []):
		stops.append({"d": float(s["d"]) * ratio, "name": s["name"]})
	stops.sort_custom(func(a, b): return a["d"] < b["d"])


func next_stop_name() -> String:
	if stops.is_empty():
		return ""
	return stops[next_stop % stops.size()]["name"]


func at_stop() -> bool:
	return waiting > 0.0 and absf(vehicle.speed()) < 0.5


func release() -> void:
	enabled = false


func pass_active() -> bool:
	return traffic != null and _pass_until > traffic.time


func grant_pass(ids: Array, secs: float) -> void:
	_pass_until = traffic.time + secs
	for id in ids:
		_ignore[id] = _pass_until


func request_reverse(secs: float) -> void:
	_recover_t = secs
	_recover_steer = 0.0


func heading() -> Vector2:
	var f := vehicle.forward()
	return Vector2(f.x, f.z).normalized()


func on_minor_approach() -> bool:
	return false


func approach_to(node: int) -> Array:
	var front := progress + vehicle.cg_to_rear + vehicle.length * 0.5
	for j in junctions:
		if int(j["node"]) == node:
			var dist := fposmod(float(j["d"]) - front + total_len * 0.5, total_len) - total_len * 0.5
			if dist > -1.0 and dist < 40.0:
				return [dist, false, bool(j["reserved"])]
	return []


func _build_junctions() -> void:
	junctions.clear()
	var net := traffic.net
	var cur := -1
	var d := 0.0
	var entry: Dictionary = {}
	while d < total_len:
		var r := traffic.box_of(point_at(d))
		if r != cur:
			if cur >= 0 and not entry.is_empty():
				entry["xd"] = d
				junctions.append(entry)
				entry = {}
			if r >= 0:
				var signalled := false
				for m in net.cluster_members.get(r, []):
					if net.signal_of[m] >= 0:
						signalled = true
				entry = {"d": d, "xd": d, "node": r, "signalled": signalled, "reserved": false, "wait": 0.0, "h": (point_at(d + 2.0) - point_at(d)).normalized()}
			cur = r
		d += 1.5


func _match_lanes() -> Array:
	var net := traffic.net
	var hits := []
	var d := 0.0
	while d < total_len:
		var p := point_at(d)
		var h := (point_at(d + 1.5) - point_at(d - 1.5)).normalized()
		var rd := traffic.streamer.nearest_road(Vector3(p.x, 0.0, p.y), 5.0)
		if not rd.is_empty() and net.is_drivable(int(rd["index"])):
			var dot := (rd["dir"] as Vector2).dot(h)
			var lane := int(rd["index"]) * 2 + (0 if dot > 0.0 else 1)
			if absf(dot) > 0.8 and net.lane_allowed(lane):
				if hits.is_empty() or hits[hits.size() - 1][0] != lane:
					hits.append([lane, 0])
				hits[hits.size() - 1][1] += 1
		d += 2.0
	var out := []
	for h in hits:
		if float(h[1]) * 2.0 >= minf(net.edge_len[int(h[0]) >> 1] * 0.5, 12.0) and (out.is_empty() or out[out.size() - 1] != h[0]):
			out.append(h[0])
	return out


func _bridge(from: int, targets: Array) -> Array:
	var net := traffic.net
	var cost := {}
	var came := {}
	var heap: Array = []
	var done := {}
	var best := INF
	var pick := -1
	var cur := from
	var g0 := 0.0
	while done.size() < 2500:
		for nxt in net.continuations(cur):
			if net.trapped.has(nxt) or done.has(nxt):
				continue
			var g: float = g0 + net.edge_len[nxt >> 1]
			if not net.is_stub(cur) and not net.is_stub(nxt):
				g += minf(float(net.turns.turn(cur, [], nxt, TurnPaths.BUS)["cost"]), 8.0) * 25.0
			if g < float(cost.get(nxt, INF)):
				cost[nxt] = g
				came[nxt] = cur
				RoadNetwork._heap_push(heap, [g, nxt])
		while not heap.is_empty() and done.has(heap[0][1]):
			RoadNetwork._heap_pop(heap)
		if heap.is_empty() or float(heap[0][0]) >= best:
			break
		var top: Array = RoadNetwork._heap_pop(heap)
		g0 = top[0]
		cur = top[1]
		done[cur] = true
		var k := targets.find(cur)
		if k >= 0 and g0 + 90.0 * k < best:
			best = g0 + 90.0 * k
			pick = k
	if pick < 0:
		return []
	var leg := [targets[pick]]
	var c: int = came[targets[pick]]
	while c != from and leg.size() < 400:
		leg.push_front(c)
		c = came[c]
	return [pick, leg]


func _lane_path(seq: Array) -> PackedVector2Array:
	var net := traffic.net
	var body := []
	for i in seq.size():
		if not net.is_stub(seq[i]):
			body.append(i)
	var out := PackedVector2Array()
	if body.size() < 3:
		return out
	var cuts := []
	for bi in body.size():
		var i: int = body[bi]
		var j: int = body[(bi + 1) % body.size()]
		var via := []
		var k := (i + 1) % seq.size()
		while k != j:
			via.append(seq[k])
			k = (k + 1) % seq.size()
		cuts.append(net.turns.turn(seq[i], via, seq[j], TurnPaths.BUS))
	for bi in body.size():
		var pts := net.lane_points(seq[body[bi]])
		var prev: Dictionary = cuts[posmod(bi - 1, body.size())]
		var tr: Dictionary = cuts[bi]
		out.append_array(RoadNetwork.sub_line(pts, float(prev["b"]), RoadNetwork.line_length(pts) - float(tr["a"])))
		out.append_array(tr["pts"])
	out.append(out[0])
	return out


func _round_path() -> void:
	if traffic.net.turns == null or traffic.streamer == null:
		return
	var want := _match_lanes()
	if want.size() < 3:
		return
	var seq := [want[0]]
	var w := 1
	while w < want.size():
		var leg := _bridge(seq[seq.size() - 1], want.slice(w, w + 12))
		if leg.is_empty():
			w += 12
			continue
		w += int(leg[0]) + 1
		seq.append_array(leg[1])
	var home := _bridge(seq[seq.size() - 1], [want[0]])
	if home.is_empty():
		return
	seq.append_array(home[1])
	seq.pop_back()
	var fresh := _lane_path(seq)
	if fresh.size() < 3:
		return
	var marks := []
	for s in stops:
		marks.append(point_at(float(s["d"])))
	path = PackedVector2Array([fresh[0]])
	for p in fresh:
		if p.distance_to(path[path.size() - 1]) > 0.2:
			path.append(p)
	path.append(path[0])
	cum.resize(path.size())
	cum[0] = 0.0
	for i in range(1, path.size()):
		cum[i] = cum[i - 1] + path[i].distance_to(path[i - 1])
	total_len = cum[cum.size() - 1]
	_place_stops(marks)
	_reserve_room()
	if vehicle.is_inside_tree() and vehicle.linear_velocity.length() < 1.0:
		var keep := 0.0
		if progress > 0.0:
			keep = _nearest_dist(Vector2(vehicle.global_position.x, vehicle.global_position.z))
		vehicle.global_transform = place_at(keep)


func _nearest_dist(pos: Vector2) -> float:
	var best := 0.0
	var best_d := INF
	for i in range(1, path.size()):
		var q := Geometry2D.get_closest_point_to_segment(pos, path[i - 1], path[i])
		var dd := q.distance_squared_to(pos)
		if dd < best_d:
			best_d = dd
			best = cum[i - 1] + q.distance_to(path[i - 1])
	return best


func _reserve_room() -> void:
	var wb := vehicle.cg_to_front + vehicle.cg_to_rear
	var back := vehicle.length * 0.5 - vehicle.cg_to_rear
	var mid := (vehicle.length - 2.0 * back) * 0.5
	var d := 0.0
	while d < total_len:
		var t := (point_at(d + 0.9) - point_at(d - 0.9)).normalized()
		var bend := absf(t.angle_to((point_at(d + wb + 0.9) - point_at(d + wb - 0.9)).normalized()))
		if bend > 0.12:
			traffic.streamer.add_clear_zone(point_at(d) + t * mid, t, vehicle.length * 0.5 + 0.2, vehicle.width * 0.5 + 0.35)
		d += 1.0


func _place_stops(marks: Array) -> void:
	var kept := []
	var from := 0.0
	for j in stops.size():
		var best := INF
		var at := 0.0
		var d := from
		while d < total_len:
			var dd := point_at(d).distance_to(marks[j])
			if dd < best - 0.5:
				best = dd
				at = d
			elif best < 6.0 and dd > 30.0:
				break
			d += 1.0
		if best < 14.0:
			stops[j]["d"] = at
			kept.append(stops[j])
			from = at + 5.0
	if kept.size() >= 2:
		stops = kept


func attach_traffic(tm: TrafficManager) -> void:
	traffic = tm
	tm.register_routed(vehicle)
	_round_path()
	_build_junctions()
	signal_stops.clear()
	var net := tm.net
	for si in net.signals.size():
		var s: Dictionary = net.signals[si]
		var center: Vector2 = s["pos"]
		var radius := 0.0
		for m in s["members"]:
			radius = maxf(radius, net.nodes[m].distance_to(center) + net.jr[m])
		radius += 4.0
		var inside := false
		for i in path.size():
			var now_in := path[i].distance_to(center) < radius
			if now_in and not inside and i > 0:
				var heading := (path[i] - path[i - 1]).normalized()
				var best_lane := -1
				var best_score := INF
				for lane in s["phase"]:
					var lp := net.lane_points(lane)
					var end := lp[lp.size() - 1]
					var sc := end.distance_to(path[i]) - 10.0 * net.lane_end_dir(lane).dot(heading)
					if sc < best_score:
						best_score = sc
						best_lane = lane
				if best_lane >= 0 and net.lane_end_dir(best_lane).dot(heading) > 0.7:
					signal_stops.append({"d": cum[i], "sig": si, "lane": best_lane})
			inside = now_in
	signal_stops.sort_custom(func(a, b): return a["d"] < b["d"])


func start_position() -> Transform3D:
	return place_at(0.0)


func place_at(dist: float) -> Transform3D:
	progress = fposmod(dist, maxf(total_len, 1.0))
	next_stop = 0
	while next_stop < stops.size() and float(stops[next_stop]["d"]) < progress:
		next_stop += 1
	var p := point_at(progress)
	var q := point_at(progress + 4.0)
	var d := (q - p).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Terrain.at2(p))


func off_route() -> float:
	var f := vehicle.forward()
	var rear := Vector2(vehicle.global_position.x, vehicle.global_position.z) - Vector2(f.x, f.z).normalized() * vehicle.cg_to_rear
	return rear.distance_to(point_at(progress))


func _offset_path(pts: PackedVector2Array, offs: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var d := Vector2.ZERO
		if i > 0:
			d += (pts[i] - pts[i - 1]).normalized()
		if i < n - 1:
			d += (pts[i + 1] - pts[i]).normalized()
		if d.length() < 0.001:
			out.append(pts[i])
			continue
		d = d.normalized()
		var right := Vector2(-d.y, d.x)
		var k := 1.0
		var turn := _turn_near(pts, i)
		if turn.x > 0.0:
			k = clampf((turn.y - 6.0) / 10.0, 0.2, 1.0)
		out.append(pts[i] + right * offs[i] * k)
	return out


func _turn_near(pts: PackedVector2Array, i: int) -> Vector2:
	var a := i
	var acc := 0.0
	while a > 0 and acc < 4.0:
		acc += pts[a].distance_to(pts[a - 1])
		a -= 1
	var b := i
	acc = 0.0
	while b < pts.size() - 1 and acc < 4.0:
		acc += pts[b].distance_to(pts[b + 1])
		b += 1
	if a == i or b == i:
		return Vector2.ZERO
	var ang := (pts[i] - pts[a]).angle_to(pts[b] - pts[i])
	var arc := pts[i].distance_to(pts[a]) + pts[i].distance_to(pts[b])
	return Vector2(ang, arc / maxf(absf(ang), 0.001))


func point_at(dist: float) -> Vector2:
	if total_len <= 0.0:
		return path[0]
	dist = fposmod(dist, total_len)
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
	var best := around
	var best_d := INF
	var d := around - 10.0
	while d <= around + 40.0:
		var q := point_at(d)
		var dd := q.distance_squared_to(pos)
		if dd < best_d:
			best_d = dd
			best = d
		d += 1.0
	return best


var _bus_acc := 0.0
var _bus_i := 0


func _physics_process(delta: float) -> void:
	_bus_acc += delta
	_bus_i += 1
	if _bus_i % 2 != 0:
		return
	var t0 := Prof.t()
	_bus_ai_step(_bus_acc)
	_bus_acc = 0.0
	Prof.add(&"bus_ai", t0)


func _bus_ai_step(delta: float) -> void:
	if vehicle == null or not enabled or vehicle.driver != self:
		return
	var fwd3 := vehicle.forward()
	var fwd := Vector2(fwd3.x, fwd3.z).normalized()
	var wb := vehicle.cg_to_front + vehicle.cg_to_rear
	var rear := Vector2(vehicle.global_position.x, vehicle.global_position.z) - fwd * vehicle.cg_to_rear
	progress = _project(rear, progress)
	var spd := vehicle.speed()
	var steer_cmd := _steer_to_path(rear, fwd, wb, spd)

	if _recover_t > 0.0:
		_recover_t -= delta
		vehicle.auto_reverse = true
		if traffic == null or traffic.free_behind(vehicle, 1.6):
			vehicle.set_controls(0.0, 0.5 if spd > -2.4 else 0.0, _recover_steer, false)
		else:
			vehicle.set_controls(0.6 if spd < -0.2 else 0.0, 0.0, _recover_steer, true)
		if _recover_t <= 0.0:
			vehicle.auto_reverse = false
		return

	var want := _curve_speed(spd)

	if next_stop < stops.size():
		var sd: float = stops[next_stop]["d"]
		var dist_to_stop := sd - (progress + wb)
		if dist_to_stop < -20.0:
			next_stop += 1
		elif dist_to_stop < 30.0:
			want = minf(want, maxf(0.0, dist_to_stop) * 0.45 + 0.6)
			if dist_to_stop < 2.0:
				want = 0.0
				if absf(spd) < 0.4:
					if waiting <= 0.0:
						waiting = stop_wait
						current_stop_name = stops[next_stop]["name"]
					else:
						waiting -= delta
						if waiting <= 0.0:
							waiting = 0.0
							next_stop += 1
	if progress >= total_len:
		progress -= total_len
		next_stop = 0
	if waiting > 0.0:
		want = 0.0

	hold_red = false
	_hold_blk = null
	var rail_lim := RailNetwork.hold_limit(Vector2(vehicle.global_position.x, vehicle.global_position.z) + fwd * (vehicle.cg_to_rear + vehicle.length * 0.5), fwd, spd)
	want = minf(want, rail_lim)
	if traffic:
		want = minf(want, _junction_limit(spd, delta))
		var front := progress + wb + vehicle.length * 0.5 - vehicle.cg_to_front
		for st in signal_stops:
			var dist := fposmod(float(st["d"]) - front, total_len)
			if dist > 50.0:
				continue
			var light := traffic.net.signal_state(int(st["sig"]), int(st["lane"]), traffic.time)
			if dist > 1.0 and (light == 2 or (light == 1 and dist > spd * spd / 6.0 + 1.0)):
				hold_red = true
				want = minf(want, sqrt(2.0 * 2.5 * maxf(dist - 1.0, 0.0)))
				if dist < 2.0:
					want = 0.0
			break

	if _bypass_offset(progress + wb) > 0.0:
		want = minf(want, 5.0)
	if pass_active():
		want = minf(want, 3.0)
	var hit := _blocked_ahead(fwd3, spd)
	if not hit.is_empty():
		want = 0.0
		_stuck_t = 0.0
		var col: Object = hit.get("collider")
		var ai := col is Vehicle and ((col as Vehicle).driver is TrafficDriver or (col as Vehicle).driver is RouteDriver)
		if absf(spd) < 0.4 and not ai and waiting <= 0.0:
			_block_t += delta
			if _block_t > 6.0:
				_block_t = 0.0
				_bypass_rid = hit.get("rid", RID())
				var dist := float((hit["position"] as Vector3).distance_to(vehicle.global_position))
				_bypass_from = progress + 1.0
				_bypass_to = progress + wb + dist + 22.0
				_recover_t = 1.2
				_recover_steer = 0.0
		else:
			_block_t = 0.0
	elif want > 1.0 and absf(spd) < 0.4:
		_stuck_t += delta
		if _stuck_t > 2.5:
			_stuck_t = 0.0
			_recover_t = 2.0
			_recover_steer = -steer_cmd
	else:
		_stuck_t = 0.0

	var t := 0.0
	var b := 0.0
	if spd < want - 0.3:
		t = clampf((want - spd) * 0.4, 0.15, 1.0)
	elif spd > want + 0.5:
		b = clampf((spd - want) * 0.3, 0.1, 1.0)
	if want == 0.0 and absf(spd) < 0.6:
		b = 0.0
		t = 0.0
	if rail_lim < INF and spd > rail_lim + 0.3:
		t = 0.0
		b = maxf(b, clampf((spd - rail_lim) * 0.7, 0.3, 1.0))
	vehicle.set_controls(t, b, steer_cmd, false)
	var p2 := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	if waiting > 0.0 or p2.distance_to(_still_anchor) > 4.0:
		_still_anchor = p2
		stopped_t = 0.0
	else:
		stopped_t += delta
	blocked_by = null
	if (absf(spd) < 0.5 or stopped_t > 1.0) and want < 3.5:
		if not hit.is_empty() and hit.get("collider") is Vehicle:
			blocked_by = hit["collider"]
		elif _hold_blk != null and is_instance_valid(_hold_blk):
			blocked_by = _hold_blk


func _line_at(d: float) -> Vector2:
	var off := _bypass_offset(d)
	var p := point_at(d)
	if off <= 0.0:
		return p
	var t := (point_at(d + 0.5) - point_at(d - 0.5)).normalized()
	return p + Vector2(t.y, -t.x) * off


func _steer_to_path(rear: Vector2, fwd: Vector2, wb: float, spd: float) -> float:
	var v := absf(spd)
	var s := progress + v * 0.06
	var ahead := s + 1.2 + v * 0.15
	var h0 := _line_at(s + 0.9) - _line_at(s - 0.9)
	var h1 := _line_at(ahead + 0.9) - _line_at(ahead - 0.9)
	var t := h0.normalized()
	var e := (rear - _line_at(progress)).dot(Vector2(-t.y, t.x))
	return TrafficDriver.steer_law(vehicle, e, fwd.angle_to(t), h0.angle_to(h1) / (ahead - s), 2.2 / (1.6 + wb * 0.25 + v * 0.32))


func _curve_speed(spd: float) -> float:
	var out := cruise_speed * cruise_speed
	var reach := clampf(spd * spd / 4.0 + 8.0, 12.0, 44.0)
	var k := -1.0
	var prev := point_at(progress + k - 2.0)
	var cur := point_at(progress + k)
	while k < reach:
		var nxt := point_at(progress + k + 2.0)
		var ang := absf((cur - prev).angle_to(nxt - cur))
		if ang > 0.01:
			out = minf(out, 1.8 * 2.0 / ang + 4.0 * maxf(k - 1.5, 0.0))
		prev = cur
		cur = nxt
		k += 2.0
	return sqrt(out)


func _junction_limit(spd: float, delta: float) -> float:
	var limit := INF
	var front := progress + vehicle.cg_to_rear + vehicle.length * 0.5
	var half_w := vehicle.width * 0.5
	for j in junctions:
		var dist := fposmod(float(j["d"]) - 1.0 - front + total_len * 0.5, total_len) - total_len * 0.5
		var span := float(j["xd"]) - float(j["d"])
		if dist < 0.0:
			if j["reserved"] and dist < -span - 3.0:
				traffic.release(int(j["node"]), self)
				j["reserved"] = false
				j["wait"] = 0.0
				j.erase("room_pts")
			continue
		if dist > 25.0 or pass_active():
			continue
		if dist < spd * spd / 6.0 + 0.5:
			continue
		var hold := false
		j["chk"] = float(j.get("chk", 0.0)) - delta
		if float(j["chk"]) <= 0.0:
			j["chk"] = 0.25
			if not j.has("room_pts"):
				_junction_samples(j)
			j["blk"] = null
			var blk: Vehicle = null
			if float(j.get("room_wait", 0.0)) < 12.0:
				blk = traffic.room_blocked(j["room_pts"], half_w, vehicle)
				if blk != null:
					j["room_wait"] = float(j.get("room_wait", 0.0)) + 0.25
			if blk == null and float(j.get("box_wait", 0.0)) < 10.0:
				blk = traffic.box_conflict(int(j["node"]), j["box_pts"], half_w, vehicle)
				if blk != null:
					j["box_wait"] = float(j.get("box_wait", 0.0)) + 0.25
			j["blk"] = blk
		if j.get("blk") != null and is_instance_valid(j["blk"]):
			hold = true
			_hold_blk = j["blk"]
		elif not j["signalled"] and dist < 14.0 and not j["reserved"]:
			traffic.refuser = null
			j["reserved"] = traffic.reserve(int(j["node"]), self, j["h"], false, float(j["wait"]))
			if not j["reserved"]:
				_hold_blk = traffic.refuser
				j["wait"] = float(j["wait"]) + delta
				if float(j["wait"]) > 10.0:
					j["reserved"] = true
				else:
					hold = true
		if hold:
			limit = minf(limit, 0.0 if dist < 1.0 else sqrt(2.0 * 2.5 * maxf(dist - 0.5, 0.0)))
			break
	return limit


func _junction_samples(j: Dictionary) -> void:
	var box := PackedVector2Array()
	var k := float(j["d"])
	while k < float(j["xd"]):
		box.append(point_at(k))
		k += 2.0
	j["box_pts"] = box
	var room := PackedVector2Array()
	k = float(j["xd"])
	while k <= float(j["xd"]) + vehicle.length + 2.5:
		room.append(point_at(k))
		k += 2.5
	j["room_pts"] = room


func _bypass_offset(d: float) -> float:
	if d < _bypass_from or d > _bypass_to:
		return 0.0
	var k := smoothstep(_bypass_from, _bypass_from + 10.0, d) * (1.0 - smoothstep(_bypass_to - 10.0, _bypass_to, d))
	return 3.2 * k


func _blocked_ahead(fwd3: Vector3, spd: float) -> Dictionary:
	var space := vehicle.get_world_3d().direct_space_state
	var from := vehicle.global_position + Vector3(0, 0.8, 0) + fwd3 * (vehicle.length * 0.5 + 0.3)
	var to := from + fwd3 * (6.0 + maxf(spd, 0.0) * 1.2)
	to.y = Terrain.height(to.x, to.z) + 0.8
	var q := PhysicsRayQueryParameters3D.create(from, to, 2 | 4)
	var ex: Array[RID] = [vehicle.get_rid()]
	if _bypass_rid.is_valid() and progress < _bypass_to:
		ex.append(_bypass_rid)
	q.exclude = ex
	var res := space.intersect_ray(q)
	var tries := 0
	while not res.is_empty() and tries < 4 and traffic != null:
		var col: Object = res.get("collider")
		if not (col is Vehicle) or float(_ignore.get((col as Vehicle).get_instance_id(), -1.0)) <= traffic.time:
			break
		ex.append(res["rid"])
		q.exclude = ex
		res = space.intersect_ray(q)
		tries += 1
	return res
