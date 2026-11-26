class_name Shops
extends Node3D

const FUEL_PRICE := 6.9
const FUEL_RATE := 9.0
const RADIUS := 4.0
const COLORS := {"fuel": Color(1.0, 0.6, 0.15), "garage": Color(0.3, 0.85, 1.0), "guns": Color(1.0, 0.3, 0.3)}
const LABELS := {"fuel": "FUEL", "garage": "GARAGE", "guns": "GUNS"}
const PAINTS: Array[Color] = [Color(0.12, 0.12, 0.14), Color(0.8, 0.8, 0.78), Color(0.18, 0.28, 0.5), Color(0.45, 0.08, 0.08),
	Color(0.2, 0.35, 0.22), Color(0.55, 0.5, 0.42), Color(0.75, 0.6, 0.15)]
const GUN_ITEMS: Array[Dictionary] = [
	{"type": "weapon", "w": WeaponDefs.BAT, "n": 0, "price": 60},
	{"type": "weapon", "w": WeaponDefs.PISTOL, "n": 36, "price": 250, "ammo_price": 90},
	{"type": "weapon", "w": WeaponDefs.SMG, "n": 96, "price": 800, "ammo_price": 220},
	{"type": "weapon", "w": WeaponDefs.SHOTGUN, "n": 24, "price": 1100, "ammo_price": 240},
	{"type": "weapon", "w": WeaponDefs.RIFLE, "n": 60, "price": 1800, "ammo_price": 380},
	{"type": "weapon", "w": WeaponDefs.GRENADE, "n": 3, "price": 450, "ammo_price": 450},
	{"type": "armor", "price": 300},
]

var player: Player
var streamer: WorldStreamer
var hud: Hud
var minimap: Minimap
var menu: ShopMenu
var spots: Array = []
var _rng := RandomNumberGenerator.new()
var _inside := -1
var _armed := true
var _wait := 0.0
var _paid := 0.0
var _owed := 0.0
var _broke := false


func setup(p: Player, s: WorldStreamer, h: Hud, m: ShopMenu, start: Vector3) -> void:
	player = p
	streamer = s
	hud = h
	minimap = h.minimap
	menu = m
	_rng.seed = 2027
	var st := Vector2(start.x, start.z)
	_add("garage", st, 60.0, 140.0)
	_add("fuel", st, 90.0, 200.0)
	for c in streamer.region.get("centers", []):
		var kind := String(c["kind"])
		if kind == "village":
			continue
		var cp := Vector2(c["pos"][0], c["pos"][1])
		var core: float = c["core"]
		var city := kind == "city"
		for i in (3 if city else 1):
			_add("fuel", cp, core * 0.6, core * 2.2)
		for i in (2 if city else 1):
			_add("garage", cp, core * 0.3, core * 1.4)
		_add("guns", cp, 10.0, core * 0.9)


func _add(kind: String, c: Vector2, r0: float, r1: float) -> void:
	var sp := RoadSpots.find(streamer, _rng, c, r0, r1, 1.5)
	var pos: Vector2 = sp["pos"]
	for o in spots:
		if (o["pos"] as Vector2).distance_to(pos) < 25.0:
			return
	var node := RoadSpots.ring(COLORS[kind], RADIUS, LABELS[kind])
	add_child(node)
	node.global_position = Vector3(pos.x, 0, pos.y)
	spots.append({"kind": kind, "pos": pos, "node": node})
	minimap.markers.append([node, COLORS[kind], false])


func _process(delta: float) -> void:
	if player == null or player.dead:
		if _inside >= 0:
			_leave()
			_inside = -1
		return
	var pp := player.target_position()
	var p2 := Vector2(pp.x, pp.z)
	var cur := -1
	for i in spots.size():
		if (spots[i]["pos"] as Vector2).distance_to(p2) < RADIUS:
			cur = i
			break
	if cur != _inside:
		_leave()
		_inside = cur
		_armed = true
		_wait = 0.0
	if cur < 0:
		return
	match String(spots[cur]["kind"]):
		"fuel":
			_fuel(delta)
		"garage":
			_garage(delta)
		"guns":
			_guns()


func _leave() -> void:
	if _inside >= 0 and String(spots[_inside]["kind"]) == "fuel" and _paid > 0.0:
		hud.toast("Fuel: paid %d zł" % int(round(_paid)))
	_paid = 0.0
	_owed = 0.0
	_broke = false
	hud.hint = ""


func _fuel(delta: float) -> void:
	var v := player.vehicle
	if v == null:
		hud.hint = "Drive in and stop to refuel."
		return
	if absf(v.speed()) > 1.0:
		hud.hint = "Stop to refuel."
		return
	if v.fuel >= v.fuel_capacity - 0.01:
		hud.hint = "Tank full."
		if _paid > 0.0:
			hud.toast("Tank full. Paid %d zł" % int(round(_paid)))
			_paid = 0.0
		return
	if player.money <= 0:
		hud.hint = "You can't afford fuel."
		if not _broke:
			_broke = true
			Sfx.play_at("click", pp_of(), -2.0)
		return
	var l := minf(FUEL_RATE * delta, v.fuel_capacity - v.fuel)
	v.fuel += l
	_owed += l * FUEL_PRICE
	_paid += l * FUEL_PRICE
	var whole := int(_owed)
	if whole > 0:
		player.money = maxi(0, player.money - whole)
		_owed -= whole
	hud.hint = "Refuelling...  %d%%" % int(v.fuel_ratio() * 100.0)


func pp_of() -> Vector3:
	return player.target_position()


func _garage(delta: float) -> void:
	var v := player.vehicle
	if v == null:
		hud.hint = "Bring a car here to repair and respray it."
		return
	if not _armed:
		return
	if v.police:
		hud.hint = "We don't touch police cars."
		return
	if Wanted.inst and Wanted.inst.level > 0.0 and Wanted.inst.seen:
		hud.hint = "Not with the cops watching!"
		_wait = 0.0
		return
	if absf(v.speed()) > 1.0:
		hud.hint = "Stop inside to get the car fixed."
		_wait = 0.0
		return
	var wanted := Wanted.inst != null and Wanted.inst.level > 0.0
	var cost := 60 + int((1.0 - v.health_ratio()) * 500.0) + (Wanted.inst.stars() * 250 if wanted else 0)
	_wait += delta
	hud.hint = "Repair and respray: %d zł" % cost
	if _wait < 1.2:
		return
	_armed = false
	if player.money < cost:
		hud.hint = ""
		hud.toast("Come back when you have %d zł." % cost)
		Sfx.play_at("click", pp_of(), -2.0)
		return
	player.money -= cost
	v.repair()
	var col := PAINTS[_rng.randi() % PAINTS.size()]
	if col.is_equal_approx(v.body_color):
		col = PAINTS[(PAINTS.find(col) + 1) % PAINTS.size()]
	v.repaint(col)
	if wanted:
		Wanted.inst.clear()
		hud.toast("New paint, new plates. The police lost you.")
	else:
		hud.toast("Repaired and resprayed: -%d zł" % cost)
	Sfx.play_at("cash", pp_of(), -2.0)
	hud.hint = ""


func _guns() -> void:
	if player.vehicle or player.riding:
		hud.hint = "Get out of the vehicle to shop."
		return
	hud.hint = ""
	if not _armed:
		return
	_armed = false
	menu.show_shop("GUN SHOP", GUN_ITEMS)
