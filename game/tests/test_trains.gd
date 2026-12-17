extends SceneTree

const REGION := "res://data/worlds/test/testbed/region.json"
const BOOT_FRAMES := 240
const MAX_WAIT_FRAMES := 6000

var failures := 0
var checks := 0
var region: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _new_sim() -> TrainSim:
	var net := RailNetwork.from_region(region)
	var sim := TrainSim.new()
	sim.setup(net)
	return sim


func _run() -> void:
	region = JSON.parse_string(FileAccess.get_file_as_string(REGION))
	_check(region.has("rail"), "region has rail data")
	_test_layout()
	_test_determinism()
	_test_run_invariants()
	_test_crossings()
	await _test_boarding()
	print("%s trains (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)


func _test_layout() -> void:
	var net := RailNetwork.from_region(region)
	_check(net != null, "network loads")
	_check(net.stations.size() == 3, "three stations")
	_check(net.crossings.size() >= 2, "at least two level crossings")
	_check(net.platforms.size() >= 3, "platforms built")
	_check(net.line.length > 800.0, "line is long enough")
	for st: Dictionary in net.stations:
		_check(not String(st["name"]).is_empty(), "station named " + String(st["name"]))
	var sim := TrainSim.new()
	sim.setup(net)
	_check(sim.trains.size() >= 2, "at least two trains")
	var kinds := {}
	for t in sim.trains:
		kinds[t.kind] = true
	_check(kinds.size() >= 2, "two train kinds")


func _snapshot(sim: TrainSim) -> Array:
	var out := []
	for t in sim.trains:
		out.append([snappedf(t.head, 0.0001), snappedf(t.v, 0.0001), t.phase, t.station, snappedf(t.door, 0.0001)])
	return out


func _test_determinism() -> void:
	var a := _new_sim()
	var b := _new_sim()
	var same := true
	for i in 4000:
		a.advance(0.25, 0.25)
		b.advance(0.25, 0.25)
		if i % 100 == 0 and _snapshot(a) != _snapshot(b):
			same = false
			break
	_check(same, "timetable deterministic for equal time steps")
	var c := _new_sim()
	var d := _new_sim()
	c.advance(900.0, 0.5)
	for i in 900:
		d.advance(1.0, 0.5)
	var close := true
	for i in c.trains.size():
		if absf(c.trains[i].head - d.trains[i].head) > 3.0 or c.trains[i].phase != d.trains[i].phase:
			close = false
	_check(close, "timetable independent of step size")


func _test_run_invariants() -> void:
	var sim := _new_sim()
	var net := sim.net
	var last: Array[float] = []
	var last_v: Array[float] = []
	var dwell_start: Array[float] = []
	var last_phase: Array[int] = []
	for t in sim.trains:
		last.append(t.head - t.dir * t.length * 0.5)
		last_v.append(t.v)
		dwell_start.append(-1.0)
		last_phase.append(t.phase)
	var max_jump := 0.0
	var door_ok := true
	var min_gap := INF
	var dwell_ok := true
	var dwells := 0
	var stops_seen := {}
	var vmax := 0.0
	var dt := 0.05
	for i in int(3600.0 / dt):
		sim.advance(dt, dt)
		for k in sim.trains.size():
			var t := sim.trains[k]
			max_jump = maxf(max_jump, absf(t.head - t.dir * t.length * 0.5 - last[k]) - maxf(t.v, last_v[k]) * dt)
			last[k] = t.head - t.dir * t.length * 0.5
			last_v[k] = t.v
			vmax = maxf(vmax, t.v)
			if t.door > 0.01 and (t.phase != Train.Phase.DWELL or t.v > 0.01 or t.station < 0):
				door_ok = false
			if t.phase == Train.Phase.DWELL and t.v < 0.01 and t.station >= 0:
				stops_seen[t.station] = true
				var expected := net.head_stop(t.station, t.dir, t.length)
				if absf(t.head - expected) > 6.0:
					door_ok = false
			if t.phase == Train.Phase.DWELL and last_phase[k] != Train.Phase.DWELL:
				dwell_start[k] = sim.clock
			if t.phase == Train.Phase.RUN and last_phase[k] == Train.Phase.DWELL and dwell_start[k] >= 0.0:
				dwells += 1
				if sim.clock - dwell_start[k] < TrainSim.MIN_DWELL - 0.5:
					dwell_ok = false
			last_phase[k] = t.phase
		min_gap = minf(min_gap, sim.pair_gap(sim.trains[0], sim.trains[1]))
	_check(max_jump < 0.01, "train positions continuous (excess jump %.4f m)" % max_jump)
	_check(door_ok, "doors open only when stopped at a platform")
	_check(dwells >= 8 and dwell_ok, "dwell at least %d s over %d stops" % [int(TrainSim.MIN_DWELL), dwells])
	_check(min_gap > 0.0, "trains never overlap (min gap %.1f m)" % min_gap)
	_check(sim.collisions == 0, "no collisions")
	_check(stops_seen.size() == 3, "all three stations served")
	_check(vmax <= net.line.speed_cap + 0.5, "speed limit respected (%.1f m/s)" % vmax)


func _test_crossings() -> void:
	var sim := _new_sim()
	var net := sim.net
	var c: Dictionary = net.crossings[0]
	var cp: Vector3 = c["pos"]
	var tg: Vector3 = c["tangent"]
	var road := Vector2(-tg.z, tg.x).normalized()
	var front := Vector2(cp.x, cp.z) - road * 30.0
	_check(RailNetwork.hold_limit(front, road, 8.0) == INF or net.crossing_closed(c), "open crossing does not hold traffic at start or is already closed")
	var closed_seen := false
	var held := false
	var near_when_closed := true
	for i in 36000:
		sim.advance(0.1, 0.1)
		if int(c["state"]) == RailNetwork.CLOSED:
			closed_seen = true
			var lim := RailNetwork.hold_limit(front, road, 8.0)
			held = lim < 8.0 or lim < INF
			var close := false
			for t in sim.trains:
				var e := t.extent()
				if absf(float(c["s"]) - t.head) < 300.0 or (e.x < float(c["s"]) + 150.0 and e.y > float(c["s"]) - 150.0):
					close = true
			near_when_closed = near_when_closed and close
			break
	_check(closed_seen, "crossing closes for a train")
	_check(held, "traffic is held at a closed crossing")
	_check(near_when_closed, "crossing closes only with a train near")
	var far_front := Vector2(cp.x, cp.z) - road * 200.0
	_check(RailNetwork.hold_limit(far_front, road, 8.0) == INF, "traffic far from the crossing is not held")
	var opened := false
	for i in 6000:
		sim.advance(0.1, 0.1)
		if int(c["state"]) == RailNetwork.OPEN:
			opened = true
			break
	_check(opened, "crossing reopens")
	_check(RailNetwork.hold_limit(front, road, 8.0) == INF, "reopened crossing releases traffic")


func _test_boarding() -> void:
	InputSetup.ensure()
	Settings.iso_view = false
	var packed := load("res://scenes/testmap.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	var player: Player = main.get("player")
	var streamer: WorldStreamer = main.get("streamer")
	var cam: TopDownCamera = main.get("cam")
	var system: TrainSystem = main.get("trains")
	_check(system != null, "train system created in the test world")
	if system == null:
		return
	for i in BOOT_FRAMES:
		await physics_frame
	player.place_at(Vector3(372.0, 0.0, 402.5))
	streamer.update_focus(player.global_position)
	var waited := 0
	while waited < MAX_WAIT_FRAMES and not streamer.ready_at(Vector2(player.global_position.x, player.global_position.z)):
		await physics_frame
		waited += 1
	system.debug_stage(0, 0, -1.0, true)
	for i in 10:
		await physics_frame
	var was_iso := cam.is_iso()
	_check(system.debug_ride(0, 1), "player enters a car through an open door")
	_check(player.in_train(), "player flagged as riding")
	_check(cam.is_iso(), "iso camera while riding")
	var cv: TrainVisual = system.consists[0]
	var train := cv.train
	system.sim.obstacles = Callable()
	system.debug_stage(1, 2, -1.0, true)
	system.debug_run(0, 100.0, 1.0, 15.0)
	system.sim.trains[0].target = 1
	var min_y := INF
	var max_y := -INF
	var max_off := 0.0
	var inside := true
	var travelled_from := system.sim.trains[0].head
	var max_turn := 0.0
	var last_yaw := 0.0
	var frames := 0
	var arrived := false
	while frames < 9000:
		await physics_frame
		frames += 1
		if not player.rider.active:
			inside = false
			break
		var car := player.rider.car
		var lp := car.global_transform.affine_inverse() * player.global_position
		if frames > 3:
			min_y = minf(min_y, lp.y)
			max_y = maxf(max_y, lp.y)
		if frames > 3:
			max_off = maxf(max_off, maxf(absf(lp.x) - 1.9, absf(lp.z) - car.half))
		var yaw := car.global_rotation.y
		if frames > 1:
			max_turn = maxf(max_turn, absf(angle_difference(last_yaw, yaw)))
		last_yaw = yaw
		if train.phase == Train.Phase.DWELL and train.door > 0.95 and train.station == 1:
			arrived = true
			break
	var ran := absf(train.head - travelled_from)
	if not arrived:
		print("ride stalled: phase %d v %.1f head %.1f limit %.1f obstacle %.1f frames %d" % [train.phase, train.v, train.head, train.limit_s, train.obstacle_d, frames])
	_check(inside, "player stays inside the car while the train runs")
	_check(ran > 380.0, "train ran %.0f m with the player aboard" % ran)
	_check(max_turn > 0.0001, "route included a curve (max yaw step %.4f rad)" % max_turn)
	_check(min_y > TrainMeshes.FLOOR - 0.02 and max_y < TrainMeshes.FLOOR + 0.02, "player glued to the floor (%.3f..%.3f)" % [min_y, max_y])
	_check(max_off < 0.05, "player stays within the car frame (%.2f)" % max_off)
	_check(arrived, "train stopped at the next station with doors open")
	if arrived and player.rider.active:
		var car := player.rider.car
		var zones := car.door_zones()
		var best: Dictionary = zones[0]
		for dz: Dictionary in zones:
			if car.door_open_side(float(dz["side"])) > 0.8:
				best = dz
				break
		var side := float(best["side"])
		_check(car.door_open_side(side) > 0.8, "a door is open on the platform side")
		player.rider.local = Vector3(0.9 * side, TrainMeshes.FLOOR, float(best["z"]))
		player.rider._move_to(Vector3(1.4 * side, TrainMeshes.FLOOR, float(best["z"])), car.global_transform)
		for i in 5:
			await physics_frame
		_check(not player.in_train(), "player alights onto the platform")
		var surface := RailNetwork.surface_offset(player.global_position.x, player.global_position.z)
		_check(surface > 1.0 and absf(player.global_position.y - surface) < 0.6, "player stands on the platform (y %.2f)" % player.global_position.y)
		_check(cam.is_iso() == was_iso, "camera mode restored after leaving")
	_check(system.sim.collisions == 0, "no collisions during the ride")
	main.queue_free()
	await process_frame
