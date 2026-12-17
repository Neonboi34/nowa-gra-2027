class_name InteriorLayout
extends RefCounted

const DOOR_W := 2.4
const DOOR_H := 3.3
const WALL_H := 4.2
const WALL_T := 0.3
const CLEAR := 1.7
const SIDE_N := 0
const SIDE_E := 1
const SIDE_S := 2
const SIDE_W := 3

const SIZES := {
	"table": Vector3(3.0, 1.3, 1.8), "chair": Vector3(0.9, 1.7, 0.9), "bed": Vector3(3.0, 1.1, 4.0),
	"wardrobe": Vector3(3.0, 3.0, 1.2), "nightstand": Vector3(1.0, 1.0, 1.0), "sofa": Vector3(3.6, 1.5, 1.6),
	"coffee": Vector3(2.0, 0.8, 1.2), "tv": Vector3(2.2, 1.8, 0.9), "bookshelf": Vector3(2.4, 3.2, 0.8),
	"lamp": Vector3(0.7, 3.0, 0.7), "plant": Vector3(0.8, 1.7, 0.8), "rug": Vector3(3.6, 0.04, 2.6),
	"counter": Vector3(3.6, 1.4, 1.2), "stove": Vector3(1.6, 1.4, 1.2), "fridge": Vector3(1.5, 3.0, 1.3),
	"sink": Vector3(2.0, 1.4, 1.2), "tub": Vector3(3.2, 1.1, 1.6), "toilet": Vector3(1.0, 1.4, 1.4),
	"basin": Vector3(1.4, 1.5, 1.0), "shelf": Vector3(3.0, 3.2, 0.9), "gondola": Vector3(4.4, 2.4, 1.4),
	"shop_counter": Vector3(4.2, 1.5, 1.5), "crate": Vector3(1.4, 1.3, 1.4), "rack": Vector3(3.2, 3.4, 1.2),
	"desk": Vector3(3.0, 1.3, 1.5), "cabinet": Vector3(1.8, 2.6, 1.0), "stairs": Vector3(4.2, 3.4, 3.2),
	"mailboxes": Vector3(2.6, 1.8, 0.5), "bench": Vector3(3.4, 1.3, 1.0), "hay": Vector3(1.8, 1.4, 1.4),
	"mat": Vector3(2.2, 0.03, 1.4), "coat_rack": Vector3(1.6, 3.0, 0.7), "fridge_case": Vector3(2.8, 2.8, 1.2),
}
const FLAT := ["rug", "mat"]
const KEEPER_GAP := 1.7
const STOREY := 5.0
const SEAT_LIFT := {"chair": 0.15, "sofa": 0.2, "bench": 0.0, "bed": 0.1}
const LIE_LIFT := 1.1

const WALL_COLORS: Array[Color] = [
	Color(0.86, 0.8, 0.66), Color(0.74, 0.82, 0.78), Color(0.84, 0.7, 0.66), Color(0.7, 0.76, 0.86),
	Color(0.88, 0.86, 0.78), Color(0.8, 0.84, 0.66), Color(0.82, 0.74, 0.58), Color(0.76, 0.7, 0.8),
]
const WOOD_COLORS: Array[Color] = [
	Color(0.5, 0.34, 0.2), Color(0.62, 0.45, 0.27), Color(0.4, 0.27, 0.17), Color(0.7, 0.55, 0.36), Color(0.34, 0.24, 0.17),
]
const FLOOR_WOOD: Array[Color] = [Color(0.55, 0.4, 0.26), Color(0.62, 0.48, 0.32), Color(0.46, 0.34, 0.24), Color(0.68, 0.56, 0.4)]
const FLOOR_TILE: Array[Color] = [Color(0.78, 0.8, 0.8), Color(0.66, 0.74, 0.78), Color(0.8, 0.76, 0.68)]
const FLOOR_CONC: Array[Color] = [Color(0.5, 0.5, 0.5), Color(0.56, 0.54, 0.5), Color(0.44, 0.45, 0.47)]
const FABRIC: Array[Color] = [
	Color(0.55, 0.22, 0.2), Color(0.25, 0.4, 0.5), Color(0.3, 0.45, 0.3), Color(0.6, 0.5, 0.25), Color(0.4, 0.3, 0.45),
]

var kind := "house"
var title := "House"
var hs := 0
var rooms: Array[Dictionary] = []
var doors: Array[Dictionary] = []
var entrance := {}
var furniture: Array[Dictionary] = []
var bounds := Rect2()
var floor_i := 0
var floors := 1
var stairs_up := {}
var stairs_down := {}
var locked: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _reserved: Array[Rect2] = []


static func kind_for(building_kind: String) -> String:
	match building_kind:
		"house", "farm":
			return "house"
		"kamienica", "blok":
			return "apartment"
		"shop":
			return "shop"
		"hall", "industrial":
			return "warehouse"
		"barn":
			return "barn"
		"landmark":
			return "civic"
	return "generic"


static func floors_for(building_kind: String, h: float) -> int:
	match kind_for(building_kind):
		"apartment":
			return clampi(roundi(h / 3.2), 1, 8)
		"house":
			return 2 if h > 7.0 and building_kind != "farm" else 1
	return 1


static func generate(hash_seed: int, building_kind: String, footprint := Vector2(12, 12), floor_index := 0, height := 0.0) -> InteriorLayout:
	var l := InteriorLayout.new()
	l.hs = hash_seed
	l._rng.seed = hash_seed * 2654435761 + 977 + floor_index * 104729
	l.kind = kind_for(building_kind)
	l.floor_i = floor_index
	l.floors = floors_for(building_kind, height)
	match l.kind:
		"house":
			if floor_index > 0:
				l._house_upper()
			else:
				l._house(building_kind == "farm", footprint)
		"apartment":
			if l.floors > 1:
				l._tower(building_kind == "kamienica")
			else:
				l._apartment(building_kind == "kamienica")
		"shop":
			l._shop(footprint)
		"warehouse":
			l._warehouse(building_kind == "industrial")
		"barn":
			l._barn()
		"civic":
			l._civic()
		_:
			l._generic()
	l._finish()
	return l


func _jit(a: float, b: float) -> float:
	return snappedf(_rng.randf_range(a, b), 0.2)


func _room(rtype: String, x0: float, z0: float, x1: float, z1: float) -> int:
	var wall := WALL_COLORS[_rng.randi() % WALL_COLORS.size()]
	var floor_col: Color
	match rtype:
		"kitchen", "bath":
			floor_col = FLOOR_TILE[_rng.randi() % FLOOR_TILE.size()]
		"storage", "open", "stair", "sales":
			floor_col = FLOOR_CONC[_rng.randi() % FLOOR_CONC.size()]
		_:
			floor_col = FLOOR_WOOD[_rng.randi() % FLOOR_WOOD.size()]
	if rtype == "sales":
		floor_col = FLOOR_TILE[_rng.randi() % FLOOR_TILE.size()]
	if rtype == "bath":
		wall = wall.lerp(Color(0.8, 0.88, 0.9), 0.5)
	rooms.append({"type": rtype, "rect": Rect2(x0, z0, x1 - x0, z1 - z0), "wall": wall, "floor": floor_col})
	return rooms.size() - 1


func _link(a: int, b: int) -> void:
	var ra: Rect2 = rooms[a]["rect"]
	var rb: Rect2 = rooms[b]["rect"]
	var eps := 0.01
	var pos := Vector2.ZERO
	var axis := 0
	if absf(ra.end.x - rb.position.x) < eps or absf(rb.end.x - ra.position.x) < eps:
		axis = 0
		var x := ra.end.x if absf(ra.end.x - rb.position.x) < eps else ra.position.x
		var lo := maxf(ra.position.y, rb.position.y)
		var hi := minf(ra.end.y, rb.end.y)
		pos = Vector2(x, (lo + hi) * 0.5)
	else:
		axis = 1
		var z := ra.end.y if absf(ra.end.y - rb.position.y) < eps else ra.position.y
		var lo := maxf(ra.position.x, rb.position.x)
		var hi := minf(ra.end.x, rb.end.x)
		pos = Vector2((lo + hi) * 0.5, z)
	doors.append({"a": a, "b": b, "pos": pos, "axis": axis})


func _enter_at(room: int, x: float) -> void:
	var r: Rect2 = rooms[room]["rect"]
	entrance = {"room": room, "pos": Vector2(x, r.end.y), "out": Vector2(0, 1)}


func _house(farm: bool, fp: Vector2) -> void:
	var w := _jit(16.0, 19.0) + (1.0 if fp.x * fp.y > 250.0 else 0.0)
	var db := _jit(6.8, 7.8)
	var df := _jit(6.4, 7.0)
	var hall_w := 4.4
	var bw := _jit(6.0, 6.6)
	var kw := _jit(6.4, 7.2)
	var kit := _room("kitchen", 0, 0, kw, db)
	var liv := _room("living", kw, 0, w, db)
	var bed := _room("bedroom", 0, db, bw, db + df)
	var hall := _room("hall", bw, db, bw + hall_w, db + df)
	var bath := _room("bath", bw + hall_w, db, w, db + df)
	_link(kit, liv)
	_link(hall, liv)
	_link(hall, bed)
	_link(hall, bath)
	_enter_at(hall, bw + hall_w * 0.5)
	title = "Farmhouse" if farm else "House"


func _apartment(old: bool) -> void:
	var st := _room("stair", 0, 0, 5.2, 11)
	var hall := _room("hall", 5.2, 6, 9.6, 11)
	var kit := _room("kitchen", 5.2, 0, 11.4, 6)
	var bed := _room("bedroom", 11.4, 0, 17.4, 6)
	var bath := _room("bath", 17.4, 0, 22.4, 6)
	var liv := _room("living", 9.6, 6, 22.4, 11)
	_link(st, hall)
	_link(hall, kit)
	_link(hall, liv)
	_link(liv, bed)
	_link(liv, bath)
	_enter_at(st, 2.6)
	title = "Tenement" if old else "Apartment Block"


func _house_upper() -> void:
	var land := _room("hall", 0, 0, 7.0, 9.6)
	var a := _room("bedroom", 7.0, 0, 14.0, 4.8)
	var b := _room("bedroom", 7.0, 4.8, 14.0, 9.6)
	var bath := _room("bath", 14.0, 0, 19.0, 4.8)
	var c := _room("bedroom", 14.0, 4.8, 20.0, 9.6)
	_link(land, a)
	_link(land, b)
	_link(a, bath)
	_link(b, c)
	title = "House"


func _tower(old: bool) -> void:
	var nflat := 1 + (_rng.randi() % 2)
	var depth := 11.0 * float(nflat)
	var st := _room("stair", 0, 0, 5.2, depth + 5.4)
	for k in nflat:
		var dz := 11.0 * float(k)
		var kit := _room("kitchen", 5.2, dz, 11.4, dz + 6)
		var hall := _room("hall", 5.2, dz + 6, 9.6, dz + 11)
		var bed := _room("bedroom", 11.4, dz, 17.4, dz + 6)
		var bath := _room("bath", 17.4, dz, 22.4, dz + 6)
		var liv := _room("living", 9.6, dz + 6, 22.4, dz + 11)
		_link(st, hall)
		_link(hall, kit)
		_link(hall, liv)
		_link(liv, bed)
		_link(liv, bath)
	if floor_i == 0:
		_enter_at(st, 2.6)
	var extra := _rng.randi_range(1 if nflat == 1 else 0, 4 - nflat)
	var z := 7.5
	for k in extra:
		if z > depth + 0.2:
			break
		locked.append({"room": st, "pos": Vector2(0.0, z)})
		z += 4.8
	title = "Tenement" if old else "Apartment Block"


func _shop(fp: Vector2) -> void:
	var area := fp.x * fp.y
	var sub := hs % 7
	var w := _jit(14.0, 18.0)
	if area < 130.0 or sub == 1:
		var k := _room("sales", 0, 0, _jit(9.0, 11.0), _jit(8.0, 9.0))
		_enter_at(k, (rooms[k]["rect"] as Rect2).size.x * 0.5)
		title = "Kiosk"
		return
	var back := _room("storage", 0, 0, 7.4, 5.4)
	var sales := _room("sales", 0, 5.4, w, 13.2)
	_link(back, sales)
	_enter_at(sales, w * 0.5)
	title = "Pharmacy" if sub == 0 else "Grocery"


func _warehouse(factory: bool) -> void:
	var w := _jit(18.0, 22.0)
	var office := _room("office", 0, 0, 6.8, 5.6)
	var open := _room("open", 0, 5.6, w, 17.0)
	_link(office, open)
	_enter_at(open, w * 0.5)
	title = "Factory" if factory else "Warehouse"


func _barn() -> void:
	var w := _jit(14.0, 17.0)
	var b := _room("open", 0, 0, w, _jit(11.0, 13.0))
	_enter_at(b, w * 0.5)
	title = "Barn"


func _civic() -> void:
	var w := _jit(16.0, 19.0)
	var nave := _room("civic", 0, 4.6, w, 17.0)
	var vestry := _room("office", 0, 0, 7.0, 4.6)
	_link(vestry, nave)
	_enter_at(nave, w * 0.5)
	title = "Historic Building"


func _generic() -> void:
	var n := 1 + hs % 3
	var w := _jit(12.0, 15.0)
	var main_d := _jit(8.0, 9.4)
	var main_room := _room("living" if hs % 2 == 0 else "open", 0, 0 if n == 1 else 5.6, w, main_d + (0.0 if n == 1 else 5.6))
	if n >= 2:
		var side := _room("office", 0, 0, 6.2, 5.6)
		_link(side, main_room)
	if n >= 3:
		var other := _room("storage", 6.2, 0, w, 5.6)
		_link(other, main_room)
	_enter_at(main_room, w * 0.5)
	title = "Building"


func _finish() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for r in rooms:
		var rc: Rect2 = r["rect"]
		lo = Vector2(minf(lo.x, rc.position.x), minf(lo.y, rc.position.y))
		hi = Vector2(maxf(hi.x, rc.end.x), maxf(hi.y, rc.end.y))
	bounds = Rect2(lo, hi - lo)
	_place_stairs()
	for i in rooms.size():
		_furnish(i)


func _place_stairs() -> void:
	var all_walls := [SIDE_N, SIDE_E, SIDE_W, SIDE_S]
	match kind:
		"house":
			if floors < 2:
				return
			if floor_i == 0:
				var ok := false
				for i in rooms.size():
					if not ok and rooms[i]["type"] == "living":
						ok = _stairs_put(i, all_walls, [0.0, 1.0, 0.5], "up")
				if not ok:
					floors = 1
			else:
				_stairs_put(0, [SIDE_N], [0.0], "down")
		"apartment":
			if floors < 2:
				return
			if floor_i < floors - 1:
				_stairs_put(0, [SIDE_N], [0.5], "up")
			if floor_i > 0:
				_stairs_put(0, [SIDE_S], [0.5], "down")


func _stairs_put(room: int, walls: Array, ts: Array, dir: String) -> bool:
	if not _along(room, "stairs", walls, ts):
		return false
	var f := furniture[-1]
	var s: Vector3 = f["size"]
	var c := to_world(f, Vector2(0, s.z * 0.5 + 0.45))
	var turned := absf(sin(f["yaw"])) > 0.5
	var zs := Vector2(0.9, s.x - 0.4) if turned else Vector2(s.x - 0.4, 0.9)
	var info := {"zone": Rect2(c - zs * 0.5, zs), "arrive": to_world(f, Vector2(0, s.z * 0.5 + 1.7)), "room": room, "dir": dir}
	if dir == "up":
		stairs_up = info
	else:
		stairs_down = info
	return true


func inner_rect(room: int) -> Rect2:
	return (rooms[room]["rect"] as Rect2).grow(-(WALL_T + 0.05))


func door_zones(room: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var r: Rect2 = rooms[room]["rect"]
	for d in doors:
		if d["a"] != room and d["b"] != room:
			continue
		out.append(_zone(d["pos"], d["axis"], r))
	if not entrance.is_empty() and entrance["room"] == room:
		out.append(_zone(entrance["pos"], 1, r))
	for lk in locked:
		if lk["room"] == room:
			out.append(_zone(lk["pos"], 0, r))
	return out


func _zone(p: Vector2, axis: int, r: Rect2) -> Rect2:
	var half := DOOR_W * 0.5 + 0.5
	var depth := CLEAR + WALL_T
	var c := r.get_center()
	if axis == 0:
		var dir := 1.0 if c.x > p.x else -1.0
		var x0 := p.x if dir > 0.0 else p.x - depth
		return Rect2(x0, p.y - half, depth, half * 2.0)
	var dirz := 1.0 if c.y > p.y else -1.0
	var z0 := p.y if dirz > 0.0 else p.y - depth
	return Rect2(p.x - half, z0, half * 2.0, depth)


func footprint_of(type: String, yaw: float, pos: Vector2) -> Rect2:
	var s: Vector3 = SIZES[type]
	var turned := absf(sin(yaw)) > 0.5
	var sz := Vector2(s.z, s.x) if turned else Vector2(s.x, s.z)
	return Rect2(pos - sz * 0.5, sz)


func _fits(room: int, type: String, yaw: float, pos: Vector2) -> bool:
	var fp := footprint_of(type, yaw, pos)
	var inner := inner_rect(room)
	if not inner.grow(0.002).encloses(fp):
		return false
	for z in door_zones(room):
		if z.intersects(fp):
			return false
	if FLAT.has(type):
		return true
	for rz in _reserved:
		if rz.intersects(fp):
			return false
	for f in furniture:
		if f["room"] != room or FLAT.has(f["type"]):
			continue
		if footprint_of(f["type"], f["yaw"], f["pos"]).grow(0.15).intersects(fp):
			return false
	return true


func _put(room: int, type: String, yaw: float, pos: Vector2, col := Color(-1, 0, 0)) -> bool:
	if not _fits(room, type, yaw, pos):
		return false
	var c := col
	if c.r < 0.0:
		c = WOOD_COLORS[_rng.randi() % WOOD_COLORS.size()]
	var c2 := FABRIC[_rng.randi() % FABRIC.size()]
	furniture.append({"type": type, "room": room, "pos": pos, "yaw": yaw, "size": SIZES[type], "col": c, "col2": c2})
	return true


func _along(room: int, type: String, walls: Array, ts: Array, col := Color(-1, 0, 0), gap := 0.0) -> bool:
	var inner := inner_rect(room)
	var s: Vector3 = SIZES[type]
	for wall: int in walls:
		for t: float in ts:
			var pos := Vector2.ZERO
			var yaw := 0.0
			match wall:
				SIDE_N:
					pos = Vector2(lerpf(inner.position.x + s.x * 0.5, inner.end.x - s.x * 0.5, t), inner.position.y + s.z * 0.5)
				SIDE_S:
					pos = Vector2(lerpf(inner.position.x + s.x * 0.5, inner.end.x - s.x * 0.5, t), inner.end.y - s.z * 0.5)
					yaw = PI
				SIDE_W:
					pos = Vector2(inner.position.x + s.z * 0.5, lerpf(inner.position.y + s.x * 0.5, inner.end.y - s.x * 0.5, t))
					yaw = PI * 0.5
				_:
					pos = Vector2(inner.end.x - s.z * 0.5, lerpf(inner.position.y + s.x * 0.5, inner.end.y - s.x * 0.5, t))
					yaw = -PI * 0.5
			pos += Vector2(sin(yaw), cos(yaw)) * gap
			if _put(room, type, yaw, pos, col):
				return true
	return false


func _center(room: int, type: String, yaw := 0.0, off := Vector2.ZERO, col := Color(-1, 0, 0)) -> bool:
	var base: Vector2 = (rooms[room]["rect"] as Rect2).get_center()
	for o: Vector2 in [off, Vector2.ZERO, Vector2(0.9, 0), Vector2(-0.9, 0), Vector2(0, 0.9), Vector2(0, -0.9)]:
		if _put(room, type, yaw, base + o, col):
			return true
	return false


func _walls_shuffled() -> Array:
	var w := [0, 1, 2, 3]
	for i in 3:
		var j := i + _rng.randi() % (4 - i)
		var tmp: int = w[i]
		w[i] = w[j]
		w[j] = tmp
	return w


func _corners(room: int, type: String) -> bool:
	return _along(room, type, _walls_shuffled(), [0.0, 1.0, 0.5])


func _furnish(room: int) -> void:
	var rtype: String = rooms[room]["type"]
	var all_t := [0.5, 0.15, 0.85, 0.0, 1.0, 0.3, 0.7]
	match rtype:
		"living":
			var wall := _rng.randi() % 4
			var opp := (wall + 2) % 4
			_center(room, "rug", 0.0, Vector2.ZERO, FABRIC[_rng.randi() % FABRIC.size()])
			_along(room, "sofa", [wall, opp, (wall + 1) % 4, (wall + 3) % 4], all_t, FABRIC[_rng.randi() % FABRIC.size()])
			_along(room, "tv", [opp, wall, (wall + 1) % 4], all_t)
			_center(room, "coffee", 0.0, Vector2(0, 0.3))
			_along(room, "bookshelf", _walls_shuffled(), all_t)
			_corners(room, "lamp")
			_corners(room, "plant")
		"kitchen":
			var wall := _rng.randi() % 4
			_along(room, "fridge", [wall, (wall + 1) % 4, (wall + 3) % 4], [0.0, 1.0], Color(0.88, 0.9, 0.92))
			_along(room, "counter", [wall, (wall + 2) % 4], [0.2, 0.0, 0.5, 0.8, 1.0], Color(0.8, 0.78, 0.7))
			_along(room, "stove", [wall, (wall + 2) % 4, (wall + 1) % 4], all_t, Color(0.85, 0.85, 0.86))
			_along(room, "sink", [wall, (wall + 2) % 4, (wall + 1) % 4], all_t, Color(0.8, 0.78, 0.7))
			if _center(room, "table", 0.0, Vector2(0, 0.4)):
				var tc: Vector2 = furniture[-1]["pos"]
				_put(room, "chair", 0.0, tc + Vector2(-0.8, -1.3))
				_put(room, "chair", 0.0, tc + Vector2(0.8, -1.3))
				_put(room, "chair", PI, tc + Vector2(-0.8, 1.3))
				_put(room, "chair", PI, tc + Vector2(0.8, 1.3))
		"bedroom":
			var wall := _rng.randi() % 4
			_center(room, "rug", 0.0, Vector2.ZERO, FABRIC[_rng.randi() % FABRIC.size()])
			var placed := _along(room, "bed", [wall, (wall + 1) % 4, (wall + 2) % 4, (wall + 3) % 4], [0.5, 0.1, 0.9, 0.0, 1.0], FABRIC[_rng.randi() % FABRIC.size()])
			if placed:
				var bf: Dictionary = furniture[-1]
				var b := footprint_of("bed", bf["yaw"], bf["pos"])
				for off in [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(0.0, 1.0)]:
					var p: Vector2 = b.get_center() + off * (b.size * 0.5 + Vector2(0.8, 0.8))
					if _put(room, "nightstand", 0.0, p):
						break
			_along(room, "wardrobe", _walls_shuffled(), all_t)
			_corners(room, "lamp")
			_corners(room, "plant")
		"bath":
			var wall := _rng.randi() % 4
			_along(room, "tub", [wall, (wall + 2) % 4, (wall + 1) % 4, (wall + 3) % 4], [0.0, 1.0, 0.5], Color(0.92, 0.94, 0.95))
			_along(room, "toilet", _walls_shuffled(), all_t, Color(0.92, 0.94, 0.95))
			_along(room, "basin", _walls_shuffled(), all_t, Color(0.92, 0.94, 0.95))
			_center(room, "mat", 0.0, Vector2.ZERO, FABRIC[_rng.randi() % FABRIC.size()])
		"hall":
			_along(room, "coat_rack", _walls_shuffled(), all_t)
			_along(room, "cabinet", _walls_shuffled(), all_t)
			_corners(room, "plant")
			_center(room, "mat", 0.0, Vector2(0, 1.4), FABRIC[_rng.randi() % FABRIC.size()])
		"stair":
			_along(room, "stairs", [SIDE_N], [0.5])
			_along(room, "mailboxes", [SIDE_W, SIDE_E], [0.5, 0.2, 0.8])
			_corners(room, "plant")
			_center(room, "mat", 0.0, Vector2(0, 3.3), Color(0.35, 0.3, 0.25))
		"sales":
			_sales(room)
		"storage":
			_along(room, "rack", _walls_shuffled(), [0.2, 0.8, 0.5, 0.0, 1.0])
			_along(room, "rack", _walls_shuffled(), [0.2, 0.8, 0.5, 0.0, 1.0])
			for i in 3:
				_along(room, "crate", _walls_shuffled(), all_t, Color(0.6, 0.46, 0.28))
		"office":
			_along(room, "desk", _walls_shuffled(), [0.5, 0.2, 0.8])
			if not furniture.is_empty() and furniture[-1]["room"] == room and furniture[-1]["type"] == "desk":
				var d: Dictionary = furniture[-1]
				var out := Vector2(sin(d["yaw"]), cos(d["yaw"]))
				_put(room, "chair", d["yaw"] + PI, d["pos"] + out * 1.4)
			_along(room, "cabinet", _walls_shuffled(), all_t)
			_corners(room, "plant")
		"open":
			for i in 3:
				_along(room, "rack", _walls_shuffled(), all_t)
			for i in 6:
				_along(room, "crate", _walls_shuffled(), all_t, Color(0.6, 0.46, 0.28))
			if kind == "barn":
				for i in 5:
					_along(room, "hay", _walls_shuffled(), all_t, Color(0.78, 0.66, 0.3))
			_center(room, "crate", 0.0, Vector2(2.5, -1.0), Color(0.6, 0.46, 0.28))
		"civic":
			var rc: Rect2 = rooms[room]["rect"]
			_center(room, "rug", 0.0, Vector2(0, -1.0), Color(0.5, 0.2, 0.2))
			var z := rc.position.y + 3.0
			while z < rc.end.y - 5.0:
				_put(room, "bench", 0.0, Vector2(rc.get_center().x - 3.4, z))
				_put(room, "bench", 0.0, Vector2(rc.get_center().x + 3.4, z))
				z += 2.6
			_along(room, "bookshelf", [SIDE_W, SIDE_E], [0.3, 0.7])
			_corners(room, "plant")
			_corners(room, "lamp")


func _sales(room: int) -> void:
	var pharmacy := title == "Pharmacy"
	var kiosk := title == "Kiosk"
	var shelf_col := Color(0.86, 0.88, 0.9) if pharmacy else WOOD_COLORS[_rng.randi() % WOOD_COLORS.size()]
	var counter_col := Color(0.55, 0.42, 0.3)
	if not _along(room, "shop_counter", [SIDE_E, SIDE_W, SIDE_N], [0.5, 0.2, 0.8], counter_col, KEEPER_GAP):
		_along(room, "shop_counter", [SIDE_E, SIDE_W, SIDE_N], [0.5, 0.2, 0.8], counter_col)
	var ks := keeper_spot()
	if not ks.is_empty():
		_reserved.append(Rect2((ks["pos"] as Vector2) - Vector2(1.1, 1.1), Vector2(2.2, 2.2)))
	_along(room, "shelf", [SIDE_N], [0.0, 1.0, 0.5, 0.25, 0.75], shelf_col)
	_along(room, "shelf", [SIDE_N], [1.0, 0.0, 0.5, 0.25, 0.75], shelf_col)
	_along(room, "shelf", [SIDE_W, SIDE_E], [0.2, 0.8, 0.5], shelf_col)
	_along(room, "shelf", [SIDE_W, SIDE_E], [0.8, 0.2, 0.5], shelf_col)
	if not kiosk:
		_along(room, "fridge_case", [SIDE_S, SIDE_E, SIDE_W], [0.0, 1.0, 0.5], Color(0.85, 0.9, 0.92))
		var rc: Rect2 = rooms[room]["rect"]
		var c := rc.get_center()
		_put(room, "gondola", 0.0, c + Vector2(-3.4, 0.2), shelf_col)
		_put(room, "gondola", 0.0, c + Vector2(3.4, 0.2), shelf_col)
	_corners(room, "plant")


func to_world(f: Dictionary, v: Vector2) -> Vector2:
	var y: float = f["yaw"]
	return (f["pos"] as Vector2) + Vector2(cos(y) * v.x + sin(y) * v.y, -sin(y) * v.x + cos(y) * v.y)


func front_of(f: Dictionary) -> Vector2:
	var y: float = f["yaw"]
	return Vector2(sin(y), cos(y))


func seats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in furniture.size():
		var f := furniture[i]
		var s: Vector3 = f["size"]
		var yaw: float = f["yaw"] + PI
		match f["type"]:
			"chair":
				out.append({"room": f["room"], "pos": to_world(f, Vector2(0, 0.05)), "yaw": yaw, "type": "chair", "furn": i, "lift": SEAT_LIFT["chair"]})
			"sofa":
				for sx in [-0.28, 0.28]:
					out.append({"room": f["room"], "pos": to_world(f, Vector2(s.x * sx, 0.1)), "yaw": yaw, "type": "sofa", "furn": i, "lift": SEAT_LIFT["sofa"]})
			"bench":
				for sx in [-0.25, 0.25]:
					out.append({"room": f["room"], "pos": to_world(f, Vector2(s.x * sx, 0.05)), "yaw": yaw, "type": "bench", "furn": i, "lift": SEAT_LIFT["bench"]})
			"bed":
				out.append({"room": f["room"], "pos": to_world(f, Vector2(0, s.z * 0.5 - 0.7)), "yaw": yaw, "type": "bed", "furn": i, "lift": SEAT_LIFT["bed"], "lie": to_world(f, Vector2(0, s.z * 0.5 - 0.5))})
	return out


func keeper_spot() -> Dictionary:
	for f in furniture:
		if f["type"] != "shop_counter":
			continue
		var s: Vector3 = f["size"]
		var p := to_world(f, Vector2(0, -(s.z * 0.5 + KEEPER_GAP * 0.5)))
		if inner_rect(f["room"]).grow(0.01).has_point(p):
			var fr := front_of(f)
			return {"room": f["room"], "pos": p, "yaw": atan2(-fr.x, -fr.y) + PI}
	return {}


func point_free(room: int, p: Vector2, margin := 0.5) -> bool:
	if not inner_rect(room).grow(-0.25).has_point(p):
		return false
	for f in furniture:
		if f["room"] != room or FLAT.has(f["type"]):
			continue
		if footprint_of(f["type"], f["yaw"], f["pos"]).grow(margin).has_point(p):
			return false
	return true


func walkable(p: Vector2, margin := 0.3) -> bool:
	for d in doors:
		if (d["pos"] as Vector2).distance_to(p) < 1.5:
			return true
	if not entrance.is_empty() and (entrance["pos"] as Vector2).distance_to(p) < 1.2:
		return true
	var r := room_of(p)
	return r >= 0 and point_free(r, p, margin)


func segment_free(room: int, a: Vector2, b: Vector2, margin := 0.45) -> bool:
	var n := maxi(int(a.distance_to(b) / 0.5), 1)
	for i in n + 1:
		if not point_free(room, a.lerp(b, float(i) / float(n)), margin):
			return false
	return true


func free_point(room: int, rng: RandomNumberGenerator, keep_from := Vector2.INF, keep_dist := 0.0) -> Vector2:
	var r := inner_rect(room)
	for i in 30:
		var p := Vector2(rng.randf_range(r.position.x + 0.6, r.end.x - 0.6), rng.randf_range(r.position.y + 0.6, r.end.y - 0.6))
		if not point_free(room, p, 0.7):
			continue
		if keep_from != Vector2.INF and p.distance_to(keep_from) < keep_dist:
			continue
		var blocked := false
		for z in door_zones(room):
			if z.grow(0.2).has_point(p):
				blocked = true
		if not blocked:
			return p
	return Vector2.INF


func room_of(p: Vector2) -> int:
	for i in rooms.size():
		if (rooms[i]["rect"] as Rect2).has_point(p):
			return i
	return -1


func door_between(a: int, b: int) -> Dictionary:
	for d in doors:
		if (d["a"] == a and d["b"] == b) or (d["a"] == b and d["b"] == a):
			return d
	return {}


func room_path(from: int, to: int) -> Array[int]:
	var prev := {from: -1}
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var r: int = queue.pop_front()
		if r == to:
			break
		for d in doors:
			var o := -1
			if d["a"] == r:
				o = d["b"]
			elif d["b"] == r:
				o = d["a"]
			if o >= 0 and not prev.has(o):
				prev[o] = r
				queue.append(o)
	var out: Array[int] = []
	if not prev.has(to):
		return out
	var c := to
	while c != -1:
		out.push_front(c)
		c = prev[c]
	return out


func debug() -> Dictionary:
	return {"kind": kind, "title": title, "rooms": rooms.size(), "furniture": furniture.size(), "size": [snappedf(bounds.size.x, 0.1), snappedf(bounds.size.y, 0.1)]}
