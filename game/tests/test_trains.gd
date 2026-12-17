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
	_test_pedestrian_limit()
	_test_signals_and_freight()
	_test_disruption()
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
			if t.phase != Train.Phase.OFF and last_phase[k] != Train.Phase.OFF:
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
	Settings.cam_mode = Settings.CamMode.TOP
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
	system.ticket = true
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
	await _test_tickets(main, system, player)
	await _test_extras(main, system, player)
	main.queue_free()
	await process_frame


func _test_pedestrian_limit() -> void:
	var sim := _new_sim()
	var net := sim.net
	var c: Dictionary = net.crossings[0]
	var cp: Vector3 = c["pos"]
	var tg: Vector3 = c["tangent"]
	var along := Vector2(tg.x, tg.z)
	var across := Vector2(-along.y, along.x)
	var centre := Vector2(cp.x, cp.z)
	c["state"] = RailNetwork.OPEN
	_check(RailNetwork.ped_limit(centre + across * 12.0, -across) == INF, "pedestrians walk freely over an open crossing")
	c["state"] = RailNetwork.CLOSED
	var far := RailNetwork.ped_limit(centre + across * 9.0, -across)
	var near := RailNetwork.ped_limit(centre + across * (RailNetwork.PED_STOP + 0.001), -across)
	_check(far > 0.0 and far < INF, "pedestrian slows toward a closed crossing (%.2f m/s)" % far)
	_check(near < 0.5, "pedestrian stops at the barrier line (%.2f m/s)" % near)
	_check(RailNetwork.ped_limit(centre + across * 12.0, across) == INF, "pedestrian walking away is not held")
	_check(RailNetwork.ped_limit(centre + across * 2.5, -across) == INF, "pedestrian already on the track may clear it")
	_check(RailNetwork.ped_limit(centre + across * 9.0 + along * 40.0, -across) == INF, "pedestrian off the road width is not held")
	c["state"] = RailNetwork.OPEN


func _test_signals_and_freight() -> void:
	var sim := _new_sim()
	var net := sim.net
	var seen := {1.0: {}, -1.0: {}}
	var freight_runs := 0
	var freight_stops := 0
	var freight_vmax := 0.0
	var worst_gap := INF
	var last_trip := {}
	var dt := 0.1
	for i in int(10800.0 / dt):
		sim.advance(dt, dt)
		for sg: Dictionary in net.signals:
			(seen[float(sg["dir"])] as Dictionary)[int(sg["state"])] = true
		for t in sim.trains:
			if not t.freight():
				continue
			if t.phase == Train.Phase.DWELL:
				freight_stops += 1
			if t.phase == Train.Phase.RUN:
				freight_vmax = maxf(freight_vmax, t.v)
			if t.trip != int(last_trip.get(t.id, 0)):
				last_trip[t.id] = t.trip
				freight_runs += 1
		for a in sim.trains.size():
			for b in range(a + 1, sim.trains.size()):
				if sim.trains[a].phase != Train.Phase.OFF and sim.trains[b].phase != Train.Phase.OFF:
					worst_gap = minf(worst_gap, sim.pair_gap(sim.trains[a], sim.trains[b]))
	for d in [1.0, -1.0]:
		var states: Dictionary = seen[d]
		_check(states.has(0) and states.has(2), "signals show green and red in direction %d" % int(d))
		_check(states.has(1), "signals show yellow in direction %d" % int(d))
	_check(freight_runs >= 3, "freight runs through the line (%d runs in 3 h)" % freight_runs)
	_check(freight_stops == 0, "freight never stops at a platform")
	_check(freight_vmax <= TrainSim.FREIGHT_SPEED + 0.3, "freight speed capped (%.1f m/s)" % freight_vmax)
	_check(worst_gap > 0.0, "freight keeps its distance from passenger trains (%.1f m)" % worst_gap)
	_check(sim.collisions == 0, "no collisions with freight on the line")


func _test_disruption() -> void:
	var sim := _new_sim()
	var net := sim.net
	var t := sim.trains[0]
	for i in 6000:
		sim.advance(0.1, 0.1)
		if t.phase == Train.Phase.RUN and t.v > 9.0 and t.head * t.dir < 700.0 and t.dir > 0.0 and t.head > 120.0:
			break
	_check(t.phase == Train.Phase.RUN and t.v > 9.0, "test train is running at speed")
	var block_s := t.head + t.dir * 210.0
	var holder := {"on": true}
	var spot := net.line.lane_pos(block_s, t.lane())
	sim.obstacles = func(_from: Vector3, _radius: float) -> Array:
		if holder["on"]:
			return [{"pos": spot, "radius": 1.0, "node": null}]
		return []
	var horned := false
	var stopped_at := INF
	for i in 1200:
		sim.advance(0.1, 0.1)
		for e: Dictionary in sim.events:
			if String(e["type"]) == "horn":
				horned = true
		sim.events.clear()
		if t.v < 0.01:
			stopped_at = t.head
			break
	_check(horned, "train sounds the horn for an obstacle on the track")
	_check(stopped_at < INF and (block_s - stopped_at) * t.dir > 2.0, "train stops short of the obstacle (%.1f m)" % ((block_s - stopped_at) * t.dir))
	var delay0 := t.delay
	sim.advance(150.0, 0.1)
	_check(t.v < 0.01, "train waits while the track is blocked")
	_check(t.delay > delay0 + 60.0, "delay accumulates while waiting (%.0f s)" % t.delay)
	var peak := t.delay
	holder["on"] = false
	sim.advance(60.0, 0.1)
	_check(t.v > 0.5 or t.phase == Train.Phase.DWELL, "train resumes when the track is clear")
	var last := peak
	for i in 4500:
		sim.advance(0.5, 0.1)
		if t.phase == Train.Phase.DWELL and t.door > 0.9:
			last = t.delay
		peak = maxf(peak, t.delay)
	_check(last < peak, "delay shrinks after later stops (peak %.0f s, now %.0f s)" % [peak, last])


func _test_tickets(main: Node, system: TrainSystem, player: Player) -> void:
	var wanted: Wanted = main.get("wanted")
	player.place_at(Vector3(372.0, 0.0, 402.5))
	system.debug_stage(0, 0, -1.0, true)
	for i in 20:
		await physics_frame
	_check(system.conductors.has(0), "passenger train has a conductor")
	_check(not system.conductors.has(2), "freight has no conductor")
	var text := system.board_text(0)
	_check(text.begins_with("DEPARTURES") and text.contains("Pl."), "departure board lists trains")
	var tr := system.sim.trains[0]
	tr.delay = 150.0
	_check(system.board_text(0).contains("DELAYED +3 min") or system.board_text(1).contains("DELAYED"), "departure board shows delays")
	tr.delay = 0.0
	var machine: Dictionary = system.visuals.machines[0]
	var mp: Vector3 = machine["pos"]
	player.place_at(mp + Vector3(0.0, 0.0, 1.0))
	for i in 5:
		await physics_frame
	player.money = 100
	system.ticket = false
	_check(system.train_prompt().contains("Buy ticket"), "ticket machine prompt")
	_check(system.use_outside(), "ticket machine accepts the interaction")
	_check(system.ticket and player.money == 100 - TrainSystem.TICKET_PRICE, "ticket bought with cash")
	system.ticket = false
	player.money = 2
	system.use_outside()
	_check(not system.ticket and player.money == 2, "no ticket without enough cash")
	player.place_at(Vector3(372.0, 0.0, 402.5))
	for i in 5:
		await physics_frame
	system.debug_stage(0, 0, -1.0, true)
	for i in 5:
		await physics_frame
	player.money = 100
	system.ticket = false
	system.debug_ride(0, 1)
	var k: TrainConductor = system.conductors[0]
	k.attach(player.rider.car, player.rider.local.z + 0.6)
	for i in 400:
		await physics_frame
		if system.asking:
			break
	_check(system.asking, "conductor asks for a ticket")
	_check(player.rider.prompt().contains("Pay fine"), "ticket check prompt offers the fine")
	player.rider.use()
	_check(system.ticket and player.money == 100 - TrainSystem.FINE and not system.asking, "paying the fine gives a ticket")
	player.rider.force_exit()
	await physics_frame
	system.debug_stage(0, 0, -1.0, false)
	for i in 5:
		await physics_frame
	player.money = 100
	system.debug_ride(0, 1)
	system.ticket = false
	k = system.conductors[0]
	k.attach(player.rider.car, player.rider.local.z + 0.6)
	var stars := wanted.level if wanted != null else 0.0
	for i in 400:
		await physics_frame
		if system.asking:
			break
	system.refuse_ticket()
	_check(system.eject_pending and (wanted == null or wanted.level > stars), "refusing the fine alerts the police")
	for i in 30:
		await physics_frame
	_check(player.in_train(), "player stays aboard until the doors open")
	tr.door_cmd = true
	for i in 400:
		await physics_frame
		if not player.in_train():
			break
	_check(not player.in_train() and not system.eject_pending, "conductor throws the player off at the next stop")
	var ft := system.sim.trains[2]
	ft.phase = Train.Phase.RUN
	ft.dir = 1.0
	ft.head = 150.0
	ft.v = 6.0
	ft.target = -2
	for i in 20:
		await physics_frame
	_check(system.consists.has(2) and (system.consists[2] as TrainVisual).cars.size() == ft.car_kinds.size(), "freight consist is built from locomotive and wagons")
	ft.phase = Train.Phase.OFF
	ft.depart_at = system.sim.clock + 1.0e6
	for i in 5:
		await physics_frame
	_check(not system.consists.has(2), "freight consist is freed when it leaves the line")
	var pf: Dictionary = system.net.platforms[0]
	var gate := system._entrance(pf)
	var centre := system._platform_center(pf)
	_check(Vector2(gate.x - centre.x, gate.z - centre.z).length() > 30.0, "platform arrivals come from an entrance away from the platform")


func _ray(node: Node, from: Vector3, to: Vector3) -> Dictionary:
	var space := node.get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return space.intersect_ray(q)


func _test_extras(main: Node, system: TrainSystem, player: Player) -> void:
	var fresh := Player.new()
	_check(Player.START_MONEY == 1000 and fresh.money == 1000, "a new player starts with 1000 zl")
	fresh.free()
	var pf: Dictionary = system.net.platforms[0]
	var o: Vector2 = pf["o"]
	var t: Vector2 = pf["t"]
	_check(bool(pf["rear"]), "main platform has a rear entrance")
	var base: Vector2 = (pf["origin"] as Vector2) + t * float(pf["rear_a"]) + o * float(pf["l1"])
	var top := RailNetwork.surface_offset(base.x + o.x * 0.4, base.y + o.y * 0.4)
	var low := RailNetwork.surface_offset(base.x + o.x * (RailNetwork.REAR_RAMP - 0.3), base.y + o.y * (RailNetwork.REAR_RAMP - 0.3))
	var off := RailNetwork.surface_offset(base.x + o.x * 3.0 + t.x * 3.0, base.y + o.y * 3.0 + t.y * 3.0)
	_check(top > 1.0 and low < 0.25 and top > low, "rear ramp rises from the ground to the platform (%.2f -> %.2f)" % [low, top])
	_check(off == 0.0, "no ground offset beside the rear ramp")
	var st: Dictionary = system.net.stations[0]
	var base_s := Vector2(system.net.line.pos(float(st["s"])).x, system.net.line.pos(float(st["s"])).z)
	var sign_p := base_s + o * (float(pf["l0"]) + 2.4) + t * (-float(pf["len"]) * 0.28)
	var top_y := float(pf["y"]) + RailNetwork.FLOOR
	var out3 := Vector3(o.x, 0.0, o.y)
	var from := Vector3(sign_p.x, top_y + 3.08, sign_p.y) + out3 * 3.0
	var hit := _ray(main, from, from - out3 * 6.0)
	_check(not hit.is_empty(), "station sign board has collision")
	var post := Vector3(sign_p.x, top_y + 1.5, sign_p.y) + Vector3(t.x, 0.0, t.y) * 2.11 + out3 * 3.0
	_check(not _ray(main, post, post - out3 * 6.0).is_empty(), "station sign post has collision")
	player.place_at(Vector3(372.0, 0.0, 402.5))
	system.debug_stage(0, 0, -1.0, false)
	for i in 20:
		await physics_frame
	var cv: TrainVisual = system.consists[0]
	var car: TrainCar = cv.cars[0]
	var inside := car.global_transform * Vector3(0.6, 0.0, 0.0)
	player.place_at(Vector3(inside.x, 0.0, inside.z))
	for i in 12:
		await physics_frame
	var l := car.global_transform.affine_inverse() * player.global_position
	_check(absf(l.x) > 1.5 and not player.in_train(), "player inside a closed train is pushed out of the hull (%.2f)" % l.x)
	var wall := car.global_transform * Vector3(0.0, 2.5, 6.0)
	var side_hit := _ray(main, wall + car.global_transform.basis.x * 3.0, wall - car.global_transform.basis.x * 3.0)
	_check(not side_hit.is_empty(), "carriage wall blocks from outside")
