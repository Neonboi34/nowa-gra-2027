class_name PedestrianManager
extends Node3D

const FILL_GAP := 5.0
const LAWN_REACH := 14.0
const CROSS_PEN := 10.0
const SKIRT_OFFS := [0.0, 0.8, 1.6, 2.4, 3.2, -0.8, -1.6]
const PLANS_PER_FRAME := 3
const PLAN_BUDGET_US := 1500
const CROSS_SPEED := 1.65
const STOP_RADIUS := 24.0
const SPAWN_SAMPLE := 12.0
const WALKER_GAP := 0.72
const CROWD_R := 4.0
const PAIR_LEAD_GAP := 1.1
const PED_GAP := 0.84

var streamer: WorldStreamer
var traffic: TrafficManager
var net := PedNetwork.new()
var net_ok := false
var focus: Node3D
var camera: Camera3D
var max_peds := 60
var work_share := 0.015
var work_min_density := 0.6
var work_max := 2
var bench_share := 0.1
var chat_share := 0.05
var chat_min_density := 0.6
var pair_share := 0.07
var spawn_max := 140.0
const BENCH_RANGE := 30.0
const CAR_CHECK := 0.033
const PATH_SHARE := 0.4
var despawn_dist := 185.0
var enabled := true
var peds: Array = []
var _seats := {}

var _rng := RandomNumberGenerator.new()
var _tick := 0.0
var _fill := ArrivalFill.new()
var _clean_t := 0.0
var _near: Array = []
var _near_at := Vector2(INF, INF)
var _near_t := -INF
var _target := 0
var _time := 0.0
var _avoid_tick := 0.0
var _odd := false
var _owed := 0.0
var _skirt_t := 0.0
var _crowd_t := 0.0
var _pair_t := 0.0
var _grid := {}
var _reactions := RandomNumberGenerator.new()
var _rays := 12
var _pending := {}
var _last_event := 0
var _seen_bodies := {}
var _linked := {}
var _incident_tick := 0.0
var _r_push := Vector2.ZERO
var _r_cap := INF
var _plan_queue: Array = []
var _cars: Array = []
var _stops := PackedVector2Array()
var _near_stops := PackedVector2Array()
var _crossings := PackedVector2Array()
var doors: InteriorManager
var door_share := 0.3
var door_spawn_share := 0.2
var _door_t := 3.0
var _lawn_t := 4.0
var _lawn: Array = []
var _last_hour := -1.0
var _door_exits: Array[Dictionary] = []
const DOOR_PERIOD := 2.5
const DOOR_MAX := 3
const DOOR_RANGE := 70.0


func setup(s: WorldStreamer, t: TrafficManager, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	traffic = t
	focus = focus_node
	camera = cam
	_rng.seed = 2718
	LookPool.prime(LookPool.Mode.RANDOM)
	LookPool.prime(LookPool.Mode.TINTED, Pedestrian.vest_color(Pedestrian.Work.SWEEP))
	LookPool.prime(LookPool.Mode.TINTED, Pedestrian.vest_color(Pedestrian.Work.LITTER))
	if streamer.world_pieces == null:
		net_ok = net.load_dir(streamer.region_dir, streamer.road_edits())
	else:
		net_ok = net.load_data(streamer.world_pieces.merge_walks(), streamer.road_edits())
	if not net_ok:
		push_warning("No walk network in " + streamer.region_dir)
	else:
		_validate_walks()
	for stop: Dictionary in streamer.region.get("bus_stops", []):
		var p: Array = stop["pos"]
		_stops.append(Vector2(p[0], p[1]))


func _validate_walks() -> void:
	var excluded := PackedInt32Array()
	for ei in net.e_pts.size():
		var pts := net.e_pts[ei]
		if pts.size() < 2:
			excluded.append(ei)
			continue
		var crossing := net.e_kind[ei] == PedNetwork.CROSSING
		var valid := not crossing or (not on_road(pts[0]) and not on_road(pts[-1]))
		for i in pts.size() - 1:
			if not valid:
				break
			var dir := (pts[i + 1] - pts[i]).normalized()
			var count := maxi(1, ceili(pts[i].distance_to(pts[i + 1]) / 1.5))
			for j in count + 1:
				var road := streamer.carriageway_at(pts[i].lerp(pts[i + 1], float(j) / count))
				if not road.is_empty() and (not crossing or absf(dir.dot(road["dir"])) > 0.55):
					valid = false
					break
		if not valid:
			excluded.append(ei)
	net.exclude_edges(excluded)


func on_road(p: Vector2) -> bool:
	return streamer != null and streamer.on_carriageway(p)


func _off_road_link(a: Vector2, b: Vector2) -> bool:
	var count := maxi(1, ceili(a.distance_to(b) / 0.75))
	for i in count:
		if on_road(a.lerp(b, float(i + 1) / count)):
			return false
	return true


func road_exit(p: Vector2) -> Vector2:
	var road := streamer.carriageway_at(p)
	var centre: Vector2 = road["point"]
	var along: Vector2 = road["dir"]
	var normal := Vector2(-along.y, along.x)
	if normal.dot(p - centre) < 0.0:
		normal = -normal
	var width := float(road["edge"]["w"]) * 0.5
	var best := net.nearest(p, width + 5.0) if net_ok else []
	if not best.is_empty():
		var walk: Vector2 = best[2]
		if not on_road(walk) and absf(p.direction_to(walk).dot(along)) < 0.55:
			return walk
	for dist in [width + 0.7, width + 2.0, width + 5.0, width + 9.0]:
		for side in [1.0, -1.0]:
			var verge := centre + normal * (float(dist) * float(side))
			if not on_road(verge):
				return verge
	return centre + normal * (width + 12.0)


func _focus_pos() -> Vector2:
	var p := focus.global_position
	if focus is Player and (focus as Player).vehicle:
		p = (focus as Player).vehicle.global_position
	return Vector2(p.x, p.z)


func _view_radius() -> float:
	var h := 40.0
	if camera:
		h = TopDownCamera.view_height_of(camera)
	return clampf(h * 1.25, 55.0, 130.0)


func _physics_process(delta: float) -> void:
	_owed += delta


func _walker_pos() -> Vector2:
	var pl := focus as Player
	if pl == null or pl.vehicle != null or pl.riding != null or pl.dead or not pl.visible:
		return Vector2.INF
	return Vector2(pl.global_position.x, pl.global_position.z)


func _peds_step(delta: float) -> void:
	if not enabled or focus == null:
		return
	_time += delta
	_rays = 12
	_drain_panic()
	_odd = not _odd
	var cars := _scan_cars()
	var walker := _walker_pos()
	var has_walker := walker.is_finite()
	_skirt_t -= delta
	if _skirt_t <= 0.0:
		_skirt_t = 0.15
		_update_skirts()
	_crowd_t -= delta
	if _crowd_t <= 0.0:
		_crowd_t = 0.1
		_update_crowd()
	_pair_t -= delta
	if _pair_t <= 0.0:
		_pair_t = 0.1
		_update_pairs()
	_avoid_tick -= delta
	var check_cars := _avoid_tick <= 0.001
	if check_cars:
		_avoid_tick = CAR_CHECK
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
		elif ped.state == Pedestrian.State.WALK and not CharBody.in_view(ped.global_position):
			ped.sight_acc += delta
			if (ped.get_instance_id() & 2 != 0) == _odd:
				continue
			step = ped.sight_acc
			ped.sight_acc = 0.0
		ped.tick(step)
		if ped.state != Pedestrian.State.DOWN and ped.state != Pedestrian.State.KNOCKED:
			if has_walker:
				ped.separate_from(walker, WALKER_GAP)
			if check_cars or step != delta:
				_vehicle_check(ped, cars, true)
	_resolve_contacts()


func _resolve_contacts() -> void:
	var active: Array[Pedestrian] = []
	var order := PackedVector2Array()
	for p in peds:
		if not is_instance_valid(p):
			continue
		var ped := p as Pedestrian
		if ped.state != Pedestrian.State.DOWN and ped.state != Pedestrian.State.KNOCKED:
			order.append(Vector2(ped.global_position.x, active.size()))
			active.append(ped)
	order.sort()
	for i in order.size():
		var x := order[i].x
		var a := active[int(order[i].y)]
		for j in range(i + 1, order.size()):
			if order[j].x - x >= PED_GAP:
				break
			var b := active[int(order[j].y)]
			var rel := b.pos2() - a.pos2()
			if rel.length_squared() >= PED_GAP * PED_GAP or absf(a.global_position.y - b.global_position.y) > 1.0:
				continue
			var dist := rel.length()
			var normal := rel / dist if dist > 0.001 else Vector2.RIGHT
			var half := normal * (PED_GAP - dist) * 0.5
			var moved := a.shove(-half)
			if not b.shove(half if moved else half * 2.0) and moved:
				a.shove(-half)


func _process(delta: float) -> void:
	var t0 := Prof.t()
	if _owed > 0.0:
		var step := _owed
		_owed = 0.0
		_peds_step(step)
		Prof.add(&"peds_phys", t0)
		t0 = Prof.t()
	_peds_spawn_step(delta)
	_run_plans()
	Prof.add(&"peds_spawn", t0)


func _peds_spawn_step(delta: float) -> void:
	if not enabled or focus == null:
		return
	_door_step(delta)
	_lawn_step(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.134
		_clean_t -= 0.134
		if _clean_t <= 0.0:
			_clean_t = 0.4
			_cleanup()
		_spawn_some()


func _door_step(delta: float) -> void:
	if doors == null or InteriorState.active or not net_ok:
		return
	_door_t -= delta
	if _door_t > 0.0:
		return
	_door_t = DOOR_PERIOD * _rng.randf_range(0.7, 1.4)
	var fp := _focus_pos()
	for i in range(_door_exits.size() - 1, -1, -1):
		var e := _door_exits[i]
		if _time < float(e["t"]):
			continue
		_door_exits.remove_at(i)
		if (e["pos"] as Vector2).distance_to(fp) < despawn_dist * 0.7:
			_spawn_at_door(e["pos"], e["out"])
	_routine_step(fp)
	var using := 0
	for p in peds:
		if is_instance_valid(p) and (p as Pedestrian).mode == Pedestrian.Mode.DOOR:
			using += 1
	if using >= DOOR_MAX or peds.is_empty():
		return
	if _rng.randf() < door_share:
		_try_door_enter(fp)
	elif _rng.randf() < door_spawn_share:
		_try_door_spawn(fp)


func _crossed(prev: float, now: float, h: float) -> bool:
	if prev < 0.0:
		return false
	if prev <= now:
		return prev < h and h <= now
	return prev < h or h <= now


func _routine_step(fp: Vector2) -> void:
	var now := Atmosphere.hour
	var prev := _last_hour
	_last_hour = now
	var events: Array[Array] = []
	if _crossed(prev, now, InteriorPopulation.OPEN_TO):
		events.append(["shop", false])
	if _crossed(prev, now, InteriorPopulation.OPEN_FROM):
		events.append(["shop", true])
	if _crossed(prev, now, InteriorPopulation.LEAVE_FROM):
		events.append(["home", false])
	if _crossed(prev, now, InteriorPopulation.RETURN_AT):
		events.append(["home", true])
	for ev in events:
		var n := 0
		for rec: Dictionary in streamer.enterable_near(fp, 60.0):
			if n >= 3:
				break
			var lk := InteriorLayout.kind_for(String(rec["k"]))
			var want := "shop" if lk == "shop" else ("home" if lk == "house" or lk == "apartment" else "")
			if want != ev[0] or not doors.enterable(rec):
				continue
			var d := doors.door_info(rec)
			if d.is_empty() or _rng.randf() > 0.5:
				continue
			var dpos: Vector2 = d["pos"]
			var out: Vector2 = d["out"]
			if ev[1]:
				if _spawn_walker_to_door(dpos, out):
					n += 1
			elif _spawn_at_door(dpos, out):
				n += 1


func _spawn_walker_to_door(dpos: Vector2, out: Vector2) -> bool:
	var start := dpos + out * 9.0
	if on_road(start) or not LookPool.available(LookPool.Mode.RANDOM) or net.nearest(start, 30.0).is_empty():
		return false
	var front := dpos + out * 0.6
	if on_road(front) or not _off_road_link(start, front):
		return false
	var ped := Pedestrian.new()
	ped.manager = self
	add_child(ped)
	ped.global_position = Terrain.at2(start)
	ped._snap_feet(0.0)
	ped.speed = _rng.randf_range(1.05, 1.5)
	peds.append(ped)
	ped.go_door(dpos)
	return true


func _door_of_rec(rec: Dictionary) -> Dictionary:
	if not doors.enterable(rec) or not doors.open_now(rec):
		return {}
	return doors.door_info(rec)


func _try_door_enter(fp: Vector2) -> void:
	for attempt in 5:
		var ped := peds[_rng.randi() % peds.size()] as Pedestrian
		if not is_instance_valid(ped) or not ped.available() or ped.mode != Pedestrian.Mode.MOVE or ped.stroller:
			continue
		var p := ped.pos2()
		if p.distance_to(fp) > DOOR_RANGE:
			continue
		var recs := streamer.enterable_near(p, 14.0)
		if recs.is_empty():
			continue
		var rec: Dictionary = recs[_rng.randi() % recs.size()]
		var d := _door_of_rec(rec)
		if d.is_empty():
			continue
		var dpos: Vector2 = d["pos"]
		var out: Vector2 = d["out"]
		var front := dpos + out * 0.6
		if p.distance_to(front) > 14.0 or (p - dpos).normalized().dot(out) < 0.3:
			continue
		if on_road(front) or not _off_road_link(p, front) or ped.ray_hit(p, front):
			continue
		ped.go_door(dpos)
		return


func door_enter(ped: Pedestrian) -> void:
	InteriorState.stats["door_in"] += 1
	var dpos := ped.pos2()
	if _rng.randf() < 0.7:
		var dir := Vector2.ZERO
		for rec: Dictionary in streamer.enterable_near(dpos, 3.0):
			var d := _door_of_rec(rec)
			if not d.is_empty() and (d["pos"] as Vector2).distance_to(dpos) < 0.3:
				dir = d["out"]
		if dir != Vector2.ZERO:
			_door_exits.append({"t": _time + _rng.randf_range(12.0, 40.0), "pos": dpos, "out": dir})
	peds.erase(ped)
	ped.queue_free()


func _try_door_spawn(fp: Vector2) -> void:
	if not LookPool.available(LookPool.Mode.RANDOM) or peds.size() >= _target + 2:
		return
	var recs := streamer.enterable_near(fp, 50.0)
	if recs.is_empty():
		return
	for attempt in 4:
		var rec: Dictionary = recs[_rng.randi() % recs.size()]
		var d := _door_of_rec(rec)
		if d.is_empty():
			continue
		var dpos: Vector2 = d["pos"]
		var dist := dpos.distance_to(fp)
		if dist < 12.0 or dist > 50.0:
			continue
		_spawn_at_door(dpos, d["out"])
		return


func _spawn_at_door(dpos: Vector2, out: Vector2) -> bool:
	var front := dpos + out * 0.5
	if on_road(front) or _crowded(front, PED_GAP) or net.nearest(front, 30.0).is_empty() or not LookPool.available(LookPool.Mode.RANDOM):
		return false
	var ped := Pedestrian.new()
	ped.manager = self
	add_child(ped)
	ped.global_position = Terrain.at2(front)
	ped._snap_feet(0.0)
	ped.speed = _rng.randf_range(1.05, 1.6)
	peds.append(ped)
	rejoin(ped)
	InteriorState.stats["door_out"] += 1
	return true


func request_plan(ped: Pedestrian, keep_goal: bool, avoid := -1, escape := false) -> void:
	if ped.plan_pending or (ped.leader != null and is_instance_valid(ped.leader)):
		return
	ped.plan_pending = true
	_plan_queue.append([ped, keep_goal, avoid, escape])


func _run_plans() -> void:
	var budget := PLANS_PER_FRAME
	var t_end := Time.get_ticks_usec() + PLAN_BUDGET_US
	while budget > 0 and not _plan_queue.is_empty():
		var item: Array = _plan_queue.pop_front()
		if not is_instance_valid(item[0]):
			continue
		var ped := item[0] as Pedestrian
		if ped.state == Pedestrian.State.FLEE and net_ok:
			ped.plan_pending = false
			_escape_plan(ped)
			budget -= 1
			if Time.get_ticks_usec() >= t_end:
				break
			continue
		if item[3] or ped.state != Pedestrian.State.WALK or not net_ok:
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
	ped.route_seed = _rng.randi() & 0xffffff
	if keep_goal and ped.goal >= 0 and ped.goal != from:
		var st := net.route(from, ped.goal, ped.path_mult(), CROSS_PEN, avoid, 2600, ped.route_noise, ped.route_seed)
		if not st.is_empty():
			ped.set_route(st, ped.goal)
			return
	for attempt in 3:
		var g := net.random_goal(from, 45.0, 200.0, _rng, ped.stroller)
		if g < 0 or g == from:
			continue
		var st := net.route(from, g, ped.path_mult(), CROSS_PEN, avoid, 2600, ped.route_noise, ped.route_seed)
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
		ped.wait_t = _rng.randf_range(2.0, 4.0)
		return
	var pick: int = opts[_rng.randi() % opts.size()]
	ped.set_route(PackedInt32Array([pick * 2 + (0 if net.e_a[pick] == from else 1)]), -1)


func crossing_go(ped: Pedestrian) -> float:
	var ei := ped.cur_edge
	if ei < 0 or ped.path.size() < 2:
		return 1.0
	var a := ped.path[0]
	var b := ped.path[ped.path.size() - 1]
	var need := ped.path_len / maxf(ped.walk_speed() * CROSS_SPEED, 0.6) + 0.5
	if not _corridor_free(a, b, need):
		return 0.0
	var rn := net.e_rnode[ei]
	var re := net.e_road[ei]
	var rnet := traffic.net
	if rn >= 0 and re >= 0 and rn < rnet.signal_of.size() and rnet.signal_of[rn] >= 0 and re < rnet.edges.size():
		var lane := rnet.lane_into(re, rn)
		if lane >= 0 and rnet.approach_signal.has(lane):
			var left := rnet.red_left(int(rnet.approach_signal[lane]), lane, traffic.time)
			if left >= 0.0:
				return CROSS_SPEED if left >= need else 0.0
	return CROSS_SPEED


func _corridor_free(a: Vector2, b: Vector2, horizon: float) -> bool:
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
	_grid.clear()
	for i in n:
		var p := list[i].pos2()
		pos[i] = p
		caps[i] = INF
		var key := _cell_key(floori(p.x / CROWD_R), floori(p.y / CROWD_R))
		var bucket: Array = _grid.get(key, [])
		if bucket.is_empty():
			_grid[key] = bucket
		bucket.append(i)
	_stimuli(list)
	for i in n:
		var cx := floori(pos[i].x / CROWD_R)
		var cz := floori(pos[i].y / CROWD_R)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var bucket: Array = _grid.get(_cell_key(cx + dx, cz + dz), [])
				for j: int in bucket:
					if j <= i:
						continue
					var rel := pos[j] - pos[i]
					var d2 := rel.length_squared()
					if d2 > CROWD_R * CROWD_R:
						continue
					var dist := sqrt(d2)
					var mates := list[i].leader == list[j] or list[j].leader == list[i]
					if mates and dist > 0.5:
						continue
					if dist > 1.0 and dist < 2.8 and not mates:
						_encounter(list[i], list[j], rel / dist)
					_react(list[i], list[j], rel, dist)
					push[i] += _r_push
					caps[i] = minf(caps[i], _r_cap)
					_react(list[j], list[i], -rel, dist)
					push[j] += _r_push
					caps[j] = minf(caps[j], _r_cap)
	var walker := _walker_pos()
	if walker.is_finite():
		for i in n:
			var rel := walker - pos[i]
			var d2 := rel.length_squared()
			if d2 > 12.25:
				continue
			_react_walker(list[i], rel, sqrt(d2))
			push[i] += _r_push
			caps[i] = minf(caps[i], _r_cap)
	for i in n:
		list[i].nudge_target = push[i].limit_length(0.7)
		list[i].cap = caps[i]


func _cell_key(cx: int, cz: int) -> int:
	return (cx * 73856093) ^ (cz * 19349663)


func _react_walker(me: Pedestrian, rel: Vector2, dist: float) -> void:
	_r_push = Vector2.ZERO
	_r_cap = INF
	if not me.moving():
		if dist < 1.1:
			var away := -rel / dist if dist > 0.01 else Vector2.from_angle(_rng.randf() * TAU)
			_r_push = away * (1.1 - dist) * 0.8
		return
	var h := me.heading()
	var right := Vector2(-h.y, h.x)
	var ahead := rel.dot(h)
	var lat := right.dot(rel)
	var look := 2.0 + clampf(me.vel2().dot(rel) / maxf(dist, 0.01), 0.0, 2.0) * 0.7
	if ahead < -0.3 or ahead > look or absf(lat) >= 1.15:
		return
	var sgn := -signf(lat)
	if absf(lat) < 0.05:
		sgn = 1.0
	if me.room(sgn) < 0.2 and me.room(-sgn) > 0.5:
		sgn = -sgn
	_r_push = right * sgn * (1.15 - absf(lat)) * clampf((look - ahead) / maxf(look * 0.7, 0.8), 0.25, 1.0)
	if ahead < 1.2 and absf(lat) < 0.6:
		_r_cap = 0.6


func _react(me: Pedestrian, other: Pedestrian, rel: Vector2, dist: float) -> void:
	_r_push = Vector2.ZERO
	_r_cap = INF
	if not me.moving():
		if dist < 0.8:
			var away := -rel / dist if dist > 0.01 else Vector2.from_angle(_rng.randf() * TAU)
			_r_push = away * (0.8 - dist) * 0.6
		return
	var h := me.heading()
	var right := Vector2(-h.y, h.x)
	var ahead := rel.dot(h)
	var lat := right.dot(rel)
	var closing := (me.vel2() - other.vel2()).dot(rel) / maxf(dist, 0.01)
	var look := 1.6 + clampf(closing, 0.0, 3.2) * 0.85
	if ahead < -0.3 or ahead > look or absf(lat) >= 0.95:
		return
	var same := other.moving() and other.heading().dot(h) > 0.6
	var sgn := -signf(lat)
	if same and ahead > 0.0:
		sgn = -1.0
		if ahead < 0.9 and other.walk_speed() < me.walk_speed() and me.room(-1.0) < 0.5:
			_r_cap = maxf(other.walk_speed() * 0.95, 0.25)
	elif absf(lat) < 0.08:
		sgn = 1.0
	if me.room(sgn) < 0.15 and me.room(-sgn) > 0.4:
		sgn = -sgn
	elif me.room(sgn) < 0.15 and ahead < 1.0 and absf(lat) < 0.55:
		_r_cap = minf(_r_cap, 0.35)
	_r_push = right * sgn * (0.95 - absf(lat)) * clampf((look - ahead) / maxf(look * 0.7, 0.8), 0.25, 1.0)


func _update_pairs() -> void:
	for o in peds:
		var f := o as Pedestrian
		if not is_instance_valid(f) or f.leader == null:
			continue
		var l := f.leader
		var broken := not is_instance_valid(l) or l.state != Pedestrian.State.WALK or f.state != Pedestrian.State.WALK
		if not broken:
			broken = l.mode == Pedestrian.Mode.SEEK or l.mode == Pedestrian.Mode.SIT or l.mode == Pedestrian.Mode.CHAT or l.mode == Pedestrian.Mode.WORK
		if not broken:
			broken = l.pos2().distance_squared_to(f.pos2()) > 196.0
		if broken:
			_break_pair(f)
			continue
		var gap := 0.0
		if l.step_i == f.step_i:
			gap = l.path_d - f.path_d
		elif l.step_i > f.step_i:
			gap = 3.0
		else:
			gap = -3.0
		var g0 := PAIR_LEAD_GAP if f.pair_trailing() else 0.0
		f.buddy_k = clampf(1.0 + (gap - g0) * 0.9, 0.55, 1.45)
		l.buddy_k = clampf(1.0 - (gap - g0) * 0.7, 0.55, 1.0)


func break_pair(ped: Pedestrian) -> void:
	var f := ped if ped.leader != null else ped.buddy
	if f != null and is_instance_valid(f):
		_break_pair(f)


func _break_pair(f: Pedestrian) -> void:
	var l := f.leader
	f.leader = null
	f.buddy_k = 1.0
	if l != null and is_instance_valid(l):
		l.buddy = null
		l.buddy_k = 1.0
	if f.state == Pedestrian.State.WALK and f.mode == Pedestrian.Mode.IDLE and f.wait_t <= 0.0:
		request_plan(f, f.goal >= 0)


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
		if not _off_road_link(sp, q):
			return false
		for c in near:
			var local: Vector3 = (c[0] as Transform3D) * Vector3(q.x, 0.0, q.y)
			if absf(local.x) < c[2] and absf(local.z) < c[3]:
				return false
	return true


func _scan_cars() -> Array:
	_cars.clear()
	var moving := []
	if _linked.size() > Vehicle.all.size() * 2 + 64:
		_linked.clear()
	for veh in Vehicle.all:
		var id := veh.get_instance_id()
		if not _linked.has(id):
			_linked[id] = true
			var callback := _impact.bind(veh)
			if not veh.impact.is_connected(callback):
				veh.impact.connect(callback)
		if veh is Aircraft and (veh as Aircraft).altitude > 2.0:
			continue
		var raw := veh.linear_velocity
		var at := veh.global_position
		var vel := Vector2(raw.x, raw.z)
		var speed := vel.length()
		var reach := veh.length * 0.5 + speed * 1.8 + 2.0
		var entry := [veh, Vector2(at.x, at.z), vel, reach * reach]
		_cars.append(entry)
		if speed > 2.0:
			moving.append(entry)
	return moving


static func cross_reacts(look: CharLook, distracted: bool) -> float:
	if look == null:
		return 0.0
	var score: float = look.nervous * 0.55 + (look.energy - 0.5) * 0.35 + look.curiosity * 0.2 - look.age * 0.25
	if distracted:
		score -= 0.25
	if score < 0.32:
		return 0.0
	var window: float = 0.95 + clampf(score - 0.32, 0.0, 0.5) * 0.8
	return window * 0.45 if distracted else window


static func _ped_distracted(ped: Pedestrian) -> bool:
	if ped._idle_phone or ped._pause_phone:
		return true
	if ped.body == null:
		return false
	if ped.body.gesture() == CharBody.Gesture.PHONE:
		return true
	return ped.body.look != null and ped.body.look.arms == CharLook.Arms.TEXTING


static func _dodge_dir(cv: Vector2, closest: Vector2) -> Vector2:
	var perp: Vector2 = Vector2(-cv.y, cv.x).normalized()
	return -perp if perp.dot(closest) < 0.0 else perp


func _vehicle_check(ped: Pedestrian, cars: Array, avoid: bool) -> void:
	var pp: Vector2 = ped.pos2()
	var crossing: bool = ped.state == Pedestrian.State.WALK and ped.mode == Pedestrian.Mode.MOVE and ped.cur_kind == PedNetwork.CROSSING
	var cross_win: float = cross_reacts(ped.body.look if ped.body != null else null, _ped_distracted(ped)) if (avoid and crossing) else 0.0
	for c: Array in cars:
		var rel: Vector2 = pp - c[1]
		if rel.length_squared() > c[3]:
			continue
		var veh: Vehicle = c[0]
		var cv: Vector2 = c[2]
		var local: Vector3 = veh.global_transform.affine_inverse() * ped.global_position
		if absf(local.y) > 2.8:
			continue
		if absf(local.x) < veh.width * 0.5 + 0.3 and absf(local.z) < veh.length * 0.5 + 0.3:
			_hit(ped, veh, cv)
			return
		if not avoid or (crossing and ped.state != Pedestrian.State.WALK):
			continue
		if crossing and cross_win <= 0.0:
			continue
		var v2: float = cv.length_squared()
		if v2 <= 0.0001:
			continue
		var t: float = rel.dot(cv) / v2
		if t <= 0.0 or t > (cross_win if crossing else 1.6):
			continue
		var closest: Vector2 = rel - cv * t
		var miss: float = closest.length()
		if not crossing:
			if miss < veh.width * 0.5 + 1.0:
				ped.dodge(_dodge_dir(cv, closest), 0.75)
				if cv.length() > 9.0:
					_panic_around(pp, 9.0, 3.0)
			continue
		if miss >= veh.width * 0.5 + 1.0:
			continue
		var speed: float = sqrt(v2)
		var t_bumper: float = t - veh.length * 0.5 / speed
		if t_bumper <= 0.3 and miss < veh.width * 0.5 + 0.6:
			ped.dodge(_dodge_dir(cv, closest), 0.75)
			continue
		if ped.path_d > ped.path_len * 0.5:
			ped.cross_hurry(2.0)
		else:
			ped.cross_retreat(1.9)


func car_exit(p: Vector3) -> Vector2:
	for c: Array in _cars:
		if not is_instance_valid(c[0]):
			continue
		var veh := c[0] as Vehicle
		if veh == null or veh.two_wheel or veh.global_position.distance_squared_to(p) > 100.0:
			continue
		var local := veh.global_transform.affine_inverse() * p
		var hx := veh.width * 0.5
		var hz := veh.length * 0.5
		if absf(local.y) > 2.0 or absf(local.x) >= hx - 0.1 or absf(local.z) >= hz - 0.1:
			continue
		var side := 1.0 if local.x >= 0.0 else -1.0
		var tail := 1.0 if local.z >= 0.0 else -1.0
		var tries: Array[Vector3] = [Vector3(side * (hx + 0.45), 0.0, local.z), Vector3(-side * (hx + 0.45), 0.0, local.z),
			Vector3(local.x, 0.0, tail * (hz + 0.45)), Vector3(local.x, 0.0, -tail * (hz + 0.45))]
		for q in tries:
			var w := veh.global_transform * q
			var spot := Vector2(w.x, w.z)
			if not Sight.inside_building(spot) and _car_free(spot, veh):
				return spot
		var first := veh.global_transform * tries[0]
		return Vector2(first.x, first.z)
	return Vector2.INF


func _car_free(p: Vector2, skip: Vehicle) -> bool:
	for c: Array in _cars:
		if not is_instance_valid(c[0]) or c[0] == skip:
			continue
		var veh := c[0] as Vehicle
		if veh == null:
			continue
		var spot := Vector3(p.x, veh.global_position.y, p.y)
		if veh.global_position.distance_squared_to(spot) > 100.0:
			continue
		var local := veh.global_transform.affine_inverse() * spot
		if absf(local.x) < veh.width * 0.5 + 0.2 and absf(local.z) < veh.length * 0.5 + 0.2:
			return false
	return true


func _hit(ped: Pedestrian, veh: Vehicle, cv: Vector2) -> void:
	ped.knock(veh, cv)
	var dv := cv.length()
	veh.apply_central_impulse(-Vector3(cv.x, 0, cv.y).normalized() * minf(dv, 25.0) * 55.0)
	veh.impact.emit(clampf(dv * 0.25, 1.6, 6.0))
	veh.crash_sound(clampf(dv * 0.25, 1.6, 6.0), Sfx.Hit.PERSON)
	_panic_around(ped.pos2(), 28.0, 6.0)


func panic_around(p: Vector2, r: float, dur: float) -> void:
	for incident in CharEvents.incidents:
		if incident.centre.distance_to(p) < r + 7.0:
			incident.closed = true
	_panic_around(p, r, dur)


func call_witnesses(p: Vector2, r: float, sev: float) -> int:
	if InteriorState.active:
		return 0
	var n := 0
	for o in peds:
		var ped := o as Pedestrian
		if not is_instance_valid(ped) or ped.state == Pedestrian.State.DOWN or ped.called:
			continue
		if ped.pos2().distance_to(p) < r and _rng.randf() < 0.15:
			ped.start_call(sev)
			n += 1
	return n


func cancel_calls() -> void:
	for o in peds:
		var ped := o as Pedestrian
		if is_instance_valid(ped) and ped.state == Pedestrian.State.CALL:
			ped.end_call()


func spawn_loose(p: Vector2, threat: Vector2, adopt: CharBody = null) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.manager = self
	ped.adopt_body = adopt
	add_child(ped)
	ped.global_position = Vector3(p.x, 0.0, p.y)
	ped._snap_feet(0.0)
	ped.speed = _rng.randf_range(1.05, 1.6)
	peds.append(ped)
	ped.panic(threat, 6.0)
	return ped


func adopt_walker(adopt: CharBody, at: Vector2, route: PackedVector2Array, leave: bool) -> Pedestrian:
	for o in peds:
		var other := o as Pedestrian
		if not is_instance_valid(other):
			continue
		var rel := at - other.pos2()
		var d := rel.length()
		if d < PED_GAP:
			var apart := rel / d if d > 0.01 else Vector2.from_angle(_rng.randf() * TAU)
			at = other.pos2() + apart * (PED_GAP + 0.05)
	var ped := Pedestrian.new()
	ped.manager = self
	ped.adopt_body = adopt
	ped.exit_on_arrive = leave
	add_child(ped)
	if adopt.get_parent() != ped:
		adopt.reparent(ped, false)
	adopt.transform = Transform3D.IDENTITY
	adopt.motion_frame = null
	ped.global_position = Vector3(at.x, 0.0, at.y)
	ped._snap_feet(0.0)
	ped.speed = _rng.randf_range(1.05, 1.5)
	ped.keep = 0.0
	peds.append(ped)
	var line := PackedVector2Array([at])
	line.append_array(route)
	ped.start_lead(line, PedNetwork.SIDEWALK, -1)
	ped._fade_in = false
	return ped


func release_ped(ped: Pedestrian) -> void:
	peds.erase(ped)
	ped.queue_free()


func _panic_around(p: Vector2, r: float, dur: float) -> void:
	for o in peds:
		var ped := o as Pedestrian
		if is_instance_valid(ped) and ped.state != Pedestrian.State.DOWN and ped.pos2().distance_to(p) < r:
			var duration := dur * _reactions.randf_range(0.8, 1.3)
			if ped.pos2().distance_squared_to(p) < 64.0:
				_pending.erase(ped.get_instance_id())
				ped.panic(p, duration)
			elif ped.state != Pedestrian.State.FLEE:
				_pending[ped.get_instance_id()] = [p, duration]
	_drain_panic()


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
		ped.wait_t = _rng.randf_range(2.0, 4.0)
		return
	var pp := ped.pos2()
	var best := net.nearest(pp, 30.0)
	if not best.is_empty() and not _can_rejoin(ped, pp, best[2]):
		best = net.nearest(pp, 30.0, int(best[0]))
		if not best.is_empty() and not _can_rejoin(ped, pp, best[2]):
			best = []
	if best.is_empty():
		ped.clear_route()
		ped.wait_t = _rng.randf_range(2.0, 4.0)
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


func _can_rejoin(ped: Pedestrian, p: Vector2, target: Vector2) -> bool:
	return _off_road_link(p, target) and (p.distance_to(target) <= 1.0 or not ped.ray_hit(p, target))


func _cleanup() -> void:
	var fp := _focus_pos()
	var vr := _view_radius()
	var keep := []
	for p in peds:
		if not is_instance_valid(p):
			continue
		var ped := p as Pedestrian
		var d := ped.pos2().distance_to(fp)
		var stale := ped.path.size() < 2 and ped.mode != Pedestrian.Mode.DOOR and ped.state == Pedestrian.State.WALK and not ped.plan_pending and d > vr and not ped.recovering_road()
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
	_near.clear()
	_near_stops.clear()
	_crossings.clear()
	for p in _stops:
		if p.distance_to(fp) <= spawn_max + STOP_RADIUS:
			_near_stops.append(p)
	var metres := 0.0
	for ei in net.edges_near(fp, spawn_max):
		var pts := net.e_pts[ei]
		if net.e_kind[ei] == PedNetwork.CROSSING:
			_crossings.append(pts[0])
			_crossings.append(pts[-1])
			continue
		var length := net.e_len[ei]
		if length < 0.2:
			continue
		var count := maxi(1, ceili(length / SPAWN_SAMPLE))
		var span := length / count
		for i in count:
			var start := i * span
			var middle := start + span * 0.5
			var p := RoadNetwork.sub_line(pts, middle, middle)[0]
			if p.distance_to(fp) > spawn_max:
				continue
			var weight := _spawn_density(p, int(net.e_kind[ei]))
			if weight > 0.0:
				_near.append([ei, start, span])
				metres += span * weight
	var weather := (1.0 - 0.6 * Atmosphere.night) * (1.0 - 0.5 * Atmosphere.rain)
	_target = clampi(ceili(metres / 60.0 * weather), 0, max_peds)


func _near_stop(p: Vector2) -> bool:
	for stop in _near_stops:
		if p.distance_squared_to(stop) < STOP_RADIUS * STOP_RADIUS:
			return true
	return false


func _spawn_density(p: Vector2, kind: int) -> float:
	var density := traffic.pedestrian_density_at(p)
	if density == 0.0 and _near_stop(p):
		density = 0.025
	return density * (PATH_SHARE if kind == PedNetwork.PATH else 1.0)


func _spawn_preference(p: Vector2) -> float:
	if _near_stop(p):
		return 1.0
	for q in _crossings:
		if p.distance_squared_to(q) < 144.0:
			return 1.0
	return 1.0 if Sight.near_building(p, 18.0) else 0.35


func _in_view(p: Vector3) -> bool:
	if camera == null or camera.is_position_behind(p):
		return false
	var rect := camera.get_viewport().get_visible_rect().grow(16.0)
	return rect.has_point(camera.unproject_position(p)) or rect.has_point(camera.unproject_position(p + Vector3.UP * 2.0))


func _pick_work(p: Vector2) -> Pedestrian.Work:
	if Atmosphere.night > 0.35 or Atmosphere.rain > 0.6 or _rng.randf() > work_share:
		return Pedestrian.Work.NONE
	if traffic.pedestrian_density_at(p) < work_min_density:
		return Pedestrian.Work.NONE
	var workers := 0
	for c in get_children():
		var ped := c as Pedestrian
		if ped and ped.work != Pedestrian.Work.NONE:
			workers += 1
	if workers >= work_max:
		return Pedestrian.Work.NONE
	var w :=Pedestrian.Work.SWEEP if _rng.randf() < 0.55 else Pedestrian.Work.LITTER
	if not LookPool.available(LookPool.Mode.TINTED, Pedestrian.vest_color(w)):
		return Pedestrian.Work.NONE
	return w


func release_seat(key: Vector3i) -> void:
	_seats.erase(key)


func find_free_seat(p: Vector2, radius: float) -> Array:
	var best: Array = []
	var best_d := radius * radius
	var cs := streamer.chunk_size
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var chunk := streamer.chunk_at(Vector3(p.x + dx * cs, 0.0, p.y + dz * cs))
			if chunk == null:
				continue
			var b := chunk.benches
			for i in range(0, b.size(), 3):
				var bp := Vector2(b[i], b[i + 1])
				var yaw := b[i + 2]
				var ax := Vector2(cos(yaw), -sin(yaw))
				var back := Vector2(sin(yaw), cos(yaw))
				for side in 2:
					var key := Vector3i(roundi(bp.x * 10.0), roundi(bp.y * 10.0), side)
					if _seats.has(key):
						continue
					var seat := bp + ax * (-0.4 if side == 0 else 0.4) + back * 0.06
					var d := seat.distance_squared_to(p)
					if d < best_d:
						best_d = d
						best = [key, seat, yaw]
	return best


func take_seat(key: Vector3i) -> bool:
	if _seats.has(key):
		return false
	_seats[key] = true
	return true


func try_bench(ped: Pedestrian) -> bool:
	var chance := bench_share * (1.0 - 0.9 * smoothstep(0.3, 0.7, Atmosphere.night)) * (1.0 - clampf(Atmosphere.rain * 3.0, 0.0, 1.0))
	if chance <= 0.0 or _rng.randf() > chance:
		return false
	var p := ped.pos2()
	var cs := streamer.chunk_size
	var cand: Array = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var chunk := streamer.chunk_at(Vector3(p.x + dx * cs, 0.0, p.y + dz * cs))
			if chunk == null:
				continue
			var b := chunk.benches
			for i in range(0, b.size(), 3):
				var bp := Vector2(b[i], b[i + 1])
				if bp.distance_squared_to(p) > BENCH_RANGE * BENCH_RANGE:
					continue
				var yaw := b[i + 2]
				var ax := Vector2(cos(yaw), -sin(yaw))
				var back := Vector2(sin(yaw), cos(yaw))
				for side in 2:
					var key := Vector3i(roundi(bp.x * 10.0), roundi(bp.y * 10.0), side)
					if not _seats.has(key):
						cand.append([key, bp + ax * (-0.4 if side == 0 else 0.4) + back * 0.06, yaw])
	cand.shuffle()
	for c in cand.slice(0, 3):
		var seat: Vector2 = c[1]
		if on_road(seat) or not _off_road_link(p, seat) or ped.ray_hit(p, seat):
			continue
		_seats[c[0]] = true
		ped.go_sit(c[0], seat, c[2])
		return true
	return false


func talk_spot_ok(p: Vector2) -> bool:
	if on_road(p) or not Sight.clear_at(p, 0.5) or Terrain.water_depth(p.x, p.y) > 0.0:
		return false
	for off: Vector2 in [Vector2(0.6, 0.0), Vector2(-0.6, 0.0), Vector2(0.0, 0.6), Vector2(0.0, -0.6)]:
		if on_road(p + off):
			return false
	var surface := String(streamer.surface_at(Vector3(p.x, 0.0, p.y)).get("name", ""))
	if surface == "field" or surface == "forest":
		return false
	return not net.nearest(p, 9.0).is_empty() or Sight.near_building(p, 10.0)


func _crowded(p: Vector2, gap: float) -> bool:
	for o in peds:
		if is_instance_valid(o) and (o as Pedestrian).pos2().distance_squared_to(p) < gap * gap:
			return true
	return false


func _open_line(a: Vector2, b: Vector2) -> bool:
	if not _off_road_link(a, b):
		return false
	var space := get_world_3d().direct_space_state
	return GroundClear.blocked_ray(space, a, b, Terrain.height(a.x, a.y) + 0.6).is_empty()


func lawn_near(p: Vector2, rmin: float, rmax: float) -> Vector2:
	for attempt in 8:
		var q := p + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(rmin, rmax)
		if talk_spot_ok(q) and _open_line(p, q):
			return q
	return Vector2.INF


func _chat_spots(centre: Vector2, n: int) -> Array[Vector2]:
	var base := _rng.randf() * TAU
	var spots: Array[Vector2] = []
	for i in n:
		var q := centre + Vector2.from_angle(base + TAU * i / n) * (0.55 + 0.14 * n)
		if not talk_spot_ok(q) or _crowded(q, PED_GAP):
			return []
		spots.append(q)
	return spots


func lawn_chat(fp: Vector2) -> bool:
	for i in range(_lawn.size() - 1, -1, -1):
		var busy: Array = _lawn[i].filter(func(o: Variant) -> bool: return is_instance_valid(o) and (o as Pedestrian).reaction == Pedestrian.Reaction.WATCH)
		if busy.is_empty():
			_lawn.remove_at(i)
	if _lawn.size() >= 3 or peds.is_empty():
		return false
	var tries := 0
	var start := _rng.randi() % peds.size()
	for step in peds.size():
		if tries >= 6:
			break
		var first := peds[(start + step) % peds.size()] as Pedestrian
		if not is_instance_valid(first) or not first.available() or first.stroller or first.pos2().distance_to(fp) > 70.0:
			continue
		var group: Array = [first]
		for o in peds:
			var other := o as Pedestrian
			if group.size() < 3 and other != first and is_instance_valid(other) and other.available() and not other.stroller and other.pos2().distance_to(first.pos2()) < LAWN_REACH:
				group.append(other)
		if group.size() < 2:
			continue
		tries += 1
		var centre := Vector2.INF
		var spots: Array[Vector2] = []
		for again in 3:
			centre = lawn_near(first.pos2(), 2.5, 8.0)
			if centre != Vector2.INF:
				spots = _chat_spots(centre, group.size())
			if not spots.is_empty():
				break
		if spots.is_empty():
			continue
		var dur := _rng.randf_range(12.0, 35.0)
		var sent: Array = []
		for k in group.size():
			var ped := group[k] as Pedestrian
			if _open_line(ped.pos2(), spots[k]):
				ped.react(Pedestrian.Reaction.WATCH, spots[k], centre, dur)
				sent.append(ped)
		if sent.size() > 1:
			_lawn.append(sent)
			return true
		for ped: Pedestrian in sent:
			ped.timer = 0.0
	return false


func _lawn_step(delta: float) -> void:
	_lawn_t -= delta
	if _lawn_t > 0.0 or not net_ok or InteriorState.active:
		return
	_lawn_t = _rng.randf_range(3.0, 7.0)
	if Atmosphere.rain > 0.3 or Atmosphere.night > 0.6 or _rng.randf() > chat_share * 3.0:
		return
	lawn_chat(_focus_pos())


func _spawn_chat(p: Vector2) -> bool:
	var n := 3 if _rng.randf() < 0.35 else 2
	var centre := p
	if _rng.randf() < 0.6:
		var lawn := lawn_near(p, 2.0, 6.0)
		if lawn != Vector2.INF:
			centre = lawn
	var spots := _chat_spots(centre, n)
	if spots.is_empty():
		return false
	var dur := _rng.randf_range(20.0, 60.0)
	for q in spots:
		var ped := Pedestrian.new()
		ped.manager = self
		add_child(ped)
		ped.global_position = Terrain.at2(q)
		ped._snap_feet(0.0)
		ped.speed = _rng.randf_range(1.05, 1.6)
		ped.start_chat(centre, dur + _rng.randf_range(-4.0, 4.0))
		peds.append(ped)
	return true


func _spawn_buddy(lead: Pedestrian, ei: int, d: float, fwd: bool) -> void:
	if not LookPool.available(LookPool.Mode.RANDOM):
		return
	var ln := net.e_len[ei]
	var back := clampf(d + (-0.9 if fwd else 0.9), 0.1, ln - 0.1)
	if absf(back - d) < 0.5:
		return
	var p := RoadNetwork.sub_line(net.e_pts[ei], back, back)[0]
	if on_road(p) or Sight.inside_building(p):
		return
	var b := Pedestrian.new()
	b.manager = self
	add_child(b)
	b.global_position = Terrain.at2(p)
	b._snap_feet(0.0)
	b.speed = lead.speed
	b._speed_k = lead._speed_k
	b.leader = lead
	lead.buddy = b
	b.start_lead(_lead_along(ei, back, fwd), net.e_kind[ei], net.e_b[ei] if fwd else net.e_a[ei])
	peds.append(b)


func _chat_ok(p: Vector2) -> bool:
	if Atmosphere.rain > 0.3 or Atmosphere.night > 0.6 or _rng.randf() > chat_share:
		return false
	return traffic.pedestrian_density_at(p) >= chat_min_density


func _spawn_some() -> void:
	if not net_ok:
		return
	var fp := _focus_pos()
	var filling := _fill.step(fp, 0.134, streamer.is_area_loaded(focus.global_position))
	_refresh_near(fp)
	var alive := 0
	for p in peds:
		if is_instance_valid(p) and (p as Pedestrian).state != Pedestrian.State.DOWN:
			alive += 1
	if alive >= _target or _near.is_empty() or not LookPool.available(LookPool.Mode.RANDOM):
		return
	var vr := FILL_GAP if filling else _view_radius()
	for attempt in 16:
		var sample: Array = _near[_rng.randi() % _near.size()]
		var ei: int = sample[0]
		var ln := net.e_len[ei]
		var d := clampf(float(sample[1]) + _rng.randf() * float(sample[2]), 0.1, ln - 0.1)
		var p := RoadNetwork.sub_line(net.e_pts[ei], d, d)[0]
		var dist := p.distance_to(fp)
		if dist < vr * 0.9 or dist > spawn_max:
			continue
		var kind := net.e_kind[ei]
		var chance := _spawn_density(p, kind) * minf(float(sample[2]) / SPAWN_SAMPLE, 1.0) / 2.4
		if _rng.randf() > chance or on_road(p) or Sight.inside_building(p) or _crowded(p, 1.2):
			continue
		var position := Terrain.at2(p)
		if (not filling and _in_view(position)) or _rng.randf() > _spawn_preference(p):
			continue
		if _chat_ok(p) and _spawn_chat(p):
			return
		var ped := Pedestrian.new()
		ped.manager = self
		ped.work = _pick_work(p)
		add_child(ped)
		ped.global_position = position
		ped._snap_feet(0.0)
		ped.speed = _rng.randf_range(1.05, 1.6) if ped.work == Pedestrian.Work.NONE else _rng.randf_range(0.75, 0.95)
		ped.stroller = ped.work == Pedestrian.Work.NONE and _rng.randf() < (0.4 if net.e_kind[ei] == PedNetwork.PATH else 0.18)
		var fwd := _rng.randf() < 0.5
		ped.start_lead(_lead_along(ei, d, fwd), net.e_kind[ei], net.e_b[ei] if fwd else net.e_a[ei])
		peds.append(ped)
		request_plan(ped, false)
		if not ped.stroller and ped.work == Pedestrian.Work.NONE and _rng.randf() < pair_share:
			_spawn_buddy(ped, ei, d, fwd)
		return


func _impact(strength: float, vehicle: Vehicle) -> void:
	if strength >= 1.6:
		CharEvents.emit(vehicle.global_position, 24.0, CharEvents.Kind.CRASH)


func _drain_panic() -> void:
	if _pending.is_empty():
		return
	for key: int in _pending.keys():
		if _rays <= 0:
			break
		var data: Array = _pending[key]
		_pending.erase(key)
		if not is_instance_id_valid(key):
			continue
		var ped := instance_from_id(key) as Pedestrian
		if ped != null and clear_step(ped, data[0]):
			ped.panic(data[0], data[1])


func clear_step(ped: Pedestrian, point: Vector2) -> bool:
	if _rays <= 0:
		return false
	_rays -= 1
	return not ped._world_ray(ped.pos2(), point, 1.2)


func _escape_plan(ped: Pedestrian) -> void:
	var p := ped.pos2()
	var near := net.nearest(p, 8.0)
	if near.is_empty():
		return
	var edge: int = near[0]
	if net.e_kind[edge] == PedNetwork.CROSSING:
		return
	var start := net.e_a[edge]
	if (net.nodes[net.e_b[edge]] - net.nodes[start]).dot(ped._away) > 0.0:
		start = net.e_b[edge]
	var goal := -1
	var best := 0.0
	for i in 5:
		var candidate := net.random_goal(start, 15.0, 65.0, _reactions, false)
		if candidate >= 0:
			var score := (net.nodes[candidate] - net.nodes[start]).dot(ped._away)
			if score > best:
				best = score
				goal = candidate
	if goal < 0:
		return
	var route := net.route(start, goal, ped.path_mult(), CROSS_PEN, edge, 600)
	if route.is_empty():
		return
	ped.escape_path = _lead_along(edge, near[1], start == net.e_b[edge])
	for step in route:
		if net.e_kind[step >> 1] == PedNetwork.CROSSING:
			break
		ped.escape_path.append_array(net.step_points(step))
	ped.escape_index = 0


func _encounter(a: Pedestrian, b: Pedestrian, dir: Vector2) -> void:
	if a.social_until > _time or b.social_until > _time or not a.available() or not b.available():
		return
	if a.heading().dot(dir) < 0.7 or b.heading().dot(dir) > -0.7 or a.heading().dot(b.heading()) > -0.75:
		return
	a.social_until = _time + 18.0
	b.social_until = a.social_until
	var chance := 0.003 if Atmosphere.night > 0.6 else 0.03
	if Atmosphere.rain <= 0.3 and minf(a.body.look.friendly, b.body.look.friendly) > 0.4 and _reactions.randf() < chance and clear_step(a, b.pos2()):
		var duration := _reactions.randf_range(5.0, 15.0)
		a.meet(b, duration, true)
		b.meet(a, duration, false)
	elif _reactions.randf() < 0.1:
		a.body.look_at_node(b, 1.2)
		b.body.look_at_node(a, 1.2)
		a.body.play(CharBody.Gesture.WAVE, 1.0)
		b.body.play(CharBody.Gesture.NOD, 0.8)


func _stimuli(walkers: Array[Pedestrian]) -> void:
	var player := focus as Player
	var origin := _walker_pos()
	var armed := origin.is_finite() and player.aiming and WeaponDefs.kind_of(player.inventory.current) == WeaponDefs.Kind.GUN
	var aim := origin.direction_to(Vector2(player.aim_point.x, player.aim_point.z)) if armed else Vector2.ZERO
	if _last_event != CharEvents.serial:
		for event: Array in CharEvents.events:
			if event[5] > _last_event and event[2] == CharEvents.Kind.HORN and Time.get_ticks_msec() * 0.001 - float(event[3]) < 0.5:
				_horn(event[0])
		_last_event = CharEvents.serial
	for obj in peds:
		var ped := obj as Pedestrian
		if not is_instance_valid(ped):
			continue
		if armed and (ped.state == Pedestrian.State.WALK or ped.state == Pedestrian.State.REACT) and origin.distance_squared_to(ped.pos2()) <= 144.0 and origin.direction_to(ped.pos2()).dot(aim) >= 0.9063:
			if ped.reaction != Pedestrian.Reaction.AIM and not clear_step(ped, origin):
				continue
			ped.aimed_at(origin)
		if ped.state == Pedestrian.State.FLEE and ped.generation < 2 and _rays > 0:
			_spread(ped, walkers)
	_incident_tick -= 0.1
	if _incident_tick > 0.0:
		return
	_incident_tick = 0.5
	CharEvents.prune(Time.get_ticks_msec() * 0.001)
	var seen := {}
	for body: CharBody in CharBody.downed:
		if is_instance_valid(body):
			var id := body.get_instance_id()
			seen[id] = true
			if not _seen_bodies.has(id):
				CharEvents.incident(body.ground_pos(), CharEvents.Kind.BODY)
	_seen_bodies = seen
	for ped in walkers:
		if not ped.exposed():
			ped.rain_checked = false
		elif not ped.rain_checked and _rays >= 8 and ped.available():
			ped.rain_checked = true
			if _reactions.randf() < 0.15:
				_shelter(ped)
		if not CharEvents.incidents.is_empty() and _rays > 0 and ped.available() and ped.body.look.curiosity >= 0.55:
			_watch(ped)


func _spread(source: Pedestrian, walkers: Array[Pedestrian]) -> void:
	var p := source.pos2()
	var cx := floori(p.x / CROWD_R)
	var cz := floori(p.y / CROWD_R)
	for x in range(cx - 3, cx + 4):
		for z in range(cz - 3, cz + 4):
			for i: int in _grid.get(_cell_key(x, z), []):
				var ped := walkers[i]
				if _rays <= 0:
					return
				if ped.state != Pedestrian.State.WALK or ped.panic_delay > 0.0 or ped.panic_cooldown > 0.0:
					continue
				if ped.pos2().distance_squared_to(p) <= 100.0 and clear_step(ped, p):
					ped.panic_origin = p
					ped.generation = source.generation + 1
					ped.panic_delay = _reactions.randf_range(0.3, 1.0)


func _watch(ped: Pedestrian) -> void:
	var p := ped.pos2()
	for item in CharEvents.incidents:
		if item.closed or item.slots == 31 or p.distance_squared_to(item.centre) > 1600.0 or ped.get_instance_id() in item.visitors:
			continue
		var first := roundi((p - item.centre).angle() * 5.0 / TAU)
		for offset: int in [0, 1, -1, 2, -2]:
			var slot := posmod(first + offset, 5)
			if item.slots & (1 << slot):
				continue
			var target := item.centre + Vector2.from_angle(slot * TAU / 5.0) * (4.5 + ped.body.look.curiosity * 2.0)
			if _rays <= 0:
				return
			if not on_road(target) and clear_step(ped, target) and _off_road_link(p, target):
				if _rays <= 0:
					return
				_rays -= 1
				if ped._world_ray(target, item.centre, 1.2):
					continue
				item.visitors.append(ped.get_instance_id())
				item.slots |= 1 << slot
				ped.react(Pedestrian.Reaction.WATCH, target, item.centre, _reactions.randf_range(10.0, 25.0))
				return


func _shelter(ped: Pedestrian) -> void:
	var space := get_world_3d().direct_space_state
	var start := ped.global_position + Vector3.UP * 1.4
	var best := 10.0
	var target := Vector2.INF
	for i in 8:
		var dir := Vector2.from_angle(i * TAU / 8.0)
		var end := start + Vector3(dir.x, 0, dir.y) * best
		_rays -= 1
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, end, 1))
		if hit.is_empty():
			continue
		var distance := start.distance_to(hit.position)
		var point := ped.pos2() + dir * (distance - 0.65)
		if distance > 0.65 and absf(hit.normal.y) < 0.25 and _off_road_link(ped.pos2(), point):
			best = distance
			target = point
	if target.is_finite():
		ped.react(Pedestrian.Reaction.SHELTER, target, ped.pos2(), _reactions.randf_range(30.0, 60.0))


func _horn(at: Vector3) -> void:
	for car: Array in _cars:
		var vehicle := car[0] as Vehicle
		if not is_instance_valid(vehicle) or vehicle.global_position.distance_to(at) > 4.0:
			continue
		var f := vehicle.forward()
		var forward := Vector2(f.x, f.z).normalized()
		for ped: Pedestrian in peds:
			if not is_instance_valid(ped) or ped.state not in [Pedestrian.State.WALK, Pedestrian.State.REACT]:
				continue
			var rel := ped.pos2() - Vector2(at.x, at.z)
			if rel.length_squared() <= 100.0 and forward.dot(rel.normalized()) > 0.65:
				var side := forward.orthogonal()
				ped.dodge(side if side.dot(rel) >= 0.0 else -side, 0.7)
				if ped.body.look.nervous < 0.35:
					ped.body.play(CharBody.Gesture.FIST, 1.4)
		return
