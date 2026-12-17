class_name InteriorScene
extends Node3D

const FADE_RATE := 7.0
const LOWER_DOT := 0.3
const LOW_SCALE := 0.08
const NEAR_DOOR := 0.7
const DOOR_TRIGGER := 2.6
const DOOR_ANGLE := 1.4
const DOOR_SPEED := 5.0

var layout: InteriorLayout
var rooms: Array[Dictionary] = []
var window_mat: StandardMaterial3D
var collider_count := 0
var current := -1
var doors: Array[Dictionary] = []
var lit: Array[bool] = []
var fx: Array[Dictionary] = []
var _clock := 0.0
var _night := -1.0


func room_at(local: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in rooms.size():
		var r: Rect2 = layout.rooms[i]["rect"]
		if r.has_point(local):
			return i
		var d := Vector2(maxf(maxf(r.position.x - local.x, local.x - r.end.x), 0.0), maxf(maxf(r.position.y - local.y, local.y - r.end.y), 0.0)).length()
		if d < best_d:
			best_d = d
			best = i
	return best


func to_local_xz(world: Vector3) -> Vector2:
	return Vector2(world.x - global_position.x, world.z - global_position.z)


func world_at(local: Vector2, y := 0.0) -> Vector3:
	return global_position + Vector3(local.x, y, local.y)


func visible_rooms(local: Vector2) -> Array[int]:
	var out: Array[int] = []
	var cur := room_at(local)
	if cur < 0:
		return out
	out.append(cur)
	for d in layout.doors:
		var other := -1
		if d["a"] == cur:
			other = d["b"]
		elif d["b"] == cur:
			other = d["a"]
		if other >= 0 and local.distance_to(d["pos"]) < NEAR_DOOR + InteriorLayout.DOOR_W * 0.5:
			out.append(other)
	return out


func snap(local: Vector2, cam_dir: Vector2) -> void:
	update(1000.0, local, cam_dir)


func update(delta: float, local: Vector2, cam_dir: Vector2) -> void:
	var vis := visible_rooms(local)
	current = vis[0] if not vis.is_empty() else -1
	var k := 1.0 - exp(-FADE_RATE * delta)
	for i in rooms.size():
		var r := rooms[i]
		r["goal"] = 1.0 if vis.has(i) else 0.0
		var a: float = lerpf(r["alpha"], r["goal"], k)
		if absf(a - r["goal"]) < 0.01:
			a = r["goal"]
		r["alpha"] = a
		var node: Node3D = r["node"]
		var show := a > 0.001
		if node.visible != show:
			node.visible = show
		if not show:
			continue
		var tr := 1.0 - a
		for g: GeometryInstance3D in r["geo"]:
			g.transparency = tr
		(r["light"] as OmniLight3D).light_energy = float(r["energy"]) * a * (1.0 if lit[i] else 0.0)
		for w: Dictionary in r["walls"]:
			var n: Vector2 = w["normal"]
			var goal := LOW_SCALE if n.dot(cam_dir) > LOWER_DOT else 1.0
			var cur: float = lerpf(w["k"], goal, k)
			if absf(cur - goal) < 0.005:
				cur = goal
			w["k"] = cur
			var wn: Node3D = w["node"]
			if w["lintel"]:
				var lk := (cur - LOW_SCALE) / (1.0 - LOW_SCALE)
				wn.scale = Vector3(1, maxf(lk, 0.001), 1)
				wn.visible = lk > 0.03
			else:
				wn.scale = Vector3(1, cur, 1)


func door_open_amount(i: int) -> float:
	return doors[i]["open"]


func tick_doors(delta: float, actors: Array[Vector2], cam_dir: Vector2) -> void:
	var k := 1.0 - exp(-DOOR_SPEED * delta)
	for d in doors:
		var pos: Vector2 = d["pos"]
		var near_d := DOOR_TRIGGER
		var side := 0.0
		for a in actors:
			var dist := a.distance_to(pos)
			if dist < near_d:
				near_d = dist
				side = (a.y - pos.y) if d["axis"] == 1 else (a.x - pos.x)
		var goal := 1.0 if near_d < DOOR_TRIGGER and not d.has("locked") else 0.0
		if goal > 0.5 and absf(side) > 0.05:
			d["side"] = signf(side)
		var o: float = lerpf(d["open"], goal, k)
		if absf(o - goal) < 0.005:
			o = goal
		d["open"] = o
		var piv: Node3D = d["pivot"]
		var sgn: float = d["side"]
		var ang := o * DOOR_ANGLE * (sgn if d["axis"] == 1 else -sgn)
		piv.rotation.y = float(d["base"]) + ang
		var vis_a := false
		var tr := 1.0
		for ri: int in d["rooms"]:
			if ri >= 0 and ri < rooms.size() and (rooms[ri]["node"] as Node3D).visible:
				vis_a = true
				tr = minf(tr, 1.0 - float(rooms[ri]["alpha"]))
		piv.visible = vis_a
		(d["mesh"] as GeometryInstance3D).transparency = tr
		var n: Vector2 = d["normal"]
		if (d["rooms"] as Array).size() > 1 and current == int(d["rooms"][1]):
			n = -n
		var goal_k := LOW_SCALE if n.dot(cam_dir) > LOWER_DOT and current >= 0 and d["rooms"].has(current) else 1.0
		var ck: float = lerpf(d["k"], goal_k, k)
		if absf(ck - goal_k) < 0.005:
			ck = goal_k
		d["k"] = ck
		piv.scale = Vector3(1, ck, 1)


func fx_label(i: int) -> String:
	var f := fx[i]
	var on: bool = f["on"]
	match f["type"]:
		"tv":
			return "[F] Turn the TV off" if on else "[F] Turn the TV on"
		"radio":
			return "[F] Turn the radio off" if on else "[F] Turn the radio on"
	return "[F] Use the tap"


func toggle_fx(i: int) -> void:
	var f := fx[i]
	var on: bool = not f["on"]
	if f["type"] == "tap" and not on:
		return
	f["on"] = on
	f["t"] = 0.0
	if f["type"] == "tv":
		(f["quad"] as Node3D).visible = on
	var pl := f["audio"] as AudioStreamPlayer3D
	if pl != null:
		if on:
			pl.play()
		else:
			pl.stop()


func tick_fx(delta: float) -> void:
	_clock += delta
	for f in fx:
		var light: OmniLight3D = f["light"]
		if f["type"] == "tap":
			if f["on"]:
				f["t"] = float(f["t"]) + delta
				if float(f["t"]) > 6.0:
					f["on"] = false
					(f["audio"] as AudioStreamPlayer3D).stop()
			continue
		if light != null:
			var a: float = rooms[f["room"]]["alpha"]
			var flick := 0.72 + 0.28 * sin(_clock * 23.0 + float(f["seed"])) * sin(_clock * 7.3)
			light.light_energy = 1.3 * flick * a if f["on"] else 0.0


func set_lit(room: int, on: bool) -> void:
	if room >= 0 and room < lit.size():
		lit[room] = on


func set_night(night: float) -> void:
	if absf(night - _night) < 0.01 or window_mat == null:
		return
	_night = night
	var day := Color(0.62, 0.8, 0.95)
	var dusk := Color(0.9, 0.55, 0.3)
	var dark := Color(0.08, 0.1, 0.18)
	var c := day.lerp(dusk, clampf(night * 2.0, 0.0, 1.0)).lerp(dark, clampf(night * 2.0 - 1.0, 0.0, 1.0))
	window_mat.albedo_color = c
	window_mat.emission = c
	window_mat.emission_energy_multiplier = lerpf(1.1, 0.35, night)


func collision_bodies() -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for r in rooms:
		for b: StaticBody3D in r["bodies"]:
			out.append(b)
	return out


func debug() -> Dictionary:
	return {"layout": layout.debug(), "current_room": current, "room_type": String(layout.rooms[current]["type"]) if current >= 0 else "",
		"colliders": collider_count, "visible_rooms": rooms.filter(func(r: Dictionary) -> bool: return (r["node"] as Node3D).visible).size()}
