class_name TrafficManager
extends Node3D

signal car_spawned(v: Vehicle)

const ThreatResponse := preload("res://scripts/traffic/threat_response.gd")
const FILL_GAP := 18.0
const MAST_MIN_W := 9.0
const LAMP_COLORS := [Color(0.25, 1.0, 0.35), Color(1.0, 0.78, 0.1), Color(1.0, 0.15, 0.1)]

var streamer: WorldStreamer
var net := RoadNetwork.new()
var focus: Node3D
var camera: Camera3D
var time := 0.0
var cars: Array = []
var obstacles: Array = []
var reservations: Dictionary = {}
var max_cars := 34
var spawn_max := 175.0
var despawn_dist := 240.0
var enabled := true
var red_runs := 0
var despawned_stale := 0
var routed: Array = []
var refuser: Vehicle = null
var box_occ: Dictionary = {}
var slow_list: Array = []
var deadlocks_found := 0
var deadlocks_resolved := 0
var deadlock_nudges := 0
var offscreen_despawns := 0

var _rng := RandomNumberGenerator.new()
var _mix := TrafficMix.new()
var _zones: Array = []
var _near_cls: PackedStringArray = []
var _patrols: Array = []
var _tick := 0.0
var _fill := ArrivalFill.new()
var _obs_tick := 0.0
var _lamp_t := 0.0
var _threat_tick := 0.0
var _seed := 1
var _lights: Dictionary = {}
var _near: Array = []
var _near_at := Vector2(INF, INF)
var _near_t := 0.0
var _target := 4
var _lamp_mats: Dictionary = {}
var _post_mat: StandardMaterial3D
var _state_mats: Array[StandardMaterial3D] = []
var _lens_mesh: QuadMesh
var _glow_mesh: PlaneMesh
var _ped_lens_mesh: QuadMesh
var _ped_glow_mesh: PlaneMesh
var _pole_shape: CylinderShape3D
var _box_info: Dictionary = {}
var _box_grid: Dictionary = {}
var _obs_grid: Dictionary = {}
var _res_t := 0.0
var _tokens: Array = []
var _back_shape: BoxShape3D
var _back_q: PhysicsShapeQueryParameters3D


func setup(s: WorldStreamer, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	focus = focus_node
	camera = cam
	net.setup(s.roads)
	net.turns.start_warm(s.roads)
	_mix.setup(s.region)
	_zones = s.region.get("road_zones", [])
	_rng.seed = 7027
	_post_mat = StandardMaterial3D.new()
	_post_mat.vertex_color_use_as_albedo = true
	_post_mat.roughness = 0.55
	for col: Color in LAMP_COLORS:
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = col
		_state_mats.append(sm)
	_lens_mesh = QuadMesh.new()
	_lens_mesh.size = Vector2(0.21, 0.21)
	_glow_mesh = PlaneMesh.new()
	_glow_mesh.size = Vector2(0.4, 0.34)
	_ped_lens_mesh = QuadMesh.new()
	_ped_lens_mesh.size = Vector2(0.16, 0.18)
	_ped_glow_mesh = PlaneMesh.new()
	_ped_glow_mesh.size = Vector2(0.26, 0.18)
	_pole_shape = CylinderShape3D.new()
	_pole_shape.radius = 0.15
	_pole_shape.height = 3.4
	_build_boxes()


func _exit_tree() -> void:
	if net.turns != null:
		net.turns.stop_warm()


func _physics_process(delta: float) -> void:
	time += delta


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_traffic_step(delta)
	Prof.add(&"traffic", t0)


func _traffic_step(delta: float) -> void:
	if focus == null or not enabled:
		return
	_obs_tick -= delta
	if _obs_tick <= 0.0:
		_obs_tick = 0.1
		obstacles = get_tree().get_nodes_in_group("vehicles")
		for o in get_tree().get_nodes_in_group("traffic_obstacles"):
			if (o as Node3D).visible:
				obstacles.append(o)
		_index_obstacles()
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.35
		_cleanup()
		_spawn_some()
		_update_lights()
	_scan_threats(delta)
	_res_t -= delta
	if _res_t <= 0.0:
		_res_t = 0.5
		_resolve_deadlocks(0.5)
	_lamp_t -= delta
	if _lamp_t <= 0.0:
		_lamp_t = 0.1
		_paint_lamps()
	net.turns.step_warm()


func _scan_threats(delta: float) -> void:
	var pl := focus as Player
	if pl == null or not pl.aiming or pl.vehicle != null or not pl.rifle_selected():
		return
	_threat_tick -= delta
	if _threat_tick > 0.0:
		return
	_threat_tick = 0.1
	var from := Vector2(pl.global_position.x, pl.global_position.z)
	for c in cars:
		if not is_instance_valid(c):
			continue
		var v := c as Vehicle
		var drv := v.driver as TrafficDriver
		if drv != null and not (drv is PoliceDriver) and drv.enabled and ThreatResponse.sees(v, from, pl._aim_dir):
			drv.threaten(pl)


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


func pedestrian_density_at(p: Vector2) -> float:
	return _mix.pedestrian_density(p)


func profile_at(p: Vector2, road_class := "tertiary") -> RoadProfile:
	return RoadProfile.resolve(_mix, _zones, p, road_class)


func road_class_at(p: Vector2) -> String:
	var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 60.0)
	return "tertiary" if rd.is_empty() else String(rd["edge"]["cls"])


func lane_limit(lane: int, boldness: float) -> float:
	var ei := lane >> 1
	var pts: PackedVector2Array = net.edge_pts[ei]
	var cls := String(net.edges[ei]["cls"])
	return profile_at(pts[pts.size() / 2], cls).driver_limit(cls, boldness)


func _off_road(p: Vector2, push: Vector2) -> Vector2:
	for i in 10:
		var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 16.0)
		if (rd.is_empty() or float(rd["dist"]) > float(rd["edge"]["w"]) * 0.5 + 0.8) and streamer.clear_shift(p, 0.25) == Vector2.ZERO:
			return p
		p += push * 0.5
	return Vector2(INF, INF)


func _cleanup() -> void:
	var fp := _focus_pos()
	var keep := []
	for c in cars:
		if not is_instance_valid(c):
			continue
		var v := c as Vehicle
		if focus is Player and (focus as Player).vehicle == v:
			keep.append(v)
			continue
		var d := fp.distance_to(Vector2(v.global_position.x, v.global_position.z))
		var drv := v.driver as TrafficDriver
		var stale := drv != null and (drv.wants_despawn or (not drv is HeavyUnit and v.health_ratio() < 0.85)) and d > _view_radius()
		if stale and d <= despawn_dist:
			despawned_stale += 1
		var lost := drv != null and not stale and drv.stalled_for() > 20.0 and not _on_screen(v.global_position, fp)
		if lost:
			offscreen_despawns += 1
		if d > despawn_dist or stale or lost:
			if drv:
				release_all(drv)
			v.queue_free()
			continue
		keep.append(v)
	cars = keep


func _refresh_near(fp: Vector2) -> void:
	if fp.distance_to(_near_at) < 30.0 and time - _near_t < 1.5:
		return
	_near_at = fp
	_near_t = time
	_near = []
	var road_m := 0.0
	for ei in streamer.edges_near(fp, spawn_max):
		if net.is_drivable(ei):
			_near.append(ei)
			var pts: PackedVector2Array = net.edge_pts[ei]
			for i in range(pts.size() - 1):
				if pts[i].distance_to(fp) < 150.0:
					road_m += pts[i].distance_to(pts[i + 1])
	net.turns.request_warm(_near)
	var cls := road_class_at(fp)
	var k := RoadProfile.blended_density(_mix, _zones, fp, cls, Atmosphere.night) * (1.0 - 0.15 * Atmosphere.rain)
	var profile := profile_at(fp, cls)
	_target = mini(maxi(int(road_m / 45.0 * k), 1 if profile.name == "WILD" else 2), max_cars)


func _spawn_some() -> void:
	var fp := _focus_pos()
	var filling := _fill.step(fp, 0.35, streamer.is_area_loaded(focus.global_position))
	_refresh_near(fp)
	var target := _target
	var active := 0
	for c in cars:
		if is_instance_valid(c) and c.driver is TrafficDriver and not (c.driver is PoliceDriver):
			active += 1
	if active >= target:
		return
	var near := _near
	if near.is_empty():
		return
	var vr := _view_radius()
	if filling:
		vr = FILL_GAP
	var spawned := 0
	for attempt in 24:
		if spawned >= (1 if filling else 3) or active + spawned >= target:
			break
		var ei: int = near[_rng.randi() % near.size()]
		if not net.turns.ready(ei) and active * 3 > target:
			continue
		var lane := ei * 2 + (_rng.randi() & 1)
		if not net.lane_allowed(lane) or net.trapped.has(lane):
			lane ^= 1
			if not net.lane_allowed(lane) or net.trapped.has(lane):
				continue
		var pts := net.lane_points(lane)
		var ln := RoadNetwork.line_length(pts)
		if ln < 14.0:
			continue
		var d := _rng.randf_range(4.0, ln - 6.0)
		var sub := RoadNetwork.sub_line(pts, d, d + 2.0)
		var p := sub[0]
		var dist := p.distance_to(fp)
		if dist < vr or dist > spawn_max:
			continue
		var cls := String(net.edges[ei]["cls"])
		var profile := profile_at(p, cls)
		if _occupied(p, profile.spacing):
			continue
		if _spawn_car(lane, d, p, (sub[sub.size() - 1] - p).normalized()):
			spawned += 1
			if _rng.randf() < profile.group and d > 26.0:
				var back := RoadNetwork.sub_line(pts, d - 20.0, d - 18.0)
				if back[0].distance_to(fp) >= vr and _spawn_car(lane, d - 20.0, back[0], (back[back.size() - 1] - back[0]).normalized(), 13.0):
					spawned += 1


func _occupied(p: Vector2, r: float) -> bool:
	for o in obstacles:
		if is_instance_valid(o) and Vector2(o.global_position.x, o.global_position.z).distance_to(p) < r:
			return true
	return false


func _patrol_ok() -> bool:
	if Wanted.inst != null and Wanted.inst.level > 0.0:
		return false
	var alive := []
	for c in _patrols:
		if is_instance_valid(c):
			alive.append(c)
	_patrols = alive
	return _patrols.size() < 2


func _spawn_car(lane: int, d: float, p: Vector2, dir: Vector2, room := 0.0) -> bool:
	var e: Dictionary = net.edges[lane >> 1]
	var lane_w := float(e["w"]) if int(e.get("ow", 0)) != 0 else float(e["w"]) * 0.5
	var profile := profile_at(p, String(e["cls"]))
	var area := profile.table
	var town := _mix.town_at(p)
	var riders := LookPool.available(LookPool.Mode.RANDOM)
	var pk: Dictionary = {}
	for i in 8:
		pk = _mix.pick(area, String(e["cls"]), lane_w, Atmosphere.night, riders, _rng, town)
		if pk["role"] != "police" or _patrol_ok():
			break
	if pk["role"] == "police" and not _patrol_ok():
		pk = {"model": "klin", "livery": "", "role": "traffic"}
	var police: bool = pk["role"] == "police"
	var model: String = pk["model"] if not police else "morawa"
	var clear := room if room > 0.0 else profile.spacing
	if _occupied(p, clear + float(VehicleModels.spec(model)["L"]) * 0.5):
		return false
	_seed += 1
	var car: Vehicle
	if police:
		car = VehicleFactory.police_car()
		car.name = "Patrol%d" % _seed
	else:
		car = VehicleFactory.make(model, _rng, pk["livery"])
		car.name = "Traffic%d" % _seed
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
	car.reset_physics_interpolation()
	car.surface_query = streamer.surface_at
	var drv: TrafficDriver
	if police:
		var pd := PoliceDriver.new()
		pd.target = focus as Player
		drv = pd
		_patrols.append(car)
	else:
		drv = TrafficDriver.new()
	drv.name = "Driver"
	car.add_child(drv)
	drv.setup(car, net, self, lane, d, _seed * 7919)
	if pk["role"] == "ambulance_call":
		car.siren = true
		drv.aggression *= 1.3
	car.driver = drv
	var v0 := minf(minf(drv.speed_limit_of(lane) * 0.6, 12.0), car.ai_vmax)
	car.linear_velocity = Vector3(dir.x, 0, dir.y) * v0
	cars.append(car)
	obstacles.append(car)
	car_spawned.emit(car)
	return true


func spawn_police(target: Player, heavy_unit := false) -> Vehicle:
	var fp := _focus_pos()
	var vr := _view_radius()
	var near := _near
	if near.is_empty():
		return null
	var min_dist := 45.0 if heavy_unit else vr + 10.0
	var max_dist := minf(spawn_max, 95.0) if heavy_unit else spawn_max
	for attempt in 30:
		var ei: int = near[_rng.randi() % near.size()]
		var lane := ei * 2 + (_rng.randi() & 1)
		if not net.lane_allowed(lane) or net.trapped.has(lane):
			lane ^= 1
			if not net.lane_allowed(lane) or net.trapped.has(lane):
				continue
		var pts := net.lane_points(lane)
		var ln := RoadNetwork.line_length(pts)
		if ln < 14.0:
			continue
		var d := _rng.randf_range(4.0, ln - 6.0)
		var sub := RoadNetwork.sub_line(pts, d, d + 2.0)
		var p := sub[0]
		var dist := p.distance_to(fp)
		if dist < min_dist or dist > max_dist or _occupied(p, 12.0):
			continue
		if not streamer.is_area_loaded(Vector3(p.x, 0, p.y)):
			continue
		var dir := (sub[sub.size() - 1] - p).normalized()
		_seed += 1
		var car := HeavyUnit.make_car(_rng) if heavy_unit else VehicleFactory.police_car()
		car.name = ("Tank%d" if heavy_unit else "Police%d") % _seed
		add_child(car)
		car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
		car.surface_query = streamer.surface_at
		var drv: PoliceDriver = HeavyUnit.new() if heavy_unit else PoliceDriver.new()
		drv.name = "Driver"
		drv.target = target
		car.add_child(drv)
		drv.setup(car, net, self, lane, d, _seed * 7919)
		car.driver = drv
		if drv is HeavyUnit:
			(drv as HeavyUnit).fit_tank()
		car.linear_velocity = Vector3(dir.x, 0, dir.y) * 8.0
		cars.append(car)
		obstacles.append(car)
		car_spawned.emit(car)
		return car
	return null


func spawn_parked_police(pos: Vector3, yaw: float) -> Vehicle:
	_seed += 1
	var car := VehicleFactory.police_car()
	car.name = "Roadblock%d" % _seed
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), Terrain.at(pos))
	car.surface_query = streamer.surface_at
	car.handbrake = true
	car.siren = true
	cars.append(car)
	obstacles.append(car)
	car_spawned.emit(car)
	return car


func _on_screen(p: Vector3, fp: Vector2) -> bool:
	if camera == null:
		return Vector2(p.x, p.z).distance_to(fp) < _view_radius() + 15.0
	var rect := camera.get_viewport().get_visible_rect()
	for o in [Vector2.ZERO, Vector2(15, 0), Vector2(-15, 0), Vector2(0, 15), Vector2(0, -15), Vector2(11, 11), Vector2(-11, 11), Vector2(11, -11), Vector2(-11, -11)]:
		var q := Vector3(p.x + o.x, p.y, p.z + o.y)
		if not camera.is_position_behind(q) and rect.has_point(camera.unproject_position(q)):
			return true
	return false


func register_routed(v: Vehicle) -> void:
	if not routed.has(v):
		routed.append(v)


func _build_boxes() -> void:
	_box_info.clear()
	_box_grid.clear()
	for root in net.cluster_members:
		var members: Array = net.cluster_members[root]
		var c := Vector2.ZERO
		for m in members:
			c += net.nodes[m]
		c /= float(members.size())
		var r := 0.0
		for m in members:
			r = maxf(r, net.nodes[m].distance_to(c) + net.jr[m])
		_box_info[root] = [c, r]
		var key := Vector2i(floori(c.x / 64.0), floori(c.y / 64.0))
		if not _box_grid.has(key):
			_box_grid[key] = []
		_box_grid[key].append(root)


func box_info(root: int) -> Array:
	return _box_info.get(root, [net.nodes[root], 8.0])


func box_of(p: Vector2) -> int:
	var cx := floori(p.x / 64.0)
	var cy := floori(p.y / 64.0)
	for ix in range(cx - 1, cx + 2):
		for iy in range(cy - 1, cy + 2):
			var lst: Array = _box_grid.get(Vector2i(ix, iy), [])
			for root in lst:
				var info: Array = _box_info[root]
				if p.distance_squared_to(info[0]) < info[1] * info[1]:
					return root
	return -1


func _index_obstacles() -> void:
	_obs_grid.clear()
	slow_list = []
	box_occ = {}
	for o in obstacles:
		if not is_instance_valid(o):
			continue
		var p3: Vector3 = (o as Node3D).global_position
		var key := Vector2i(floori(p3.x / 48.0), floori(p3.z / 48.0))
		var cell: Array = _obs_grid.get(key, [])
		if cell.is_empty():
			_obs_grid[key] = cell
		cell.append(o)
		if o is Vehicle:
			var v := o as Vehicle
			if absf(v.speed()) < 3.0:
				var p := Vector2(p3.x, p3.z)
				var f3 := v.forward()
				var fd := Vector2(f3.x, f3.z).normalized() * maxf(v.length * 0.5 - v.width * 0.5, 0.0)
				slow_list.append([p - fd, p + fd, v])
				var root := box_of(p)
				if root >= 0:
					if not box_occ.has(root):
						box_occ[root] = []
					box_occ[root].append(v)


func near_obstacles(p: Vector2, r: float) -> Array:
	var out := []
	for ix in range(floori((p.x - r) / 48.0), floori((p.x + r) / 48.0) + 1):
		for iy in range(floori((p.y - r) / 48.0), floori((p.y + r) / 48.0) + 1):
			var cell: Array = _obs_grid.get(Vector2i(ix, iy), [])
			if not cell.is_empty():
				out.append_array(cell)
	return out


func box_conflict(node: int, samples: PackedVector2Array, half_w: float, me: Vehicle) -> Vehicle:
	var occ: Array = box_occ.get(node, [])
	for v in occ:
		if v == me or not is_instance_valid(v):
			continue
		var ov := v as Vehicle
		var f3 := ov.forward()
		var f := Vector2(f3.x, f3.z).normalized()
		var c := Vector2(ov.global_position.x, ov.global_position.z)
		var hl := maxf(ov.length * 0.5 - ov.width * 0.5, 0.0)
		var lim := half_w + ov.width * 0.5 + 0.8
		var a := c - f * hl
		var b := c + f * hl
		for sp in samples:
			if Geometry2D.get_closest_point_to_segment(sp, a, b).distance_to(sp) < lim:
				return ov
	return null


func room_blocked(samples: PackedVector2Array, half_w: float, me: Vehicle) -> Vehicle:
	for e in slow_list:
		var vo: Variant = e[2]
		if not is_instance_valid(vo) or vo == me:
			continue
		var v := vo as Vehicle
		if v.driver == null:
			continue
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var lim := half_w + v.width * 0.5 + 0.4
		for sp in samples:
			if Geometry2D.get_closest_point_to_segment(sp, a, b).distance_to(sp) < lim:
				return v
	return null


func driver_of(v: Variant) -> Object:
	if not is_instance_valid(v) or not (v is Vehicle):
		return null
	var d: Object = (v as Vehicle).driver
	if d is TrafficDriver or d is RouteDriver:
		return d
	return null


func free_behind(v: Vehicle, depth := 5.0) -> bool:
	if _back_q == null:
		_back_shape = BoxShape3D.new()
		_back_q = PhysicsShapeQueryParameters3D.new()
		_back_q.shape = _back_shape
		_back_q.collision_mask = 1 | 2
	var f3 := v.forward()
	var f := Vector2(f3.x, f3.z).normalized()
	var c := Vector2(v.global_position.x, v.global_position.z) - f * (v.length * 0.5 + 0.2 + depth * 0.5)
	_back_shape.size = Vector3(v.width + 0.3, 1.0, depth)
	_back_q.transform = Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.y)), Terrain.at2(c, 0.8))
	_back_q.exclude = [v.get_rid()]
	return v.get_world_3d().direct_space_state.intersect_shape(_back_q, 1).is_empty()


func in_box(v: Vehicle) -> bool:
	var root := box_of(Vector2(v.global_position.x, v.global_position.z))
	return root >= 0 and box_occ.has(root) and (box_occ[root] as Array).has(v)


func _resolve_deadlocks(dt: float) -> void:
	var live := []
	for tk in _tokens:
		var holder: Object = tk["holder"] if is_instance_valid(tk["holder"]) else null
		if holder == null or not is_instance_valid(holder) or holder.vehicle == null:
			continue
		var hp := Vector2(holder.vehicle.global_position.x, holder.vehicle.global_position.z)
		if hp.distance_to(tk["last"]) < 0.15:
			tk["still"] += dt
		else:
			tk["still"] = 0.0
		tk["last"] = hp
		if tk["still"] >= 3.0 and not tk["rev"]:
			tk["rev"] = true
			tk["end"] = float(tk["end"]) + 4.0
			holder.grant_pass(tk["ids"], 4.0)
			for m in tk["members"]:
				if m != holder and is_instance_valid(m) and m.vehicle != null and free_behind(m.vehicle):
					m.request_reverse(1.8)
		if time > float(tk["end"]):
			if hp.distance_to(tk["start"]) >= 4.0:
				deadlocks_resolved += 1
			continue
		live.append(tk)
	_tokens = live
	var pool: Array = []
	for c in cars:
		if is_instance_valid(c):
			pool.append(c)
	for c in routed:
		if is_instance_valid(c):
			pool.append(c)
	for c in pool:
		var d: Object = driver_of(c)
		if d == null or d.stopped_t < 4.0 or d.pass_active() or d.blocked_by == null:
			continue
		var members: Array = [d]
		var cur: Object = d
		var cycle := false
		for step in 6:
			var nd: Object = driver_of(cur.blocked_by)
			if nd == null or nd.stopped_t < 4.0:
				break
			if nd == d:
				cycle = true
				break
			if members.has(nd):
				break
			members.append(nd)
			cur = nd
			if nd.blocked_by == null:
				break
		if cycle:
			_break_cycle(members)
		elif d.stopped_t > 15.0:
			var tail: Object = members[members.size() - 1]
			var tb: Variant = tail.blocked_by
			var tail_free: bool = tb == null or not is_instance_valid(tb) or absf((tb as Vehicle).speed()) > 1.0
			if tail.stopped_t > 15.0 and tail_free and not tail.hold_red and not tail.pass_active():
				deadlock_nudges += 1
				tail.grant_pass([], 5.0)


func _break_cycle(members: Array) -> void:
	for m in members:
		if m.pass_active():
			return
	deadlocks_found += 1
	var holder: Object = null
	for m in members:
		if m.vehicle != null and in_box(m.vehicle):
			holder = m
			break
	if holder == null:
		for m in members:
			if m is RouteDriver:
				holder = m
				break
	if holder == null:
		var best := -1.0
		for m in members:
			if m.stopped_t > best:
				best = m.stopped_t
				holder = m
	var ids := []
	for m in members:
		if m != holder and m.vehicle != null:
			ids.append(m.vehicle.get_instance_id())
	holder.grant_pass(ids, 5.0)
	var hp := Vector2(holder.vehicle.global_position.x, holder.vehicle.global_position.z)
	_tokens.append({"holder": holder, "members": members, "ids": ids, "end": time + 5.0, "start": hp, "last": hp, "still": 0.0, "rev": false})


func reserve(node: int, drv: Object, h: Vector2, minor: bool, patience := 0.0) -> bool:
	var np := net.nodes[node]
	var holders: Array = reservations.get(node, [])
	var alive := []
	for hd in holders:
		if not is_instance_valid(hd[0]):
			continue
		var od: Object = hd[0]
		if not od.enabled or not is_instance_valid(od.vehicle):
			continue
		var op := Vector2(od.vehicle.global_position.x, od.vehicle.global_position.z)
		if op.distance_to(np) > 40.0:
			continue
		alive.append(hd)
	reservations[node] = alive
	for hd in alive:
		if hd[0] == drv:
			return true
		var oh: Vector2 = hd[1]
		if oh.dot(h) < 0.85:
			refuser = hd[0].vehicle
			return false
	if minor and not clear_to_cross(node, drv, h):
		return false
	if not minor and patience < 4.0 and _car_on_right(node, drv, h):
		return false
	alive.append([drv, h])
	reservations[node] = alive
	return true


func _car_on_right(node: int, drv: Object, h: Vector2) -> bool:
	var np := net.nodes[node]
	var right := Vector2(-h.y, h.x)
	for c in cars + routed:
		if not is_instance_valid(c):
			continue
		var od: Object = driver_of(c)
		if od == null or od == drv or not od.enabled:
			continue
		var a: Array = od.approach_to(node)
		if a.is_empty() or bool(a[1]) or bool(a[2]):
			continue
		var dist: float = a[0]
		if dist < -1.0 or dist > 20.0:
			continue
		var op := Vector2(od.vehicle.global_position.x, od.vehicle.global_position.z)
		if (op - np).dot(right) <= 0.0:
			continue
		if od.heading().dot(-right) > 0.6:
			return true
	return false


func clear_to_cross(node: int, drv: Object, h: Vector2) -> bool:
	var np := net.nodes[node]
	for o in obstacles:
		if not is_instance_valid(o) or not (o is Vehicle) or o == drv.vehicle:
			continue
		var v := o as Vehicle
		var op := Vector2(v.global_position.x, v.global_position.z)
		var to_n := np - op
		var dist := to_n.length()
		if dist > 32.0 or dist < 1.0:
			continue
		var vel := Vector2(v.linear_velocity.x, v.linear_velocity.z)
		if vel.length() < 2.0 or vel.dot(to_n) <= 0.0:
			continue
		if vel.normalized().dot(h) > 0.85:
			continue
		if dist / vel.length() < 4.5:
			refuser = v
			return false
	return true


func release(node: int, drv: Object) -> void:
	var holders: Array = reservations.get(node, [])
	for i in range(holders.size() - 1, -1, -1):
		if holders[i][0] == drv:
			holders.remove_at(i)


func release_all(drv: Object) -> void:
	for node in reservations.keys():
		release(node, drv)


func _update_lights() -> void:
	var fp := _focus_pos()
	var built := 0
	for si in net.signals.size():
		var pos: Vector2 = net.signals[si]["pos"]
		var d := pos.distance_to(fp)
		if d < 190.0 and not _lights.has(si):
			if built >= 3:
				continue
			built += 1
			_lights[si] = _build_light(si)
		elif d > 240.0 and _lights.has(si):
			_lights[si].queue_free()
			_lights.erase(si)
			_lamp_mats.erase(si)


func free_posts(si: int, car: Vehicle) -> Array[Node]:
	var root: Node3D = _lights.get(si)
	if root == null:
		return []
	var posts := root.find_children("Post*", "StaticBody3D", true, false)
	for body: StaticBody3D in posts:
		car.add_collision_exception_with(body)
	return posts


func _build_light(si: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Signal%d" % si
	add_child(root)
	var mats := {}
	var s: Dictionary = net.signals[si]
	var poles: Array = []
	var far_heads: Array = []
	for lane in s["phase"]:
		var pts := net.lane_points(lane)
		var end := pts[pts.size() - 1]
		var dir := net.lane_end_dir(lane)
		var right := Vector2(-dir.y, dir.x)
		var e: Dictionary = net.edges[lane >> 1]
		var side := float(e["w"]) * 0.5 - net.lane_offset(lane) + 0.9
		var sites := SignalMeshes.ped_sites(end, dir, float(e["w"]), net.lane_offset(lane))
		var p := _off_road(sites[0], right)
		if p.x == INF:
			continue
		var arm := 0.0
		if float(e["w"]) >= MAST_MIN_W and side >= 2.0 and side <= 9.0:
			arm = side
		var pole := Node3D.new()
		root.add_child(pole)
		pole.position = Terrain.at2(p, -0.15)
		pole.rotation.y = atan2(-dir.x, -dir.y)
		poles.append([p, pole])
		var pm := MeshInstance3D.new()
		pm.mesh = SignalMeshes.post(arm)
		pm.material_override = _post_mat
		pole.add_child(pm)
		var plate: Array = s.get("direction_plate", [])
		if plate.size() == 3 and dir.dot(Vector2(float(plate[0]), float(plate[1]))) > 0.95:
			var plate_mesh := MeshInstance3D.new()
			plate_mesh.name = "DirectionPlate"
			plate_mesh.mesh = PropMeshes.mesh(PropMeshes.SIGN_DIRECTION_PLATE)
			plate_mesh.material_override = PropMeshes.material(PropMeshes.SIGN_DIRECTION_PLATE)
			plate_mesh.position = Vector3(0, 1.58, 0.19)
			plate_mesh.set_instance_shader_parameter("plate_variant", posmod(int(plate[2]), ProcTex.STREET_VARIANTS))
			pole.add_child(plate_mesh)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = _pole_shape
		cs.position = Vector3(0, 1.7, 0)
		body.add_child(cs)
		body.name = "Post"
		pole.add_child(body)
		var heads: Array = []
		for hx in SignalMeshes.head_xforms(arm):
			var hn := Node3D.new()
			hn.transform = hx
			pole.add_child(hn)
			heads.append(_lens_pair(hn, _lens_mesh, Vector3(0, 0.33, 0.158), _glow_mesh, Vector3(0, 0.506, 0)))
		var pn := Node3D.new()
		pn.transform = SignalMeshes.ped_xform()
		pole.add_child(pn)
		var ped := _lens_pair(pn, _ped_lens_mesh, Vector3(0, SignalMeshes.PED_Y[1], 0.108), _ped_glow_mesh, Vector3(0, 0.286, 0))
		var ph: int = s["phase"][lane]
		var key := "%d_%d" % [ph, lane]
		mats[key] = {"lane": lane, "heads": heads, "ped": ped, "far": [], "st": -1}
		far_heads.append([key, sites[1], right])
	for fh: Array in far_heads:
		var far := _off_road(fh[1], -(fh[2] as Vector2))
		if far.x == INF:
			continue
		mats[fh[0]]["far"] = _build_far_ped(root, poles, far, fh[2])
	_lamp_mats[si] = mats
	return root


func _build_far_ped(root: Node3D, poles: Array, site: Vector2, right: Vector2) -> Array:
	var host: Node3D = null
	for entry: Array in poles:
		if (entry[0] as Vector2).distance_to(site) < 1.5:
			host = entry[1]
			break
	var pn := Node3D.new()
	if host != null:
		var face := Vector3(right.x, 0.0, right.y)
		var local := Basis(Vector3.UP, -host.rotation.y) * face
		pn.transform = Transform3D(Basis(Vector3.UP, atan2(local.x, local.z)), Vector3(0.0, SignalMeshes.PED_POS.y, 0.0) + local * 0.17)
		host.add_child(pn)
	else:
		host = Node3D.new()
		root.add_child(host)
		host.position = Terrain.at2(site, -0.15)
		host.rotation.y = atan2(-right.y, right.x)
		var pm := MeshInstance3D.new()
		pm.mesh = SignalMeshes.ped_post()
		pm.material_override = _post_mat
		host.add_child(pm)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		cs.shape = _pole_shape
		cs.position = Vector3(0, 1.7, 0)
		body.add_child(cs)
		body.name = "Post"
		host.add_child(body)
		pn.transform = SignalMeshes.ped_xform(true)
		host.add_child(pn)
	return _lens_pair(pn, _ped_lens_mesh, Vector3(0, SignalMeshes.PED_Y[1], 0.108), _ped_glow_mesh, Vector3(0, 0.286, 0))


func _lens_pair(parent: Node3D, lens_mesh: Mesh, lens_pos: Vector3, glow_mesh: Mesh, glow_pos: Vector3) -> Array:
	var lens := MeshInstance3D.new()
	lens.mesh = lens_mesh
	lens.material_override = _state_mats[2]
	lens.position = lens_pos
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lens)
	var glow := MeshInstance3D.new()
	glow.mesh = glow_mesh
	glow.material_override = _state_mats[2]
	glow.position = glow_pos
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glow)
	return [lens, glow]


func _paint_lamps() -> void:
	for si in _lamp_mats:
		var mats: Dictionary = _lamp_mats[si]
		for key in mats:
			var entry: Dictionary = mats[key]
			var st := net.signal_state(si, int(entry["lane"]), time)
			if st == int(entry["st"]):
				continue
			entry["st"] = st
			for h: Array in entry["heads"]:
				_set_lens(h, SignalMeshes.LENS_Y[st], st)
			var go := st == 2
			_set_lens(entry["ped"], SignalMeshes.PED_Y[0] if go else SignalMeshes.PED_Y[1], 0 if go else 2)
			if not (entry["far"] as Array).is_empty():
				_set_lens(entry["far"], SignalMeshes.PED_Y[0] if go else SignalMeshes.PED_Y[1], 0 if go else 2)


func _set_lens(pair: Array, y: float, st: int) -> void:
	var lens: MeshInstance3D = pair[0]
	var glow: MeshInstance3D = pair[1]
	lens.position.y = y
	lens.material_override = _state_mats[st]
	glow.material_override = _state_mats[st]
