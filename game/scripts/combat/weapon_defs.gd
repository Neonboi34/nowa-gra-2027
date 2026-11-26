class_name WeaponDefs
extends RefCounted

enum Kind { MELEE, GUN, THROW }

const FISTS := 0
const BAT := 1
const PISTOL := 2
const SMG := 3
const SHOTGUN := 4
const RIFLE := 5
const GRENADE := 6
const COUNT := 7

const LIST: Array[Dictionary] = [
	{"name": "Fists", "kind": Kind.MELEE, "dmg": 16.0, "rate": 0.3, "spread": 0.0, "pellets": 1, "mag": 0, "reload": 0.0,
		"range": 1.3, "noise": 4.0, "auto": true, "knock": 2.5, "sound": "punch", "pickup_ammo": 0, "short": "FISTS"},
	{"name": "Baseball Bat", "kind": Kind.MELEE, "dmg": 32.0, "rate": 0.5, "spread": 0.0, "pellets": 1, "mag": 0, "reload": 0.0,
		"range": 1.7, "noise": 5.0, "auto": true, "knock": 5.0, "sound": "punch", "pickup_ammo": 0, "short": "BAT"},
	{"name": "Pistol", "kind": Kind.GUN, "dmg": 26.0, "rate": 0.2, "spread": 0.05, "pellets": 1, "mag": 12, "reload": 1.1,
		"range": 32.0, "noise": 35.0, "auto": false, "knock": 1.5, "sound": "pistol", "pickup_ammo": 36, "short": "PISTOL"},
	{"name": "SMG", "kind": Kind.GUN, "dmg": 14.0, "rate": 0.07, "spread": 0.13, "pellets": 1, "mag": 32, "reload": 1.5,
		"range": 26.0, "noise": 40.0, "auto": true, "knock": 0.8, "sound": "smg", "pickup_ammo": 96, "short": "SMG"},
	{"name": "Shotgun", "kind": Kind.GUN, "dmg": 15.0, "rate": 0.75, "spread": 0.3, "pellets": 8, "mag": 6, "reload": 2.2,
		"range": 16.5, "noise": 45.0, "auto": false, "knock": 4.0, "sound": "shotgun", "pickup_ammo": 24, "short": "SHOTGUN"},
	{"name": "Assault Rifle", "kind": Kind.GUN, "dmg": 25.5, "rate": 0.147, "spread": 0.07, "pellets": 1, "mag": 30, "reload": 2.4,
		"range": 35.0, "noise": 45.0, "auto": true, "knock": 1.8, "sound": "rifle", "pickup_ammo": 60, "short": "RIFLE"},
	{"name": "Grenade", "kind": Kind.THROW, "dmg": 130.0, "rate": 0.8, "spread": 0.0, "pellets": 1, "mag": 1, "reload": 0.0,
		"range": 18.0, "noise": 60.0, "auto": false, "knock": 9.0, "sound": "boom", "pickup_ammo": 3, "short": "GRENADE"},
]


static func get_def(w: int) -> Dictionary:
	return LIST[clampi(w, 0, COUNT - 1)]


static func kind_of(w: int) -> int:
	return int(get_def(w)["kind"])


static func is_gun(w: int) -> bool:
	return kind_of(w) == Kind.GUN


static func uses_ammo(w: int) -> bool:
	return kind_of(w) != Kind.MELEE


static func preferred_range(w: int) -> float:
	match w:
		SHOTGUN:
			return 7.5
		SMG:
			return 10.5
		RIFLE:
			return 16.0
		PISTOL:
			return 12.5
	return 0.0
