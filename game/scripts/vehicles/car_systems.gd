class_name CarSystems
extends RefCounted

enum { ENGINE, RADIATOR, GEARBOX, STEERING, FUEL }

const NAMES := ["ENGINE", "RADIATOR", "GEARBOX", "STEERING", "FUEL TANK"]
const SENS := [1.0, 0.8, 0.9, 0.7, 1.0]
const LIMP_POWER := 0.2

var hp := PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0])
var pos := PackedVector2Array()
var rad := PackedFloat32Array()
var pull := 0.0
var tank_ruptured := false
var misfire := 0.0
var _pull_sign := 0.0
var _warn := ""
var _dirty := true
var _car: Vehicle


func setup(v: Vehicle) -> void:
	_car = v
	var l := v.length
	var w := v.width
	if v.kind == "bus":
		pos = PackedVector2Array([Vector2(0, l * 0.42), Vector2(0, l * 0.47), Vector2(0, l * 0.36),
			Vector2(0, -v.cg_to_front + 0.2), Vector2(-w * 0.3, -l * 0.1)])
		rad = PackedFloat32Array([0.6, 0.3, 0.4, 0.5, 0.5])
	else:
		pos = PackedVector2Array([Vector2(0, -l * 0.33), Vector2(0, -l * 0.46), Vector2(0, -l * 0.2),
			Vector2(0, -v.cg_to_front + 0.1), Vector2(0, l * 0.33)])
		rad = PackedFloat32Array([0.42, 0.22, 0.3, 0.5, 0.38])


func reset() -> void:
	hp.fill(1.0)
	pull = 0.0
	_pull_sign = 0.0
	tank_ruptured = false
	misfire = 0.0
	_dirty = true


func crush(p: Vector2, dir: Vector2, prev: float, target: float, radius: float) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var guarded := _player_driving() and Growth.has("bumper_cars")
	for i in hp.size():
		if guarded and (i == RADIATOR or i == STEERING):
			continue
		var rel := pos[i] - p
		var s := rel.dot(dir)
		var w := CarDeform.falloff(absf(rel.dot(perp)), radius)
		if w <= 0.0:
			continue
		var r := rad[i]
		var pen_new := target * w - s + r
		if pen_new <= 0.0:
			continue
		var pen_old := maxf(prev * w - s + r, 0.0)
		var d := (pen_new - pen_old) / (2.0 * r) * float(SENS[i])
		if d > 0.0:
			if i == STEERING and _pull_sign == 0.0:
				_pull_sign = -signf(dir.x) if absf(dir.x) > 0.5 else (1.0 if randf() < 0.5 else -1.0)
			damage(i, d)


func shot(local: Vector2, amount: float) -> void:
	for i in hp.size():
		var d := local.distance_to(pos[i])
		var reach := rad[i] + 0.6
		if d < reach:
			damage(i, amount / 260.0 * (1.0 - d / reach) * float(SENS[i]))


func damage(i: int, d: float) -> void:
	if hp[i] <= 0.0:
		return
	hp[i] = maxf(0.0, hp[i] - d)
	if i == STEERING:
		if _pull_sign == 0.0:
			_pull_sign = 1.0 if randf() < 0.5 else -1.0
		pull = (1.0 - hp[i]) * 0.09 * _pull_sign
	if i == FUEL and hp[i] <= 0.0:
		tank_ruptured = true
	_dirty = true


func tick(dt: float, running: bool, throttle: float) -> void:
	if misfire > 0.0:
		misfire -= dt
	elif running and hp[ENGINE] < 0.45 and randf() < (0.45 - hp[ENGINE]) * 2.2 * dt:
		misfire = randf_range(0.12, 0.35)
	if running and hp[RADIATOR] < 0.7:
		damage(ENGINE, (0.7 - hp[RADIATOR]) * 0.016 * (0.3 + throttle) * dt)


func repair_part(i: int, target: float) -> void:
	hp[i] = maxf(hp[i], target)
	if i == STEERING:
		pull = 0.0
		_pull_sign = 0.0
	if i == FUEL:
		tank_ruptured = false
	_dirty = true


func _player_driving() -> bool:
	return is_instance_valid(_car) and _car.driver is Player


func _limping() -> bool:
	if hp[ENGINE] > 0.0 and hp[GEARBOX] > 0.0:
		return false
	return _player_driving() and not _car.two_wheel and _car.kind != "plane" and Growth.has("limp_home")


func alive() -> bool:
	return hp[ENGINE] > 0.0 or _limping()


func power() -> float:
	if _limping():
		return LIMP_POWER
	if hp[ENGINE] <= 0.0 or hp[GEARBOX] <= 0.0:
		return 0.0
	return (0.25 + 0.75 * hp[ENGINE]) * (0.08 if misfire > 0.0 else 1.0)


func max_gear(n: int) -> int:
	if _limping():
		return 1
	var g := hp[GEARBOX]
	if g >= 0.6:
		return n
	return clampi(int(ceil(g / 0.6 * n)), 1, n)


func steer_rate_k() -> float:
	return 0.4 + 0.6 * hp[STEERING]


func leak() -> float:
	return maxf(0.0, 0.6 - hp[FUEL]) * 0.4


func steaming() -> bool:
	return hp[RADIATOR] < 0.35


func warnings() -> String:
	if not _dirty:
		return _warn
	_dirty = false
	var out := PackedStringArray()
	for i in hp.size():
		if hp[i] <= 0.0:
			out.append(NAMES[i] + " DEAD" if i != FUEL else "TANK RUPTURED")
		elif hp[i] < 0.6:
			out.append(NAMES[i] if i != FUEL else "FUEL LEAK")
	_warn = "  ".join(out)
	return _warn
