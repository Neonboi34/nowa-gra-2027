class_name Inventory
extends RefCounted

signal changed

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
	if WeaponDefs.uses_ammo(w):
		ammo[w] += rounds
		if first or mag[w] == 0:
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
		ammo[w] = ammo[w] / 2
	changed.emit()


func to_dict() -> Dictionary:
	return {"owned": owned.duplicate(), "ammo": ammo.duplicate(), "mag": mag.duplicate(), "current": current}


func from_dict(d: Dictionary) -> void:
	var o: Array = d.get("owned", [])
	var a: Array = d.get("ammo", [])
	var m: Array = d.get("mag", [])
	for w in WeaponDefs.COUNT:
		owned[w] = bool(o[w]) if w < o.size() else false
		ammo[w] = int(a[w]) if w < a.size() else 0
		mag[w] = int(m[w]) if w < m.size() else 0
	owned[WeaponDefs.FISTS] = true
	current = clampi(int(d.get("current", 0)), 0, WeaponDefs.COUNT - 1)
	if not owned[current]:
		current = WeaponDefs.FISTS
	reload_t = 0.0
	changed.emit()
