class_name ParkingManager
extends Node3D

signal car_spawned(v: Vehicle)

const CELL := 64.0

var streamer: WorldStreamer
var focus: Node3D
var camera: Camera3D
var spawn_radius := 150.0
var despawn_radius := 200.0
var occupancy := 0.62
var cars: Dictionary = {}

var _spots: Array = []
var _grid: Dictionary = {}
var _tick := 0.0
var _wake_tick := 0.0
var _calm: Dictionary = {}


func setup(s: WorldStreamer, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	focus = focus_node
	camera = cam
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
		h = camera.global_position.y - Terrain.height(camera.global_position.x, camera.global_position.z)
	return clampf(h * 1.2, 50.0, 125.0)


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
	var vr := _view_radius()
	for i in cars.keys():
		var v: Vehicle = cars[i]
		if not is_instance_valid(v):
			cars.erase(i)
			continue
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
			continue
		if vp.distance_to(fp) > despawn_radius:
			v.queue_free()
			cars.erase(i)
	var r := int(ceil(spawn_radius / CELL))
	var ck := Vector2i(int(floor(fp.x / CELL)), int(floor(fp.y / CELL)))
	var made := 0
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for i in _grid.get(ck + Vector2i(dx, dz), []):
				if made >= 6:
					return
				if cars.has(i) or not _spot_used(i):
					continue
				var sp: Array = _spots[i]
				var p := Vector2(sp[0], sp[1])
				var d := p.distance_to(fp)
				if d > spawn_radius or d < vr:
					continue
				if not streamer.is_area_loaded(Vector3(p.x, 0, p.y)):
					continue
				_spawn(i, p, Vector2(sp[2], sp[3]))
				made += 1


func _spawn(i: int, p: Vector2, dir: Vector2) -> void:
	var h := sin(float(i) * 78.233 + 1.7) * 43758.5453
	h -= floorf(h)
	var col: Color = TrafficManager.CAR_COLORS[int(h * 997.0) % TrafficManager.CAR_COLORS.size()]
	var car := VehicleFactory.car(col.darkened(floorf(h * 3.0) * 0.05), 1 if h > 0.7 else 0)
	car.name = "Parked%d" % i
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
	car.auto_reverse = false
	car.set_controls(0, 0, 0, true)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = true
	CarAlarm.new().setup(car)
	cars[i] = car
	car_spawned.emit(car)


func _wake_near() -> void:
	var movers := []
	var idle: Array[Vehicle] = []
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		if veh.linear_velocity.length() > 1.0:
			movers.append(Vector2(veh.global_position.x, veh.global_position.z))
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
			for m in movers:
				if cp.distance_to(m) < 8.0:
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
