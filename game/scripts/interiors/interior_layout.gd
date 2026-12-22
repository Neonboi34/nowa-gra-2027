class_name InteriorLayout
extends RefCounted

const F := CharLook.VIS
const DOOR_W := F * 1.52
const DOOR_H := F * 2.07
const WALL_H := F * 2.6
const WALL_T := 0.3
const CLEAR := 1.7
const LANE := 1.2
const CELL := 0.3
const SILL_H := F * 0.9
const WIN_W := F * 1.3
const WIN_H := F * 1.05
const WIN_DEPTH := 0.9
const USE_TYPES: Array[String] = ["fridge", "wardrobe", "cabinet", "dresser", "wallunit", "counter", "sink", "stove", "basin", "toilet", "washer"]
const SIDE_N := 0
const SIDE_E := 1
const SIDE_S := 2
const SIDE_W := 3

const SIZES := {
	"table": Vector3(1.4, 0.75, 0.9) * F, "chair": Vector3(0.5, 0.95, 0.5) * F, "bed": Vector3(1.6, 0.6, 2.1) * F,
	"wardrobe": Vector3(1.7, 2.1, 0.6) * F, "nightstand": Vector3(0.5, 0.55, 0.45) * F, "sofa": Vector3(2.2, 0.9, 0.95) * F,
	"armchair": Vector3(0.95, 0.9, 0.9) * F, "coffee": Vector3(1.1, 0.45, 0.65) * F, "tv": Vector3(1.6, 1.3, 0.5) * F,
	"bookshelf": Vector3(1.3, 2.1, 0.4) * F, "wallunit": Vector3(2.6, 2.1, 0.55) * F, "dresser": Vector3(1.2, 0.9, 0.5) * F,
	"lamp": Vector3(0.45, 1.75, 0.45) * F, "plant": Vector3(0.5, 1.2, 0.5) * F, "rug": Vector3(2.6, 0.028, 1.9) * F,
	"counter": Vector3(1.2, 0.9, 0.62) * F, "stove": Vector3(0.65, 0.9, 0.62) * F, "fridge": Vector3(0.68, 1.85, 0.65) * F,
	"sink": Vector3(1.0, 0.9, 0.62) * F, "tub": Vector3(1.8, 0.6, 0.8) * F, "toilet": Vector3(0.5, 0.95, 0.72) * F,
	"basin": Vector3(0.65, 0.9, 0.5) * F, "washer": Vector3(0.62, 0.85, 0.6) * F,
	"shelf": Vector3(1.8, 2.1, 0.5) * F, "gondola": Vector3(2.6, 1.5, 0.8) * F,
	"shop_counter": Vector3(2.4, 1.0, 0.8) * F, "crate": Vector3(0.8, 0.75, 0.8) * F, "rack": Vector3(2.2, 2.3, 0.75) * F,
	"desk": Vector3(1.5, 0.75, 0.75) * F, "cabinet": Vector3(0.9, 1.4, 0.45) * F, "stairs": Vector3(2.9, 2.35, 2.2) * F,
	"mailboxes": Vector3(1.6, 1.5, 0.22) * F, "bench": Vector3(2.0, 0.95, 0.6) * F, "hay": Vector3(1.2, 0.9, 0.9) * F,
	"mat": Vector3(1.3, 0.03, 0.8) * F, "coat_rack": Vector3(1.2, 1.9, 0.45) * F, "fridge_case": Vector3(1.8, 2.0, 0.75) * F,
}
const FLAT := ["rug", "mat"]
const KEEPER_GAP := 1.5
const STOREY := 5.0
const SEAT_LIFT := {"chair": 0.0, "sofa": 0.06, "armchair": 0.06, "bench": 0.0, "bed": 0.12}
const LIE_LIFT := 1.1

const FLOOR_CONC: Array[Color] = [Color(0.5, 0.49, 0.47), Color(0.56, 0.52, 0.46), Color(0.42, 0.43, 0.45)]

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
var windows: Array[Dictionary] = []
var bkind := "house"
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
	l.bkind = building_kind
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


func _room(rtype: String, x0: float, z0: float, x1: float, z1: float, salt := 0) -> int:
	var id := InteriorStyle.pick(hs, bkind, floor_i * 7 + salt)
	var st := InteriorStyle.get_style(id)
	var walls: Array = st["wall"]
	var wall: Color = walls[_rng.randi() % walls.size()]
	var floor_col: Color = st["floor"]
	var wall_pat: int = st["wall_pat"]
	var floor_pat: int = st["floor_pat"]
	var wall_par: float = 0.0
	if st["panel"] > 0.0 and rtype in ["living", "hall"]:
		wall_pat = InteriorMesh.Pat.BOARDS
		wall_par = F
	match rtype:
		"kitchen":
			floor_col = st["kit_floor"]
			floor_pat = st["kit_pat"]
			wall_pat = InteriorMesh.Pat.BATHTILE
			wall_par = F * 1.45
		"bath":
			var baths: Array[Color] = [Color(0.34, 0.6, 0.66), Color(0.8, 0.6, 0.56), Color(0.44, 0.58, 0.4), Color(0.72, 0.74, 0.74)]
			floor_col = baths[_rng.randi() % baths.size()]
			wall = floor_col.lerp(Color(0.9, 0.9, 0.84), 0.35)
			floor_col = floor_col.lerp(Color(0.84, 0.82, 0.76), 0.4)
			floor_pat = InteriorMesh.Pat.TILE
			wall_pat = InteriorMesh.Pat.BATHTILE
			wall_par = F * 1.8
		"stair":
			var paints: Array[Color] = [Color(0.36, 0.55, 0.42), Color(0.42, 0.52, 0.62), Color(0.72, 0.54, 0.28), Color(0.6, 0.36, 0.28)]
			wall = paints[_rng.randi() % paints.size()]
			wall_pat = InteriorMesh.Pat.LAMPERIA
			wall_par = F * 1.2
			floor_col = Color(0.66, 0.62, 0.55)
			floor_pat = InteriorMesh.Pat.TERRAZZO
		"sales":
			var shops: Array[Color] = [Color(0.82, 0.76, 0.6), Color(0.66, 0.74, 0.68), Color(0.78, 0.66, 0.54)]
			wall = shops[_rng.randi() % shops.size()]
			wall_pat = InteriorMesh.Pat.PLAIN
			floor_col = Color(0.72, 0.66, 0.56) if hs % 2 == 0 else Color(0.64, 0.64, 0.62)
			floor_pat = InteriorMesh.Pat.TILE if hs % 2 == 0 else InteriorMesh.Pat.TERRAZZO
			wall_par = 0.0
		"office", "civic":
			var offices: Array[Color] = [Color(0.34, 0.5, 0.4), Color(0.56, 0.44, 0.3), Color(0.4, 0.48, 0.58)]
			wall = offices[_rng.randi() % offices.size()]
			wall_pat = InteriorMesh.Pat.LAMPERIA
			wall_par = F * 1.15
			floor_col = Color(0.5, 0.34, 0.2)
			floor_pat = InteriorMesh.Pat.HERRING
		"storage", "open":
			floor_col = FLOOR_CONC[_rng.randi() % FLOOR_CONC.size()]
			floor_pat = InteriorMesh.Pat.CONCRETE
			wall_pat = InteriorMesh.Pat.BRICK if (hs + rooms.size()) % 2 == 0 else InteriorMesh.Pat.CONCRETE
			wall = Color(0.64, 0.3, 0.2) if wall_pat == InteriorMesh.Pat.BRICK else Color(0.6, 0.58, 0.54)
			wall_par = 0.0
			if kind == "barn":
				wall_pat = InteriorMesh.Pat.PLANK
				wall = Color(0.5, 0.34, 0.2)
				floor_col = Color(0.5, 0.4, 0.28)
	rooms.append({"type": rtype, "rect": Rect2(x0, z0, x1 - x0, z1 - z0), "wall": wall, "floor": floor_col,
		"wall_pat": wall_pat, "wall_par": wall_par, "floor_pat": floor_pat, "style": id})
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
	var w := _jit(15.4, 17.0) + (1.0 if fp.x * fp.y > 250.0 else 0.0)
	var db := _jit(6.6, 7.2)
	var df := _jit(6.2, 6.8)
	var hall_w := 4.4
	var bw := _jit(6.0, 6.4)
	var kw := _jit(6.2, 6.8)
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
		var kit := _room("kitchen", 5.2, dz, 11.4, dz + 6, k + 1)
		var hall := _room("hall", 5.2, dz + 6, 9.6, dz + 11, k + 1)
		var bed := _room("bedroom", 11.4, dz, 17.4, dz + 6, k + 1)
		var bath := _room("bath", 17.4, dz, 22.4, dz + 6, k + 1)
		var liv := _room("living", 9.6, dz + 6, 22.4, dz + 11, k + 1)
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
	_place_windows()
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
	var stair_rect := footprint_of("stairs", f["yaw"], f["pos"]).grow(0.1)
	windows = windows.filter(func(w: Dictionary) -> bool: return w["room"] != room or not window_rect(w).intersects(stair_rect))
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


func style_of(room: int) -> Dictionary:
	return InteriorStyle.get_style(rooms[room]["style"])


func side_gaps(room: int, side: int) -> Array[float]:
	var r: Rect2 = rooms[room]["rect"]
	var out: Array[float] = []
	var eps := 0.01
	for d in doors:
		if d["a"] != room and d["b"] != room:
			continue
		var p: Vector2 = d["pos"]
		if d["axis"] == 0:
			if (side == SIDE_W and absf(p.x - r.position.x) < eps) or (side == SIDE_E and absf(p.x - r.end.x) < eps):
				out.append(p.y)
		else:
			if (side == SIDE_N and absf(p.y - r.position.y) < eps) or (side == SIDE_S and absf(p.y - r.end.y) < eps):
				out.append(p.x)
	if not entrance.is_empty() and entrance["room"] == room and side == SIDE_S:
		out.append((entrance["pos"] as Vector2).x)
	out.sort()
	return out


func exterior(room: int, side: int) -> bool:
	var r: Rect2 = rooms[room]["rect"]
	match side:
		SIDE_N:
			return absf(r.position.y - bounds.position.y) < 0.01
		SIDE_S:
			return absf(r.end.y - bounds.end.y) < 0.01
		SIDE_W:
			return absf(r.position.x - bounds.position.x) < 0.01
	return absf(r.end.x - bounds.end.x) < 0.01


func _place_windows() -> void:
	for i in rooms.size():
		var r: Rect2 = rooms[i]["rect"]
		var rtype: String = rooms[i]["type"]
		var limit := 1 if rtype in ["bath", "storage", "hall", "stair"] else (3 if rtype in ["sales", "civic", "open"] else 2)
		var count := 0
		for side: int in [SIDE_N, SIDE_W, SIDE_E, SIDE_S]:
			if not exterior(i, side):
				continue
			var horizontal := side == SIDE_N or side == SIDE_S
			var lo := (r.position.x if horizontal else r.position.y) + 0.7 + WIN_W * 0.5
			var hi := (r.end.x if horizontal else r.end.y) - 0.7 - WIN_W * 0.5
			if hi < lo:
				continue
			var n := 1 if hi - lo < WIN_W + 1.6 else 2
			var here := 0
			for k in n:
				var at := lerpf(lo, hi, 0.5 if n == 1 else 0.12 + 0.76 * float(k))
				var clash := false
				for g in side_gaps(i, side):
					if absf(g - at) < (DOOR_W + WIN_W) * 0.5 + 0.35:
						clash = true
				for lk in locked:
					if lk["room"] == i and side == SIDE_W and absf((lk["pos"] as Vector2).y - at) < (DOOR_W + WIN_W) * 0.5 + 0.35:
						clash = true
				if clash or here >= limit:
					continue
				windows.append({"room": i, "side": side, "at": at})
				here += 1
				count += 1
			if count >= limit * 2:
				break


func window_rect(w: Dictionary) -> Rect2:
	var inner := inner_rect(w["room"])
	var at: float = w["at"]
	var half := WIN_W * 0.5 + 0.1
	match int(w["side"]):
		SIDE_N:
			return Rect2(at - half, inner.position.y - 0.05, half * 2.0, WIN_DEPTH)
		SIDE_S:
			return Rect2(at - half, inner.end.y - WIN_DEPTH + 0.05, half * 2.0, WIN_DEPTH)
		SIDE_W:
			return Rect2(inner.position.x - 0.05, at - half, WIN_DEPTH, half * 2.0)
	return Rect2(inner.end.x - WIN_DEPTH + 0.05, at - half, WIN_DEPTH, half * 2.0)


func approach_points(room: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var centre := (rooms[room]["rect"] as Rect2).get_center()
	var ends: Array = []
	for d in doors:
		if d["a"] == room or d["b"] == room:
			ends.append([d["pos"], d["axis"]])
	if not entrance.is_empty() and entrance["room"] == room:
		ends.append([entrance["pos"], 1])
	for lk in locked:
		if lk["room"] == room:
			ends.append([lk["pos"], 0])
	for e: Array in ends:
		var p: Vector2 = e[0]
		if int(e[1]) == 0:
			p.x += 1.2 * signf(centre.x - p.x)
		else:
			p.y += 1.2 * signf(centre.y - p.y)
		out.append(p)
	return out


func use_point(f: Dictionary) -> Vector2:
	return (f["pos"] as Vector2) + front_of(f) * ((f["size"] as Vector3).z * 0.5 + LANE * 0.5 + 0.1)


func lanes_ok(room: int) -> bool:
	var area := inner_rect(room).grow(-LANE * 0.5)
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return true
	var nx := int(area.size.x / CELL) + 1
	var nz := int(area.size.y / CELL) + 1
	var grid := PackedByteArray()
	grid.resize(nx * nz)
	var needs: Array[Vector2] = []
	for f in furniture:
		if f["room"] != room or FLAT.has(f["type"]):
			continue
		var r := footprint_of(f["type"], f["yaw"], f["pos"]).grow(LANE * 0.5 - 0.02)
		var x0 := maxi(ceili((r.position.x - area.position.x) / CELL), 0)
		var x1 := mini(floori((r.end.x - area.position.x) / CELL), nx - 1)
		var z0 := maxi(ceili((r.position.y - area.position.y) / CELL), 0)
		var z1 := mini(floori((r.end.y - area.position.y) / CELL), nz - 1)
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				grid[z * nx + x] = 1
		if USE_TYPES.has(f["type"]):
			needs.append(use_point(f))
	var ends := approach_points(room)
	var start := -1
	var goals := ends.size()
	needs = ends + needs
	for p in needs:
		var cx := clampi(roundi((p.x - area.position.x) / CELL), 0, nx - 1)
		var cz := clampi(roundi((p.y - area.position.y) / CELL), 0, nz - 1)
		if grid[cz * nx + cx] != 1:
			start = cz * nx + cx
			break
		if goals > 0:
			return false
	if start < 0:
		return needs.is_empty()
	var stack := PackedInt32Array([start])
	grid[start] = 2
	while not stack.is_empty():
		var c := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		var x := c % nx
		if x > 0 and grid[c - 1] == 0:
			grid[c - 1] = 2
			stack.append(c - 1)
		if x < nx - 1 and grid[c + 1] == 0:
			grid[c + 1] = 2
			stack.append(c + 1)
		if c >= nx and grid[c - nx] == 0:
			grid[c - nx] = 2
			stack.append(c - nx)
		if c + nx < grid.size() and grid[c + nx] == 0:
			grid[c + nx] = 2
			stack.append(c + nx)
	for i in needs.size():
		var p := needs[i]
		var cx := clampi(roundi((p.x - area.position.x) / CELL), 0, nx - 1)
		var cz := clampi(roundi((p.y - area.position.y) / CELL), 0, nz - 1)
		var reach := 1 if i < goals else 3
		var found := false
		for z in range(maxi(cz - reach, 0), mini(cz + reach, nz - 1) + 1):
			for x in range(maxi(cx - reach, 0), mini(cx + reach, nx - 1) + 1):
				if grid[z * nx + x] == 2:
					found = true
		if not found:
			return false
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


func _fits(room: int, type: String, yaw: float, pos: Vector2, margin := 0.15) -> bool:
	var fp := footprint_of(type, yaw, pos)
	var inner := inner_rect(room)
	if not inner.grow(0.002).encloses(fp):
		return false
	for z in door_zones(room):
		if z.intersects(fp):
			return false
	if FLAT.has(type):
		return true
	if type != "stairs" and (SIZES[type] as Vector3).y > SILL_H + 0.15:
		for w in windows:
			if w["room"] == room and window_rect(w).intersects(fp):
				return false
	for rz in _reserved:
		if rz.intersects(fp):
			return false
	for f in furniture:
		if f["room"] != room or FLAT.has(f["type"]):
			continue
		if footprint_of(f["type"], f["yaw"], f["pos"]).grow(margin).intersects(fp):
			return false
	return true


func _put(room: int, type: String, yaw: float, pos: Vector2, col := Color(-1, 0, 0), margin := 0.15) -> bool:
	if not _fits(room, type, yaw, pos, margin):
		return false
	var st := style_of(room)
	var fabrics: Array = st["fabric"]
	var c := col
	if c.r < 0.0:
		c = st["wood"]
		if type in ["sofa", "armchair", "bed"]:
			c = st["wood"] if type == "bed" else fabrics[_rng.randi() % fabrics.size()]
	var c2: Color = fabrics[_rng.randi() % fabrics.size()]
	furniture.append({"type": type, "room": room, "pos": pos, "yaw": yaw, "size": SIZES[type], "col": c, "col2": c2})
	if not FLAT.has(type) and not lanes_ok(room):
		furniture.pop_back()
		return false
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


func _back_walls() -> Array:
	var far := [SIDE_N, SIDE_W]
	var near := [SIDE_E, SIDE_S]
	if _rng.randf() < 0.5:
		far.reverse()
	if _rng.randf() < 0.5:
		near.reverse()
	return far + near


func _corners(room: int, type: String) -> bool:
	return _along(room, type, _walls_shuffled(), [0.0, 1.0, 0.5])


func _wall_yaw(wall: int) -> float:
	return [0.0, -PI * 0.5, PI, PI * 0.5][wall]


func _kitchen_run(room: int, items: Array) -> bool:
	var inner := inner_rect(room)
	var total := 0.0
	for it: String in items:
		total += (SIZES[it] as Vector3).x + 0.02
	for wall: int in _back_walls():
		var horizontal := wall == SIDE_N or wall == SIDE_S
		var lo := inner.position.x if horizontal else inner.position.y
		var hi := inner.end.x if horizontal else inner.end.y
		if total > hi - lo:
			continue
		for start: float in [lo, hi - total, (lo + hi - total) * 0.5]:
			var mark := furniture.size()
			var x := start
			var ok := true
			for it: String in items:
				var s: Vector3 = SIZES[it]
				var along := x + s.x * 0.5
				var pos := Vector2.ZERO
				match wall:
					SIDE_N:
						pos = Vector2(along, inner.position.y + s.z * 0.5)
					SIDE_S:
						pos = Vector2(along, inner.end.y - s.z * 0.5)
					SIDE_W:
						pos = Vector2(inner.position.x + s.z * 0.5, along)
					_:
						pos = Vector2(inner.end.x - s.z * 0.5, along)
				if not _put(room, it, _wall_yaw(wall), pos, Color(0.86, 0.87, 0.86) if it == "fridge" else Color(-1, 0, 0), 0.0):
					ok = false
					break
				x += s.x + 0.02
			if ok:
				return true
			furniture.resize(mark)
	return false


func _dining(room: int, off: Vector2) -> void:
	if not _center(room, "table", 0.0, off):
		return
	var tc: Vector2 = furniture[-1]["pos"]
	var tz := (SIZES["table"] as Vector3).z * 0.5 + (SIZES["chair"] as Vector3).z * 0.5 + 0.03
	for off2: Vector2 in [Vector2(-0.5, -tz), Vector2(0.5, -tz), Vector2(-0.5, tz), Vector2(0.5, tz)]:
		_put(room, "chair", 0.0 if off2.y < 0.0 else PI, tc + off2, Color(-1, 0, 0), 0.0)


func _lounge(room: int) -> void:
	var all_t := [0.5, 0.3, 0.7, 0.15, 0.85, 0.0, 1.0]
	var st := style_of(room)
	var order := _walls_shuffled()
	var rect := inner_rect(room)
	if rect.size.x > rect.size.y + 1.0:
		order = [SIDE_N, SIDE_W, SIDE_E, SIDE_S] if _rng.randf() < 0.7 else [SIDE_W, SIDE_N, SIDE_E, SIDE_S]
	var sofa := {}
	var tv := {}
	for wall: int in order:
		var mark := furniture.size()
		if not _along(room, "tv", [wall], all_t):
			continue
		tv = furniture[-1]
		var fwd := front_of(tv)
		for dist: float in [4.0, 3.5, 4.5, 3.1, 5.2]:
			if _put(room, "sofa", float(tv["yaw"]) + PI, (tv["pos"] as Vector2) + fwd * dist, Color(-1, 0, 0), 0.0):
				sofa = furniture[-1]
				break
		if sofa.is_empty():
			furniture.resize(mark)
			tv = {}
			continue
		break
	if sofa.is_empty():
		_along(room, "sofa", order, all_t)
		_along(room, "tv", order, all_t)
		return
	var f2 := front_of(sofa)
	var side := Vector2(-f2.y, f2.x)
	var mid := ((sofa["pos"] as Vector2) + (tv["pos"] as Vector2)) * 0.5 + f2 * -0.1
	var turned := absf(sin(sofa["yaw"])) > 0.5
	var rug_yaw := PI * 0.5 if turned else 0.0
	if not _put(room, "rug", rug_yaw, mid):
		_center(room, "rug", rug_yaw)
	_put(room, "coffee", float(sofa["yaw"]), (sofa["pos"] as Vector2) + f2 * 1.75, Color(-1, 0, 0), 0.0)
	for sg: float in [1.0, -1.0]:
		if _put(room, "armchair", atan2(-side.x * sg, -side.y * sg), mid + side * sg * 2.75):
			break
	for sg: float in [-1.0, 1.0]:
		if _put(room, "lamp", 0.0, (sofa["pos"] as Vector2) + side * sg * 2.05):
			break
	if st["heat"] == "tiled_stove":
		_along(room, "stove", _walls_shuffled(), [0.0, 1.0, 0.5], Color(0.36, 0.55, 0.46))


func _furnish(room: int) -> void:
	var rtype: String = rooms[room]["type"]
	var all_t := [0.5, 0.15, 0.85, 0.0, 1.0, 0.3, 0.7]
	var st := style_of(room)
	match rtype:
		"living":
			_lounge(room)
			var storage: String = st["storage"]
			if not _along(room, storage, _back_walls(), all_t):
				_along(room, "bookshelf", _back_walls(), all_t)
			var has_lamp := false
			for f in furniture:
				has_lamp = has_lamp or (f["room"] == room and f["type"] == "lamp")
			if not has_lamp:
				_corners(room, "lamp")
			if (rooms[room]["rect"] as Rect2).size.x > 8.6:
				var r: Rect2 = rooms[room]["rect"]
				_dining(room, Vector2(r.size.x * 0.27 * (1.0 if _rng.randf() < 0.5 else -1.0), 0.0))
			_along(room, "dresser", _walls_shuffled(), all_t)
			_corners(room, "plant")
			_corners(room, "plant")
		"kitchen":
			var run := ["fridge", "counter", "sink", "stove"]
			if _rng.randf() < 0.5:
				run.reverse()
			if not _kitchen_run(room, run):
				for part: Array in [["fridge"], ["counter", "sink"], ["stove"]]:
					if not _kitchen_run(room, part):
						for one: String in part:
							_along(room, one, _walls_shuffled(), all_t)
			_dining(room, Vector2(0, 0.2))
			_along(room, "washer" if _rng.randf() < 0.5 else "dresser", _walls_shuffled(), all_t)
			_corners(room, "plant")
		"bedroom":
			var wall := _rng.randi() % 4
			var placed := _along(room, "bed", [wall, (wall + 1) % 4, (wall + 2) % 4, (wall + 3) % 4], [0.5, 0.2, 0.8, 0.0, 1.0])
			if placed:
				var bf: Dictionary = furniture[-1]
				var fwd := front_of(bf)
				var side := Vector2(cos(bf["yaw"]), -sin(bf["yaw"]))
				var head: Vector2 = (bf["pos"] as Vector2) - fwd * ((SIZES["bed"] as Vector3).z * 0.5 - (SIZES["nightstand"] as Vector3).z * 0.5)
				var reach := ((SIZES["bed"] as Vector3).x + (SIZES["nightstand"] as Vector3).x) * 0.5 + 0.06
				for sg: float in [1.0, -1.0]:
					if _put(room, "nightstand", bf["yaw"], head + side * sg * reach, Color(-1, 0, 0), 0.0):
						if _rng.randf() < 0.5:
							break
				_put(room, "rug", PI * 0.5 if absf(sin(bf["yaw"])) > 0.5 else 0.0, (bf["pos"] as Vector2) + fwd * 1.0)
			else:
				_center(room, "rug")
			_along(room, "wardrobe", _back_walls(), all_t)
			if rooms[room]["style"] == "student":
				_desk(room)
			else:
				_along(room, "dresser", _walls_shuffled(), all_t)
			_corners(room, "lamp")
			_corners(room, "plant")
		"bath":
			var wall := _rng.randi() % 4
			_along(room, "tub", [wall, (wall + 2) % 4, (wall + 1) % 4, (wall + 3) % 4], [0.0, 1.0, 0.5], Color(0.92, 0.94, 0.95))
			_along(room, "toilet", _walls_shuffled(), all_t, Color(0.92, 0.94, 0.95))
			_along(room, "basin", _walls_shuffled(), all_t, Color(0.92, 0.94, 0.95))
			_along(room, "washer", _walls_shuffled(), all_t)
			_center(room, "mat")
		"hall":
			_along(room, "coat_rack", _back_walls(), all_t)
			_along(room, "dresser", _walls_shuffled(), all_t)
			_along(room, "cabinet", _walls_shuffled(), all_t)
			_corners(room, "plant")
			_center(room, "rug", PI * 0.5)
		"stair":
			_along(room, "mailboxes", [SIDE_W, SIDE_E], [0.7, 0.5, 0.85])
			_corners(room, "plant")
			_center(room, "mat", 0.0, Vector2(0, 3.3))
		"sales":
			_sales(room)
		"storage":
			_along(room, "rack", _walls_shuffled(), [0.2, 0.8, 0.5, 0.0, 1.0])
			_along(room, "rack", _walls_shuffled(), [0.2, 0.8, 0.5, 0.0, 1.0])
			for i in 3:
				_along(room, "crate", _walls_shuffled(), all_t)
		"office":
			_desk(room)
			_along(room, "cabinet", _walls_shuffled(), all_t)
			_along(room, "bookshelf", _walls_shuffled(), all_t)
			_along(room, "cabinet", _walls_shuffled(), all_t)
			_corners(room, "plant")
		"open":
			for i in 3:
				_along(room, "rack", _walls_shuffled(), all_t)
			for i in 7:
				_along(room, "crate", _walls_shuffled(), all_t)
			if kind == "barn":
				for i in 6:
					_along(room, "hay", _walls_shuffled(), all_t, Color(0.78, 0.66, 0.3))
			_center(room, "crate", 0.0, Vector2(2.5, -1.0))
		"civic":
			var rc: Rect2 = rooms[room]["rect"]
			_put(room, "rug", PI * 0.5, rc.get_center() + Vector2(0, -1.0))
			var z := rc.position.y + 3.0
			while z < rc.end.y - 4.5:
				_put(room, "bench", 0.0, Vector2(rc.get_center().x - 3.4, z), Color(-1, 0, 0), 0.0)
				_put(room, "bench", 0.0, Vector2(rc.get_center().x + 3.4, z), Color(-1, 0, 0), 0.0)
				z += 2.4
			_along(room, "bookshelf", [SIDE_W, SIDE_E], [0.3, 0.7])
			_corners(room, "plant")
			_corners(room, "lamp")


func _desk(room: int) -> void:
	if _along(room, "desk", _walls_shuffled(), [0.5, 0.2, 0.8, 0.0, 1.0]):
		var d: Dictionary = furniture[-1]
		var gap := ((SIZES["desk"] as Vector3).z + (SIZES["chair"] as Vector3).z) * 0.5 + 0.03
		_put(room, "chair", float(d["yaw"]) + PI, (d["pos"] as Vector2) + front_of(d) * gap, Color(-1, 0, 0), 0.0)


func _sales(room: int) -> void:
	var pharmacy := title == "Pharmacy"
	var kiosk := title == "Kiosk"
	var shelf_col: Color = Color(0.86, 0.88, 0.9) if pharmacy else style_of(room)["wood"]
	var counter_col := Color(0.55, 0.36, 0.2)
	if not _along(room, "shop_counter", [SIDE_E, SIDE_W, SIDE_N], [0.5, 0.2, 0.8], counter_col, KEEPER_GAP):
		_along(room, "shop_counter", [SIDE_E, SIDE_W, SIDE_N], [0.5, 0.2, 0.8], counter_col)
	var ks := keeper_spot()
	if not ks.is_empty():
		_reserved.append(Rect2((ks["pos"] as Vector2) - Vector2(0.9, 0.9), Vector2(1.8, 1.8)))
	_along(room, "shelf", [SIDE_N], [0.0, 1.0, 0.5, 0.25, 0.75], shelf_col)
	_along(room, "shelf", [SIDE_N], [1.0, 0.0, 0.5, 0.25, 0.75], shelf_col)
	_along(room, "shelf", [SIDE_W, SIDE_E], [0.2, 0.8, 0.5, 0.0, 1.0], shelf_col)
	_along(room, "shelf", [SIDE_W, SIDE_E], [0.8, 0.2, 0.5, 0.0, 1.0], shelf_col)
	_along(room, "shelf", [SIDE_N, SIDE_W], [0.3, 0.7, 0.5], shelf_col)
	if not kiosk:
		_along(room, "fridge_case", [SIDE_S, SIDE_E, SIDE_W, SIDE_N], [0.0, 1.0, 0.5, 0.2, 0.8], Color(0.85, 0.9, 0.92))
		var rc: Rect2 = rooms[room]["rect"]
		var c := rc.get_center()
		var metal := Color(0.66, 0.68, 0.7)
		_put(room, "gondola", 0.0, c + Vector2(-3.2, 0.1), metal)
		_put(room, "gondola", 0.0, c + Vector2(3.2, 0.1), metal)
	_center(room, "mat", 0.0, Vector2(0, 2.0))
	_corners(room, "crate")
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
				for sx in [-0.2, 0.2]:
					out.append({"room": f["room"], "pos": to_world(f, Vector2(s.x * sx, 0.1)), "yaw": yaw, "type": "sofa", "furn": i, "lift": SEAT_LIFT["sofa"]})
			"armchair":
				out.append({"room": f["room"], "pos": to_world(f, Vector2(0, 0.1)), "yaw": yaw, "type": "armchair", "furn": i, "lift": SEAT_LIFT["armchair"]})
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
