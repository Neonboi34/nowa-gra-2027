class_name WeaponDefs
extends RefCounted

enum Kind { MELEE, GUN }

const FISTS := 0
const LEVER := 1
const PISTOL := 2
const SMG := 3
const RIFLE := 4
const COUNT := 5
const PLAYER: Array[int] = [FISTS, LEVER]
const LARGE := &"large"
const SMALL := &"small"

const LIST: Array[Dictionary] = [
	{"name": "Fists", "key": "fists", "kind": Kind.MELEE, "slot": &"", "npc": false, "bag": Vector2i.ZERO, "dmg": 16.0, "rate": 0.3, "spread": 0.0, "pellets": 1, "mag": 0, "reload": 0.0,
		"range": 1.3, "noise": 4.0, "auto": true, "knock": 2.5, "sound": "punch"},
	{"name": "Lever Rifle", "key": "lever_rifle", "kind": Kind.GUN, "slot": LARGE, "npc": false, "bag": Vector2i.ZERO, "dmg": 170.0, "rate": 0.95, "spread": 0.012, "pellets": 1, "mag": 5, "reload": 0.55,
		"range": 55.0, "noise": 90.0, "auto": false, "knock": 9.0, "sound": "", "heavy": true, "per_shell": true, "car_dmg": 90.0},
	{"name": "Sidearm", "key": "sidearm", "kind": Kind.GUN, "slot": SMALL, "npc": true, "bag": Vector2i(2, 2), "dmg": 26.0, "rate": 0.2, "spread": 0.05, "pellets": 1, "mag": 12, "reload": 1.1,
		"range": 32.0, "noise": 35.0, "auto": false, "knock": 1.5, "sound": "pistol"},
	{"name": "Patrol Auto", "key": "patrol_auto", "kind": Kind.GUN, "slot": SMALL, "npc": true, "bag": Vector2i(3, 2), "dmg": 14.0, "rate": 0.07, "spread": 0.13, "pellets": 1, "mag": 32, "reload": 1.5,
		"range": 26.0, "noise": 40.0, "auto": true, "knock": 0.8, "sound": "smg"},
	{"name": "Carbine", "key": "carbine", "kind": Kind.GUN, "slot": LARGE, "npc": true, "bag": Vector2i.ZERO, "dmg": 25.5, "rate": 0.147, "spread": 0.07, "pellets": 1, "mag": 30, "reload": 2.4,
		"range": 35.0, "noise": 45.0, "auto": true, "knock": 1.8, "sound": "rifle"},
]


static func get_def(w: int) -> Dictionary:
	return LIST[clampi(w, 0, COUNT - 1)]


static func kind_of(w: int) -> int:
	return int(get_def(w)["kind"])


static func is_gun(w: int) -> bool:
	return kind_of(w) == Kind.GUN


static func uses_ammo(w: int) -> bool:
	return kind_of(w) != Kind.MELEE


static func is_heavy(w: int) -> bool:
	return bool(get_def(w).get("heavy", false))


static func preferred_range(w: int) -> float:
	match w:
		SMG:
			return 10.5
		RIFLE:
			return 16.0
		PISTOL:
			return 12.5
	return 0.0
