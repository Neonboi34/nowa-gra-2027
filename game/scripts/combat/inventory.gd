class_name Inventory
extends RefCounted

signal changed

const GRID := Vector2i(8, 5)
const SIZES := [Vector2i.ZERO, Vector2i(4,1), Vector2i(2,2), Vector2i(3,2),
	Vector2i(5,1), Vector2i(5,2), Vector2i.ONE]
var slots: Dictionary = {}


func fits(w: int, rect: Rect2i) -> bool:
	var size: Vector2i = SIZES[w]
	if rect.size != size and rect.size != Vector2i(size.y, size.x):
		return false
	if not Rect2i(Vector2i.ZERO, GRID).encloses(rect):
		return false
	for other in slots:
		if other != w and rect.intersects(slots[other]):
			return false
	return true


func _store(w: int) -> void:
	if w == WeaponDefs.FISTS or slots.has(w):
		return
	for y in GRID.y:
		for x in GRID.x:
			var rect := Rect2i(Vector2i(x,y), SIZES[w])
			if fits(w, rect):
				slots[w] = rect
				return
	# A fragmented layout must never lose a pickup.
	var packed := [Vector2i.ZERO, Vector2i(0,3), Vector2i(5,2), Vector2i(5,0),
		Vector2i(0,2), Vector2i.ZERO, Vector2i(7,2)]
	for item in range(1, WeaponDefs.COUNT):
		if owned[item]:
			slots[item] = Rect2i(packed[item], SIZES[item])

var owned: Array[bool] = []
var ammo: Array[int] = []
var mag: Array[int] = []
var current := WeaponDefs.FISTS
var reload_t := 0.0
var cooldown := 0.0


func _init() -> void:
	owned.resize(WeaponDefs.COUNT)
	ammo.resize(WeaponDefs.COUNT)
	mag.resize(WeaponDefs.COUNT)
	owned.fill(false)
	ammo.fill(0)
	mag.fill(0)
	owned[WeaponDefs.FISTS] = true


func give(w: int, rounds: int) -> void:
	var first := not owned[w]
	owned[w] = true
	_store(w)
	if WeaponDefs.uses_ammo(w):
		ammo[w] += rounds
		if first or (mag[w] == 0 and (w != current or reload_t <= 0.0)):
			_fill_mag(w)
	if first and current == WeaponDefs.FISTS:
		current = w
	changed.emit()


func _fill_mag(w: int) -> void:
	var size: int = WeaponDefs.get_def(w)["mag"]
	if WeaponDefs.kind_of(w) == WeaponDefs.Kind.THROW:
		return
	var take := mini(size - mag[w], ammo[w])
	mag[w] += take
	ammo[w] -= take


func rounds_left(w: int) -> int:
	if WeaponDefs.kind_of(w) == WeaponDefs.Kind.THROW:
		return ammo[w]
	return mag[w] + ammo[w]


func cycle(dir: int) -> void:
	for i in WeaponDefs.COUNT:
		var w := posmod(current + dir * (i + 1), WeaponDefs.COUNT)
		if owned[w] and (not WeaponDefs.uses_ammo(w) or rounds_left(w) > 0):
			if w != current:
				current = w
				reload_t = 0.0
				changed.emit()
			return


func select(w: int) -> void:
	if w >= 0 and w < WeaponDefs.COUNT and owned[w] and w != current:
		current = w
		reload_t = 0.0
		changed.emit()


func tick(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0:
			reload_t = 0.0
			_fill_mag(current)
			changed.emit()


func start_reload() -> void:
	var w := current
	if WeaponDefs.kind_of(w) != WeaponDefs.Kind.GUN or reload_t > 0.0:
		return
	var size: int = WeaponDefs.get_def(w)["mag"]
	if mag[w] >= size or ammo[w] <= 0:
		return
	reload_t = float(WeaponDefs.get_def(w)["reload"])


func reload_progress() -> float:
	if reload_t <= 0.0:
		return 0.0
	return 1.0 - reload_t / maxf(float(WeaponDefs.get_def(current)["reload"]), 0.01)


func try_use() -> bool:
	var w := current
	if cooldown > 0.0 or reload_t > 0.0:
		return false
	var k := WeaponDefs.kind_of(w)
	if k == WeaponDefs.Kind.GUN:
		if mag[w] <= 0:
			start_reload()
			return false
		mag[w] -= 1
		if mag[w] == 0 and ammo[w] > 0:
			start_reload()
	elif k == WeaponDefs.Kind.THROW:
		if ammo[w] <= 0:
			return false
		ammo[w] -= 1
	cooldown = float(WeaponDefs.get_def(w)["rate"])
	if k == WeaponDefs.Kind.THROW and ammo[w] <= 0:
		cycle(-1)
	changed.emit()
	return true


func halve_ammo() -> void:
	for w in WeaponDefs.COUNT:
		var remaining := rounds_left(w) >> 1
		mag[w] = mini(mag[w], remaining)
		ammo[w] = remaining - mag[w]
	if WeaponDefs.kind_of(current) == WeaponDefs.Kind.THROW and ammo[current] == 0:
		cycle(-1)
		return
	changed.emit()


func to_dict() -> Dictionary:
	var layout := {}
	for w in slots:
		var r: Rect2i = slots[w]
		layout[str(w)] = [r.position.x, r.position.y, r.size.x, r.size.y]
	return {"owned": owned.duplicate(), "ammo": ammo.duplicate(), "mag": mag.duplicate(), "current": current, "layout": layout}


func from_dict(d: Dictionary) -> void:
	var o: Array = d.get("owned", [])
	var a: Array = d.get("ammo", [])
	var m: Array = d.get("mag", [])
	for w in WeaponDefs.COUNT:
		owned[w] = bool(o[w]) if w < o.size() else false
		ammo[w] = maxi(0, int(a[w])) if w < a.size() else 0
		var capacity := int(WeaponDefs.get_def(w)["mag"]) if WeaponDefs.kind_of(w) == WeaponDefs.Kind.GUN else 0
		mag[w] = clampi(int(m[w]), 0, capacity) if w < m.size() else 0
	owned[WeaponDefs.FISTS] = true
	current = clampi(int(d.get("current", 0)), 0, WeaponDefs.COUNT - 1)
	slots.clear()
	var layout = d.get("layout", {})
	for w in range(1, WeaponDefs.COUNT):
		if not owned[w]:
			continue
		var row = layout.get(str(w), []) if layout is Dictionary else []
		if row is Array and row.size() == 4 and row.all(func(v): return v is int or v is float):
			var rect := Rect2i(int(row[0]), int(row[1]), int(row[2]), int(row[3]))
			if fits(w, rect):
				slots[w] = rect
	for w in range(1, WeaponDefs.COUNT):
		if owned[w]:
			_store(w)
	if not owned[current]:
		current = WeaponDefs.FISTS
	cooldown = 0.0
	reload_t = 0.0
	changed.emit()
