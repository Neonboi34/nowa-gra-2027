extends SceneTree

var streamer: WorldStreamer
var tm: TrafficManager
var focus: Node3D
var bus: Vehicle
var bus_drv: RouteDriver
var frame := 0
var impacts := 0
var hooked := {}
var speed_sum := 0.0
var speed_n := 0
var stopped_long := {}
var wall0 := 0
var box_max := 0
var box_sum := 0
var box_n := 0
var phys_sum := 0.0
var phys_n := 0
const STEP := 0.25
var prof_us := {}
var prof_calls := {}
var use_bus := true
var all_stop := {}
var longest_ever := 0.0
var longest_info := ""
var longest_free := 0.0
var free_info := ""
var red_stop := {}
var free_stop := {}
var last_speed: Dictionary = {}
var last_speed_trend: Dictionary = {}
var passing: Dictionary = {}
var speed_reversals := 0
var completed_passes := 0
var speed_ratio_sum := 0.0
var speed_ratio_samples := 0


func _init() -> void:
	Prof.on = true
	use_bus = not OS.get_cmdline_user_args().has("--nobus")
	streamer = WorldStreamer.new()
	root.add_child(streamer)
	streamer.load_region("res://data/worlds/normal/podlasie_south")
	focus = Node3D.new()
	root.add_child(focus)
	tm = TrafficManager.new()
	root.add_child(tm)
	tm.setup(streamer, focus, null)
	var best := Vector2.ZERO
	var sp: Array = streamer.region["spawn"]
	var spawn := Vector2(sp[0], sp[1])
	var order := []
	for s in tm.net.signals:
		order.append([(s["pos"] as Vector2).distance_to(spawn), s["pos"]])
	order.sort_custom(func(a, b): return a[0] < b[0])
	var pick := 0
	var bsig := 2
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--focus="):
			pick = int(a.substr(8))
		if a.begins_with("--bsig="):
			bsig = int(a.substr(7))
	best = order[mini(pick, order.size() - 1)][1]
	var routes: Array = streamer.region.get("bus_routes", [])
	var route_d := 0.0
	if use_bus and not routes.is_empty():
		bus = VehicleFactory.city_bus(Color(0.85, 0.72, 0.1))
		bus.name = "Bus"
		bus_drv = RouteDriver.new()
		bus_drv.setup(bus, routes[0])
		bus_drv.attach_traffic(tm)
		if not bus_drv.signal_stops.is_empty():
			var st: Dictionary = bus_drv.signal_stops[mini(bsig, bus_drv.signal_stops.size() - 1)]
			best = tm.net.signals[int(st["sig"])]["pos"]
			route_d = maxf(float(st["d"]) - 90.0, 0.0)
		root.add_child(bus)
		var p := bus_drv.point_at(route_d)
		var q := bus_drv.point_at(route_d + 4.0)
		var dd := (q - p).normalized()
		bus.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dd.x, -dd.y)), Terrain.at2(p))
		bus.add_child(bus_drv)
		bus.driver = bus_drv
		bus_drv.progress = route_d
		while bus_drv.next_stop < bus_drv.stops.size() and float(bus_drv.stops[bus_drv.next_stop]["d"]) < route_d + 10.0:
			bus_drv.next_stop += 1
		bus.linear_velocity = Vector3(dd.x, 0, dd.y) * 6.0
	focus.position = Vector3(best.x, 0, best.y)
	tm.car_spawned.connect(func(v: Vehicle) -> void:
		v.impact.connect(func(_s: float) -> void:
			impacts += 1
			var d := v.driver as TrafficDriver
			print("IMPACT %s at %s spd=%.1f %s" % [v.name, v.global_position, v.speed(), d.debug_text() if d else ""])))
	print("focus at signal ", best, " signals ", tm.net.signals.size(), " bus ", bus != null)


func _info(key: String) -> String:
	if key == "Bus":
		return "bus progress=%.0f blocked_by=%s" % [bus_drv.progress, str(bus_drv.blocked_by)]
	for c in tm.cars:
		if is_instance_valid(c) and c.name == key:
			var d := c.driver as TrafficDriver
			return d.debug_text() + " chain=" + _chain(d) if d else ""
	return ""


func _chain(d: Object) -> String:
	var out := ""
	for i in 7:
		var b: Variant = d.get("blocked_by")
		if b == null or not is_instance_valid(b):
			out += "|end hold_red=%s stopped=%.0f" % [str(d.get("hold_red")), float(d.get("stopped_t"))]
			break
		var bv := b as Vehicle
		out += " > %s(spd %.1f %s st %.0f)" % [bv.name, bv.speed(), (bv.driver as TrafficDriver).reason if bv.driver is TrafficDriver else "-", float(bv.driver.get("stopped_t")) if bv.driver else -1.0]
		d = bv.driver
		if d == null:
			break
	return out


func _red_chain(d: Object) -> bool:
	for i in 12:
		if d == null:
			return false
		if d.get("hold_red") == true:
			return true
		var nxt: Variant = d.get("blocked_by")
		if nxt == null or not is_instance_valid(nxt) or not (nxt is Vehicle):
			return false
		if absf((nxt as Vehicle).speed()) > 1.0:
			return true
		d = (nxt as Vehicle).driver
	return false


func _tmi(key: String) -> int:
	var v: Variant = tm.get(key)
	return 0 if v == null else int(v)


func _sample_driving(car: Vehicle, speed: float) -> void:
	var driver := car.driver as TrafficDriver
	if driver == null:
		return
	var id := car.get_instance_id()
	var change := speed - float(last_speed.get(id, speed))
	last_speed[id] = speed
	if absf(change) >= 0.35:
		var trend := signf(change)
		if trend != float(last_speed_trend.get(id, trend)):
			speed_reversals += 1
		last_speed_trend[id] = trend
	var limit := driver._limit_at(driver.progress)
	if limit > 0.0 and limit < INF:
		speed_ratio_sum += speed / limit
		speed_ratio_samples += 1
	if driver._ot_state == 1:
		passing[id] = driver._ot_lead_id
	elif passing.has(id):
		var lead := instance_from_id(int(passing[id])) as Vehicle
		if is_instance_valid(lead):
			var rel := lead.global_position - car.global_position
			if rel.dot(car.forward()) < -(car.length + lead.length) * 0.5:
				completed_passes += 1
		passing.erase(id)


func _physics_process(delta: float) -> bool:
	frame += 1
	var t := frame * delta
	var pf := Prof.take_frame()
	for k in pf[0]:
		prof_us[k] = int(prof_us.get(k, 0)) + int(pf[0][k])
		prof_calls[k] = int(prof_calls.get(k, 0)) + int(pf[1][k])
	if frame % 30 == 0:
		for c in tm.cars:
			if is_instance_valid(c):
				var s: float = absf(c.speed())
				_sample_driving(c, s)
				speed_sum += s
				speed_n += 1
				var key: String = c.name
				if s < 0.3:
					stopped_long[key] = stopped_long.get(key, 0.0) + 0.5
					all_stop[key] = all_stop.get(key, 0.0) + STEP
					if _red_chain(c.driver):
						red_stop[key] = red_stop.get(key, 0.0) + STEP
					else:
						free_stop[key] = free_stop.get(key, 0.0) + STEP
				else:
					stopped_long[key] = 0.0
					all_stop[key] = 0.0
					red_stop[key] = 0.0
					free_stop[key] = 0.0
		if bus != null and is_instance_valid(bus):
			if absf(bus.speed()) < 0.3 and bus_drv.waiting <= 0.0:
				stopped_long["Bus"] = stopped_long.get("Bus", 0.0) + 0.5
				all_stop["Bus"] = all_stop.get("Bus", 0.0) + STEP
				if _red_chain(bus_drv):
					red_stop["Bus"] = red_stop.get("Bus", 0.0) + STEP
				else:
					free_stop["Bus"] = free_stop.get("Bus", 0.0) + STEP
			else:
				stopped_long["Bus"] = 0.0
				all_stop["Bus"] = 0.0
				red_stop["Bus"] = 0.0
				free_stop["Bus"] = 0.0
		for k in free_stop:
			if free_stop[k] > longest_free:
				longest_free = free_stop[k]
				free_info = "%s t=%.0f %s" % [k, t, _info(k)]
		for k in all_stop:
			if all_stop[k] > longest_ever:
				longest_ever = all_stop[k]
				longest_info = "%s t=%.0f %s" % [k, t, _info(k)]
		var in_box := 0
		for root_id in tm.box_occ:
			for v in tm.box_occ[root_id]:
				if is_instance_valid(v) and absf(v.speed()) < 0.3:
					in_box += 1
		box_max = maxi(box_max, in_box)
		box_sum += in_box
		box_n += 1
		phys_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		phys_n += 1
	if frame % 900 == 0:
		var worst := 0.0
		for k in stopped_long:
			worst = maxf(worst, stopped_long[k])
		var now := Time.get_ticks_msec()
		print("wall %.1fs  physics_ms %.2f" % [(now - wall0) / 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		wall0 = now
		print("t=%d cars=%d avg_speed=%.1f km/h impacts=%d red_runs=%d stale_despawn=%d longest_stop=%.0fs" % [t, tm.cars.size(), speed_sum / maxf(speed_n, 1) * 3.6, impacts, tm.red_runs, tm.despawned_stale, worst])
	if t >= 120.0:
		var stuck := []
		for c in tm.cars:
			if is_instance_valid(c) and free_stop.get(c.name, 0.0) > 20.0:
				stuck.append(c)
		if bus != null and free_stop.get("Bus", 0.0) > 20.0:
			stuck.append(bus)
		for c in stuck.slice(0, 8):
			var d: Object = c.driver
			var dt := "no driver"
			if d is TrafficDriver:
				dt = (d as TrafficDriver).debug_text()
			elif d is RouteDriver:
				dt = "bus progress=%.0f" % (d as RouteDriver).progress
			print("STUCK %s %.0fs pos=%s %s" % [c.name, free_stop[c.name], c.global_position, dt])
		var worst_all := 0.0
		for k in stopped_long:
			worst_all = maxf(worst_all, stopped_long[k])
		for root_id in tm.box_occ:
			for v in tm.box_occ[root_id]:
				if is_instance_valid(v) and absf(v.speed()) < 0.3 and v.driver is TrafficDriver:
					print("INBOX node=%d %s pos=(%.0f,%.0f) %s chain=%s" % [root_id, v.name, v.global_position.x, v.global_position.z, (v.driver as TrafficDriver).debug_text(), _chain(v.driver)])
		print("dead_picks=%d" % tm.net.dead_picks)
		print("METRICS stuck=%d longest_stop=%.0fs longest_nonred=%.0fs deadlocks_found=%d deadlocks_resolved=%d nudges=%d box_stopped_max=%d box_stopped_mean=%.2f offscreen_despawns=%d impacts=%d red_runs=%d avg_speed=%.1f physics_ms_mean=%.2f" % [stuck.size(), longest_ever, longest_free, _tmi("deadlocks_found"), _tmi("deadlocks_resolved"), _tmi("deadlock_nudges"), box_max, float(box_sum) / maxf(box_n, 1), _tmi("offscreen_despawns"), impacts, tm.red_runs, speed_sum / maxf(speed_n, 1) * 3.6, phys_sum / maxf(phys_n, 1)])
		for k in [&"traffic_ai", &"traffic", &"bus_ai", &"police_ai"]:
			if prof_calls.has(k):
				print("PROF %s avg_per_physics_frame=%.3f ms per_call=%.3f ms" % [k, float(prof_us[k]) / 1000.0 / frame, float(prof_us[k]) / 1000.0 / maxi(int(prof_calls[k]), 1)])
		print("DRIVING speed_reversals_per_car_min=%.2f sampled_passes=%d mean_speed_limit_pct=%.1f" % [speed_reversals * 60.0 / maxf(speed_n * STEP, 1.0), completed_passes, speed_ratio_sum * 100.0 / maxf(speed_ratio_samples, 1)])
		print("LONGEST ", longest_info)
		print("LONGEST_NONRED %.0fs %s" % [longest_free, free_info])
		print("DONE")
		quit(0)
	return false
