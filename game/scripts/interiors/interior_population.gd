class_name InteriorPopulation
extends RefCounted

const OPEN_FROM := 7.0
const OPEN_TO := 21.0
const ENTRANCE_CLEAR := 3.4


static func shop_open(hour: float) -> bool:
	return hour >= OPEN_FROM and hour < OPEN_TO


static func closed(l: InteriorLayout, hour: float) -> bool:
	return l.kind == "shop" and not shop_open(hour)


static func is_night(hour: float) -> bool:
	return hour >= 22.0 or hour < 6.0


static func _count(l: InteriorLayout, hour: float, rng: RandomNumberGenerator) -> int:
	var night := is_night(hour)
	var evening := hour >= 17.0 and hour < 22.0
	var table: Array
	match l.kind:
		"house", "apartment":
			table = [1, 2, 2, 3, 3] if night else ([1, 1, 2, 2, 3] if evening else [0, 0, 1, 1, 2])
		"civic":
			table = [0, 0, 1] if night else [1, 2, 2, 3]
		"shop":
			table = [0, 0, 1, 1, 2]
		_:
			table = [0, 0, 1] if night else [0, 1, 1, 2]
	return table[rng.randi() % table.size()]


static func plan(l: InteriorLayout, hour: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if closed(l, hour):
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = l.hs * 40503 + int(hour / 3.0) * 7919 + 11
	var ent: Vector2 = l.entrance["pos"]
	var taken := {}
	if l.kind == "shop":
		var ks := l.keeper_spot()
		if not ks.is_empty():
			out.append({"role": "keeper", "room": ks["room"], "pos": ks["pos"], "yaw": ks["yaw"], "seat": false, "seed": rng.randi()})
	var want := _count(l, hour, rng)
	if l.kind == "shop":
		want = mini(want, 2)
	var seats := l.seats()
	var night := is_night(hour)
	for i in want:
		var info := {"role": "customer" if l.kind == "shop" else "resident", "seed": rng.randi(), "seat": false}
		var spot_done := false
		var sit_chance := 0.55 if not night else 0.7
		if l.kind != "shop" and not seats.is_empty() and rng.randf() < sit_chance:
			var pool: Array[int] = []
			for k in seats.size():
				var s: Dictionary = seats[k]
				if taken.has(k) or (s["pos"] as Vector2).distance_to(ent) < ENTRANCE_CLEAR:
					continue
				if night and s["type"] != "bed" and s["type"] != "sofa":
					continue
				pool.append(k)
			if not pool.is_empty():
				var k := pool[rng.randi() % pool.size()]
				taken[k] = true
				var s: Dictionary = seats[k]
				info["room"] = s["room"]
				info["pos"] = s["pos"]
				info["yaw"] = s["yaw"]
				info["seat"] = true
				info["seat_type"] = s["type"]
				spot_done = true
		if not spot_done:
			var rooms_ok: Array[int] = []
			for r in l.rooms.size():
				if l.rooms[r]["type"] != "stair":
					rooms_ok.append(r)
			if rooms_ok.is_empty():
				continue
			var room := rooms_ok[rng.randi() % rooms_ok.size()]
			var p := l.free_point(room, rng, ent, ENTRANCE_CLEAR)
			if p == Vector2.INF:
				continue
			info["room"] = room
			info["pos"] = p
			info["yaw"] = rng.randf() * TAU
		out.append(info)
	return out
