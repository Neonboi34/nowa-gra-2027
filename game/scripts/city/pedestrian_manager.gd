class_name PedestrianManager
extends Node3D

const SKIP_CLASSES := {"motorway": true, "trunk": true, "motorway_link": true, "trunk_link": true}
const WALK_OFF := 1.25

var streamer: WorldStreamer
var traffic: TrafficManager
var focus: Node3D
var camera: Camera3D
var max_peds := 60
var spawn_max := 140.0
var despawn_dist := 185.0
var enabled := true
var peds: Array = []

var _adj: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _tick := 0.0
var _near: Array = []
var _near_at := Vector2(INF, INF)
var _near_t := -INF
var _target := 0
var _time := 0.0
var _avoid_tick := 0.0
var _skip := false
var _skipped := 0.0
var _skirt_t := 0.0
const SKIRT_OFFS := [0.0, 0.8, 1.6, 2.4, 3.2, -0.8, -1.6]


func setup(s: WorldStreamer, t: TrafficManager, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	traffic = t
	focus = focus_node
	camera = cam
	_rng.seed = 2718
	var net := traffic.net
	for ei in net.edges.size():
		if SKIP_CLASSES.has(net.edges[ei]["cls"]):
			continue
		for k in ["a", "b"]:
			var n: int = net.edges[ei][k]
			if not _adj.has(n):
				_adj[n] = []
			_adj[n].append(ei)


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


func is_urban(p: Vector2) -> bool:
	var ch := streamer.chunk_at(Vector3(p.x, 0, p.y))
	if ch == null:
		return false
	return ch.surface_at_local(p.x - ch.position.x, p.y - ch.position.z).b > 0.5


func sidewalk(ei: int, edge_side: float, fwd: bool) -> PackedVector2Array:
	var net := traffic.net
	var off := float(net.edges[ei]["w"]) * 0.5 + WALK_OFF
	var pts := RoadNetwork.offset_line(net.edge_pts[ei], edge_side * off)
	if not fwd:
		pts.reverse()
	return pts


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
	var cars := _moving_cars()
	_skirt_t -= delta
	if _skirt_t <= 0.0:
		_skirt_t = 0.15
		_update_skirts()
	_avoid_tick -= delta
	var check_avoid := _avoid_tick <= 0.0
	if check_avoid:
		_avoid_tick = 0.05
	for p in peds:
		var ped := p as Pedestrian
		if not is_instance_valid(ped):
			continue
		ped.tick(delta)
		if ped.state != Pedestrian.State.DOWN and ped.state != Pedestrian.State.KNOCKED:
			_vehicle_check(ped, cars, check_avoid)


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_peds_spawn_step(delta)
	Prof.add(&"peds_spawn", t0)


func _peds_spawn_step(delta: float) -> void:
	if not enabled or focus == null:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.4
		_cleanup()
		_spawn_some()


func _update_skirts() -> void:
	var still := []
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		if veh.linear_velocity.length() < 1.5:
			still.append([veh.global_transform.affine_inverse(), Vector2(veh.global_position.x, veh.global_position.z),
				veh.width * 0.5 + 0.45, veh.length * 0.5 + 0.45])
	for o in peds:
		var ped := o as Pedestrian
		if not is_instance_valid(ped) or ped.state != Pedestrian.State.WALK or ped.path.size() < 2:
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
		var outward := _outward_sign(ped, samples[0][0], samples[0][1])
		var best := ped.lat_target
		if not _skirt_free(samples, best, near) or (best != 0.0 and _skirt_free(samples, 0.0, near)):
			best = 0.0
			for off in SKIRT_OFFS:
				if _skirt_free(samples, off * outward, near):
					best = off * outward
					break
		ped.lat_target = best


func _outward_sign(ped: Pedestrian, p: Vector2, dir: Vector2) -> float:
	if ped.edge < 0:
		return 1.0
	var pts: PackedVector2Array = traffic.net.edge_pts[ped.edge]
	var best_q := p
	var best_d := INF
	for j in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1])
		var d := q.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best_q = q
	return 1.0 if Vector2(-dir.y, dir.x).dot(p - best_q) >= 0.0 else -1.0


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


func _moving_cars() -> Array:
	var out := []
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		var vel := Vector2(veh.linear_velocity.x, veh.linear_velocity.z)
		if vel.length() > 2.0:
			out.append([veh, Vector2(veh.global_position.x, veh.global_position.z), vel])
	return out


func _vehicle_check(ped: Pedestrian, cars: Array, avoid: bool) -> void:
	var pp := ped.pos2()
	for c in cars:
		var veh: Vehicle = c[0]
		var cp: Vector2 = c[1]
		var cv: Vector2 = c[2]
		var rel := pp - cp
		var reach := veh.length * 0.5 + cv.length() * 1.8 + 2.0
		if rel.length_squared() > reach * reach:
			continue
		var local := veh.global_transform.affine_inverse() * ped.global_position
		if absf(local.x) < veh.width * 0.5 + 0.3 and absf(local.z) < veh.length * 0.5 + 0.3:
			_hit(ped, veh, cv)
			return
		if not avoid:
			continue
		var v2 := cv.length_squared()
		var t := rel.dot(cv) / v2
		if t <= 0.0 or t > 1.6:
			continue
		var closest := rel - cv * t
		if closest.length() < veh.width * 0.5 + 1.4:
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


func spawn_loose(p: Vector2, threat: Vector2) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.manager = self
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


func next_leg(ped: Pedestrian) -> void:
	var net := traffic.net
	var e: Dictionary = net.edges[ped.edge]
	var n: int = e["b"] if ped.forward_dir else e["a"]
	var options: Array = _adj.get(n, [])
	var tries := []
	for ei in options:
		if ei != ped.edge:
			tries.append(ei)
	tries.shuffle()
	var side := ped.side
	if _rng.randf() < 0.2:
		side = -side
	for ei in tries:
		var fwd: bool = int(net.edges[ei]["a"]) == n
		var es := side if fwd else -side
		var pts := sidewalk(ei, es, fwd)
		if pts.size() < 2 or not is_urban(pts[0]) or not is_urban(pts[pts.size() - 1]):
			continue
		_start_leg(ped, ei, fwd, side, pts)
		return
	var back := not ped.forward_dir
	var bs := -ped.side
	var pts := sidewalk(ped.edge, bs if back else -bs, back)
	_start_leg(ped, ped.edge, back, bs, pts)


func _start_leg(ped: Pedestrian, ei: int, fwd: bool, side: float, pts: PackedVector2Array) -> void:
	ped.edge = ei
	ped.forward_dir = fwd
	ped.side = side
	var full := PackedVector2Array([ped.pos2()])
	full.append_array(pts)
	ped.set_path(full, 0.0)


func rejoin(ped: Pedestrian) -> void:
	var pp := ped.pos2()
	var net := traffic.net
	var best := -1
	var best_d := 30.0
	var best_q := Vector2.ZERO
	var best_dir := Vector2.ZERO
	for ei in streamer.edges_near(pp, 32.0):
		if SKIP_CLASSES.has(net.edges[ei]["cls"]):
			continue
		var pts: PackedVector2Array = net.edge_pts[ei]
		for j in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(pp, pts[j], pts[j + 1])
			var d := q.distance_to(pp)
			if d < best_d:
				best_d = d
				best = ei
				best_q = q
				best_dir = (pts[j + 1] - pts[j]).normalized()
	if best < 0:
		ped.set_path(PackedVector2Array(), 0.0)
		return
	var rel := pp - best_q
	var edge_side := 1.0 if Vector2(-best_dir.y, best_dir.x).dot(rel) >= 0.0 else -1.0
	var fwd := _rng.randf() < 0.5
	var pts := sidewalk(best, edge_side, fwd)
	var start := 0
	var bd := INF
	for i in pts.size():
		var d := pts[i].distance_to(pp)
		if d < bd:
			bd = d
			start = i
	var rest := pts.slice(start)
	if rest.size() < 2:
		rest = pts.slice(maxi(pts.size() - 2, 0))
	_start_leg(ped, best, fwd, edge_side if fwd else -edge_side, rest)


func _cleanup() -> void:
	var fp := _focus_pos()
	var vr := _view_radius()
	var keep := []
	for p in peds:
		if not is_instance_valid(p):
			continue
		var ped := p as Pedestrian
		var d := ped.pos2().distance_to(fp)
		var stale := ped.path.size() < 2 and ped.state == Pedestrian.State.WALK and d > vr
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
	var net := traffic.net
	var metres := 0.0
	for ei in streamer.edges_near(fp, spawn_max):
		if SKIP_CLASSES.has(net.edges[ei]["cls"]):
			continue
		var pts: PackedVector2Array = net.edge_pts[ei]
		var mid := pts[pts.size() / 2]
		if mid.distance_to(fp) > spawn_max + 40.0 or not is_urban(mid):
			continue
		_near.append(ei)
		metres += RoadNetwork.line_length(pts)
	var k := traffic.density_at(fp) * (1.0 - 0.6 * Atmosphere.night) * (1.0 - 0.5 * Atmosphere.rain)
	_target = clampi(int(metres / 30.0 * k), 0, max_peds)


func _spawn_some() -> void:
	var fp := _focus_pos()
	_refresh_near(fp)
	var alive := 0
	for p in peds:
		if is_instance_valid(p) and (p as Pedestrian).state != Pedestrian.State.DOWN:
			alive += 1
	if alive >= _target or _near.is_empty():
		return
	var vr := _view_radius()
	var made := 0
	for attempt in 16:
		if made >= 3 or alive + made >= _target:
			break
		var ei: int = _near[_rng.randi() % _near.size()]
		var fwd := _rng.randf() < 0.5
		var edge_side := 1.0 if _rng.randf() < 0.5 else -1.0
		var pts := sidewalk(ei, edge_side, fwd)
		var ln := RoadNetwork.line_length(pts)
		if ln < 6.0:
			continue
		var d := _rng.randf_range(1.0, ln - 1.0)
		var p := RoadNetwork.sub_line(pts, d, d + 0.5)[0]
		var dist := p.distance_to(fp)
		if dist < vr * 0.9 or dist > spawn_max or not is_urban(p):
			continue
		var ped := Pedestrian.new()
		ped.manager = self
		add_child(ped)
		ped.global_position = Terrain.at2(p)
		ped.edge = ei
		ped.forward_dir = fwd
		ped.side = edge_side if fwd else -edge_side
		ped.speed = _rng.randf_range(1.05, 1.6)
		ped.set_path(pts, d)
		peds.append(ped)
		made += 1
