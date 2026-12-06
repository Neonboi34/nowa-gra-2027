extends SceneTree

const SPOTS := [Vector2(12338, -2866), Vector2(12252, -2900)]

var streamer: WorldStreamer
var tm: TrafficManager
var pk: ParkingManager
var focus: Node3D
var started := false
var t := 0.0
var frame := 0
var secs := 120.0
var hits: Array = []
var cte := {"straight": [0, 0.0, 0.0], "bend": [0, 0.0, 0.0], "turn": [0, 0.0, 0.0]}
var trail := {}
var dump := ""
var do_sweep := true
var last_hit := {}
var edge_n := 0
var edge_off := 0
var speed_sum := 0.0
var speed_n := 0
var still := {}
var still_worst := 0.0
var km := 0.0
var overlap_n := 0
var hidden := false
var bus: Vehicle
var use_bus := false
var _bus_d := 0.0
var bus_cte := [0, 0.0, 0.0]


func _init() -> void:
	var at: Vector2 = SPOTS[0]
	var seed_v := 7027
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--spot="):
			at = SPOTS[int(a.substr(7))]
		elif a.begins_with("--at="):
			var q := a.substr(5).split(",")
			at = Vector2(float(q[0]), float(q[1]))
		elif a.begins_with("--secs="):
			secs = float(a.substr(7))
		elif a.begins_with("--seed="):
			seed_v = int(a.substr(7))
		elif a.begins_with("--dump="):
			dump = a.substr(7)
		elif a == "--hidden":
			hidden = true
		elif a == "--bus":
			use_bus = true
		elif a == "--nosweep":
			do_sweep = false
	seed(seed_v)
	streamer = WorldStreamer.new()
	root.add_child(streamer)
	streamer.load_region("res://data/worlds/normal/podlasie_south")
	focus = Node3D.new()
	root.add_child(focus)
	focus.position = Vector3(at.x, 0, at.y)
	tm = TrafficManager.new()
	root.add_child(tm)
	tm.setup(streamer, focus, null)
	tm._rng.seed = seed_v
	tm.enabled = false
	if use_bus:
		_make_bus()
	pk = ParkingManager.new()
	root.add_child(pk)
	pk.setup(streamer, focus, null)
	tm.car_spawned.connect(func(v: Vehicle) -> void: v.impact.connect(_on_impact.bind(v)))


func _on_impact(dv: float, v: Vehicle) -> void:
	var key := v.get_instance_id()
	if t - float(last_hit.get(key, -9.0)) < 1.0:
		return
	last_hit[key] = t
	if v.driver is RouteDriver:
		var br := v.driver as RouteDriver
		var bf := br.heading()
		var bs := PhysicsServer3D.body_get_direct_state(v.get_rid())
		var bc := bs.get_contact_collider_position(0) if bs.get_contact_count() > 0 else Vector3.ZERO
		var bo: Object = bs.get_contact_collider_object(0) if bs.get_contact_count() > 0 else null
		var bh := {"t": t, "v": "Bus", "model": "bus", "kind": "bus>" + ("car" if bo is Vehicle else "static"), "x": v.global_position.x, "z": v.global_position.z, "dv": dv, "spd": v.speed(), "zone": "-", "cte": 0.0, "ev": 0.0, "by": br._bypass_offset(br.progress + 6.0), "ot": 0.0, "kr": 0.0, "rec": br._recover_t, "why": "-",
			"cx": bc.x, "cz": bc.z, "L": v.length, "W": v.width, "fx": bf.x, "fz": bf.y, "trail": (trail.get(v.get_instance_id(), []) as Array).duplicate(), "path": []}
		var bk := br.progress - 25.0
		while bk < br.progress + 25.0:
			var bq := br.point_at(bk)
			bh["path"].append([bq.x, bq.y])
			bk += 1.0
		hits.append(bh)
		return
	var d := v.driver as TrafficDriver
	if d == null:
		return
	var st := PhysicsServer3D.body_get_direct_state(v.get_rid())
	var kind := "?"
	var cp := Vector3.ZERO
	var best := -1.0
	for i in st.get_contact_count():
		var im := st.get_contact_impulse(i).length()
		if im <= best:
			continue
		best = im
		cp = st.get_contact_collider_position(i)
		var o := st.get_contact_collider_object(i)
		if o is Vehicle:
			var ov := o as Vehicle
			kind = "parked" if ov.driver == null else "moving"
		elif o == null:
			kind = "pole/tree"
		elif o.get_parent() is WorldChunk:
			kind = "wall"
		else:
			kind = "signal"
	var f := d.heading()
	var p := Vector2(v.global_position.x, v.global_position.z)
	var rear := p - f * v.cg_to_rear
	var pp := d.point_at(d.progress)
	var pd := (d.point_at(d.progress + 0.5) - pp).normalized()
	var h := {"t": t, "v": v.name, "model": v.model, "kind": kind, "x": p.x, "z": p.y, "dv": dv, "spd": v.speed(), "cte": (rear - pp).dot(Vector2(-pd.y, pd.x)),
		"zone": _zone(d), "why": d.reason, "ev": d._evade_off, "by": d.bypass_offset(d.progress + 3.0), "ot": d._ot_off, "kr": d._kr, "rec": d._recover_t, "cx": cp.x, "cz": cp.z,
		"L": v.length, "W": v.width, "fx": f.x, "fz": f.y, "trail": (trail.get(key, []) as Array).duplicate(), "path": []}
	var k := d.progress - 25.0
	while k < d.progress + 25.0:
		var q := d.point_at(maxf(k, 0.0))
		h["path"].append([q.x, q.y])
		k += 1.0
	hits.append(h)


func _make_bus() -> void:
	bus = VehicleFactory.city_bus(Color(0.85, 0.72, 0.1))
	bus.name = "Bus"
	var rd := RouteDriver.new()
	rd.setup(bus, streamer.region["bus_routes"][0])
	rd.attach_traffic(tm)
	bus.driver = rd
	var keep := focus.position
	_bus_start(rd, Vector2(keep.x, keep.z))


func _bus_start(rd: RouteDriver, fp: Vector2) -> void:
	var best := 0.0
	var bd := INF
	var k := 0.0
	while k < rd.total_len:
		var dd := rd.point_at(k).distance_to(fp)
		if dd < bd:
			bd = dd
			best = k
		k += 5.0
	_bus_d = maxf(best - 80.0, 0.0)
	var p0 := rd.point_at(_bus_d)
	focus.position = Vector3(p0.x, 0, p0.y)


func _add_bus() -> void:
	var rd := bus.driver as RouteDriver
	var best := _bus_d
	root.add_child(bus)
	var p := rd.point_at(best)
	var dir := (rd.point_at(best + 4.0) - p).normalized()
	bus.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
	bus.add_child(rd)
	bus.driver = rd
	rd.progress = best
	while rd.next_stop < rd.stops.size() and float(rd.stops[rd.next_stop]["d"]) < best + 10.0:
		rd.next_stop += 1
	bus.impact.connect(_on_impact.bind(bus))
	print("bus at ", p)


func _zone(d: TrafficDriver) -> String:
	var ang := 0.0
	for k in [-2.0, 2.0, 6.0]:
		var a := d.point_at(d.progress + k - 3.0)
		var b := d.point_at(d.progress + k)
		var c := d.point_at(d.progress + k + 3.0)
		ang = maxf(ang, absf((b - a).angle_to(c - b)))
	return "turn" if ang > 0.25 else ("bend" if ang > 0.06 else "straight")


func _sweep() -> void:
	var space := root.world_3d.direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := BoxShape3D.new()
	q.shape = sh
	q.collision_mask = 1
	sh.size = Vector3(60, 2.0, 60)
	q.transform = Transform3D(Basis(), focus.position + Vector3(0, Terrain.height(focus.position.x, focus.position.z) + 1.0, 0))
	print("SWEEP control hits near focus: %d" % space.intersect_shape(q, 32).size())
	var fp := Vector2(focus.position.x, focus.position.z)
	for cls in 4:
		var n := 0
		var bad := {}
		var bad_n := 0
		for ei in streamer.edges_near(fp, 200.0):
			if not tm.net.is_drivable(ei):
				continue
			for lane in [ei * 2, ei * 2 + 1]:
				if not tm.net.lane_allowed(lane) or tm.net.trapped.has(lane) or tm.net.is_stub(lane):
					continue
				var pts := tm.net.lane_points(lane)
				if pts[0].distance_to(fp) > 190.0:
					continue
				var line := RoadNetwork.sub_line(pts, 2.0, RoadNetwork.line_length(pts) - TurnPaths.FRONT[cls] - 1.0)
				n += 1
				var r := _sweep_line(space, q, sh, line, cls)
				if r != Vector2.INF:
					bad_n += 1
					bad["lane %d w=%.1f" % [lane, float(tm.net.edges[ei]["w"])]] = r
				for nxt in tm.net.continuations(lane):
					if tm.net.trapped.has(nxt) or tm.net.is_stub(nxt):
						continue
					var tr := tm.net.turns.turn(lane, [], nxt, cls)
					n += 1
					r = _sweep_line(space, q, sh, tr["pts"], cls)
					if r != Vector2.INF:
						bad_n += 1
						bad["turn %d>%d cost %.2f" % [lane, nxt, float(tr["cost"])]] = r
		print("SWEEP_TOTAL cls %d paths %d blocked %d" % [cls, n, bad_n])
		if cls < 2:
			for k in bad:
				print("SWEEP ", cls, " ", k, " ", bad[k])


func _sweep_line(space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D, sh: BoxShape3D, pts: PackedVector2Array, cls: int) -> Vector2:
	sh.size = Vector3(TurnPaths.HALF_W[cls] * 2.0, 0.8, TurnPaths.FRONT[cls] + 0.9)
	var ln := RoadNetwork.line_length(pts)
	var d := 0.0
	while d < ln:
		var a := RoadNetwork.sub_line(pts, maxf(d - 0.6, 0.0), minf(d + 0.6, ln))
		var dir := (a[a.size() - 1] - a[0]).normalized()
		var c := RoadNetwork.sub_line(pts, d, ln)[0] + dir * (TurnPaths.FRONT[cls] - 0.9) * 0.5
		q.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(c, 0.9))
		if not space.intersect_shape(q, 1).is_empty():
			return c
		d += 0.7
	return Vector2.INF


func _physics_process(delta: float) -> bool:
	frame += 1
	if bus != null and started:
		focus.position = bus.global_position
		streamer.update_focus(focus.position)
	Vehicle.focus = focus.position
	if not started:
		streamer.update_focus(focus.position)
		if frame > 60 and streamer.pending_count() == 0 and streamer.ready_count() == 0 and streamer._stage_queue.is_empty():
			started = true
			if use_bus:
				_add_bus()
			tm.enabled = true
			print("loaded chunks %d frame %d" % [streamer.loaded_count(), frame])
		return false
	if do_sweep and t > 1.5:
		do_sweep = false
		_sweep()
	t += delta
	if frame % 12 == 0 and bus != null and started:
		var btr: Array = trail.get(bus.get_instance_id(), [])
		var bff := (bus.driver as RouteDriver).heading()
		btr.append([bus.global_position.x, bus.global_position.z, bff.x, bff.y, bus.speed()])
		if btr.size() > 40:
			btr.pop_front()
		trail[bus.get_instance_id()] = btr
	if frame % 12 == 0:
		for c in tm.cars:
			if not is_instance_valid(c) or not (c.driver is TrafficDriver):
				continue
			var v := c as Vehicle
			v.sight_hidden = hidden
			var d := v.driver as TrafficDriver
			var f := d.heading()
			var p := Vector2(v.global_position.x, v.global_position.z)
			var tr: Array = trail.get(v.get_instance_id(), [])
			tr.append([p.x, p.y, f.x, f.y, v.speed()])
			if tr.size() > 40:
				tr.pop_front()
			trail[v.get_instance_id()] = tr
			speed_sum += absf(v.speed())
			speed_n += 1
			km += absf(v.speed()) * 0.1 / 1000.0
			if absf(v.speed()) < 0.3:
				still[v.name] = float(still.get(v.name, 0.0)) + 0.1
				still_worst = maxf(still_worst, still[v.name])
			else:
				still[v.name] = 0.0
			if v.speed() < 1.0:
				continue
			var rear := p - f * v.cg_to_rear
			var pp := d.point_at(d.progress)
			var pd := (d.point_at(d.progress + 0.5) - pp).normalized()
			var e := absf((rear - pp).dot(Vector2(-pd.y, pd.x)))
			var z: Array = cte[_zone(d)]
			z[0] += 1
			z[1] += e
			z[2] = maxf(z[2], e)
			if e > 0.6:
				overlap_n += 1
			var right := Vector2(-f.y, f.x)
			var off := false
			for cx in [-0.5, 0.5]:
				for cz in [-0.5, 0.5]:
					var q: Vector2 = p + right * cx * v.width + f * cz * v.length
					var rd := streamer.nearest_road(Vector3(q.x, 0, q.y), 20.0)
					if rd.is_empty() or float(rd["dist"]) > float(rd["edge"]["w"]) * 0.5 + 0.35:
						off = true
			edge_n += 1
			if off:
				edge_off += 1
	if t >= secs:
		_report()
		quit(0)
	return false


func _report() -> void:
	var by := {}
	for h in hits:
		var k := "%s/%s" % [h["kind"], h["zone"]]
		by[k] = int(by.get(k, 0)) + 1
		print("HIT t=%.1f %s %s %s %s at (%.1f,%.1f) dv=%.1f spd=%.1f cte=%.2f ev=%.1f by=%.1f ot=%.1f kr=%.1f rec=%.1f why=%s" % [h["t"], h["v"], h["model"], h["kind"], h["zone"], h["x"], h["z"], h["dv"], h["spd"], h["cte"], h["ev"], h["by"], h["ot"], h["kr"], h["rec"], h["why"]])
	print("BY ", by)
	for k in cte:
		print("CTE %s n=%d mean=%.2f max=%.2f" % [k, cte[k][0], cte[k][1] / maxf(cte[k][0], 1), cte[k][2]])
	print("CORNERS hits=%d km=%.2f hits_per_km=%.2f offroad=%.1f%% cte_over=%d avg_speed=%.1f km/h longest_stop=%.0fs red_runs=%d cars=%d parked=%d deadlocks=%d/%d" % [hits.size(), km, hits.size() / maxf(km, 0.01), 100.0 * edge_off / maxf(edge_n, 1), overlap_n, speed_sum / maxf(speed_n, 1) * 3.6, still_worst, tm.red_runs, tm.cars.size(), pk.cars.size(), tm.deadlocks_found, tm.deadlocks_resolved])
	if dump != "":
		var f := FileAccess.open(dump, FileAccess.WRITE)
		f.store_string(JSON.stringify(hits))
