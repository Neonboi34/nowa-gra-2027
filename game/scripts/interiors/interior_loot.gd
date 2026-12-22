class_name InteriorLoot
extends RefCounted

const CHANCE := 0.4

static var taken := {}


static func peek(id: String) -> Dictionary:
	if taken.has(id):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	rng.randi()
	if rng.randf() >= CHANCE:
		return {}
	var money := rng.randi_range(2, 40)
	if rng.randf() < 0.05:
		money += rng.randi_range(60, 200)
	return {"money": money}


static func take(id: String) -> Dictionary:
	var out := peek(id)
	taken[id] = true
	return out


static func searched(id: String) -> bool:
	return taken.has(id)


static func reset() -> void:
	taken.clear()
