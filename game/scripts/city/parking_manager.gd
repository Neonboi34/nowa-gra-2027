class_name ParkingManager
extends Node3D

signal car_spawned(v: Vehicle)

const CELL := 64.0
const MAX_PARKED := 45
const JUNCTION_CLEAR := 15.0
const BEND_SPAN := 12.0
const BEND_MAX := 0.6
const FILL_GAP := 7.0
const YAW_USUAL := 0.044
const YAW_RARE := 0.087
const RARE := 0.1
const REACH := 0.24
const ACROSS := 0.1
const ALONG := 0.25
const NEIGHBOUR_L := 5.15
const NEIGHBOUR_W := 2.0

var streamer: WorldStreamer
var focus: Node3D
var camera: Camera3D
var spawn_radius := 150.0
var despawn_radius := 200.0
var occupancy := 0.62
var cars: Dictionary = {}

var _spots: Array = []
var _grid: Dictionary = {}
var _junctions: Dictionary = {}
var _verdict: Dictionary = {}
var _tick := 0.0
var _fill := ArrivalFill.new()
var _wake_tick := 0.0
var _calm: Dictionary = {}
var _loose: Array = []
var _mix := TrafficMix.new()


func setup(s: WorldStreamer, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	focus = focus_node
	camera = cam
	_mix.setup(s.region)
	var rnodes: Array = s.roads.get("nodes", [])
	var deg := PackedInt32Array()
	deg.resize(rnodes.size())
	for e in s.roads.get("edges", []):
		deg[int(e["a"])] += 1
		deg[int(e["b"])] += 1
	for ni in rnodes.size():
		if deg[ni] < 3:
			continue
		var jk := Vector2i(int(floor(float(rnodes[ni][0]) / CELL)), int(floor(float(rnodes[ni][1]) / CELL)))
		if not _junctions.has(jk):
			_junctions[jk] = []
		_junctions[jk].append(Vector2(float(rnodes[ni][0]), float(rnodes[ni][1])))
	for sp in s.roads.get("parking", []):
		var i := _spots.size()
		_spots.append(sp)
		var k := Vector2i(int(floor(float(sp[0]) / CELL)), int(floor(float(sp[1]) / CELL)))
		if not _grid.has(k):
			_grid[k] = []
		_grid[k].append(i)


func _focus_pos() -> Vector2:
	var p := focus.global_position
	return Vector2(p.x, p.z)


func _view_radius() -> float:
	var h := 40.0
	if camera:
		h = TopDownCamera.view_height_of(camera)
	return clampf(h * 1.2, 50.0, 125.0)


func _spot_ok(i: int) -> bool:
	if _verdict.has(i):
		return _verdict[i]
	var sp: Array = _spots[i]
	var p := Vector2(sp[0], sp[1])
	var ok := sp.size() > 4 or (not _near_junction(p) and not _on_bend(p))
	_verdict[i] = ok
	return ok


func _near_junction(p: Vector2) -> bool:
	var ck := Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for j: Vector2 in _junctions.get(ck + Vector2i(dx, dz), []):
				if j.distance_to(p) < JUNCTION_CLEAR:
					return true
	return false


func _on_bend(p: Vector2) -> bool:
	var edges: Array = streamer.roads["edges"]
	var best := 12.0
	var pts: Array = []
	var seg := 0
	for ei in streamer.edges_near(p, 12.0):
		var ep: Array = edges[ei]["pts"]
		for j in ep.size() - 1:
			var a := Vector2(ep[j][0], ep[j][1])
			var b := Vector2(ep[j + 1][0], ep[j + 1][1])
			var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
			if d < best:
				best = d
				pts = ep
				seg = j
	if pts.is_empty():
		return false
	var back := seg
	var acc := 0.0
	while back > 0 and acc < BEND_SPAN:
		acc += Vector2(pts[back][0], pts[back][1]).distance_to(Vector2(pts[back - 1][0], pts[back - 1][1]))
		back -= 1
	var fwd := seg + 1
	acc = 0.0
	while fwd < pts.size() - 1 and acc < BEND_SPAN:
		acc += Vector2(pts[fwd][0], pts[fwd][1]).distance_to(Vector2(pts[fwd + 1][0], pts[fwd + 1][1]))
		fwd += 1
	var d0 := Vector2(pts[seg][0], pts[seg][1]) - Vector2(pts[back][0], pts[back][1])
	var d1 := Vector2(pts[fwd][0], pts[fwd][1]) - Vector2(pts[seg + 1][0], pts[seg + 1][1])
	if d0.length() < 1.0 or d1.length() < 1.0:
		return false
	return absf(d0.angle_to(d1)) > BEND_MAX


func _spot_used(i: int) -> bool:
	var h := sin(float(i) * 12.9898 + 4.1) * 43758.5453
	return h - floorf(h) < occupancy


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_parking_step(delta)
	Prof.add(&"parking", t0)


func _parking_step(delta: float) -> void:
	if focus == null or _spots.is_empty():
		return
	_wake_tick -= delta
	if _wake_tick <= 0.0:
		_wake_tick = 0.2
		_wake_near()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	var fp := _focus_pos()
	var filling := _fill.step(fp, 0.1, streamer.is_area_loaded(focus.global_position))
	if filling:
		_tick = 0.1
	var vr := _view_radius()
	spawn_radius = clampf(vr + 35.0, 60.0, 140.0)
	despawn_radius = spawn_radius + 30.0
	var parked: Array = []
	_sweep_loose(fp)
	for i in cars.keys():
		var raw: Variant = cars[i]
		if not is_instance_valid(raw):
			cars.erase(i)
			continue
		var v := raw as Vehicle
		var vp := Vector2(v.global_position.x, v.global_position.z)
		var sp: Array = _spots[i]
		var moved := vp.distance_to(Vector2(sp[0], sp[1])) > 3.0
		var driven := v.driver != null
		if driven or moved:
			if vp.distance_to(fp) > despawn_radius and not driven:
				v.queue_free()
				cars.erase(i)
			elif driven:
				cars.erase(i)
				_loose.erase(v)
				_loose.append(v)
			continue
		var dist := vp.distance_to(fp)
		if dist > despawn_radius:
			v.queue_free()
			cars.erase(i)
			continue
		parked.append([dist, i])
	if parked.size() > MAX_PARKED:
		parked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for k in range(MAX_PARKED, parked.size()):
			var fi: int = parked[k][1]
			var fv: Vehicle = cars[fi]
			fv.queue_free()
			cars.erase(fi)
		parked.resize(MAX_PARKED)
	var budget := mini(1 if filling else 2, MAX_PARKED - parked.size())
	if budget <= 0:
		return
	var r := int(ceil(spawn_radius / CELL))
	var ck := Vector2i(int(floor(fp.x / CELL)), int(floor(fp.y / CELL)))
	var cand: Array = []
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for i in _grid.get(ck + Vector2i(dx, dz), []):
				if cars.has(i) or not _spot_used(i):
					continue
				var sp: Array = _spots[i]
				var d := Vector2(sp[0], sp[1]).distance_to(fp)
				if d > spawn_radius or d < (FILL_GAP if filling else vr) or not _spot_ok(i):
					continue
				cand.append([d, i])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var made := 0
	for c in cand:
		if made >= budget:
			return
		var ci: int = c[1]
		var sp: Array = _spots[ci]
		var p := Vector2(sp[0], sp[1])
		if not streamer.is_area_loaded(Vector3(p.x, 0, p.y)):
			continue
		_spawn(ci, p, Vector2(sp[2], sp[3]))
		made += 1


func _sweep_loose(fp: Vector2) -> void:
	var ridden: Vehicle = (focus as Player).riding if focus is Player else null
	for i in range(_loose.size() - 1, -1, -1):
		var raw: Variant = _loose[i]
		if not is_instance_valid(raw):
			_loose.remove_at(i)
			continue
		if i == _loose.size() - 1:
			continue
		var v := raw as Vehicle
		if v.driver is Player:
			_loose.remove_at(i)
			_loose.append(v)
			continue
		if v.driver != null or v == ridden or is_instance_valid(v.entry_user):
			continue
		if Vector2(v.global_position.x, v.global_position.z).distance_to(fp) > despawn_radius:
			_loose.remove_at(i)
			v.queue_free()


static func park_offset(i: int, length: float, width: float, others: PackedVector2Array) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5309 + i * 104729
	var rare := rng.randf() < RARE
	var yaw := rng.randf_range(YAW_USUAL, YAW_RARE) if rare else rng.randf_range(0.004, YAW_USUAL)
	var reach := REACH
	var along := ALONG
	for o in others:
		if absf(o.x) < 1.5:
			along = minf(along, maxf(absf(o.y) - (length + NEIGHBOUR_L) * 0.5 - 0.3, 0.0) * 0.5)
		if absf(o.y) < 2.0 and absf(o.x) < 4.5:
			reach = minf(reach, maxf(absf(o.x) - (width + NEIGHBOUR_W) * 0.5 - 0.2, 0.0) * 0.5)
	yaw = minf(yaw, asin(clampf(reach / (length * 0.5), 0.0, 1.0)))
	var side := minf(ACROSS, maxf(reach - length * 0.5 * sin(yaw), 0.0))
	return Vector3(yaw * (1.0 if rng.randf() < 0.5 else -1.0), rng.randf_range(-side, side), rng.randf_range(-along, along))


func _neighbours(i: int, p: Vector2, dir: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var right := Vector2(-dir.y, dir.x)
	var ck := Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for j: int in _grid.get(ck + Vector2i(dx, dz), []):
				var rel := Vector2(_spots[j][0], _spots[j][1]) - p
				if j != i and rel.length_squared() < 100.0:
					out.append(Vector2(rel.dot(right), rel.dot(dir)))
	return out


func _spawn(i: int, p: Vector2, dir: Vector2) -> void:
	var h := sin(float(i) * 78.233 + 1.7) * 43758.5453
	h -= floorf(h)
	var h2 := sin(float(i) * 31.417 + 5.3) * 24634.6345
	h2 -= floorf(h2)
	var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 40.0)
	var cls := "tertiary" if rd.is_empty() else String(rd["edge"]["cls"])
	var zone := RoadProfile.resolve(_mix, streamer.region.get("road_zones", []), p, cls)
	var pk := _mix.parked_pick(zone.table, h, h2)
	var spot: Array = _spots[i]
	var spec := VehicleModels.spec(pk["model"])
	var kerb: bool = spot.size() > 4 and spot[4] == "kerb"
	if spot.size() > 4 and (float(spec["W"]) > 2.4 or (kerb and float(spec["L"]) > 5.15)):
		pk = {"model": "szlak", "livery": ""}
		spec = VehicleModels.spec("szlak")
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210 + i * 7919
	var car := VehicleFactory.make(pk["model"], rng, pk["livery"])
	car.name = "Parked%d" % i
	add_child(car)
	var face := dir.normalized()
	var off := park_offset(i, float(spec["L"]), float(spec["W"]), _neighbours(i, p, face))
	var basis := Basis(Vector3.UP, atan2(-dir.x, -dir.y) + off.x)
	var position_on_ground := Terrain.at2(p + Vector2(-face.y, face.x) * off.y + face * off.z)
	if spot.size() > 4:
		if kerb and spot.size() > 5 and spot[5]:
			var rise: float = Mats.LAYER_HEIGHT["sidewalk"] - Mats.LAYER_HEIGHT["road"]
			basis *= Basis(Vector3.BACK, atan2(rise, float(spec["track"])))
			position_on_ground.y += Mats.LAYER_HEIGHT["road"] + rise * 0.5
		else:
			position_on_ground.y += Mats.LAYER_HEIGHT["road"]
	car.global_transform = Transform3D(basis, position_on_ground)
	car.reset_physics_interpolation()
	car.auto_reverse = false
	car.set_controls(0, 0, 0, true)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = true
	var cat: String = VehicleModels.spec(pk["model"])["cat"]
	if cat == "car" or cat == "van":
		CarAlarm.new().setup(car)
	cars[i] = car
	car_spawned.emit(car)


func _on_course(m: Vehicle, car: Vehicle, cp: Vector2) -> bool:
	var rel := cp - Vector2(m.global_position.x, m.global_position.z)
	if m.driver is Player or m.driver == null:
		return rel.length() < 8.0
	var vel := Vector2(m.linear_velocity.x, m.linear_velocity.z)
	var reach := (m.length + car.length) * 0.5 + 1.0
	if rel.length() > reach + vel.length() * 0.5:
		return false
	var dir := vel.normalized()
	var axis := Vector2(car.global_basis.z.x, car.global_basis.z.z)
	var span := absf(axis.cross(dir)) * car.length * 0.5 + absf(axis.dot(dir)) * car.width * 0.5
	var gap := m.width * 0.5 + span + 0.3 + absf(m.angular_velocity.y) * 1.2
	return rel.dot(dir) > -reach and absf(rel.cross(dir)) < gap


func _wake_near() -> void:
	var movers := []
	var spots := PackedVector2Array()
	var reach := PackedFloat32Array()
	var idle: Array[Vehicle] = []
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		if veh.linear_velocity.length() > 1.0:
			movers.append(veh)
			spots.append(Vector2(veh.global_position.x, veh.global_position.z))
			reach.append(maxf(veh.length * 0.5 + 1.0 + veh.linear_velocity.length() * 0.5, 8.0))
		if veh.driver == null and veh != focus:
			idle.append(veh)
	var fp := _focus_pos()
	var seen := {}
	for car in idle:
		var id := car.get_instance_id()
		seen[id] = true
		var cp := Vector2(car.global_position.x, car.global_position.z)
		var near := focus.visible and cp.distance_to(fp) < 2.5
		if not near:
			for i in movers.size():
				var gap := cp - spots[i]
				var far := reach[i] + car.length * 0.5
				if gap.length_squared() > far * far:
					continue
				var m: Vehicle = movers[i]
				if m != car and _on_course(m, car, cp):
					near = true
					break
		if car.freeze:
			_calm.erase(id)
			if near:
				car.freeze = false
			continue
		if near or not car.can_rest():
			_calm.erase(id)
			continue
		_calm[id] = float(_calm.get(id, 0.0)) + 0.2
		if _calm[id] >= 1.5:
			_calm.erase(id)
			car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			car.freeze = true
	for id in _calm.keys():
		if not seen.has(id):
			_calm.erase(id)
