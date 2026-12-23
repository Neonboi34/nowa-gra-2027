class_name MissionManager
extends Node3D

signal started(title: String)
signal finished(title: String, passed: bool)

const GIVER_COL := Color(1.0, 0.4, 0.85)
const GOAL_COL := Color(0.6, 1.0, 0.3)
const GIVER_R := 2.2
const STRAY_RANGE := 150.0

static var inst: MissionManager

var player: Player
var streamer: WorldStreamer
var combat: Combat
var hud: Hud
var minimap: Minimap
var vehicle_hook: Callable
var spawn := Vector3.ZERO
var completed: Array[String] = []
var mission: Dictionary = {}
var _defs: Array = []
var _givers: Dictionary = {}
var _step := -1
var _spots: Dictionary = {}
var _objs: Dictionary = {}
var _aggro: Dictionary = {}
var _protect: Array[String] = []
var _entries: Array = []
var _nodes: Array[Node] = []
var _reward := 0
var _timed := false
var _cooldown := 0.0
var _goal_node: Node3D
var _strays: Array = []
var _stray_t := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _enter_tree() -> void:
	inst = self


func _exit_tree() -> void:
	if inst == self:
		inst = null


func setup(p: Player, s: WorldStreamer, c: Combat, h: Hud, start: Vector3, hook: Callable) -> void:
	player = p
	streamer = s
	combat = c
	hud = h
	minimap = h.minimap
	spawn = start
	vehicle_hook = hook
	_defs = MissionDefs.list()
	_rng.seed = 1939
	if bool(streamer.region.get("sandbox", false)):
		return
	for gk in MissionDefs.GIVERS:
		var g: Dictionary = MissionDefs.GIVERS[gk]
		var pos := _resolve(g["at"], {})
		var node := RoadSpots.ring(GIVER_COL, GIVER_R, String(g["name"]))
		add_child(node)
		Terrain.place(node, pos)
		var entry := [node, GIVER_COL, true]
		_givers[gk] = {"pos": pos, "node": node, "entry": entry, "name": g["name"]}
	_refresh_givers()
	if completed.is_empty():
		hud.toast("Someone is waiting for you. Follow the pink marker.")


func active() -> bool:
	return not mission.is_empty()


func _available(giver: String) -> Dictionary:
	for d in _defs:
		var def: Dictionary = d
		if String(def["giver"]) != giver or completed.has(String(def["id"])):
			continue
		var after := String(def["after"])
		if after.is_empty() or completed.has(after):
			return def
	return {}


func _refresh_givers() -> void:
	for gk in _givers:
		var g: Dictionary = _givers[gk]
		var on := not active() and not _available(gk).is_empty()
		(g["node"] as Node3D).visible = on
		var has := minimap.markers.has(g["entry"])
		if on and not has:
			minimap.markers.append(g["entry"])
		elif not on and has:
			minimap.markers.erase(g["entry"])


func _resolve(at: Array, spots: Dictionary) -> Vector2:
	var anchor := String(at[0])
	var c := Vector2(spawn.x, spawn.z)
	if anchor == "spawn":
		c = Vector2(spawn.x, spawn.z)
	elif anchor == "giver":
		var gk := String(mission.get("giver", "")) if active() else ""
		if _givers.has(gk):
			c = _givers[gk]["pos"]
	elif anchor.begins_with("spot:"):
		c = spots.get(anchor.substr(5), c)
	else:
		var cd := RoadSpots.center(streamer, anchor)
		if not cd.is_empty():
			c = Vector2(cd["pos"][0], cd["pos"][1])
	var r1 := float(at[2])
	if r1 <= 0.0:
		return c
	return RoadSpots.find(streamer, _rng, c, float(at[1]), r1, 1.5)["pos"]


func _process(delta: float) -> void:
	_time += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	if player == null:
		return
	if _goal_node:
		_goal_node.rotation.y = _time * 0.6
	_stray_t -= delta
	if _stray_t <= 0.0:
		_stray_t = 1.0
		_sweep_strays()
	if not active():
		_check_givers()
		return
	_update_aggro()
	if _check_fail():
		return
	_tick_step()


func _check_givers() -> void:
	if player.dead or _cooldown > 0.0:
		return
	var pp := player.target_position()
	var p2 := Vector2(pp.x, pp.z)
	for gk in _givers:
		var g: Dictionary = _givers[gk]
		if not (g["node"] as Node3D).visible:
			continue
		if (g["pos"] as Vector2).distance_to(p2) > GIVER_R + 0.5:
			continue
		if Wanted.inst and Wanted.inst.level > 0.0:
			hud.hint = "Lose the police first."
			return
		if hud.hint == "Lose the police first.":
			hud.hint = ""
		_start(_available(gk))
		return
	if hud.hint == "Lose the police first.":
		hud.hint = ""


func _start(def: Dictionary) -> void:
	if def.is_empty():
		return
	mission = def
	started.emit(String(def["title"]))
	if Wanted.inst:
		Wanted.inst.director.on_mission_start()
	_spots.clear()
	var sp: Dictionary = def["spots"]
	for k in sp:
		_spots[k] = _resolve(sp[k], _spots)
	_objs.clear()
	_aggro.clear()
	_protect.clear()
	_reward = 0
	_refresh_givers()
	hud.show_big(String(def["title"]).to_upper(), "", 3.0, Color(1.0, 0.85, 0.4))
	_step = -1
	_next()


func _next() -> void:
	_clear_goal()
	if _timed:
		_timed = false
		hud.mission_time = -1.0
	_step += 1
	var steps: Array = mission["steps"]
	while _step < steps.size():
		var st: Dictionary = steps[_step]
		if not _enter_step(st):
			return
		_step += 1
	_pass()


func _enter_step(st: Dictionary) -> bool:
	hud.objective = String(st.get("text", ""))
	if st.has("time"):
		_timed = true
		hud.mission_time = float(st["time"])
	match String(st["do"]):
		"talk":
			hud.objective = ""
			for l in st["lines"]:
				hud.say(String(l[0]), String(l[1]))
			return false
		"car":
			_spawn_car(st)
			return true
		"gang":
			_spawn_gang(st)
			return true
		"pay":
			_reward += int(st["n"])
			return true
		"release":
			var key := String(st["key"])
			_protect.erase(key)
			_drop_entries_for(_objs.get(key))
			return true
		"enter":
			var v: Vehicle = _objs.get(String(st["key"]))
			if v and is_instance_valid(v):
				_mark(v, true)
			return false
		"goto":
			_goal(_spots[String(st["at"])], float(st.get("r", 5.0)))
			return false
		"item":
			_spawn_item(st)
			return false
		"kill":
			for f in _objs.get(String(st["key"]), []):
				if is_instance_valid(f) and (f as Fighter).alive:
					_mark(f, true, Color(1.0, 0.25, 0.2))
			return false
	return true


func _tick_step() -> void:
	var st: Dictionary = mission["steps"][_step]
	var pp := player.target_position()
	var p2 := Vector2(pp.x, pp.z)
	match String(st["do"]):
		"talk":
			if not hud.talking():
				_next()
		"enter":
			if player.vehicle != null and player.vehicle == _objs.get(String(st["key"])):
				_next()
		"goto":
			var need := String(st.get("need", ""))
			var car: Vehicle = _objs.get(need) if not need.is_empty() else null
			if car and player.vehicle != car:
				hud.objective = "Get back in the car."
				return
			hud.objective = String(st.get("text", ""))
			var goal: Vector2 = _spots[String(st["at"])]
			if p2.distance_to(goal) > float(st.get("r", 5.0)):
				return
			if bool(st.get("stop", false)) and absf(player.current_speed()) > 2.0:
				hud.objective = "Stop in the marker."
				return
			_next()
		"item":
			var node: Node3D = _objs.get(String(st["key"]))
			if node == null or not is_instance_valid(node):
				_next()
				return
			var b := node.get_node("Box") as Node3D
			b.rotation.y = _time * 2.2
			b.position.y = 0.8 + sin(_time * 3.0) * 0.12
			var reach := 1.4 if player.vehicle == null and player.riding == null else 3.0
			if Vector2(node.global_position.x, node.global_position.z).distance_to(p2) < reach:
				Sfx.play_at("pickup", pp, -4.0)
				hud.toast("Picked up: %s" % String(st["label"]).to_lower())
				node.queue_free()
				_next()
		"kill":
			var left := 0
			for f in _objs.get(String(st["key"]), []):
				if is_instance_valid(f) and (f as Fighter).alive:
					left += 1
				elif is_instance_valid(f):
					_drop_entries_for(f)
			if left == 0:
				_next()
			else:
				hud.objective = "%s  (%d left)" % [String(st.get("text", "")), left]


func _check_fail() -> bool:
	for key in _protect:
		var v: Vehicle = _objs.get(key)
		if v == null or not is_instance_valid(v) or v.wrecked:
			fail("The car was destroyed.")
			return true
	if _timed and hud.mission_time <= 0.0:
		fail("You ran out of time.")
		return true
	return false


func _update_aggro() -> void:
	var pp := player.target_position()
	for key in _aggro:
		var a: Dictionary = _aggro[key]
		if bool(a["on"]):
			continue
		var trig := Vector2(pp.x, pp.z).distance_to(a["pos"]) < float(a["r"])
		for f in _objs.get(key, []):
			if is_instance_valid(f) and ((f as Fighter).hp < (f as Fighter).max_hp or not (f as Fighter).alive):
				trig = true
		if not trig:
			continue
		a["on"] = true
		var first := true
		for f in _objs.get(key, []):
			if is_instance_valid(f) and (f as Fighter).alive:
				(f as Fighter).give_up = 1e9
				if first:
					(f as Fighter).say("That's the one!", 2.0)
					first = false


func _leave_cars() -> void:
	for k in _objs:
		var o: Variant = _objs[k]
		if is_instance_valid(o) and o is Vehicle:
			_strays.append(o)


func _sweep_strays(near := Vector2.INF) -> void:
	var pp := player.target_position()
	for i in range(_strays.size() - 1, -1, -1):
		var o: Variant = _strays[i]
		if not is_instance_valid(o):
			_strays.remove_at(i)
			continue
		var car := o as Vehicle
		if car == player.vehicle or car == player.riding or car.driver != null or is_instance_valid(car.entry_user):
			continue
		var at := Vector2(car.global_position.x, car.global_position.z)
		if at.distance_to(near) < 14.0 or at.distance_to(Vector2(pp.x, pp.z)) > STRAY_RANGE:
			_strays.remove_at(i)
			car.queue_free()


func _spawn_car(st: Dictionary) -> void:
	var p: Vector2 = _spots[String(st["at"])]
	var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 40.0)
	var dir := Vector2(0, -1)
	if not rd.is_empty():
		dir = rd["dir"]
		var q: Vector2 = rd["point"]
		var off := p - q
		var w: float = float(rd["edge"]["w"]) * 0.5 - 1.2
		p = q + (off.normalized() if off.length() > 0.1 else Vector2(-dir.y, dir.x)) * maxf(w, 1.0)
	var car := VehicleFactory.car(st.get("color", Color(0.5, 0.5, 0.5)), int(st.get("variant", 0)))
	car.name = "MissionCar"
	_sweep_strays(p)
	get_parent().add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Terrain.at2(p))
	car.fuel = car.fuel_capacity * 0.6
	car.auto_reverse = false
	car.set_controls(0, 0, 0, true)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = true
	if vehicle_hook.is_valid():
		vehicle_hook.call(car)
	var key := String(st["key"])
	_objs[key] = car
	if bool(st.get("protect", false)):
		_protect.append(key)


func _spawn_gang(st: Dictionary) -> void:
	var c: Vector2 = _spots[String(st["at"])]
	var ws: Array = st.get("w", [WeaponDefs.FISTS])
	var list: Array = []
	var count := int(st.get("n", 1))
	var enemy_hp := 70.0
	if Wanted.inst:
		count = Wanted.inst.director.count(count)
		enemy_hp *= Wanted.inst.director.hp_mult()
	for i in count:
		var a := TAU * float(i) / float(count) + _rng.randf() * 0.6
		var p := c + Vector2(cos(a), sin(a)) * _rng.randf_range(2.5, 5.0)
		var pos := Vector3(p.x, 0, p.y)
		if not combat.free_spot(pos):
			pos = Vector3(c.x, 0, c.y) + Vector3(_rng.randf_range(-1.5, 1.5), 0, _rng.randf_range(-1.5, 1.5))
		var f := combat.spawn_fighter("gang", pos, int(ws[i % ws.size()]), enemy_hp, 0.0)
		f.add_to_group("mission")
		f.give_up = 0.0
		list.append(f)
	_objs[String(st["key"])] = list
	_aggro[String(st["key"])] = {"pos": c, "r": float(st.get("aggro", 30.0)), "on": false}


func _spawn_item(st: Dictionary) -> void:
	var p: Vector2 = _spots[String(st["at"])]
	var root := Node3D.new()
	add_child(root)
	root.global_position = Terrain.at2(p)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.2, 0.36)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = GOAL_COL
	m.emission_enabled = true
	m.emission = GOAL_COL
	m.emission_energy_multiplier = 0.8
	mi.material_override = m
	mi.name = "Box"
	mi.position = Vector3(0, 0.8, 0)
	root.add_child(mi)
	_objs[String(st["key"])] = root
	_nodes.append(root)
	_mark(root, true)


func _goal(p: Vector2, r: float) -> void:
	_goal_node = RoadSpots.ring(GOAL_COL, r, "")
	add_child(_goal_node)
	Terrain.place(_goal_node, p)
	_mark(_goal_node, true)


func _clear_goal() -> void:
	if _goal_node and is_instance_valid(_goal_node):
		_drop_entries_for(_goal_node)
		_goal_node.queue_free()
	_goal_node = null
	for e in _entries.duplicate():
		var n: Variant = e[0]
		if not is_instance_valid(n) or not (n is Fighter or n is Vehicle):
			_drop_entry(e)


func _mark(n: Node3D, edge: bool, col := GOAL_COL) -> void:
	var e := [n, col, edge]
	_entries.append(e)
	minimap.markers.append(e)


func _drop_entry(e: Array) -> void:
	_entries.erase(e)
	minimap.markers.erase(e)


func _drop_entries_for(n: Variant) -> void:
	if n == null:
		return
	for e in _entries.duplicate():
		if is_same(e[0], n):
			_drop_entry(e)


func _cleanup() -> void:
	_clear_goal()
	for e in _entries.duplicate():
		_drop_entry(e)
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	for k in _objs:
		var o: Variant = _objs[k]
		if o is Array:
			for f in o:
				if is_instance_valid(f):
					(f as Fighter).remove_from_group("mission")
	_objs.clear()
	_aggro.clear()
	_protect.clear()
	hud.objective = ""
	hud.mission_time = -1.0
	_timed = false
	mission = {}
	_step = -1
	_cooldown = 4.0
	_refresh_givers()


func _pass() -> void:
	finished.emit(String(mission["title"]), true)
	if Wanted.inst:
		Wanted.inst.director.on_complete()
	var id := String(mission["id"])
	if not completed.has(id):
		completed.append(id)
		Growth.award("xp_mission")
	player.money += _reward
	hud.show_big("MISSION PASSED", "+%d zł" % _reward if _reward > 0 else "", 4.5, Color(1.0, 0.8, 0.25))
	Sfx.play_at("pass", player.global_position, 0.0)
	_cleanup()
	if _all_done():
		hud.toast("That's all the work for now.")


func _all_done() -> bool:
	for d in _defs:
		if not completed.has(String(d["id"])):
			return false
	return true


func fail(reason: String, quiet := false, record_failure := true) -> void:
	if not active():
		return
	finished.emit(String(mission["title"]), false)
	if record_failure and Wanted.inst:
		Wanted.inst.director.on_fail(false)
	hud.clear_lines()
	if quiet:
		hud.toast("Mission failed.")
	else:
		hud.show_big("MISSION FAILED", reason, 4.5, Color(0.85, 0.12, 0.1))
		Sfx.play_at("fail", player.global_position, -2.0)
	_leave_cars()
	_cleanup()


func abort() -> void:
	if active():
		hud.clear_lines()
		_leave_cars()
		_cleanup()
		_cooldown = 0.0


func on_player_downed() -> void:
	fail("", true, false)


func to_dict() -> Dictionary:
	var data := {"completed": completed.duplicate()}
	if Wanted.inst:
		data["director"] = Wanted.inst.director.to_dict()
	return data


func from_dict(d: Dictionary) -> void:
	abort()
	completed.clear()
	for id in d.get("completed", []):
		completed.append(String(id))
	if Wanted.inst:
		Wanted.inst.director.from_dict(d.get("director", {}))
	_refresh_givers()
