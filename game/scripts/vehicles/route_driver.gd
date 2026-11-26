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


func attach_traffic(tm: TrafficManager) -> void:
	traffic = tm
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
	var p := point_at(0.0)
	var q := point_at(4.0)
	var d := (q - p).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Terrain.at2(p))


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
	var look := 4.0 + wb * 0.5 + absf(spd) * 0.55
	var aim := point_at(progress + look)
	var boff := _bypass_offset(progress + look)
	if boff > 0.0:
		var dd := (point_at(progress + look + 1.0) - aim).normalized()
		aim += Vector2(dd.y, -dd.x) * boff
	var to_t := aim - rear
	var alpha := fwd.angle_to(to_t)
	var delta_cmd := atan(2.0 * wb * sin(alpha) / maxf(to_t.length(), 1.0))
	var steer_cmd := clampf(delta_cmd / vehicle.steer_max, -1.0, 1.0)

	if _recover_t > 0.0:
		_recover_t -= delta
		vehicle.auto_reverse = true
		vehicle.set_controls(0.0, 0.6, _recover_steer, false)
		if _recover_t <= 0.0:
			vehicle.auto_reverse = false
		return

	var curve := 0.0
	for k in [12.0, 24.0, 36.0]:
		var a := point_at(progress + k - 6.0)
		var b := point_at(progress + k)
		var c := point_at(progress + k + 6.0)
		curve = maxf(curve, absf((b - a).angle_to(c - b)))
	var want := cruise_speed * clampf(1.0 - curve * 1.6, 0.35, 1.0)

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

	if traffic:
		var front := progress + wb + vehicle.length * 0.5 - vehicle.cg_to_front
		for st in signal_stops:
			var dist := fposmod(float(st["d"]) - front, total_len)
			if dist > 50.0:
				continue
			var light := traffic.net.signal_state(int(st["sig"]), int(st["lane"]), traffic.time)
			if dist > 1.0 and (light == 2 or (light == 1 and dist > spd * spd / 6.0 + 1.0)):
				want = minf(want, sqrt(2.0 * 2.5 * maxf(dist - 1.0, 0.0)))
				if dist < 2.0:
					want = 0.0
			break

	if _bypass_offset(progress + wb) > 0.0:
		want = minf(want, 5.0)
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
	vehicle.set_controls(t, b, steer_cmd, false)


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
	q.exclude = [vehicle.get_rid()]
	if _bypass_rid.is_valid() and progress < _bypass_to:
		q.exclude = [vehicle.get_rid(), _bypass_rid]
	return space.intersect_ray(q)
