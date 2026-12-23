class_name TrainSim
extends RefCounted

const ACCEL := 1.0
const SERVICE_BRAKE := 0.9
const BRAKE_MAX := 1.3
const EMERGENCY_BRAKE := 3.2
const DOOR_TIME := 2.2
const MIN_DWELL := 30.0
const SAFE := 26.0
const GRANT_DIST := 150.0
const SCAN_PERIOD := 0.2
const TRACK_HALF := 1.9
const TRACK_CLEAR := 3.5
const NOMINAL_SPEED := 15.0
const NOMINAL_PAD := 20.0
const LAYOUT := [0, 1, 2, 1]
const BLOCK_NONE := -1
const FREIGHT_SPEED := 14.0
const FREIGHT_GAP_MIN := 330.0
const FREIGHT_GAP_SPAN := 240.0
const FREIGHT_CARS := ["locomotive", "boxcar", "coal_wagon", "tank_wagon"]

var net: RailNetwork
var line: RailLine
var trains: Array[Train] = []
var clock := 0.0
var owner_of: Dictionary = {}
var events: Array[Dictionary] = []
var obstacles: Callable = Callable()
var can_spawn: Callable = Callable()
var freight_reserve := ""
var collisions := 0
var stop_count := 0
var min_gap := INF


func setup(n: RailNetwork, configs: Array[Dictionary] = []) -> void:
	net = n
	line = n.line
	owner_of = {"X1": BLOCK_NONE, "Z0": BLOCK_NONE, "Z1": BLOCK_NONE, "X2": BLOCK_NONE}
	var cfgs := configs
	if cfgs.is_empty():
		cfgs = default_configs()
	for cfg in cfgs:
		_add_train(cfg)


static func default_configs() -> Array[Dictionary]:
	return [
		{"kind": "emu", "cars": 3, "livery": "lagoon", "start": 0, "offset": 24.0},
		{"kind": "railbus", "cars": 1, "livery": "orchard", "start": 2, "offset": -1.0},
		{"kind": "freight", "cars": 4, "car_kinds": FREIGHT_CARS, "livery": "orchard", "start": -1, "offset": 140.0},
	]


func _add_train(cfg: Dictionary) -> void:
	var t := Train.new()
	t.id = trains.size()
	t.kind = String(cfg["kind"])
	t.livery = String(cfg.get("livery", "lagoon"))
	var count := int(cfg["cars"])
	var kinds: Array = cfg.get("car_kinds", [])
	for i in count:
		var ck: String = String(kinds[i]) if not kinds.is_empty() else t.kind
		t.car_kinds.append(ck)
		t.car_flip.append(i == count - 1 and count > 1 and kinds.is_empty())
		var spec := TrainMeshes.car_spec(ck)
		t.car_len.append(float(spec["length"]))
		var seats := PackedByteArray()
		seats.resize((spec["seats"] as Array).size())
		t.car_seats.append(seats)
	var total := 0.0
	for l in t.car_len:
		total += l
	t.length = total + Train.CAR_GAP * (count - 1)
	if t.freight():
		t.phase = Train.Phase.OFF
		t.station = -1
		t.leg = 0
		t.dir = 1.0
		t.head = 0.0
		t.depart_at = float(cfg["offset"])
		trains.append(t)
		return
	t.leg = int(cfg["start"])
	t.station = LAYOUT[t.leg]
	var start_term: String = net.stations[t.station]["terminus"]
	t.dir = -1.0 if start_term == "start" else (1.0 if start_term == "end" else (1.0 if t.leg < 2 else -1.0))
	t.target = -1
	t.head = net.head_stop(t.station, t.dir, t.length)
	t.phase = Train.Phase.DWELL
	t.door_o = _platform_o(t)
	var offset := float(cfg["offset"])
	if offset < 0.0:
		offset = _cycle_time(t) * 0.5 + 24.0
	t.plan_index = 0
	t.plan_t = offset
	t.depart_at = offset
	t.arrived_at = offset - 40.0
	_fill_seats(t, 0.2)
	trains.append(t)
	t.door_cmd = clock < t.depart_at - 10.0
	t.door = 1.0 if t.door_cmd else 0.0


func _hash(a: int, b: int) -> int:
	return absi((a * 73856093) ^ (b * 19349663) ^ 0x5bd1e995) % 100003


func _rand01(a: int, b: int, c: int = 0) -> float:
	return float(_hash(a * 31 + c, b)) / 100003.0


func _fill_seats(t: Train, ratio: float) -> void:
	for ci in t.car_seats.size():
		var seats := t.car_seats[ci]
		for k in seats.size():
			seats[k] = 1 if _rand01(t.id + 1, ci * 97 + k, 7) < ratio else 0


func dwell_for(t: Train, n: int) -> float:
	return MIN_DWELL + float(_hash(t.id + 3, n) % 16)


func nominal_run(a: int, b: int) -> float:
	var d := absf(float(net.stations[a]["s"]) - float(net.stations[b]["s"]))
	return d / NOMINAL_SPEED + NOMINAL_PAD


func _cycle_time(t: Train) -> float:
	var total := 0.0
	for i in LAYOUT.size():
		var a: int = LAYOUT[i]
		var b: int = LAYOUT[(i + 1) % LAYOUT.size()]
		total += nominal_run(a, b) + dwell_for(t, i)
	return total


func _platform_o(t: Train) -> Vector2:
	var pf := net.platform_for(t.station, net.lane_for(t.station, t.dir))
	if pf.is_empty():
		return Vector2.ZERO
	return pf["o"] as Vector2


func advance(dt: float, max_step := 0.05) -> void:
	var n := maxi(1, ceili(dt / max_step))
	var h := dt / float(n)
	for i in n:
		_step(h)


func _step(dt: float) -> void:
	clock += dt
	for t in trains:
		_update_blocks(t)
	for t in trains:
		_update_train(t, dt)
	_update_crossings(dt)
	_update_signals()
	_check_gaps()
	if events.size() > 64:
		events = events.slice(events.size() - 32)


func extent_blocks(t: Train) -> Array[String]:
	var e := t.extent()
	var out: Array[String] = []
	if not line.has_loop:
		out.append("X1")
		return out
	if e.x < line.loop_s0:
		out.append("X1")
	if e.y > line.loop_s1:
		out.append("X2")
	if e.y > line.loop_s0 and e.x < line.loop_s1:
		out.append("Z1" if t.lane() == 1 else "Z0")
	return out


func route(dir: float) -> Array[String]:
	var out: Array[String] = []
	if not line.has_loop:
		out.append("X1")
	elif dir > 0.0:
		out.append_array(["X1", "Z0", "X2"])
	else:
		out.append_array(["X2", "Z1", "X1"])
	return out


func block_range(b: String) -> Vector2:
	match b:
		"X1":
			return Vector2(0.0, line.loop_s0 if line.has_loop else line.length)
		"X2":
			return Vector2(line.loop_s1, line.length)
		_:
			return Vector2(line.loop_s0, line.loop_s1)


func _head_block(t: Train) -> int:
	var order := route(t.dir)
	var probe := t.head + t.dir * 0.01
	for i in order.size():
		var r := block_range(order[i])
		if probe >= r.x and probe <= r.y:
			if i + 1 < order.size() and probe == r.y and t.dir > 0.0:
				continue
			return i
	return order.size() - 1


func _update_blocks(t: Train) -> void:
	if t.phase == Train.Phase.OFF:
		for b in owner_of.keys():
			if owner_of[b] == t.id:
				owner_of[b] = BLOCK_NONE
		t.limit_s = INF
		return
	var order := route(t.dir)
	var mine := extent_blocks(t)
	for b in owner_of.keys():
		if owner_of[b] == t.id and not mine.has(b) and not t.holding_block:
			owner_of[b] = BLOCK_NONE
	for b in mine:
		if owner_of[b] == BLOCK_NONE:
			owner_of[b] = t.id
	t.limit_s = INF
	var hi := _head_block(t)
	if hi + 1 >= order.size():
		return
	var cur := order[hi]
	var nxt := order[hi + 1]
	var r := block_range(cur)
	var boundary := r.y if t.dir > 0.0 else r.x
	var to_boundary := (boundary - t.head) * t.dir
	if owner_of[nxt] == t.id:
		return
	if to_boundary > GRANT_DIST + t.v * 8.0:
		t.limit_s = boundary - t.dir * SAFE
		return
	if owner_of[nxt] == BLOCK_NONE and not _reserved(t, nxt):
		owner_of[nxt] = t.id
		return
	t.limit_s = boundary - t.dir * SAFE


func _update_train(t: Train, dt: float) -> void:
	if t.phase == Train.Phase.OFF:
		_freight_wait(t)
		return
	t.horn_t = maxf(0.0, t.horn_t - dt)
	t.scan_t -= dt
	if t.scan_t <= 0.0:
		t.scan_t = SCAN_PERIOD
		_scan_obstacles(t)
	_update_doors(t, dt)
	if t.phase == Train.Phase.DWELL:
		t.v = 0.0
		_dwell(t, dt)
		return
	_run(t, dt)


func _update_doors(t: Train, dt: float) -> void:
	var goal := 1.0 if t.door_cmd else 0.0
	t.door = move_toward(t.door, goal, dt / DOOR_TIME)


func _dwell(t: Train, dt: float) -> void:
	var left := t.depart_at - clock
	if t.door_cmd and left < 9.0:
		t.door_cmd = false
		events.append({"type": "chime_close", "train": t.id, "t": clock})
	t.held = ""
	_process_pending(t)
	if left > 0.0 or t.door > 0.0:
		return
	if not _may_depart(t):
		t.held = "signal"
		return
	_depart(t)


func _may_depart(t: Train) -> bool:
	var order := route(t.dir)
	var hi := _head_block(t)
	if hi + 1 >= order.size():
		return true
	var nxt := order[hi + 1]
	var r := block_range(order[hi])
	var boundary := r.y if t.dir > 0.0 else r.x
	if (boundary - t.head) * t.dir > GRANT_DIST:
		return true
	if owner_of[nxt] == t.id:
		return true
	if owner_of[nxt] == BLOCK_NONE and not _reserved(t, nxt):
		owner_of[nxt] = t.id
		return true
	return false


func _reserved(t: Train, block: String) -> bool:
	return freight_reserve == block and not t.freight()


func _depart(t: Train) -> void:
	var next_leg := (t.leg + 1) % LAYOUT.size()
	var new_dir := _next_dir(t)
	if new_dir != t.dir:
		t.head -= t.dir * t.length
	t.delay = maxf(0.0, clock - t.plan_t)
	t.dir = new_dir
	t.plan_arr = t.plan_t + nominal_run(t.station, LAYOUT[next_leg])
	t.leg = next_leg
	t.target = LAYOUT[next_leg]
	t.phase = Train.Phase.RUN
	t.v = 0.0
	t.emergency = false
	t.door_closing_warned = false
	t.trip += 1


func _next_dir(t: Train) -> float:
	var term: String = net.stations[t.station]["terminus"]
	if term == "start":
		return 1.0
	if term == "end":
		return -1.0
	var next_station: int = LAYOUT[(t.leg + 1) % LAYOUT.size()]
	return 1.0 if next_station > t.station else -1.0


func _run(t: Train, dt: float) -> void:
	var stop_head := _stop_head(t)
	var d_stop := (stop_head - t.head) * t.dir
	var cap := net.speed_cap
	if t.freight():
		cap = FREIGHT_SPEED
	var step_ahead := 12.0
	var x := 0.0
	var reach := 260.0
	while x <= reach:
		var limit := line.limit_at(t.head + t.dir * x)
		cap = minf(cap, sqrt(limit * limit + 2.0 * SERVICE_BRAKE * x))
		x += step_ahead
	cap = minf(cap, sqrt(2.0 * SERVICE_BRAKE * maxf(d_stop - 0.2, 0.0)) + 0.35)
	if is_finite(t.limit_s):
		var d_block := (t.limit_s - t.head) * t.dir
		cap = minf(cap, sqrt(2.0 * SERVICE_BRAKE * maxf(d_block, 0.0)))
	var brake := BRAKE_MAX
	t.emergency = false
	if t.obstacle_d < INF:
		var room := t.obstacle_d - 4.0
		var allowed := sqrt(2.0 * 1.6 * maxf(room, 0.0))
		if allowed < cap:
			cap = allowed
			if t.v * t.v / (2.0 * BRAKE_MAX) > room:
				brake = EMERGENCY_BRAKE
				t.emergency = true
		if t.obstacle_d < 160.0 and t.horn_t <= 0.0 and t.v > 1.0:
			t.horn_t = 5.0
			events.append({"type": "horn", "train": t.id, "t": clock})
	if t.v < cap:
		t.v = minf(cap, t.v + ACCEL * dt)
	else:
		t.v = maxf(cap, t.v - brake * dt)
	if not t.freight():
		t.delay = maxf(t.delay, clock - t.plan_arr)
	var travel := t.v * dt
	t.head += t.dir * travel
	t.distance += travel
	var past := (t.head - stop_head) * t.dir
	if past > 0.0:
		t.head = stop_head
		t.v = 0.0
	if d_stop < 1.5 and t.v < 0.25 and not t.emergency:
		_arrive(t, stop_head)


func _stop_head(t: Train) -> float:
	if t.freight():
		return line.length - 6.0 if t.dir > 0.0 else 6.0 + t.length
	return net.head_stop(t.target, t.dir, t.length)


func _freight_wait(t: Train) -> void:
	t.v = 0.0
	if clock < t.depart_at:
		return
	var east := t.trip % 2 == 0
	var block := "X1" if east else "X2"
	if can_spawn.is_valid() and not bool(can_spawn.call(line.lane_pos(0.0 if east else line.length, 0 if east else 1))):
		freight_reserve = ""
		return
	freight_reserve = block
	if owner_of[block] != BLOCK_NONE:
		return
	var span := t.length + 70.0
	for o in trains:
		if o == t or o.phase == Train.Phase.OFF:
			continue
		var e := o.extent()
		if (east and e.x < span) or (not east and e.y > line.length - span):
			return
	freight_reserve = ""
	var want_dir := 1.0 if east else -1.0
	if want_dir != t.dir:
		t.car_kinds.reverse()
		t.car_len.reverse()
		t.car_flip.reverse()
		t.car_seats.reverse()
	t.dir = want_dir
	t.head = t.length if east else line.length - t.length
	t.v = 2.0
	t.phase = Train.Phase.RUN
	t.target = -2
	t.limit_s = INF
	t.obstacle_d = INF
	t.emergency = false
	t.trip += 1
	owner_of[block] = t.id


func _freight_done(t: Train) -> void:
	t.phase = Train.Phase.OFF
	t.v = 0.0
	t.target = -1
	t.depart_at = clock + FREIGHT_GAP_MIN + float(_hash(t.id + 11, t.trip) % int(FREIGHT_GAP_SPAN))
	events.append({"type": "freight_gone", "train": t.id, "t": clock})


func _arrive(t: Train, stop_head: float) -> void:
	if t.freight():
		_freight_done(t)
		return
	t.delay = maxf(0.0, clock - t.plan_arr)
	t.head = stop_head
	t.v = 0.0
	t.phase = Train.Phase.DWELL
	t.station = t.target
	t.target = -1
	t.arrived_at = clock
	t.door_o = _platform_o(t)
	stop_count += 1
	var n := LAYOUT.size()
	t.plan_index += 1
	var seg_from: int = LAYOUT[(t.leg + n - 1) % n]
	var plan_next := t.plan_t + nominal_run(seg_from, t.station) + dwell_for(t, t.leg)
	t.plan_t = plan_next
	t.depart_at = maxf(clock + MIN_DWELL, plan_next)
	t.door_cmd = true
	events.append({"type": "chime_open", "train": t.id, "t": clock, "station": t.station})
	_schedule_exchange(t)


func _schedule_exchange(t: Train) -> void:
	var term: String = net.stations[t.station]["terminus"]
	var seed_a := t.id * 1000 + t.trip
	for ci in t.car_seats.size():
		var seats := t.car_seats[ci]
		for k in seats.size():
			if seats[k] == 1:
				var leave := term != "" or _rand01(seed_a, ci * 131 + k, 11) < 0.45
				if leave:
					t.pending.append({"t": clock + 3.0 + _rand01(seed_a, ci * 131 + k, 12) * 9.0, "kind": "leave", "car": ci, "seat": k})
	var boarders := int(_rand01(seed_a, 5, 21) * 5.0) + 1
	if term == "end":
		boarders += 1
	for b in boarders:
		t.pending.append({"t": clock + 5.0 + _rand01(seed_a, b, 22) * 14.0, "kind": "board", "n": b})
	t.pending.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["t"]) < float(y["t"]))


func _process_pending(t: Train) -> void:
	while not t.pending.is_empty() and float(t.pending[0]["t"]) <= clock:
		var p: Dictionary = t.pending.pop_front()
		if p["kind"] == "leave":
			var seats := t.car_seats[int(p["car"])]
			var k := int(p["seat"])
			if seats[k] == 1:
				seats[k] = 0
				events.append({"type": "alight", "train": t.id, "car": int(p["car"]), "seat": k, "t": clock})
		else:
			var ci := int(_rand01(t.id * 17 + t.trip, int(p["n"]), 31) * t.car_seats.size()) % t.car_seats.size()
			var seats := t.car_seats[ci]
			var free: Array[int] = []
			for k in seats.size():
				if seats[k] == 0:
					free.append(k)
			if not free.is_empty():
				var pick := free[int(_rand01(t.id * 17 + t.trip, int(p["n"]), 32) * free.size()) % free.size()]
				seats[pick] = 1
				events.append({"type": "board", "train": t.id, "car": ci, "seat": pick, "t": clock})
	if t.pending.is_empty() and t.phase == Train.Phase.DWELL:
		pass


func claim_seat(t: Train, car: int, seat: int, by: int) -> bool:
	var seats := t.car_seats[car]
	if seats[seat] != 0:
		return false
	seats[seat] = by
	return true


func free_seat(t: Train, car: int, seat: int) -> void:
	t.car_seats[car][seat] = 0


func doors_open(t: Train) -> bool:
	return t.phase == Train.Phase.DWELL and t.door > 0.6


func _scan_obstacles(t: Train) -> void:
	t.obstacle_d = INF
	t.obstacle_node = null
	if not obstacles.is_valid() or t.phase != Train.Phase.RUN:
		return
	var look := maxf(90.0, t.v * t.v / (2.0 * BRAKE_MAX) + 60.0)
	var head3 := line.lane_pos(t.head, t.lane())
	var lo := t.head if t.dir > 0.0 else t.head - look
	var hi := t.head + look if t.dir > 0.0 else t.head
	for o: Dictionary in obstacles.call(head3, look + 12.0):
		var p: Vector3 = o["pos"]
		var info := line.nearest(p, t.lane(), maxf(lo - 6.0, 0.0), minf(hi + 6.0, line.length))
		if absf(p.y - (info["pos"] as Vector3).y) > TRACK_CLEAR:
			continue
		var across := float(o.get("radius", 1.0))
		var along := across * 0.5
		if o.has("axis"):
			var way := line.flat_tangent(float(info["s"]))
			var axis: Vector2 = o["axis"]
			var half: Vector2 = o["half"]
			var c := absf(axis.x * way.x + axis.y * way.z)
			var x := absf(axis.x * way.z - axis.y * way.x)
			across = c * half.x + x * half.y
			along = c * half.y + x * half.x
		if absf(float(info["lateral"])) > TRACK_HALF + across:
			continue
		var ahead := (float(info["s"]) - t.head) * t.dir - along
		if ahead < -1.0 or ahead > look:
			continue
		if ahead < t.obstacle_d:
			t.obstacle_d = maxf(ahead, 0.0)
			t.obstacle_node = o.get("node")
	if t.obstacle_d < 1.2 and t.v > 0.5 and t.obstacle_node != null:
		events.append({"type": "hit", "train": t.id, "node": t.obstacle_node, "speed": t.v, "t": clock})
		collisions += 1
		t.obstacle_d = INF


func _update_crossings(dt: float) -> void:
	for c: Dictionary in net.crossings:
		var sc: float = c["s"]
		var demand := false
		var clear_for := false
		for t in trains:
			if t.phase == Train.Phase.OFF:
				continue
			var e := t.extent()
			if e.y > sc - 9.0 and e.x < sc + 9.0:
				demand = true
				continue
			var ahead := (sc - t.head) * t.dir
			if ahead > 0.0:
				var moving := t.phase == Train.Phase.RUN
				if (moving or _departs_toward(t, sc)) and ahead < maxf(110.0, t.v * 18.0):
					demand = true
		var state: int = c["state"]
		var tm: float = c["t"] + dt
		match state:
			RailNetwork.OPEN:
				if demand:
					state = RailNetwork.WARN
					tm = 0.0
			RailNetwork.WARN:
				if tm >= RailNetwork.WARN_TIME:
					state = RailNetwork.LOWERING
					tm = 0.0
			RailNetwork.LOWERING:
				c["arm"] = clampf(float(c["arm"]) + dt / RailNetwork.LOWER_TIME, 0.0, 1.0)
				if float(c["arm"]) >= 1.0:
					state = RailNetwork.CLOSED
					tm = 0.0
			RailNetwork.CLOSED:
				if not demand and tm > 2.0:
					state = RailNetwork.RAISING
					tm = 0.0
			RailNetwork.RAISING:
				c["arm"] = clampf(float(c["arm"]) - dt / RailNetwork.RAISE_TIME, 0.0, 1.0)
				if demand:
					state = RailNetwork.LOWERING
					tm = 0.0
				elif float(c["arm"]) <= 0.0:
					state = RailNetwork.OPEN
					tm = 0.0
		c["state"] = state
		c["t"] = tm


func _departs_toward(t: Train, sc: float) -> bool:
	if t.phase != Train.Phase.DWELL or clock < t.depart_at - 10.0:
		return false
	var d := _next_dir(t)
	return (sc - t.head) * d > 0.0 and (sc - t.head) * d < 150.0


func _update_signals() -> void:
	for sg: Dictionary in net.signals:
		var guarded := ""
		var sd: float = sg["dir"]
		match String(sg["guard"]):
			"zone":
				guarded = "Z0" if sd > 0.0 else "Z1"
			"far":
				guarded = "X2"
			"near":
				guarded = "X1"
		var o: int = owner_of.get(guarded, BLOCK_NONE)
		var state := 0
		if o != BLOCK_NONE:
			state = 2
			var tr := trains[o]
			if tr.dir == sd and (float(sg["s"]) - tr.head) * sd > 0.0 and not extent_blocks(tr).has(guarded):
				state = 0
		if state == 0:
			var beyond := ""
			if String(sg["guard"]) == "zone":
				beyond = "X2" if sd > 0.0 else "X1"
			if beyond != "" and owner_of.get(beyond, BLOCK_NONE) != BLOCK_NONE:
				state = 1
			elif String(sg["guard"]) != "zone" and _terminus_busy(sd):
				state = 1
		sg["state"] = state


func _terminus_busy(sd: float) -> bool:
	for t in trains:
		if t.phase == Train.Phase.DWELL and t.station == (net.stations.size() - 1 if sd > 0.0 else 0):
			return true
	return false


func departures(st: int, count: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var n := LAYOUT.size()
	for t in trains:
		if t.freight() or t.phase == Train.Phase.OFF:
			continue
		var e := _eta_for(t, st)
		if e == INF:
			continue
		var at_leg := t.leg
		var k0 := 0 if t.phase == Train.Phase.RUN else 1
		if not (t.phase == Train.Phase.DWELL and t.station == st):
			for k in range(k0, n + k0):
				if LAYOUT[(t.leg + k) % n] == st:
					at_leg = (t.leg + k) % n
					break
		var d := _next_dir_from(st, at_leg)
		var dest := net.stations.size() - 1 if d > 0.0 else 0
		var here := t.phase == Train.Phase.DWELL and t.station == st
		rows.append({"time": e, "train": t.id, "dest": dest, "lane": net.lane_for(st, d), "delay": t.delay, "boarding": here and t.door > 0.1})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (-1.0 if bool(a["boarding"]) else float(a["time"])) < (-1.0 if bool(b["boarding"]) else float(b["time"])))
	return rows.slice(0, count)


func _next_dir_from(st: int, leg: int) -> float:
	var term: String = net.stations[st]["terminus"]
	if term == "start":
		return 1.0
	if term == "end":
		return -1.0
	var next_station: int = LAYOUT[(leg + 1) % LAYOUT.size()]
	return 1.0 if next_station > st else -1.0


func pair_gap(a: Train, b: Train) -> float:
	var ea := a.extent()
	var eb := b.extent()
	var lo := maxf(ea.x, eb.x)
	var hi := minf(ea.y, eb.y)
	if hi > lo and a.lane() != b.lane() and line.has_loop:
		var zl := line.loop_s0 + line.loop_ease * 0.55
		var zh := line.loop_s1 - line.loop_ease * 0.55
		if lo >= zl and hi <= zh:
			return 1000.0
	return maxf(ea.x - eb.y, eb.x - ea.y)


func _check_gaps() -> void:
	for i in trains.size():
		for j in range(i + 1, trains.size()):
			if trains[i].phase == Train.Phase.OFF or trains[j].phase == Train.Phase.OFF:
				continue
			min_gap = minf(min_gap, pair_gap(trains[i], trains[j]))


func eta(st: int) -> Dictionary:
	var best := {"time": INF, "train": -1, "boarding": false, "dest": -1}
	for t in trains:
		if t.freight():
			continue
		if t.phase == Train.Phase.DWELL and t.station == st and t.door > 0.1:
			return {"time": 0.0, "train": t.id, "boarding": true, "dest": _destination(t, st)}
	for t in trains:
		if t.freight():
			continue
		var e := _eta_for(t, st)
		if e < float(best["time"]):
			best = {"time": e, "train": t.id, "boarding": t.phase == Train.Phase.DWELL and t.station == st and t.door > 0.1, "dest": _destination(t, st)}
	return best


func _destination(t: Train, st: int) -> int:
	var d := t.dir
	if t.phase == Train.Phase.DWELL and t.station == st:
		d = _next_dir(t)
	return net.stations.size() - 1 if d > 0.0 else 0


func _eta_for(t: Train, st: int) -> float:
	if t.phase == Train.Phase.DWELL and t.station == st:
		return maxf(t.depart_at - clock, 0.0)
	var time := 0.0
	var leg := t.leg
	var from_station := t.station
	var d_now := 0.0
	if t.phase == Train.Phase.RUN:
		var stop_head := net.head_stop(t.target, t.dir, t.length)
		d_now = maxf((stop_head - t.head) * t.dir, 0.0)
		time = d_now / maxf(minf(t.v + 4.0, 16.0), 6.0) + 6.0
		if t.target == st:
			return time
		from_station = t.target
		leg = (leg + 1) % LAYOUT.size()
	else:
		time = maxf(t.depart_at - clock, 0.0)
		leg = (t.leg + 1) % LAYOUT.size()
		from_station = t.station
	for k in LAYOUT.size() * 2:
		var to_station: int = LAYOUT[leg]
		time += nominal_run(from_station, to_station) * 0.8 + 6.0
		if to_station == st:
			return time
		time += dwell_for(t, leg)
		from_station = to_station
		leg = (leg + 1) % LAYOUT.size()
	return INF
