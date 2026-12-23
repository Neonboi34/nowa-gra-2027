class_name InteriorManager
extends Node

signal entered(title: String)
signal exited

const SCAN_STEP := 0.2
const SCAN_RADIUS := 14.0
const ENTER_RANGE := 3.2
const EXIT_RANGE := 3.4
const FADE_TIME := 0.3
const MIN_AREA := 24.0
const MIN_EDGE := 3.0
const INSIDE_STEP := 2.2
const CAM_HEIGHT := 19.0
const ACT_REACH := 1.5
const SEARCH_REACH := 0.95
var player: Player
var streamer: WorldStreamer
var cam: TopDownCamera
var hud: Hud
var atmosphere: Atmosphere
var sight: SightSystem
var outside: Array[Node] = []

var inside := false
var scene: InteriorScene
var layout: InteriorLayout
var prompt_text := ""
var lock_target := {}
var door_world := Vector2.ZERO
var door_out := Vector2(0, 1)

var _rec := {}
var _door_cache := {}
var _title_cache := {}
var _near := {}
var _scan_t := 0.0
var _fade: ColorRect
var _fade_a := 0.0
var _fade_goal := 0.0
var _after: Callable
var _busy := false
var _saved_iso := 1
var _saved_vis: Array = []
var _env: Environment
var _cooldown := 0.0
var residents: Array[InteriorResident] = []
var floor_scenes: Array[InteriorScene] = []
var floor_now := 0
var _origin := Vector3.ZERO
var _height := 0.0
var _stair_cd := 0.0
var _arrivals: Array[Dictionary] = []
var _arrive_t := 0.0
var _act := {}
var _act_t := 0.0


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.012, 0.02, 0.04)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.6, 0.62, 0.7)
	_env.ambient_light_energy = 0.4
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.ssao_enabled = true
	_env.ssao_radius = 1.0
	_env.ssao_intensity = 2.4
	_env.ssao_light_affect = 0.35


func is_inside() -> bool:
	return inside


func busy() -> bool:
	return _busy


func exit_xz() -> Vector2:
	return door_world + door_out * 1.8


func debug() -> Dictionary:
	if not inside or scene == null:
		return {"inside": false}
	var d := scene.debug()
	d["inside"] = true
	d["door"] = [snappedf(door_world.x, 0.1), snappedf(door_world.y, 0.1)]
	d["kind"] = String(_rec.get("k", ""))
	d["residents"] = residents.size()
	d["floor"] = floor_now
	d["floors"] = layout.floors
	return d


static func polygon_area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var j := (i + 1) % pts.size()
		a += pts[i].x * pts[j].y - pts[j].x * pts[i].y
	return absf(a) * 0.5


static func edge_normal(pts: PackedVector2Array, i: int) -> Vector2:
	var a := pts[i]
	var b := pts[(i + 1) % pts.size()]
	var e := (b - a).normalized()
	var n := Vector2(e.y, -e.x)
	var mid := (a + b) * 0.5
	if Geometry2D.is_point_in_polygon(mid + n * 0.4, pts):
		n = -n
	return n


static func door_for(rec: Dictionary, road_dist: Callable) -> Dictionary:
	var pts: PackedVector2Array = rec["ring"]
	var n := pts.size()
	var given: Vector2 = rec.get("door", Vector2.INF)
	if given != Vector2.INF:
		var best := 0
		var best_d := INF
		for i in n:
			var q := Geometry2D.get_closest_point_to_segment(given, pts[i], pts[(i + 1) % n])
			var d := q.distance_squared_to(given)
			if d < best_d:
				best_d = d
				best = i
		return {"pos": given, "out": edge_normal(pts, best)}
	var pick := -1
	var pick_score := INF
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var len := a.distance_to(b)
		if len < MIN_EDGE:
			continue
		var mid := (a + b) * 0.5
		var out := edge_normal(pts, i)
		var rd: float = road_dist.call(mid + out * 1.0) if road_dist.is_valid() else INF
		if rd == INF:
			rd = 500.0
		var score := rd - len * 0.02 + float(i) * 0.0001
		if score < pick_score:
			pick_score = score
			pick = i
	if pick < 0:
		return {}
	var m := (pts[pick] + pts[(pick + 1) % n]) * 0.5
	return {"pos": m, "out": edge_normal(pts, pick)}


func _road_dist(p: Vector2) -> float:
	if streamer == null:
		return INF
	var r := streamer.nearest_road(Vector3(p.x, 0, p.y), 90.0)
	if r.is_empty():
		return INF
	return float(r["dist"])


func _door_of(rec: Dictionary) -> Dictionary:
	var key: int = rec["hs"]
	if _door_cache.has(key):
		return _door_cache[key]
	var d := door_for(rec, _road_dist)
	_door_cache[key] = d
	return d


func door_info(rec: Dictionary) -> Dictionary:
	return _door_of(rec)


func open_now(rec: Dictionary) -> bool:
	return not (InteriorLayout.kind_for(String(rec["k"])) == "shop" and not InteriorPopulation.shop_open(Atmosphere.hour))


func enterable(rec: Dictionary) -> bool:
	if not bool(rec.get("enter", false)):
		return false
	var pts: PackedVector2Array = rec["ring"]
	return pts.size() >= 3 and polygon_area(pts) >= MIN_AREA


func _scan() -> void:
	_near = {}
	lock_target = {}
	prompt_text = ""
	if player == null or streamer == null or not player.can_interact():
		return
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var best := ENTER_RANGE
	for rec: Dictionary in streamer.enterable_near(pp, SCAN_RADIUS):
		if not enterable(rec):
			continue
		var d := _door_of(rec)
		if d.is_empty():
			continue
		var door_pos: Vector2 = d["pos"]
		var dist := (door_pos + (d["out"] as Vector2) * 0.6).distance_to(pp)
		if dist < best:
			best = dist
			_near = {"rec": rec, "door": d}
	if not _near.is_empty():
		var rec: Dictionary = _near["rec"]
		var key: int = rec["hs"]
		if not _title_cache.has(key):
			var lay := InteriorLayout.generate(key, String(rec["k"]), _footprint_size(rec))
			_title_cache[key] = lay.title.get_slice(" ", lay.title.get_slice_count(" ") - 1)
		_near["title"] = _title_cache[key]
		if not open_now(rec):
			prompt_text = "Closed"
			if Growth.has("lockpicking"):
				lock_target = _near
				prompt_text = "[K] Pick lock"
			_near = {}
		else:
			prompt_text = "[F] Enter"


static func _footprint_size(rec: Dictionary) -> Vector2:
	var box: Rect2 = rec.get("box", Rect2(0, 0, 12, 12))
	return box.size


func use() -> bool:
	if _busy or _cooldown > 0.0:
		return inside or not _near.is_empty()
	if inside:
		if not _act.is_empty():
			_do_act()
		elif _near_exit():
			exit()
		return true
	if _near.is_empty():
		return false
	enter(_near["rec"], _near["door"])
	return true


func _near_exit() -> bool:
	if scene == null:
		return false
	var local := scene.to_local_xz(player.global_position)
	return not layout.entrance.is_empty() and local.distance_to(layout.entrance["pos"]) < EXIT_RANGE


func enter(rec: Dictionary, door: Dictionary = {}, instant := false) -> bool:
	if inside or _busy:
		return false
	if door.is_empty():
		door = _door_of(rec)
	if door.is_empty():
		return false
	_busy = true
	lock_target = {}
	_rec = rec
	door_world = door["pos"]
	door_out = door["out"]
	if instant:
		_do_enter()
	else:
		_fade_to(1.0, _do_enter)
	return true


func exit(instant := false) -> void:
	if not inside or _busy:
		return
	_busy = true
	if instant:
		_do_exit()
	else:
		_fade_to(1.0, _do_exit)


func _fade_to(goal: float, after := Callable()) -> void:
	_fade_goal = goal
	_after = after


func _do_enter() -> void:
	_height = float(_rec.get("h", 0.0))
	layout = InteriorLayout.generate(int(_rec["hs"]), String(_rec["k"]), _footprint_size(_rec), 0, _height)
	scene = InteriorBuilder.build(layout)
	var ground := Terrain.at2(door_world).y
	var origin := Vector3(door_world.x - (layout.entrance["pos"] as Vector2).x, ground - InteriorState.LAYER_DROP, door_world.y - (layout.entrance["pos"] as Vector2).y)
	_origin = origin
	get_parent().add_child(scene)
	scene.global_position = origin
	floor_scenes = [scene]
	floor_now = 0
	InteriorState.active = true
	InteriorState.floor_y = origin.y
	_saved_iso = cam.mode() if cam != null else Settings.CamMode.ISO
	_saved_vis.clear()
	for n in outside:
		if is_instance_valid(n) and "visible" in n:
			_saved_vis.append([n, n.visible])
			n.visible = false
	if atmosphere != null:
		atmosphere.set_indoors(true)
	if sight != null:
		sight.suspended = true
	if cam != null:
		cam.interior = true
		cam.interior_height = CAM_HEIGHT
		cam.environment = _env
		cam.set_iso(true, true)
	_spawn_residents(layout, scene)
	var local: Vector2 = (layout.entrance["pos"] as Vector2) + Vector2(0, -INSIDE_STEP)
	player.place_at(scene.world_at(local, 0.0))
	player.rotation.y = 0.0
	inside = true
	_refresh_view(1000.0)
	if cam != null:
		cam.snap()
		cam.settle_interior()
	_busy = false
	_cooldown = 0.5
	if _fade_goal > 0.0:
		_fade_to(0.0)
	entered.emit(layout.title)


func _spawn_arrival(info: Dictionary) -> void:
	var r := InteriorResident.new()
	scene.add_child(r)
	var a := info.duplicate()
	a["pos"] = (layout.entrance["pos"] as Vector2) + Vector2(0, -0.6)
	a["room"] = layout.entrance["room"]
	a["seat"] = false
	a["lie"] = false
	r.begin(a, layout, scene, player)
	r.begin_arrival()
	residents.append(r)
	InteriorState.stats["res_in"] += 1


func _tick_arrivals(delta: float) -> void:
	if _arrivals.is_empty() or floor_now != 0 or layout.entrance.is_empty():
		return
	if Atmosphere.hour < InteriorPopulation.RETURN_AT or Atmosphere.hour >= InteriorPopulation.AWAY_TO + 3.0:
		return
	_arrive_t -= delta
	if _arrive_t > 0.0:
		return
	_arrive_t = 3.0
	_spawn_arrival(_arrivals.pop_front())


func _spawn_residents(l: InteriorLayout, sc: InteriorScene) -> void:
	if l.floor_i == 0:
		_arrivals = InteriorPopulation.away_now(l, Atmosphere.hour)
	for info in InteriorPopulation.plan(l, Atmosphere.hour):
		var r := InteriorResident.new()
		sc.add_child(r)
		r.begin(info, l, sc, player)
		residents.append(r)


func _build_floor(f: int) -> void:
	while floor_scenes.size() <= f:
		floor_scenes.append(null)
	if floor_scenes[f] != null:
		return
	var l := InteriorLayout.generate(int(_rec["hs"]), String(_rec["k"]), _footprint_size(_rec), f, _height)
	var sc := InteriorBuilder.build(l)
	get_parent().add_child(sc)
	sc.global_position = _origin + Vector3(0, float(f) * InteriorLayout.STOREY, 0)
	sc.visible = false
	floor_scenes[f] = sc
	_spawn_residents(l, sc)


func change_floor(f: int) -> void:
	if f < 0 or f >= layout.floors or f == floor_now:
		return
	var up := f > floor_now
	_build_floor(f)
	var nl := (floor_scenes[f] as InteriorScene).layout
	var st: Dictionary = nl.stairs_down if up else nl.stairs_up
	var arrive: Vector2 = st["arrive"] if not st.is_empty() else (nl.rooms[0]["rect"] as Rect2).get_center()
	scene.visible = false
	scene = floor_scenes[f]
	layout = nl
	scene.visible = true
	floor_now = f
	InteriorState.floor_y = scene.global_position.y
	player.place_at(scene.world_at(arrive, 0.0))
	_stair_cd = 1.0
	_act = {}
	_refresh_view(1000.0)


func _check_stairs(local: Vector2) -> void:
	if _stair_cd > 0.0 or _busy:
		return
	var up: Dictionary = layout.stairs_up
	var down: Dictionary = layout.stairs_down
	if not up.is_empty() and (up["zone"] as Rect2).has_point(local):
		_take_stairs(floor_now + 1)
	elif not down.is_empty() and (down["zone"] as Rect2).has_point(local):
		_take_stairs(floor_now - 1)


func _take_stairs(f: int) -> void:
	if f < 0 or f >= layout.floors:
		return
	if f < floor_scenes.size() and floor_scenes[f] != null:
		change_floor(f)
		return
	_busy = true
	_fade_a = 1.0
	_fade.color.a = 1.0
	_fade_to(1.0, func() -> void:
		_busy = false
		change_floor(f)
		_fade_to(0.0))


func _do_exit() -> void:
	if player.interact != null and player.interact.holding():
		player.interact.stand()
	residents.clear()
	_arrivals.clear()
	_act = {}
	var outpos := exit_xz()
	InteriorState.active = false
	player.place_at(Terrain.at2(outpos))
	player.rotation.y = atan2(-door_out.x, -door_out.y)
	for pair: Array in _saved_vis:
		if is_instance_valid(pair[0]):
			(pair[0] as Node).visible = pair[1]
	_saved_vis.clear()
	if atmosphere != null:
		atmosphere.set_indoors(false)
	if sight != null:
		sight.suspended = false
	if cam != null:
		cam.interior = false
		cam.environment = null
		cam.set_mode(_saved_iso, true)
		cam.snap()
	for sc in floor_scenes:
		if sc != null and is_instance_valid(sc):
			sc.get_parent().remove_child(sc)
			sc.free()
	floor_scenes.clear()
	floor_now = 0
	scene = null
	inside = false
	if streamer != null:
		streamer.update_focus(player.global_position)
	_busy = false
	_cooldown = 0.5
	if _fade_goal > 0.0:
		_fade_to(0.0)
	exited.emit()


func _cam_dir() -> Vector2:
	if cam == null:
		return Vector2(0.7, 0.7)
	var d := Vector2(cam.global_position.x - player.global_position.x, cam.global_position.z - player.global_position.z)
	return d.normalized() if d.length() > 0.01 else Vector2(0.7, 0.7)


func _refresh_view(delta: float) -> void:
	if scene == null:
		return
	var local := scene.to_local_xz(player.global_position)
	scene.update(delta, local, _cam_dir())
	scene.set_night(Atmosphere.night)
	var actors: Array[Vector2] = [local]
	for r in residents:
		if is_instance_valid(r) and r.is_alive() and r.r_scene == scene:
			actors.append(r.local2())
	scene.tick_doors(delta, actors, _cam_dir())
	scene.tick_fx(delta)
	scene.tick_containers(delta)
	if scene.current >= 0:
		var night := clampf(Atmosphere.night, 0.0, 1.0)
		var on: bool = scene.lit[scene.current]
		var goal := lerpf(0.5, 0.3, night) if on else lerpf(0.22, 0.045, night)
		var tint := Color(0.66, 0.7, 0.8).lerp(Color(0.62, 0.56, 0.56), night) if on else Color(0.55, 0.62, 0.8).lerp(Color(0.3, 0.4, 0.75), night)
		var k := 1.0 - exp(-6.0 * delta)
		_env.ambient_light_energy = lerpf(_env.ambient_light_energy, goal, k)
		_env.ambient_light_color = _env.ambient_light_color.lerp(tint, k)


func _process(delta: float) -> void:
	if _fade != null:
		_fade_a = move_toward(_fade_a, _fade_goal, delta / FADE_TIME)
		_fade.color.a = _fade_a
		if _fade_a >= 1.0 and _after.is_valid():
			var cb := _after
			_after = Callable()
			cb.call()
	_cooldown = maxf(_cooldown - delta, 0.0)
	if player == null:
		return
	if inside:
		if scene == null:
			return
		_refresh_view(delta)
		if player.dead and not _busy:
			exit(true)
			return
		var local := scene.to_local_xz(player.global_position)
		_stair_cd = maxf(_stair_cd - delta, 0.0)
		_tick_arrivals(delta)
		_check_stairs(local)
		if scene == null:
			return
		local = scene.to_local_xz(player.global_position)
		var has_ex := not layout.entrance.is_empty()
		var ex: Vector2 = layout.entrance["pos"] if has_ex else Vector2(-99, -99)
		_act_t -= delta
		if _act_t <= 0.0:
			_act_t = 0.12
			_scan_inside(local)
		if not _act.is_empty():
			prompt_text = _act["label"]
		else:
			prompt_text = "[F] Exit" if has_ex and local.distance_to(ex) < EXIT_RANGE else ""
		if has_ex and not _busy and _cooldown <= 0.0 and local.y > ex.y - InteriorLayout.WALL_T * 0.5 - 0.1 and absf(local.x - ex.x) < InteriorLayout.DOOR_W * 0.5 + 0.3:
			exit()
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_STEP
		_scan()
	if _busy:
		prompt_text = ""


func _seat_taken(p: Vector2) -> bool:
	for r in residents:
		if is_instance_valid(r) and r.r_seat and r.r_mode == InteriorResident.RMode.SIT and r.r_seat_pos.distance_to(p) < 0.9:
			return true
	return false


func _night_now() -> bool:
	return Atmosphere.hour >= 21.0 or Atmosphere.hour < 5.0


func _edge_dist(f: Dictionary, p: Vector2) -> float:
	var r := layout.footprint_of(f["type"], f["yaw"], f["pos"])
	return Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()


func _loot_id(furn: int) -> String:
	return "%d:%d:%d" % [layout.hs, layout.floor_i, furn]


func _switch_spot(d: Dictionary, cur: int) -> Vector2:
	var c := (layout.rooms[cur]["rect"] as Rect2).get_center()
	var p: Vector2 = d["pos"]
	var off := InteriorLayout.DOOR_W * 0.5 + 0.38
	if int(d["axis"]) == 0:
		return p + Vector2(0.5 * signf(c.x - p.x), off if c.x > p.x else -off)
	return p + Vector2(off if c.y < p.y else -off, 0.5 * signf(c.y - p.y))


func _scan_inside(local: Vector2) -> void:
	_act = {}
	if _busy or player.interact == null or player.interact.holding() or not player.can_interact():
		return
	var cur := scene.room_at(local)
	var best := ACT_REACH
	for s in layout.seats():
		if s["room"] != cur:
			continue
		var d := local.distance_to(s["pos"])
		if d >= best or _seat_taken(s["pos"]):
			continue
		best = d
		if s["type"] == "bed" and _night_now():
			_act = {"kind": "sleep", "pos": s["lie"], "yaw": s["yaw"], "label": "[F] Sleep"}
		else:
			_act = {"kind": "sit", "pos": s["pos"], "yaw": s["yaw"], "lift": s["lift"], "label": "[F] Sit"}
	for i in layout.furniture.size():
		var f := layout.furniture[i]
		if f["room"] != cur:
			continue
		var edge := _edge_dist(f, local)
		if f["type"] == "lamp" and edge < SEARCH_REACH and edge < best:
			best = edge
			_act = {"kind": "light", "room": cur, "label": "[F] Light"}
		elif InteriorFurniture.CONTAINERS.has(f["type"]) and edge < SEARCH_REACH and edge < best and not InteriorLoot.searched(_loot_id(i)):
			best = edge
			_act = {"kind": "fridge" if f["type"] == "fridge" else "search", "furn": i, "label": "[F] Search"}
	for i in scene.fx.size():
		var fxd: Dictionary = scene.fx[i]
		if fxd["room"] != cur:
			continue
		var df := _edge_dist(layout.furniture[fxd["furn"]], local)
		if df < minf(best, SEARCH_REACH):
			best = df
			_act = {"kind": "fx", "idx": i, "label": scene.fx_label(i)}
	for lk in layout.locked:
		var dl := local.distance_to(lk["pos"])
		if lk["room"] == cur and dl < minf(best, 1.6):
			best = dl
			_act = {"kind": "locked", "label": "Locked"}
	for i in layout.doors.size():
		var dr: Dictionary = layout.doors[i]
		if dr["a"] != cur and dr["b"] != cur:
			continue
		var sw := local.distance_to(_switch_spot(dr, cur))
		if sw < minf(best, 0.9):
			best = sw
			_act = {"kind": "light", "room": cur, "label": "[F] Light"}
		var d3 := local.distance_to(dr["pos"])
		if d3 < minf(best, 1.5):
			best = d3
			_act = {"kind": "door", "idx": i, "label": "[F] Open" if scene.doors[i]["held"] else "[F] Close"}


func _do_act() -> void:
	var kind: String = _act["kind"]
	match kind:
		"sit":
			player.interact.sit_at(_act["pos"], _act["yaw"], _act["lift"])
		"sleep":
			player.interact.lie_at(_act["pos"], _act["yaw"])
			_sleep()
		"search", "fridge":
			var furn: int = _act["furn"]
			scene.open_container(furn)
			var first := not InteriorLoot.taken.has(_loot_id(furn))
			var type: String = layout.furniture[furn]["type"]
			var seen := InteriorLoot.peek(_loot_id(furn), type)
			var item: String = seen.get("item", "")
			var note := "Empty"
			if item != "":
				var left := player.inventory.add_item(item, int(seen["count"]))
				if left >= int(seen["count"]):
					note = "Bag full"
				else:
					InteriorLoot.take(_loot_id(furn), type)
					note = String(ItemDefs.def(item)["name"])
			else:
				var money: int = InteriorLoot.take(_loot_id(furn), type).get("money", 0)
				player.money += money
				if money > 0:
					note = "+%d zł" % money
			if first and InteriorLoot.taken.has(_loot_id(furn)):
				Growth.gain("burglary", Growth.value("gains", "container"))
			if hud != null:
				hud.toast(note)
		"fx":
			scene.toggle_fx(_act["idx"])
		"door":
			var d: Dictionary = scene.doors[_act["idx"]]
			d["held"] = not d["held"]
		"light":
			var rm: int = _act["room"]
			scene.set_lit(rm, not scene.lit[rm])
	_act = {}


func _sleep() -> void:
	_busy = true
	await get_tree().create_timer(0.8).timeout
	if not inside:
		return
	_fade_to(1.0, func() -> void:
		if player.interact != null:
			player.interact.stand()
		var dt := fposmod(7.0 - Atmosphere.hour, 24.0)
		if atmosphere != null:
			atmosphere.skip_hours(dt)
		_busy = false
		_fade_to(0.0))


func force_exit() -> void:
	_after = Callable()
	if inside:
		_do_exit()
	elif not _busy:
		return
	_busy = false
	_fade_a = 0.0
	_fade_goal = 0.0
	_fade.color.a = 0.0
