class_name InteriorLoot
extends RefCounted

const CHANCE := 0.55
const FINDS := {
	"fridge": ["sausage", "water", "bread", "water"],
	"counter": ["bread", "sausage", "water", "cash_roll"],
	"wardrobe": ["cash_roll", "bandage", "ammo_lever", "ring"],
	"dresser": ["bandage", "ring", "watch", "cash_roll"],
	"nightstand": ["watch", "ring", "bandage", "cash_roll"],
	"desk": ["papers", "cash_roll", "watch", "ammo_lever"],
	"wallunit": ["cash_roll", "watch", "papers", "ring"],
	"cabinet": ["bandage", "medkit", "wrench", "water"],
}

static var taken := {}


static func _pending(id: String) -> String:
	if not taken.has(id):
		return id
	var again := id + ":2"
	if Growth.has("second_look") and not taken.has(again):
		return again
	return ""


static func peek(id: String, type := "") -> Dictionary:
	var key := _pending(id)
	if key.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	rng.randi()
	var lucky := rng.randf() < CHANCE
	if not lucky and not Growth.has("always_find"):
		return {}
	var money := rng.randi_range(2, 40)
	if lucky and rng.randf() < 0.05:
		money += rng.randi_range(60, 200)
	var out := {"money": money}
	if FINDS.has(type) and rng.randf() < 0.7:
		var picks: Array = FINDS[type]
		out["item"] = picks[mini(int(pow(rng.randf(), 1.4) * picks.size()), picks.size() - 1)]
		out["count"] = rng.randi_range(2, 6) if out["item"] == "ammo_lever" else 1
		out["money"] = 0
	return out


static func take(id: String, type := "") -> Dictionary:
	var key := _pending(id)
	var out := peek(id, type)
	if not key.is_empty():
		taken[key] = true
	return out


static func searched(id: String) -> bool:
	return _pending(id).is_empty()


static func reset() -> void:
	taken.clear()
