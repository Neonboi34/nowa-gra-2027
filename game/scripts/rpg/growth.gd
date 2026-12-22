class_name Growth
extends Node

const PATH := "res://data/rpg/growth.json"
const SKILL_MAX := 100

static var inst: Growth
static var _data := {}

var player: Player
var traits: Array[String] = []
var points := {}
var fraction := {}
var level := 1
var xp := 0.0
var perks: Array[String] = []
var abilities: Array[String] = []
var ability_picks := 0
var perk_picks := 0
var fresh := {}
var shake := 0.0
var _cell := {}
var _mult := {}


func _enter_tree() -> void:
	inst = self


func _exit_tree() -> void:
	if inst == self:
		inst = null


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data


static func info(section: String, id: String) -> Dictionary:
	return data()[section].get(id, {})


static func value(section: String, key: String) -> float:
	return float(data()[section][key])


static func has(id: String) -> bool:
	if inst == null:
		return false
	if id in inst.perks or id in inst.abilities:
		return true
	for t in inst.traits:
		if id in info("traits", t).get("flags", []):
			return true
	return false


static func mod(key: String, default := 1.0) -> float:
	if inst == null:
		return default
	var out := 1.0
	var found := false
	for t in inst.traits:
		var mods: Dictionary = info("traits", t).get("mods", {})
		if mods.has(key):
			out *= float(mods[key])
			found = true
	return out if found else default


static func skill(id: String) -> int:
	return int(inst.points.get(id, 0)) if inst else 0


static func gain(id: String, amount: float) -> void:
	if inst:
		inst.add_skill(id, amount)


static func award(key: String) -> void:
	if inst:
		inst.add_xp(value("levels", key))


static func took_life() -> void:
	if inst:
		inst.shake = mod("shake_time", 0.0)


static func shaking() -> bool:
	return inst != null and inst.shake > 0.0


static func skill_cost(at: int) -> float:
	return value("skill_cost", "base") + value("skill_cost", "per_point") * at


static func xp_need(at: int) -> float:
	return value("levels", "xp_base") + value("levels", "xp_step") * (at - 1)


static func level_cap() -> int:
	return int(value("levels", "cap"))


static func freshness_k(n: int) -> float:
	return maxf(value("freshness", "floor"), 1.0 / (1.0 + value("freshness", "decay") * n))


func freshness(skill_id: String, key: String) -> float:
	var counts: Dictionary = fresh.get_or_add(skill_id, {})
	var n := int(counts.get(key, 0))
	counts[key] = n + 1
	return freshness_k(n)


func add_skill(id: String, amount: float) -> void:
	if not data()["skills"].has(id) or amount <= 0.0:
		return
	var at := int(points.get(id, 0))
	var left := float(fraction.get(id, 0.0)) + amount
	var gained := 0
	while at < SKILL_MAX and left >= skill_cost(at):
		left -= skill_cost(at)
		at += 1
		gained += 1
	points[id] = at
	fraction[id] = left if at < SKILL_MAX else 0.0
	if gained > 0:
		add_xp(gained * value("levels", "xp_per_skill_point"))


func add_xp(amount: float) -> void:
	if level >= level_cap():
		return
	xp += amount
	var before := level
	while level < level_cap() and xp >= xp_need(level):
		xp -= xp_need(level)
		level += 1
		if level % 2 == 0:
			ability_picks += 1
		else:
			perk_picks += 1
	if level >= level_cap():
		xp = 0.0
	if level > before and Hud.inst:
		Hud.inst.toast("Level %d - [L]" % level)


func perk_ready(id: String) -> bool:
	var needs: Dictionary = info("perks", id).get("needs", {})
	for s: String in needs:
		if int(points.get(s, 0)) < int(needs[s]):
			return false
	return true


func pick_ability(id: String) -> bool:
	if ability_picks <= 0 or id in abilities or not data()["abilities"].has(id):
		return false
	ability_picks -= 1
	_learn(id)
	return true


func pick_perk(id: String) -> bool:
	if perk_picks <= 0 or id in perks or not data()["perks"].has(id) or not perk_ready(id):
		return false
	perk_picks -= 1
	perks.append(id)
	return true


func _learn(id: String) -> void:
	abilities.append(id)
	var item := String(info("abilities", id).get("item", ""))
	if item.is_empty() or player == null or player.inventory.count_of(item) > 0:
		return
	if player.inventory.add_item(item, 1) > 0 and Pickups.inst:
		Pickups.inst.drop_item(player.global_position, item, 1)


func _allowed(ids: Array) -> Array[String]:
	var out: Array[String] = []
	var pasts := 0
	var quirks := 0
	for id: Variant in ids:
		if not id is String or not data()["traits"].has(id) or id in out:
			continue
		if String(info("traits", id)["kind"]) == "past":
			if pasts >= 1:
				continue
			pasts += 1
		else:
			if quirks >= int(data()["quirk_limit"]):
				continue
			quirks += 1
		out.append(id)
	return out


func reset() -> void:
	traits.clear()
	points.clear()
	fraction.clear()
	level = 1
	xp = 0.0
	perks.clear()
	abilities.clear()
	ability_picks = 0
	perk_picks = 0
	fresh.clear()
	shake = 0.0
	_cell.clear()
	_mult.clear()


func choose_traits(ids: Array) -> bool:
	var picked := _allowed(ids)
	if picked.size() != ids.size():
		return false
	reset()
	traits = picked
	for t in traits:
		var row := info("traits", t)
		var start: Dictionary = row.get("skills", {})
		for s: String in start:
			points[s] = mini(SKILL_MAX, int(points.get(s, 0)) + int(start[s]))
		for a: String in row.get("abilities", []):
			if a not in abilities:
				_learn(a)
	return true


func to_dict() -> Dictionary:
	var skills := {}
	for s: String in data()["skills"]:
		skills[s] = [int(points.get(s, 0)), float(fraction.get(s, 0.0))]
	return {"traits": traits.duplicate(), "skills": skills, "level": level, "xp": xp,
		"perks": perks.duplicate(), "abilities": abilities.duplicate(),
		"ability_picks": ability_picks, "perk_picks": perk_picks, "fresh": fresh.duplicate(true)}


static func _num(v: Variant, fallback := 0.0) -> float:
	return float(v) if (v is int or v is float) and is_finite(float(v)) else fallback


static func _list(v: Variant) -> Array:
	return v if v is Array else []


static func _map(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


func from_dict(source: Variant) -> void:
	reset()
	var d := _map(source)
	traits = _allowed(_list(d.get("traits")))
	var skills := _map(d.get("skills"))
	for s: String in data()["skills"]:
		var row := _list(skills.get(s))
		if row.size() == 2:
			points[s] = clampi(int(_num(row[0])), 0, SKILL_MAX)
			fraction[s] = maxf(0.0, _num(row[1]))
	level = clampi(int(_num(d.get("level"), 1.0)), 1, level_cap())
	xp = clampf(_num(d.get("xp")), 0.0, xp_need(level) - 1.0) if level < level_cap() else 0.0
	for id: Variant in _list(d.get("perks")):
		if id is String and data()["perks"].has(id) and id not in perks:
			perks.append(id)
	for id: Variant in _list(d.get("abilities")):
		if id is String and data()["abilities"].has(id) and id not in abilities:
			abilities.append(id)
	ability_picks = clampi(int(_num(d.get("ability_picks"))), 0, level_cap())
	perk_picks = clampi(int(_num(d.get("perk_picks"))), 0, level_cap())
	var saved := _map(d.get("fresh"))
	for s: Variant in saved:
		var counts := _map(saved[s])
		var kept := {}
		for key: Variant in counts:
			kept[String(key)] = maxi(0, int(_num(counts[key])))
		fresh[String(s)] = kept


func drive(two_wheel: bool, at: Vector2, dist: float) -> void:
	var id := "two_wheels" if two_wheel else "driving"
	var size := value("freshness", "cell")
	var key := "%d:%d" % [floori(at.x / size), floori(at.y / size)]
	if _cell.get(id, "") != key:
		_cell[id] = key
		_mult[id] = freshness(id, key)
	add_skill(id, dist * value("gains", "drive_per_100m") / 100.0 * float(_mult[id]))


func _physics_process(delta: float) -> void:
	shake = maxf(0.0, shake - delta)
	if player == null or not is_instance_valid(player):
		return
	var v := player.vehicle
	if v == null or not is_instance_valid(v) or v is Aircraft:
		return
	var spd := absf(v.speed())
	if spd > value("gains", "drive_min_speed"):
		drive(v.two_wheel, Vector2(v.global_position.x, v.global_position.z), spd * delta)
