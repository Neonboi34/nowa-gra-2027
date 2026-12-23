class_name Pickups
extends Node3D

const RESPAWN := 180.0
const SHOW_DIST := 110.0
const DROP_LIFE := 40.0

static var inst: Pickups

var player: Player
var streamer: WorldStreamer
var spots: Array = []
var _nodes: Dictionary = {}
var _taken: Dictionary = {}
var _drops: Array = []
var _time := 0.0
var _tick := 0.0
var _rng := RandomNumberGenerator.new()
var _box: BoxMesh
var _mats: Dictionary = {}


func _enter_tree() -> void:
	inst = self


func _exit_tree() -> void:
	if inst == self:
		inst = null


func setup(p: Player, s: WorldStreamer, start: Vector3) -> void:
	player = p
	streamer = s
	_box = BoxMesh.new()
	_box.size = Vector3(0.55, 0.55, 0.55)
	_rng.seed = 5813
	_place_world(start)


func _mat(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.6
	_mats[key] = m
	return m


func _place_world(start: Vector3) -> void:
	_add_near(Vector2(start.x, start.z), {"type": "health", "n": 50}, 10.0, 20.0)
	for starter: Array in [["bandage", 2], ["bread", 1], ["water", 1]]:
		_add_near(Vector2(start.x, start.z), {"type": "item", "item": starter[0], "n": starter[1]}, 6.0, 30.0)
	var table := [
		[{"type": "health", "n": 50}, 4.0], [{"type": "armor", "n": 50}, 2.5], [{"type": "cash", "n": 150}, 2.0],
		[{"type": "weapon", "w": WeaponDefs.LEVER, "n": 3}, 0.7],
		[{"type": "item", "item": "bandage", "n": 2}, 1.6], [{"type": "item", "item": "bread", "n": 1}, 1.2],
		[{"type": "item", "item": "water", "n": 1}, 1.0], [{"type": "item", "item": "sausage", "n": 1}, 0.8],
		[{"type": "item", "item": "ammo_lever", "n": 8}, 1.0], [{"type": "item", "item": "watch", "n": 1}, 0.3],
		[{"type": "item", "item": "ring", "n": 1}, 0.3], [{"type": "item", "item": "wrench", "n": 1}, 0.4],
		[{"type": "item", "item": "cash_roll", "n": 1}, 0.4], [{"type": "item", "item": "medkit", "n": 1}, 0.25],
	]
	var total := 0.0
	for e in table:
		total += float(e[1])
	for c in streamer.region.get("centers", []):
		var cp := Vector2(c["pos"][0], c["pos"][1])
		var core: float = c["core"]
		var n := 10 if String(c["kind"]) == "city" else (5 if String(c["kind"]) == "town" else 2)
		for i in n:
			var r := _rng.randf() * total
			var pick: Dictionary = table[0][0]
			for e in table:
				r -= float(e[1])
				if r <= 0.0:
					pick = e[0]
					break
			_add_near(cp, pick.duplicate(), 0.0, core * 1.2)


func _add_near(c: Vector2, data: Dictionary, r0: float, r1: float) -> void:
	for attempt in 12:
		var a := _rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * _rng.randf_range(r0, r1)
		var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 30.0)
		if rd.is_empty():
			continue
		var q: Vector2 = rd["point"]
		var dir: Vector2 = rd["dir"]
		var side := Vector2(-dir.y, dir.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var w: float = float(rd["edge"]["w"]) * 0.5 + 1.3
		data["pos"] = q + side * w
		data["id"] = spots.size()
		spots.append(data)
		return


func sight_nodes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for k in _nodes:
		out.append(_nodes[k] as Node3D)
	for d: Dictionary in _drops:
		var n := d["node"] as Node3D
		if is_instance_valid(n):
			out.append(n)
	return out


func drop_cash(pos: Vector3, amount: int) -> void:
	_drop({"type": "cash", "n": amount}, pos)


func drop_weapon(pos: Vector3, w: int, rounds: int) -> void:
	_drop({"type": "weapon", "w": w, "n": rounds}, pos)


func drop_item(pos: Vector3, id: String, count: int) -> void:
	_drop({"type": "item", "item": id, "n": count, "wait": true, "life": RESPAWN}, pos)


func clear_drops() -> void:
	for d: Dictionary in _drops:
		var node: Variant = d["node"]
		if is_instance_valid(node):
			(node as Node).queue_free()
	_drops.clear()


func _drop(data: Dictionary, pos: Vector3) -> void:
	var inside := InteriorState.active
	var off := Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6)) * (0.4 if inside else 1.0)
	data["pos"] = Vector2(pos.x, pos.z) + off
	data["inside"] = inside
	if inside:
		data["y"] = InteriorState.floor_y
	data["until"] = _time + float(data.get("life", DROP_LIFE))
	data["node"] = _make_node(data)
	_drops.append(data)


func _make_node(data: Dictionary) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var p: Vector2 = data["pos"]
	root.global_position = Vector3(p.x, float(data["y"]), p.y) if data.has("y") else Terrain.at2(p)
	var mi := MeshInstance3D.new()
	mi.mesh = _box
	var col := Color(0.3, 0.85, 0.35)
	match String(data["type"]):
		"health":
			col = Color(0.95, 0.2, 0.2)
		"armor":
			col = Color(0.25, 0.45, 1.0)
		"cash":
			col = Color(0.3, 0.85, 0.35)
		"weapon":
			col = Color(1.0, 0.8, 0.2)
	if String(data["type"]) == "item":
		col = ItemDefs.def(data["item"])["tint"]
		mi.scale = Vector3(0.5, 0.4, 0.5)
	mi.material_override = _mat(col)
	mi.position = Vector3(0, 0.8, 0)
	mi.name = "Box"
	if String(data["type"]) == "cash":
		mi.scale = Vector3(0.8, 0.35, 0.55)
	root.add_child(mi)
	return root


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_pickups_step(delta)
	Prof.add(&"pickups", t0)


func _pickups_step(delta: float) -> void:
	_time += delta
	if player == null:
		return
	var pp := player.target_position()
	var p2 := Vector2(pp.x, pp.z)
	var spin := _time * 2.2
	for k in _nodes:
		var node: Node3D = _nodes[k]
		var b := node.get_node("Box") as Node3D
		b.rotation.y = spin
		b.position.y = 0.8 + sin(_time * 3.0 + float(k)) * 0.12
	for d in _drops:
		var node: Node3D = d["node"]
		if is_instance_valid(node):
			var b := node.get_node("Box") as Node3D
			b.rotation.y = spin
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		_stream(p2)
	if player.dead:
		return
	var reach := 1.3 if player.vehicle == null and player.riding == null else 2.8
	if not InteriorState.active:
		for k in _nodes.keys():
			var data: Dictionary = spots[k]
			if (data["pos"] as Vector2).distance_to(p2) < reach and _apply(data):
				data.erase("left")
				_taken[k] = _time + RESPAWN
				(_nodes[k] as Node).queue_free()
				_nodes.erase(k)
	var i := 0
	while i < _drops.size():
		var d: Dictionary = _drops[i]
		var expired := _time > float(d["until"])
		var near: bool = (d["pos"] as Vector2).distance_to(p2) < reach and bool(d["inside"]) == InteriorState.active \
				and (not d.has("y") or absf(float(d["y"]) - InteriorState.floor_y) < 1.0)
		if d.get("wait", false):
			d["wait"] = near
			near = false
		if expired or (near and _apply(d)):
			var node: Node = d["node"]
			if is_instance_valid(node):
				node.queue_free()
			_drops.remove_at(i)
			continue
		i += 1


func _stream(p2: Vector2) -> void:
	for k in spots.size():
		var data: Dictionary = spots[k]
		var near := (data["pos"] as Vector2).distance_to(p2) < SHOW_DIST
		var avail := float(_taken.get(k, -1.0)) < _time
		if near and avail and not _nodes.has(k):
			_nodes[k] = _make_node(data)
		elif (not near or not avail) and _nodes.has(k):
			(_nodes[k] as Node).queue_free()
			_nodes.erase(k)


func _apply(data: Dictionary) -> bool:
	var n: int = data.get("left", data["n"])
	var msg := ""
	match String(data["type"]):
		"health":
			if player.hp >= player.max_hp:
				return false
			player.hp = minf(player.max_hp, player.hp + n)
			msg = "+%d health" % n
		"armor":
			if player.armor >= 100.0:
				return false
			player.armor = minf(100.0, player.armor + n)
			msg = "+%d armor" % n
		"cash":
			player.money += n
			msg = "+%d zł" % n
		"item":
			var left := player.inventory.add_item(data["item"], n)
			if left == n:
				return false
			data["left"] = left
			msg = "+%d %s" % [n - left, ItemDefs.def(data["item"])["name"]]
			if left > 0:
				Sfx.play_at("pickup", player.global_position, -6.0)
				return false
		"weapon":
			var w: int = data["w"]
			if w not in WeaponDefs.PLAYER:
				return false
			var had := player.inventory.owned[w]
			player.inventory.give(w, n)
			msg = String(WeaponDefs.get_def(w)["name"]) if not had else "%s ammo +%d" % [String(WeaponDefs.get_def(w)["name"]), n]
	Sfx.play_at("pickup", player.global_position, -6.0)
	if Hud.inst:
		Hud.inst.toast(msg)
	return true
