class_name TrafficManager
extends Node3D

signal car_spawned(v: Vehicle)

const CAR_COLORS := [
	Color(0.62, 0.1, 0.1), Color(0.15, 0.25, 0.5), Color(0.85, 0.85, 0.82), Color(0.12, 0.12, 0.13),
	Color(0.35, 0.45, 0.3), Color(0.75, 0.6, 0.2), Color(0.5, 0.52, 0.56), Color(0.4, 0.2, 0.35),
	Color(0.9, 0.9, 0.9), Color(0.2, 0.2, 0.22), Color(0.55, 0.12, 0.08), Color(0.18, 0.35, 0.55),
]
const LAMP_COLORS := [Color(0.25, 1.0, 0.35), Color(1.0, 0.78, 0.1), Color(1.0, 0.15, 0.1)]

var streamer: WorldStreamer
var net := RoadNetwork.new()
var focus: Node3D
var camera: Camera3D
var time := 0.0
var cars: Array = []
var obstacles: Array = []
var reservations: Dictionary = {}
var max_cars := 48
var spawn_max := 175.0
var despawn_dist := 240.0
var enabled := true
var red_runs := 0
var despawned_stale := 0

var _rng := RandomNumberGenerator.new()
var _tick := 0.0
var _obs_tick := 0.0
var _seed := 1
var _lights: Dictionary = {}
var _near: Array = []
var _near_at := Vector2(INF, INF)
var _near_t := 0.0
var _target := 4
var _lamp_mats: Dictionary = {}
var _pole_mesh: CylinderMesh
var _head_mesh: BoxMesh
var _lamp_mesh: QuadMesh
var _pole_mat: StandardMaterial3D


func setup(s: WorldStreamer, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	focus = focus_node
	camera = cam
	net.setup(s.roads)
	_rng.seed = 7027
	_pole_mesh = CylinderMesh.new()
	_pole_mesh.top_radius = 0.08
	_pole_mesh.bottom_radius = 0.09
	_pole_mesh.height = 3.4
	_head_mesh = BoxMesh.new()
	_head_mesh.size = Vector3(0.36, 0.95, 0.32)
	_lamp_mesh = QuadMesh.new()
	_lamp_mesh.size = Vector2(0.5, 0.5)
	_pole_mat = StandardMaterial3D.new()
	_pole_mat.albedo_color = Color(0.22, 0.23, 0.24)
	_pole_mat.roughness = 0.6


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
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.35
		_cleanup()
		_spawn_some()
		_update_lights()
	_paint_lamps()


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


func density_at(p: Vector2) -> float:
	var best := 0.7
	for c in streamer.region.get("centers", []):
		var cp := Vector2(c["pos"][0], c["pos"][1])
		var core: float = c["core"]
		var reach := core * 1.6
		var d := cp.distance_to(p)
		if d >= reach:
			continue
		var t := 1.0 - d / reach
		var k := 1.0
		match String(c["kind"]):
			"city":
				k = 1.0 + 1.7 * t
			"town":
				k = 0.9 + 0.8 * t
			_:
				k = 0.8 + 0.4 * t
		best = maxf(best, k)
	return best


func _off_road(p: Vector2, push: Vector2) -> Vector2:
	for i in 10:
		var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 16.0)
		if rd.is_empty() or float(rd["dist"]) > float(rd["edge"]["w"]) * 0.5 + 0.45:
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
		var stale := drv != null and drv.wants_despawn and d > _view_radius()
		if stale and d <= despawn_dist:
			despawned_stale += 1
		if d > despawn_dist or stale:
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
	var k := density_at(fp) * (1.0 - 0.45 * Atmosphere.night) * (1.0 - 0.15 * Atmosphere.rain)
	_target = clampi(int(road_m / 45.0 * k), 3, max_cars)


func _spawn_some() -> void:
	var fp := _focus_pos()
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
	var spawned := 0
	for attempt in 24:
		if spawned >= 3 or active + spawned >= target:
			break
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
		if dist < vr or dist > spawn_max:
			continue
		if _occupied(p, 28.0):
			continue
		_spawn_car(lane, d, p, (sub[sub.size() - 1] - p).normalized())
		spawned += 1


func _occupied(p: Vector2, r: float) -> bool:
	for o in obstacles:
		if is_instance_valid(o) and Vector2(o.global_position.x, o.global_position.z).distance_to(p) < r:
			return true
	return false


func _spawn_car(lane: int, d: float, p: Vector2, dir: Vector2) -> void:
	_seed += 1
	var car := VehicleFactory.car(CAR_COLORS[_rng.randi() % CAR_COLORS.size()], 1 if _rng.randf() < 0.3 else 0)
	car.name = "Traffic%d" % _seed
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
	car.surface_query = streamer.surface_at
	var drv := TrafficDriver.new()
	drv.name = "Driver"
	car.add_child(drv)
	drv.setup(car, net, self, lane, d, _seed * 7919)
	car.driver = drv
	var v0 := minf(net.speed_of(lane >> 1) * 0.6, 8.0)
	car.linear_velocity = Vector3(dir.x, 0, dir.y) * v0
	cars.append(car)
	obstacles.append(car)
	car_spawned.emit(car)


func spawn_police(target: Player) -> Vehicle:
	var fp := _focus_pos()
	var vr := _view_radius()
	var near := _near
	if near.is_empty():
		return null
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
		if dist < vr + 10.0 or dist > spawn_max or _occupied(p, 12.0):
			continue
		if not streamer.is_area_loaded(Vector3(p.x, 0, p.y)):
			continue
		var dir := (sub[sub.size() - 1] - p).normalized()
		_seed += 1
		var car := VehicleFactory.police_car()
		car.name = "Police%d" % _seed
		add_child(car)
		car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
		car.surface_query = streamer.surface_at
		var drv := PoliceDriver.new()
		drv.name = "Driver"
		drv.target = target
		car.add_child(drv)
		drv.setup(car, net, self, lane, d, _seed * 7919)
		car.driver = drv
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


func reserve(node: int, drv: TrafficDriver, h: Vector2, minor: bool, patience := 0.0) -> bool:
	var np := net.nodes[node]
	var holders: Array = reservations.get(node, [])
	var alive := []
	for hd in holders:
		var od: TrafficDriver = hd[0]
		if not is_instance_valid(od) or not od.enabled or od.vehicle == null:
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
			return false
	if minor and not clear_to_cross(node, drv, h):
		return false
	if not minor and patience < 4.0 and _car_on_right(node, drv, h):
		return false
	alive.append([drv, h])
	reservations[node] = alive
	return true


func _car_on_right(node: int, drv: TrafficDriver, h: Vector2) -> bool:
	var np := net.nodes[node]
	var right := Vector2(-h.y, h.x)
	for c in cars:
		if not is_instance_valid(c):
			continue
		var od := (c as Vehicle).driver as TrafficDriver
		if od == null or od == drv or not od.enabled:
			continue
		var a := od.approach_to(node)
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


func clear_to_cross(node: int, drv: TrafficDriver, h: Vector2) -> bool:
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
			return false
	return true


func release(node: int, drv: TrafficDriver) -> void:
	var holders: Array = reservations.get(node, [])
	for i in range(holders.size() - 1, -1, -1):
		if holders[i][0] == drv:
			holders.remove_at(i)


func release_all(drv: TrafficDriver) -> void:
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


func _build_light(si: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Signal%d" % si
	add_child(root)
	var mats := {}
	var s: Dictionary = net.signals[si]
	for lane in s["phase"]:
		var pts := net.lane_points(lane)
		var end := pts[pts.size() - 1]
		var dir := net.lane_end_dir(lane)
		var right := Vector2(-dir.y, dir.x)
		var e: Dictionary = net.edges[lane >> 1]
		var side := float(e["w"]) * 0.5 - net.lane_offset(lane) + 0.9
		var p := _off_road(end + right * side + dir * 0.6, right)
		if p.x == INF:
			continue
		var pole := Node3D.new()
		root.add_child(pole)
		pole.position = Terrain.at2(p, -0.15)
		pole.rotation.y = atan2(-dir.x, -dir.y)
		var pm := MeshInstance3D.new()
		pm.mesh = _pole_mesh
		pm.material_override = _pole_mat
		pm.position = Vector3(0, 1.7, 0)
		pole.add_child(pm)
		var hm := MeshInstance3D.new()
		hm.mesh = _head_mesh
		hm.material_override = _pole_mat
		hm.position = Vector3(0, 3.55, 0)
		pole.add_child(hm)
		var ph: int = s["phase"][lane]
		var key := "%d_%d" % [ph, lane]
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = LAMP_COLORS[2]
		mats[key] = [m, lane]
		var lm := MeshInstance3D.new()
		lm.mesh = _lamp_mesh
		lm.material_override = m
		lm.rotation_degrees = Vector3(-90, 0, 0)
		lm.position = Vector3(0, 4.05, 0)
		pole.add_child(lm)
	_lamp_mats[si] = mats
	return root


func _paint_lamps() -> void:
	for si in _lamp_mats:
		var mats: Dictionary = _lamp_mats[si]
		for key in mats:
			var entry: Array = mats[key]
			var st := net.signal_state(si, int(entry[1]), time)
			var col: Color = LAMP_COLORS[st]
			var m: StandardMaterial3D = entry[0]
			if m.albedo_color != col:
				m.albedo_color = col
