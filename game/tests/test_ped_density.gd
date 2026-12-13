extends SceneTree

const TOWN := Vector2(400.0, 400.0)
const SPEEDWAY := Vector2(800.0, 1300.0)
const PHYSICS_HZ := 120
const ROAD_LIMIT := 1.0

var failures := 0
var road_time: Dictionary = {}
var longest := 0.0
var crossers: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: int) -> void:
	for i in seconds * PHYSICS_HZ:
		await physics_frame


func _observe(manager: PedestrianManager, seconds: int) -> float:
	var total := 0
	for i in seconds * PHYSICS_HZ:
		await physics_frame
		total += manager.peds.size()
		var still_on_road := {}
		for ped: Pedestrian in manager.peds:
			if ped.state == Pedestrian.State.DOWN or ped.state == Pedestrian.State.KNOCKED:
				continue
			if manager.streamer.carriageway_at(ped.pos2()).is_empty():
				continue
			var id := ped.get_instance_id()
			if ped.crossing():
				crossers[id] = true
				continue
			var elapsed := float(road_time.get(id, 0.0)) + 1.0 / PHYSICS_HZ
			still_on_road[id] = elapsed
			longest = maxf(longest, elapsed)
		road_time = still_on_road
	return float(total) / (seconds * PHYSICS_HZ)


func _quiet_road_point() -> Vector2:
	var best := Vector2.ZERO
	var best_clearance := -1.0
	for z in range(345, 460, 5):
		var point := Vector2(320.0, z)
		var clearance := INF
		for vehicle: Vehicle in Vehicle.all:
			var pos := vehicle.global_position
			clearance = minf(clearance, point.distance_squared_to(Vector2(pos.x, pos.z)))
		if clearance > best_clearance:
			best_clearance = clearance
			best = point
	return best


func _run() -> void:
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var manager: PedestrianManager = scene.get("pedestrians")
	if manager == null:
		_check(false, "testmap boots with a pedestrian manager")
		quit(1)
		return
	scene.call("_debug_teleport", TOWN)
	await _settle(10)
	var town: float = await _observe(manager, 15)
	_check(town >= 8.0, "Testowo averages %.1f pedestrians over 15 s" % town)
	_check(not crossers.is_empty(), "%d pedestrians use graph crossings in Testowo" % crossers.size())

	if not manager.peds.is_empty():
		var ped: Pedestrian = manager.peds[0]
		ped.clear_route()
		ped.state = Pedestrian.State.WALK
		ped.global_position = Terrain.at2(_quiet_road_point())
		_check(not manager.streamer.carriageway_at(ped.pos2()).is_empty(), "recovery starts on Main Street")
		await _observe(manager, 1)
		_check(is_instance_valid(ped) and manager.streamer.carriageway_at(ped.pos2()).is_empty(),
			"displaced pedestrian walks off Main Street within 1 s")

	scene.call("_debug_teleport", SPEEDWAY)
	await _settle(5)
	var speedway: float = await _observe(manager, 10)
	_check(speedway <= 1.0 and town >= 5.0 * maxf(1.0, speedway),
		"Speedway averages %.1f pedestrians over 10 s" % speedway)
	_check(longest <= ROAD_LIMIT, "longest continuous road occupancy outside crossings is %.2f s" % longest)
	scene.queue_free()
	await process_frame
	print("PASS ped_density" if failures == 0 else "FAIL ped_density (%d)" % failures)
	quit(0 if failures == 0 else 1)
