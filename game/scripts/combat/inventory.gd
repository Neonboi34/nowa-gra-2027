class_name Inventory
extends RefCounted

signal changed
signal shell_loaded

const GRID := Vector2i(8, 5)
var slots: Dictionary = {}
var owned: Array[bool] = []
var ammo: Array[int] = []
var mag: Array[int] = []
var mods: Dictionary = {}
var current := WeaponDefs.FISTS
var reload_t := 0.0
var cooldown := 0.0


func _init() -> void:
	owned.resize(WeaponDefs.COUNT)
	ammo.resize(WeaponDefs.COUNT)
	mag.resize(WeaponDefs.COUNT)
	_clear()


func _clear() -> void:
	owned.fill(false)
	ammo.fill(0)
	mag.fill(0)
	mods.clear()
	slots.clear()
	owned[WeaponDefs.FISTS] = true
	current = WeaponDefs.FISTS


func fits(w: int, rect: Rect2i) -> bool:
	var size: Vector2i = WeaponDefs.get_def(w)["bag"]
	if size == Vector2i.ZERO or (rect.size != size and rect.size != Vector2i(size.y, size.x)):
		return false
	if not Rect2i(Vector2i.ZERO, GRID).encloses(rect):
		return false
	for other in slots:
		if other != w and rect.intersects(slots[other]):
			return false
	return true


func _store(w: int) -> void:
	var size: Vector2i = WeaponDefs.get_def(w)["bag"]
	if size == Vector2i.ZERO or slots.has(w):
		return
	for y in GRID.y:
		for x in GRID.x:
			var rect := Rect2i(Vector2i(x, y), size)
			if fits(w, rect):
				slots[w] = rect
				return


func holder(slot: StringName) -> int:
	for w in WeaponDefs.PLAYER:
		if owned[w] and WeaponDefs.get_def(w)["slot"] == slot:
			return w
	return WeaponDefs.FISTS


func mods_of(w: int) -> Dictionary:
	return mods.get(w, {})


func give(w: int, rounds: int) -> void:
	if w not in WeaponDefs.PLAYER:
		return
	var first := not owned[w]
	var slot: StringName = WeaponDefs.get_def(w)["slot"]
	var other := holder(slot)
	if first and slot != &"" and other != WeaponDefs.FISTS:
		_drop(other)
	owned[w] = true
	_store(w)
	if WeaponDefs.uses_ammo(w):
		ammo[w] += rounds
		if first:
			_fill_mag(w)
	changed.emit()


func _drop(w: int) -> void:
	owned[w] = false
	ammo[w] = 0
	mag[w] = 0
	slots.erase(w)
	mods.erase(w)
	if current == w:
		current = WeaponDefs.FISTS
		reload_t = 0.0


func _fill_mag(w: int) -> void:
	var take := mini(int(WeaponDefs.get_def(w)["mag"]) - mag[w], ammo[w])
	mag[w] += take
	ammo[w] -= take


func rounds_left(w: int) -> int:
	return mag[w] + ammo[w]


func cycle(dir: int) -> void:
	var list := WeaponDefs.PLAYER
	var at := maxi(list.find(current), 0)
	for i in list.size():
		var w := list[posmod(at + dir * (i + 1), list.size())]
		if owned[w]:
			select(w)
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
			var def := WeaponDefs.get_def(current)
			if def.get("per_shell", false):
				if ammo[current] > 0 and mag[current] < int(def["mag"]):
					mag[current] += 1
					ammo[current] -= 1
					shell_loaded.emit()
					if ammo[current] > 0 and mag[current] < int(def["mag"]):
						reload_t = float(def["reload"])
			else:
				_fill_mag(current)
			changed.emit()


func start_reload() -> void:
	var w := current
	if WeaponDefs.kind_of(w) != WeaponDefs.Kind.GUN or reload_t > 0.0:
		return
	if mag[w] >= int(WeaponDefs.get_def(w)["mag"]) or ammo[w] <= 0:
		return
	reload_t = float(WeaponDefs.get_def(w)["reload"])


func cancel_reload() -> void:
	reload_t = 0.0


func reload_progress() -> float:
	if reload_t <= 0.0:
		return 0.0
	return 1.0 - reload_t / maxf(float(WeaponDefs.get_def(current)["reload"]), 0.01)


func try_use() -> bool:
	var w := current
	var def := WeaponDefs.get_def(w)
	if cooldown > 0.0 or (reload_t > 0.0 and not (def.get("per_shell", false) and mag[w] > 0)):
		return false
	if WeaponDefs.kind_of(w) == WeaponDefs.Kind.GUN:
		if mag[w] <= 0:
			start_reload()
			return false
		reload_t = 0.0
		mag[w] -= 1
	cooldown = float(def["rate"])
	changed.emit()
	return true


func halve_ammo() -> void:
	for w in WeaponDefs.COUNT:
		var remaining := rounds_left(w) >> 1
		mag[w] = mini(mag[w], remaining)
		ammo[w] = remaining - mag[w]
	changed.emit()


func to_dict() -> Dictionary:
	var weapons := {}
	for w in WeaponDefs.PLAYER:
		if w == WeaponDefs.FISTS or not owned[w]:
			continue
		var row := {"ammo": ammo[w], "mag": mag[w], "mods": mods_of(w).duplicate()}
		if slots.has(w):
			var r: Rect2i = slots[w]
			row["bag"] = [r.position.x, r.position.y, r.size.x, r.size.y]
		weapons[WeaponDefs.get_def(w)["key"]] = row
	return {"weapons": weapons, "equipped": WeaponDefs.get_def(current)["key"]}


func from_dict(d: Dictionary) -> void:
	_clear()
	var weapons: Variant = d.get("weapons", {})
	if not weapons is Dictionary:
		weapons = {}
	for w in WeaponDefs.PLAYER:
		var key: String = WeaponDefs.get_def(w)["key"]
		var row: Variant = weapons.get(key)
		if w == WeaponDefs.FISTS or not row is Dictionary:
			continue
		owned[w] = true
		ammo[w] = maxi(0, int(row.get("ammo", 0)))
		mag[w] = clampi(int(row.get("mag", 0)), 0, int(WeaponDefs.get_def(w)["mag"]))
		var saved_mods: Variant = row.get("mods", {})
		if saved_mods is Dictionary and not saved_mods.is_empty():
			mods[w] = saved_mods.duplicate()
		var rect: Variant = row.get("bag", [])
		if rect is Array and rect.size() == 4 and rect.all(func(v): return v is int or v is float):
			var at := Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))
			if fits(w, at):
				slots[w] = at
		_store(w)
		if String(d.get("equipped", "")) == key:
			current = w
	cooldown = 0.0
	reload_t = 0.0
	changed.emit()
