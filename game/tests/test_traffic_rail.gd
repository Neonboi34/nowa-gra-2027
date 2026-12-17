extends SceneTree

const MODELS := ["bicycle", "moto_sport", "scooter", "sedan", "van_small", "bus"]
const REGION := "res://data/worlds/test/testbed"

var streamer: WorldStreamer
var tm: TrafficManager
var focus: Node3D
var net_rail: RailNetwork
var crossing: Dictionary
var lane := -1
var lane_d0 := 0.0
var idx := 0
var phase := 0
var t := 0.0
var car: Vehicle
var drv: TrafficDriver
var min_dist := INF
var fails := 0
var rng := RandomNumberGenerator.new()
var started := false
var wait0 := 0


func _initialize() -> void:
	LookPool.prime(LookPool.Mode.RANDOM)
	wait0 = Time.get_ticks_msec()
	streamer = WorldStreamer.new()
	root.add_child(streamer)
	streamer.load_region(REGION)
	focus = Node3D.new()
	root.add_child(focus)
	tm = TrafficManager.new()
	root.add_child(tm)
	tm.setup(streamer, focus, null)
	tm.enabled = false
	var region: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "/region.json"))
	net_rail = RailNetwork.from_region(region)
	crossing = net_rail.crossings[0]
	var cp: Vector3 = crossing["pos"]
	focus.position = cp
	print("edges ", tm.net.edges.size())
	var c2 := Vector2(cp.x, cp.z)
	for l in tm.net.edges.size() * 2:
		var pts := tm.net.lane_points(l)
		var d := 0.0
		for i in range(1, pts.size()):
			var seg := pts[i] - pts[i - 1]
			if seg.length() < 0.1:
				continue
			var q := Geometry2D.get_closest_point_to_segment(c2, pts[i - 1], pts[i])
			if q.distance_to(c2) < 4.0 and absf(seg.normalized().x) < 0.3 and d + pts[i - 1].distance_to(q) > 60.0 and lane < 0:
				lane = l
				lane_d0 = d + pts[i - 1].distance_to(q) - 55.0
			d += seg.length()
	print("lane ", lane, " start ", lane_d0)


func _fail(msg: String) -> void:
	fails += 1
	print("FAIL ", msg)


func _spawn(model: String) -> void:
	var lp := tm.net.lane_points(lane)
	var sub := RoadNetwork.sub_line(lp, lane_d0, lane_d0 + 4.0)
	var p := sub[0]
	var dir := (sub[sub.size() - 1] - sub[0]).normalized()
	car = VehicleFactory.city_bus(Color(0.8, 0.7, 0.1)) if model == "bus" else VehicleFactory.make(model, rng)
	tm.add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
	car.surface_query = streamer.surface_at
	drv = TrafficDriver.new()
	car.add_child(drv)
	drv.setup(car, tm.net, tm, lane, lane_d0, 4242)
	car.driver = drv
	car.freeze = false
	var v0 := minf(7.0, car.ai_vmax)
	car.linear_velocity = Vector3(dir.x, 0.0, dir.y) * v0
	tm.cars.append(car)
	tm.obstacles.append(car)
	crossing["state"] = RailNetwork.CLOSED
	min_dist = INF
	t = 0.0
	phase = 1


func _physics_process(delta: float) -> bool:
	if not started:
		if not LookPool.available(LookPool.Mode.RANDOM) and Time.get_ticks_msec() - wait0 < 40000:
			return false
		started = true
	if lane < 0:
		_fail("no lane through crossing")
		quit(1)
		return true
	if idx >= MODELS.size():
		print("traffic_rail ", "OK" if fails == 0 else "FAILED")
		quit(0 if fails == 0 else 1)
		return true
	var model: String = MODELS[idx]
	t += delta
	tm.time += delta
	match phase:
		0:
			_spawn(model)
		1:
			var cp: Vector3 = crossing["pos"]
			crossing["state"] = RailNetwork.CLOSED
			var d := Vector2(car.global_position.x - cp.x, car.global_position.z - cp.z).length()
			min_dist = minf(min_dist, d)
			if t > 22.0:
				var rest := car.speed() < 0.6
				print("%s closed: min dist %.1f speed %.2f" % [model, min_dist, car.speed()])
				if min_dist < 4.5:
					_fail("%s entered the closed crossing (%.1f m)" % [model, min_dist])
				if not rest:
					_fail("%s did not stop (%.2f m/s)" % [model, car.speed()])
				crossing["state"] = RailNetwork.OPEN
				t = 0.0
				phase = 2
		2:
			var cp2: Vector3 = crossing["pos"]
			var d2 := Vector2(car.global_position.x - cp2.x, car.global_position.z - cp2.z).length()
			var side := (car.global_position - cp2).dot(Vector3(0.0, 0.0, 1.0))
			if t > 20.0:
				print("%s reopened: dist %.1f" % [model, d2])
				if d2 < 8.0:
					_fail("%s did not resume after the crossing opened" % model)
				drv.release()
				tm.cars.erase(car)
				tm.obstacles.erase(car)
				car.queue_free()
				idx += 1
				phase = 0
	return false
