class_name TrainSystem
extends Node

const VIEW_IN := 300.0
const VIEW_OUT := 380.0
const WAIT_FAR := 85.0
const WAIT_FREE := 140.0
const FLOOR := TrainMeshes.FLOOR
const TICKET_PRICE := 6
const FINE := 40
const MACHINE_REACH := 2.1
const ASK_TIME := 14.0
const ANNOUNCE_RANGE := 70.0
const ENTRANCE_DIST := 34.0
const HULL_HALF := 1.5
const ARRIVAL_WINDOW := 75.0
const ARRIVAL_SPAWN_MIN := 42.0
const SEEN_HOLD := 5.0
const VIEW_MARGIN := 6.0
const FOLK_GAP := 0.6
const IDLE_STEP := 0.045

var net: RailNetwork
var sim: TrainSim
var visuals: RailVisuals
var player: Player
var cam: TopDownCamera
var hud: Hud
var atmosphere: Atmosphere
var rider := TrainRider.new()
var consists: Dictionary = {}
var waiting: Array = []
var walkers: Array[TrainFolk] = []
var rng := RandomNumberGenerator.new()
var sec_per_hour := 60.0
var follow_clock := true
var _expected_hour := 0.0
var _wait_t := 0.0
var _board_queue: Array[Dictionary] = []
var hits := 0
var wanted: Wanted
var peds: PedestrianManager
var wait_goal: Array[int] = []
var last_seen: Array[float] = []
var _clock := 0.0
var ticket := false
var asking := false
var ask_t := 0.0
var eject_pending := false
var checked := false
var conductors: Dictionary = {}
var _was_riding := false
var _board_t := 0.0
var _seek_t := 0.0
var _slack := 0.0


func setup(n: RailNetwork, p: Player, c: TopDownCamera, h: Hud, a: Atmosphere) -> void:
	process_physics_priority = -20
	net = n
	player = p
	cam = c
	hud = h
	atmosphere = a
	rng.seed = 909
	sim = TrainSim.new()
	sim.setup(net)
	if atmosphere != null:
		sec_per_hour = atmosphere.day_minutes * 60.0 / 24.0
		_expected_hour = Atmosphere.hour
		sim.advance(Atmosphere.hour * sec_per_hour, 0.5)
	else:
		sim.advance(60.0, 0.5)
	sim.obstacles = _collect_obstacles
	sim.can_spawn = _spawn_ok
	visuals = RailVisuals.new()
	visuals.name = "RailVisuals"
	add_child(visuals)
	visuals.build(net)
	for pf in net.platforms:
		waiting.append([])
		wait_goal.append(-1)
		last_seen.append(-100.0)
	rider.player = player
	rider.system = self
	rider.cam = cam
	if player != null:
		player.rider = rider
	_update_consists()


func _exit_tree() -> void:
	if RailNetwork.inst == net:
		RailNetwork.inst = null
	if player != null and is_instance_valid(player) and player.rider == rider:
		player.rider = null


func _sync_clock(delta: float) -> void:
	if atmosphere == null or not follow_clock:
		return
	_expected_hour = fposmod(_expected_hour + delta / sec_per_hour, 24.0)
	var diff := fposmod(Atmosphere.hour - _expected_hour + 12.0, 24.0) - 12.0
	if absf(diff) > 0.1:
		if diff > 0.0:
			sim.advance(minf(diff * sec_per_hour, 900.0), 1.0)
		_expected_hour = Atmosphere.hour


func _spawn_ok(p: Vector3) -> bool:
	if player == null:
		return true
	return Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() > VIEW_OUT


func _physics_process(delta: float) -> void:
	_slack += delta
	if consists.is_empty() and not rider.active and not visuals.busy and _slack < IDLE_STEP:
		return
	delta = _slack
	_slack = 0.0
	_clock += delta
	_sync_clock(delta)
	sim.advance(delta)
	_handle_events()
	_update_consists()
	_update_ride(delta)
	_update_boards(delta)
	var dark := Atmosphere.lights_on
	for id in consists:
		var cv: TrainVisual = consists[id]
		cv.update_pose()
		cv.update_state(net, dark)
	visuals.update_state(delta, dark)
	_scan_boarding()
	_update_folk(delta)
	if rider.active and not _rider_ok():
		rider.force_exit()


func _rider_ok() -> bool:
	return rider.train != null and consists.has(rider.train.id)


func _update_consists() -> void:
	var focus := player.global_position if player != null else Vector3.ZERO
	for t in sim.trains:
		if t.phase == Train.Phase.OFF:
			if consists.has(t.id):
				_free_consist(t.id)
			continue
		var mid := net.line.lane_pos(t.car_s(t.car_kinds.size() / 2), t.lane())
		var d := Vector2(mid.x - focus.x, mid.z - focus.z).length()
		var riding := rider.active and rider.train == t
		if not consists.has(t.id) and d < VIEW_IN:
			var cv := TrainVisual.new()
			cv.name = "Train%d" % t.id
			add_child(cv)
			cv.build(t, net.line, rng)
			consists[t.id] = cv
			if not t.freight():
				var k := TrainConductor.make(rng, self, t, cv.cars[(t.id * 2 + t.trip) % cv.cars.size()])
				conductors[t.id] = k
		elif consists.has(t.id) and d > VIEW_OUT and not riding:
			_free_consist(t.id)


func _free_consist(id: int) -> void:
	var cv: TrainVisual = consists[id]
	consists.erase(id)
	conductors.erase(id)
	cv.queue_free()


func set_cutaway(id: int, on: bool) -> void:
	if consists.has(id):
		(consists[id] as TrainVisual).cutaway = on


func neighbour_car(t: Train, car: TrainCar, sign_z: float) -> TrainCar:
	if not consists.has(t.id):
		return null
	var cv: TrainVisual = consists[t.id]
	var step := 1 if sign_z > 0.0 else -1
	if car.flip:
		step = -step
	var j := car.index + step
	if j < 0 or j >= cv.cars.size():
		return null
	return cv.cars[j]


func train_marks() -> PackedVector2Array:
	var out := PackedVector2Array()
	for t in sim.trains:
		if t.phase == Train.Phase.OFF:
			continue
		var p := net.line.lane_pos(t.car_s(t.car_kinds.size() / 2), t.lane())
		out.append(Vector2(p.x, p.z))
	return out


func ride_status(t: Train, car: TrainCar) -> String:
	if t.phase == Train.Phase.DWELL:
		var nm: String = net.stations[t.station]["name"]
		if t.door > 0.6:
			return "Doors open at %s - walk out to leave" % nm
		return "Doors closing"
	var target: String = net.stations[t.target]["name"] if t.target >= 0 else ""
	return "Next stop: %s" % target


func _fmt_time(sec: float) -> String:
	var s := maxi(0, int(ceil(sec)))
	return "%d:%02d" % [s / 60, s % 60]


func train_prompt() -> String:
	if rider.active:
		return rider.prompt()
	if player == null or player.vehicle != null or player.riding != null or player.dead:
		return ""
	var pp := player.global_position
	if _near_machine() >= 0:
		return "[F] Buy ticket (%d zł)" % TICKET_PRICE if not ticket else "You already have a ticket"
	var near := -1
	for pf: Dictionary in net.platforms:
		var rel := Vector2(pp.x, pp.z) - (pf["origin"] as Vector2)
		var a := rel.dot(pf["t"] as Vector2)
		var l := rel.dot(pf["o"] as Vector2)
		if a > -9.0 and a < float(pf["len"]) + 9.0 and l > 0.0 and l < float(pf["l1"]) + 3.0:
			near = int(pf["station"])
			break
	if near < 0:
		return ""
	var rows := sim.departures(near, 1)
	if rows.is_empty():
		return ""
	var row := rows[0]
	var dest: String = net.stations[int(row["dest"])]["name"]
	var late := _late_text(float(row["delay"]))
	if bool(row["boarding"]):
		return "Train to %s - doors open, walk in to board%s" % [dest, late]
	return "Next train to %s in %s%s" % [dest, _fmt_time(float(row["time"])), late]


func _late_text(delay: float) -> String:
	if delay < 60.0:
		return ""
	return " (delayed +%d min)" % maxi(1, roundi(delay / 60.0))


func _scan_boarding() -> void:
	if rider.active or player == null or player.dead or not player.visible:
		return
	if player.vehicle != null or player.riding != null or player.water_state != WaterState.DRY:
		return
	for id in consists:
		var cv: TrainVisual = consists[id]
		var t := cv.train
		var car := cv.car_containing(player.global_position, -0.6)
		if car == null:
			continue
		var l := car.global_transform.affine_inverse() * player.global_position
		var open := t.phase == Train.Phase.DWELL and t.door >= 0.15
		if open and absf(l.x) < 1.45 and l.y > FLOOR - 0.7 and l.y < FLOOR + 1.3:
			rider.enter(car, t)
			return
		if absf(l.x) < HULL_HALF:
			var side := 1.0 if l.x >= 0.0 else -1.0
			var out := car.global_transform * Vector3(side * (HULL_HALF + 0.45), l.y, l.z)
			player._place_on_surface(Vector3(out.x, player.global_position.y, out.z))
			return


func _collect_obstacles(from: Vector3, radius: float) -> Array:
	var out: Array = []
	var r2 := radius * radius
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v == null or not is_instance_valid(v):
			continue
		if Vector2(v.global_position.x - from.x, v.global_position.z - from.z).length_squared() < r2:
			var f := v.forward()
			out.append({"pos": v.global_position, "axis": Vector2(f.x, f.z).normalized(), "half": Vector2(v.width, v.length) * 0.5, "node": v})
	if player != null and not rider.active and player.vehicle == null and player.riding == null and not player.dead:
		if Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length_squared() < r2:
			out.append({"pos": player.global_position, "radius": 0.45, "node": player})
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null or ped.state == Pedestrian.State.DOWN:
			continue
		if Vector2(ped.global_position.x - from.x, ped.global_position.z - from.z).length_squared() < r2:
			out.append({"pos": ped.global_position, "radius": 0.4, "node": ped})
	return out


func _handle_events() -> void:
	for e: Dictionary in sim.events:
		var id: int = e["train"]
		var cv: TrainVisual = consists.get(id)
		match String(e["type"]):
			"chime_open", "chime_close", "horn":
				if cv != null:
					cv.play_event(String(e["type"]))
				if String(e["type"]) != "horn":
					_announce(id, String(e["type"]) == "chime_open")
			"alight":
				if cv != null:
					_alight_folk(cv, int(e["car"]), int(e["seat"]))
			"board":
				if cv != null and rng.randf() < 0.8:
					cv.spawn_seated(cv.cars[int(e["car"])], int(e["seat"]), rng)
			"hit":
				_apply_hit(e)
	sim.events.clear()


func _apply_hit(e: Dictionary) -> void:
	var node: Object = e["node"]
	if node == null or not is_instance_valid(node):
		return
	hits += 1
	var t := sim.trains[int(e["train"])]
	var forward := net.line.flat_tangent(t.head) * t.dir
	var speed: float = e["speed"]
	var head_pos := net.line.lane_pos(t.head, t.lane())
	if Combat.inst != null and Combat.inst.camera != null:
		Combat.inst.camera.add_shake(0.5)
	if node is Vehicle:
		var v := node as Vehicle
		v.take_damage(320.0, {"kind": "train", "from": head_pos})
		v.apply_central_impulse(forward * v.mass * speed * 0.9 + Vector3.UP * v.mass * 2.5)
		v.apply_torque_impulse(Vector3(0.0, v.mass * 3.0, 0.0))
	elif node is Player:
		(node as Player).take_damage(80.0, {"kind": "vehicle", "push": forward * 16.0, "from": head_pos})
	elif node.has_method("take_damage"):
		node.call("take_damage", 400.0, {"kind": "vehicle", "push": forward * 14.0, "from": head_pos})


func _door_for(cv: TrainVisual, car: TrainCar, seat_z: float) -> Dictionary:
	var best := {}
	var best_d := INF
	for dz: Dictionary in car.door_zones():
		if car.door_open_side(float(dz["side"])) < 0.5:
			continue
		var d := absf(float(dz["z"]) - seat_z)
		if d < best_d:
			best_d = d
			best = dz
	return best


func _alight_folk(cv: TrainVisual, ci: int, seat_i: int) -> void:
	var car := cv.cars[ci]
	if not car.folk.has(seat_i):
		return
	var f: TrainFolk = car.folk[seat_i]
	cv.folk_count = maxi(0, cv.folk_count - 1)
	var seat: Dictionary = (car.spec["seats"] as Array)[seat_i]
	var sp: Vector3 = seat["position"]
	var door := _door_for(cv, car, sp.z)
	var xf := car.global_transform
	var start := f.global_position
	f.release_seat()
	f.get_parent().remove_child(f)
	add_child(f)
	f.global_position = start
	if door.is_empty():
		f.queue_free()
		return
	var side: float = door["side"]
	var dz: float = door["z"]
	var pts: Array[Vector3] = []
	pts.append(xf * Vector3(0.0, FLOOR, sp.z))
	pts.append(xf * Vector3(0.0, FLOOR, dz))
	pts.append(xf * Vector3(side * 1.8, FLOOR, dz))
	var o3 := Vector3(train_o(cv.train).x, 0.0, train_o(cv.train).y)
	var pf := net.platform_for(cv.train.station, net.lane_for(cv.train.station, cv.train.dir))
	var out := xf * Vector3(side * 2.9, FLOOR, dz)
	if not pf.is_empty():
		var rel := Vector2(out.x, out.z) - (pf["origin"] as Vector2)
		var a := rel.dot(pf["t"] as Vector2)
		var ramp: int = pf["ramp_end"]
		var a_goal := (float(pf["len"]) + RailNetwork.RAMP + ENTRANCE_DIST) if ramp > 0 else -(RailNetwork.RAMP + ENTRANCE_DIST)
		var l_goal := float(pf["l0"]) + 1.4 + rng.randf() * 1.6
		var origin: Vector2 = pf["origin"]
		var q1 := origin + (pf["t"] as Vector2) * a + (pf["o"] as Vector2) * (float(pf["l0"]) + 1.0)
		var q2 := origin + (pf["t"] as Vector2) * a_goal + (pf["o"] as Vector2) * l_goal
		pts.append(Vector3(q1.x, out.y, q1.y))
		pts.append(Vector3(q2.x, out.y - 1.0, q2.y))
	else:
		pts.append(out)
	f.train_id = cv.train.id
	walkers.append(f)
	if peds != null and pts.size() > 4:
		var route := PackedVector2Array()
		for k in range(4, pts.size()):
			route.append(Vector2(pts[k].x, pts[k].z))
		var head: Array[Vector3] = []
		head.assign(pts.slice(0, 4))
		f.walk_path(head, func(fo: TrainFolk) -> void: _hand_over(fo, route))
		return
	f.walk_path(pts, _on_walker_done)


func _hand_over(f: TrainFolk, route: PackedVector2Array) -> void:
	walkers.erase(f)
	if not is_instance_valid(f):
		return
	if peds == null or not is_instance_valid(peds):
		f.queue_free()
		return
	peds.adopt_walker(f.body, Vector2(f.global_position.x, f.global_position.z), route, true)
	f.queue_free()


func train_o(t: Train) -> Vector2:
	return t.door_o


func _on_walker_done(f: TrainFolk) -> void:
	walkers.erase(f)
	if is_instance_valid(f):
		f.queue_free()


func _platform_center(pf: Dictionary) -> Vector3:
	var o: Vector2 = pf["o"]
	var t: Vector2 = pf["t"]
	var c := (pf["origin"] as Vector2) + t * (float(pf["len"]) * 0.5) + o * ((float(pf["l0"]) + float(pf["l1"])) * 0.5)
	return Vector3(c.x, float(pf["y"]) + FLOOR, c.y)


func _wait_target(pi: int) -> int:
	var pf: Dictionary = net.platforms[pi]
	var st: Dictionary = net.stations[int(pf["station"])]
	if st["terminus"] != "":
		return 4
	return 2


func _separate_walkers() -> void:
	var n := walkers.size()
	for f: TrainFolk in walkers:
		if is_instance_valid(f):
			f.blocked = false
	for i in n:
		var a := walkers[i]
		if not is_instance_valid(a) or a.mode != TrainFolk.Mode.WALK:
			continue
		for j in range(i + 1, n):
			var b := walkers[j]
			if not is_instance_valid(b) or b.mode != TrainFolk.Mode.WALK:
				continue
			var rel := Vector2(b.global_position.x - a.global_position.x, b.global_position.z - a.global_position.z)
			if rel.length_squared() > FOLK_GAP * FOLK_GAP:
				continue
			if absf(a.global_position.y - b.global_position.y) > 1.2:
				continue
			if a.remaining() > b.remaining():
				a.blocked = true
			else:
				b.blocked = true


func _update_folk(delta: float) -> void:
	_separate_walkers()
	_wait_t -= delta
	if _wait_t <= 0.0:
		_wait_t = 0.5
		_refresh_waiting()
	for i in range(_board_queue.size() - 1, -1, -1):
		var q := _board_queue[i]
		q["t"] = float(q["t"]) - delta
		if float(q["t"]) <= 0.0:
			_board_queue.remove_at(i)
			_start_boarding(q["folk"], q["pi"], q["train"])


func _in_view(p: Vector3) -> bool:
	if player != null and Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() < ARRIVAL_SPAWN_MIN * 0.5:
		return true
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return false
	for o: Vector3 in [Vector3.ZERO, Vector3(VIEW_MARGIN, 0, 0), Vector3(-VIEW_MARGIN, 0, 0), Vector3(0, 0, VIEW_MARGIN), Vector3(0, 0, -VIEW_MARGIN), Vector3(0, 2.0, 0)]:
		if cam.is_position_in_frustum(p + o):
			return true
	return false


func _spot_for(pf: Dictionary) -> Vector3:
	var a := (float(pf["len"]) - 6.0) * rng.randf() + 3.0
	var l := float(pf["l0"]) + 1.2 + rng.randf() * (float(pf["l1"]) - float(pf["l0"]) - 2.0)
	var q := (pf["origin"] as Vector2) + (pf["t"] as Vector2) * a + (pf["o"] as Vector2) * l
	return Vector3(q.x, float(pf["y"]) + FLOOR, q.y)


func _refresh_waiting() -> void:
	var pp := player.global_position if player != null else Vector3.ZERO
	for pi in net.platforms.size():
		var pf: Dictionary = net.platforms[pi]
		var arr: Array = waiting[pi]
		for k in range(arr.size() - 1, -1, -1):
			if not is_instance_valid(arr[k]):
				arr.remove_at(k)
		var c := _platform_center(pf)
		var gate := _entrance(pf)
		var d := Vector2(c.x - pp.x, c.z - pp.z).length()
		if _in_view(c) or _in_view(gate):
			last_seen[pi] = _clock
		var docked := _docked_train(pi)
		if d > WAIT_FREE and _clock - last_seen[pi] >= SEEN_HOLD:
			for f: TrainFolk in arr:
				f.queue_free()
			arr.clear()
			continue
		if docked != null and docked.door > 0.5:
			if wait_goal[pi] >= 0:
				wait_goal[pi] = -2
			for f: TrainFolk in arr:
				if not f.has_meta("boarding"):
					f.set_meta("boarding", true)
					_board_queue.append({"t": 0.4 + rng.randf() * 5.0, "folk": f, "pi": pi, "train": docked.id})
			continue
		if docked == null and wait_goal[pi] == -2:
			wait_goal[pi] = -1
		if d >= WAIT_FAR or docked != null:
			continue
		var rows := sim.departures(int(pf["station"]), 1)
		if rows.is_empty() or float(rows[0]["time"]) > ARRIVAL_WINDOW or int(rows[0]["lane"]) != int(pf["lane"]):
			continue
		if wait_goal[pi] < 0:
			wait_goal[pi] = rng.randi_range(1, _wait_target(pi))
		if arr.size() >= wait_goal[pi] or _clock - last_seen[pi] < SEEN_HOLD:
			continue
		var gate_seen := _in_view(gate)
		var gate_far := Vector2(gate.x - pp.x, gate.z - pp.z).length() >= ARRIVAL_SPAWN_MIN
		var spot := _spot_for(pf)
		var face := -(pf["o"] as Vector2)
		var f := TrainFolk.make(rng)
		if not gate_seen and gate_far and rng.randf() < 0.5:
			add_child(f)
			f.stand_at(gate, 0.0)
			f.wait_station = int(pf["station"])
			f.face_yaw = atan2(-face.x, -face.y)
			arr.append(f)
			var on_the_way: Array[Vector3] = [Vector3(gate.x, spot.y, gate.z), spot]
			f.walk_path(on_the_way, _on_arrived)
		elif not _in_view(spot):
			add_child(f)
			f.stand_at(spot, atan2(-face.x, -face.y))
			f.wait_station = int(pf["station"])
			f.face_yaw = atan2(-face.x, -face.y)
			arr.append(f)
		else:
			f.free()


func _entrance(pf: Dictionary) -> Vector3:
	var ramp: int = pf["ramp_end"]
	var a := (float(pf["len"]) + RailNetwork.RAMP + ENTRANCE_DIST) if ramp > 0 else -(RailNetwork.RAMP + ENTRANCE_DIST)
	var l := (float(pf["l0"]) + float(pf["l1"])) * 0.5
	var q := (pf["origin"] as Vector2) + (pf["t"] as Vector2) * a + (pf["o"] as Vector2) * l
	return Vector3(q.x, WorldChunk.ground_height(q.x, q.y), q.y)


func _on_arrived(f: TrainFolk) -> void:
	if is_instance_valid(f):
		f.rotation.y = f.face_yaw


func _docked_train(pi: int) -> Train:
	var pf: Dictionary = net.platforms[pi]
	for t in sim.trains:
		if t.phase == Train.Phase.DWELL and t.station == int(pf["station"]) and net.lane_for(t.station, t.dir) == int(pf["lane"]) and consists.has(t.id):
			return t
	return null


func _start_boarding(folk_ref: Variant, pi: int, train_id: int) -> void:
	if not is_instance_valid(folk_ref):
		return
	var f: TrainFolk = folk_ref
	if not consists.has(train_id):
		f.remove_meta("boarding")
		return
	var cv: TrainVisual = consists[train_id]
	var pf: Dictionary = net.platforms[pi]
	if cv.train.phase != Train.Phase.DWELL or cv.train.door < 0.4:
		f.remove_meta("boarding")
		return
	var best_car: TrainCar
	var best_door := {}
	var best_d := INF
	for car in cv.cars:
		for dz: Dictionary in car.door_zones():
			if car.door_open_side(float(dz["side"])) < 0.5:
				continue
			var w := car.global_transform * Vector3(float(dz["side"]) * 1.75, FLOOR, float(dz["z"]))
			var d := Vector2(w.x - f.global_position.x, w.z - f.global_position.z).length() + rng.randf() * 4.0
			if d < best_d:
				best_d = d
				best_car = car
				best_door = dz
	if best_car == null:
		f.remove_meta("boarding")
		return
	var xf := best_car.global_transform
	var side: float = best_door["side"]
	var dz: float = best_door["z"]
	var gate := xf * Vector3(side * 2.4, FLOOR, dz)
	var inside := xf * Vector3(side * 1.1, FLOOR, dz)
	var arr: Array = waiting[pi]
	arr.erase(f)
	f.train_id = train_id
	f.car_index = best_car.index
	walkers.append(f)
	f.walk_path([gate, inside], _on_boarded)


func _on_boarded(f: TrainFolk) -> void:
	walkers.erase(f)
	if not is_instance_valid(f):
		return
	var id := f.train_id
	if consists.has(id):
		var cv: TrainVisual = consists[id]
		var ci := clampi(f.car_index, 0, cv.cars.size() - 1)
		var seats: PackedByteArray = cv.train.car_seats[ci]
		var free: Array[int] = []
		for i in seats.size():
			if seats[i] == 0 and not cv.cars[ci].folk.has(i):
				free.append(i)
		if not free.is_empty():
			var pick := free[rng.randi() % free.size()]
			if sim.claim_seat(cv.train, ci, pick, 1):
				cv.spawn_seated(cv.cars[ci], pick, rng)
	f.queue_free()


func _near_machine() -> int:
	if player == null or visuals == null:
		return -1
	var pp := player.global_position
	for m: Dictionary in visuals.machines:
		var mp: Vector3 = m["pos"]
		if Vector2(pp.x - mp.x, pp.z - mp.z).length() < MACHINE_REACH and absf(pp.y - mp.y) < 1.6:
			return int(m["station"])
	return -1


func use_outside() -> bool:
	if rider.active or player == null or player.dead:
		return false
	if _near_machine() < 0:
		return false
	buy_ticket()
	return true


func buy_ticket() -> void:
	if ticket:
		hud_toast("You already have a ticket.")
	elif player.money < TICKET_PRICE:
		hud_toast("Not enough cash for a ticket.")
	else:
		player.money -= TICKET_PRICE
		ticket = true
		hud_toast("Ticket bought (%d zł)." % TICKET_PRICE)


func hud_toast(text: String) -> void:
	if hud != null:
		hud.toast(text)


func answer_fine() -> void:
	if not asking:
		return
	if player.money < FINE:
		hud_toast("Not enough cash for the fine. Space to refuse.")
		return
	player.money -= FINE
	ticket = true
	checked = true
	asking = false
	hud_toast("Fine paid (%d zł). Conductor: Keep the receipt." % FINE)


func refuse_ticket() -> void:
	asking = false
	checked = true
	eject_pending = true
	hud_toast("Conductor: Then you get off at the next stop. Police are on their way.")
	if wanted != null and player != null:
		wanted.report(0.5, player.global_position)


func eject_done() -> void:
	eject_pending = false
	hud_toast("The conductor threw you off the train.")


func _update_ride(delta: float) -> void:
	var riding := rider.active
	if riding and not _was_riding:
		checked = ticket
		asking = false
		eject_pending = false
		_seek_t = 6.0
	elif not riding and _was_riding:
		ticket = false
		asking = false
		eject_pending = false
	_was_riding = riding
	for id in conductors.keys():
		var k: TrainConductor = conductors[id]
		if not is_instance_valid(k):
			conductors.erase(id)
			continue
		var seeking := false
		var tcar: TrainCar = null
		var tz := 0.0
		if riding and rider.train.id == id and not checked and not asking and _seek_t <= 0.0:
			seeking = true
			tcar = rider.car
			tz = rider.local.z
		k.update(delta, tcar, tz, seeking)
	if not riding:
		return
	_seek_t = maxf(_seek_t - delta, 0.0)
	var kd: TrainConductor = conductors.get(rider.train.id)
	if kd != null and not checked and not asking and kd.car == rider.car and absf(kd.z - rider.local.z) < TrainConductor.REACH + 0.4:
		if ticket:
			checked = true
			hud_toast("Conductor: Thank you.")
		else:
			asking = true
			ask_t = ASK_TIME
			hud_toast("Conductor: Ticket, please!")
	if asking:
		ask_t -= delta
		if Input.is_action_just_pressed("dodge") or ask_t <= 0.0:
			refuse_ticket()
	if eject_pending and rider.train.phase == Train.Phase.DWELL and rider.train.door > 0.8:
		rider.eject()


func _update_boards(delta: float) -> void:
	_board_t -= delta
	if _board_t > 0.0 or visuals == null:
		return
	_board_t = 1.0
	var pp := player.global_position if player != null else Vector3.ZERO
	for bd: Dictionary in visuals.boards:
		var i: int = bd["station"]
		var bp: Vector3 = bd["pos"]
		if Vector2(bp.x - pp.x, bp.z - pp.z).length() > 160.0:
			continue
		visuals.set_board(i, board_text(i))


func board_text(st: int) -> String:
	var lines: PackedStringArray = ["DEPARTURES"]
	for row in sim.departures(st, 3):
		var dest: String = net.stations[int(row["dest"])]["name"]
		var when := "BOARDING" if bool(row["boarding"]) else _fmt_time(float(row["time"]))
		lines.append("%s  Pl.%d  %s" % [dest, int(row["lane"]) + 1, when])
		var delay := float(row["delay"])
		if delay >= 60.0:
			lines.append("   DELAYED +%d min" % maxi(1, roundi(delay / 60.0)))
	return "\n".join(lines)


func _announce(id: int, arriving: bool) -> void:
	if player == null or rider.active or hud == null:
		return
	var t := sim.trains[id]
	if t.station < 0:
		return
	var pf := net.platform_for(t.station, net.lane_for(t.station, t.dir))
	if pf.is_empty():
		return
	var c := _platform_center(pf)
	if Vector2(c.x - player.global_position.x, c.z - player.global_position.z).length() > ANNOUNCE_RANGE:
		return
	var dest := ""
	var lane := 0
	for row in sim.departures(t.station, 3):
		if int(row["train"]) == id:
			dest = net.stations[int(row["dest"])]["name"]
			lane = int(row["lane"])
			break
	if dest.is_empty():
		return
	var word := "arriving at" if arriving else "departing from"
	hud.toast("Train to %s %s platform %d%s" % [dest, word, lane + 1, _late_text(t.delay)])


func debug_stage(id: int, station: int, dir: float, open: bool, depart_in: float = 1.0e6) -> void:
	var t := sim.trains[id]
	t.phase = Train.Phase.DWELL
	t.station = station
	t.dir = dir
	t.target = -1
	t.head = net.head_stop(station, dir, t.length)
	t.v = 0.0
	t.door_cmd = open
	t.door = 1.0 if open else 0.0
	t.depart_at = sim.clock + depart_in
	t.pending.clear()
	t.door_o = sim._platform_o(t)
	follow_clock = false


func debug_run(id: int, s: float, dir: float, speed: float) -> void:
	var t := sim.trains[id]
	t.phase = Train.Phase.RUN
	t.dir = dir
	t.head = s
	t.v = speed
	t.door_cmd = false
	t.door = 0.0
	t.target = net.stations.size() - 1 if dir > 0.0 else 0
	follow_clock = false


func debug_ride(id: int, car_index: int) -> bool:
	if not consists.has(id):
		return false
	var cv: TrainVisual = consists[id]
	var car := cv.cars[clampi(car_index, 0, cv.cars.size() - 1)]
	player.global_position = car.global_transform * Vector3(0.0, FLOOR, 0.0)
	rider.enter(car, cv.train)
	return rider.active
