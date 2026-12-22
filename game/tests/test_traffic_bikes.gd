extends SceneTree

const REGION := "res://data/worlds/test/testbed"

var streamer: WorldStreamer
var tm: TrafficManager
var focus: Node3D
var lane := -1
var lane_d0 := 0.0
var lane_len := 0.0
var fails := 0
var rng := RandomNumberGenerator.new()
var DT := 1.0 / float(Engine.physics_ticks_per_second)
var impacts := 0


func _initialize() -> void:
	rng.seed = 22
	LookPool.prime(LookPool.Mode.RANDOM)
	streamer = WorldStreamer.new()
	root.add_child(streamer)
	streamer.load_region(REGION)
	focus = Node3D.new()
	root.add_child(focus)
	tm = TrafficManager.new()
	root.add_child(tm)
	tm.setup(streamer, focus, null)
	tm.max_cars = 0
	var best := 0.0
	for l in tm.net.edges.size() * 2:
		var pts := tm.net.lane_points(l)
		var len := RoadNetwork.line_length(pts)
		var e: Dictionary = tm.net.edges[l >> 1]
		if len > best and int(e.get("ow", 0)) == 0 and float(e["w"]) >= 6.0:
			var straight := true
			var h0 := (pts[1] - pts[0]).normalized()
			for i in range(1, pts.size()):
				if absf(h0.angle_to((pts[i] - pts[i - 1]).normalized())) > 0.08:
					straight = false
			if straight:
				best = len
				lane = l
				lane_len = len
	var mid := tm.net.lane_points(lane)[0]
	focus.position = Vector3(mid.x + 150.0, 0.0, mid.y)
	print("lane ", lane, " length ", lane_len)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		fails += 1


func _place(v: Vehicle, d: float, speed: float, lat := 0.0) -> void:
	var lp := tm.net.lane_points(lane)
	var sub := RoadNetwork.sub_line(lp, d, d + 3.0)
	var dir := (sub[sub.size() - 1] - sub[0]).normalized()
	tm.add_child(v)
	v.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(sub[0]) + Vector3(-dir.y, 0.0, dir.x) * lat)
	v.surface_query = streamer.surface_at
	v.freeze = false
	v.linear_velocity = Vector3(dir.x, 0.0, dir.y) * speed
	v.impact.connect(func(st: float) -> void:
		if v.model == "bicycle":
			impacts += 1
		print("  impact ", v.model, " ", st, " at ", v.global_position))


func _ai(v: Vehicle, d: float, seed_v: int) -> TrafficDriver:
	var drv := TrafficDriver.new()
	v.add_child(drv)
	drv.setup(v, tm.net, tm, lane, d, seed_v)
	drv._polite = true
	v.driver = drv
	tm.cars.append(v)
	tm.obstacles.append(v)
	return drv


func _clear(v: Vehicle) -> void:
	if v.driver is TrafficDriver:
		(v.driver as TrafficDriver).release()
	tm.cars.erase(v)
	tm.obstacles.erase(v)
	v.queue_free()


func _run() -> void:
	var waited := 0
	while not LookPool.available(LookPool.Mode.RANDOM) and waited < 2400:
		await physics_frame
		waited += 1
	if lane < 0 or lane_len < 120.0:
		_check(false, "a long straight two-way lane exists")
		quit(1)
		return
	await _scenario(false)
	await _scenario(true)
	await _styles()
	print("traffic_bikes ", "OK" if fails == 0 else "FAILED")
	quit(0 if fails == 0 else 1)


func _scenario(jam: bool) -> void:
	impacts = 0
	var d0 := 4.0
	# Main normally sets the physics focus. Keep this interaction in view.
	Vehicle.focus = Terrain.at2(RoadNetwork.sub_line(tm.net.lane_points(lane), d0 + 36.0, d0 + 39.0)[0])
	var bike := VehicleFactory.make("bicycle", rng)
	_place(bike, d0 + 36.0, 0.0 if jam else 4.0, 1.2 if jam else 0.0)
	var bike_drv: TrafficDriver = null
	if jam:
		var hold := Node.new()
		bike.add_child(hold)
		bike.driver = hold
		tm.obstacles.append(bike)
	else:
		bike_drv = _ai(bike, d0 + 36.0, 11)
	var ahead: Vehicle = null
	if jam:
		ahead = VehicleFactory.make("hatch", rng)
		_place(ahead, d0 + 46.0, 0.0)
		ahead.freeze = true
		# A stopped driver is waiting in the queue. An empty car triggers a bypass.
		ahead.driver = Node.new()
		ahead.add_child(ahead.driver)
		tm.obstacles.append(ahead)
	var car := VehicleFactory.make("sedan", rng)
	_place(car, d0, 7.0)
	var drv := _ai(car, d0, 77)
	var min_lat := INF
	var min_speed := INF
	var passed := false
	var rest_off := INF
	var rest_lat := INF
	for i in int(24.0 / DT):
		await physics_frame
		var rel := bike.global_position - car.global_position
		var fwd := car.forward()
		var along := rel.dot(fwd)
		var lat := absf(rel.cross(fwd).y)
		if absf(along) < 3.0:
			min_lat = minf(min_lat, lat)
			min_speed = minf(min_speed, car.speed())
		if along < -3.0:
			passed = true
		if jam and i > int(18.0 / DT):
			rest_off = along
			rest_lat = lat
	var label := "stopped cyclist" if jam else "moving cyclist"
	print("%s: min lateral %.2f min speed abreast %.2f passed %s impacts %d rest along %.2f lat %.2f" % [label, min_lat, min_speed, str(passed), impacts, rest_off, rest_lat])
	_check(impacts == 0, label + ": no contact between car and bike")
	if jam:
		_check(car.speed() < 1.0 and absf(rest_off) < 4.5 and rest_lat > 0.9, "car pulls up beside the cyclist, offset sideways (along %.1f, lateral %.1f)" % [rest_off, rest_lat])
	else:
		_check(passed, "car overtakes the cyclist")
		_check(min_lat > 1.0, "car keeps a gap of %.2f m while passing" % min_lat)
		_check(min_speed > 3.5, "car does not crawl behind the cyclist (%.1f m/s abreast)" % min_speed)
	_clear(car)
	if bike_drv != null:
		_clear(bike)
	else:
		tm.obstacles.erase(bike)
		bike.queue_free()
	if ahead != null:
		tm.obstacles.erase(ahead)
		ahead.queue_free()
	await physics_frame


func _styles() -> void:
	var young := VehicleFactory.make("bicycle", rng)
	var old := VehicleFactory.make("bicycle", rng)
	_place(young, 10.0, 0.0)
	_place(old, 30.0, 0.0)
	var dy := _ai(young, 10.0, 5)
	var do := _ai(old, 30.0, 5)
	for i in 240:
		await physics_frame
	if young.rider == null or old.rider == null:
		_check(false, "cyclists have riders")
	else:
		young.rider.body.look.age = 0.15
		young.rider.body.look.energy = 1.2
		old.rider.body.look.age = 0.9
		old.rider.body.look.energy = 0.7
		dy._style_ready = false
		do._style_ready = false
		dy._read_style()
		do._read_style()
		dy.aggression = 1.0
		do.aggression = 1.0
		print("young dash %.2f vmax %.1f, old dash %.2f vmax %.1f" % [dy._dash, dy._vmax(), do._dash, do._vmax()])
		_check(dy._vmax() > do._vmax() * 1.8, "young cyclists ride much faster than old ones")
		_check(do._vmax() < 4.6 and dy._vmax() > 7.0, "old ones ride calmly, young ones race")
	_clear(young)
	_clear(old)
	await physics_frame
