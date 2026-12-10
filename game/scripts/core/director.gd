class_name DifficultyDirector
extends RefCounted

var skill := 0.0
var deaths := 0
var recent_kills := 0.0
var since_damage := 0.0
var low_hp := 1.0
var _health := 1.0
var _armor := 0.0
var _losses := 0
var _wins := 0
var _fails := 0


func tick(delta: float, health: float, armor: float) -> void:
	health = clampf(health, 0.0, 1.0)
	since_damage = 0.0 if health < _health or armor < _armor else since_damage + delta
	_health = health
	_armor = armor
	low_hp = minf(low_hp, health)
	recent_kills = maxf(0.0, recent_kills - delta / 8.0)


func on_kill() -> void:
	recent_kills = minf(6.0, recent_kills + 1.0)


func on_fail(died: bool) -> void:
	deaths += int(died)
	_fails += 1
	_wins = 0
	_losses += 1
	skill = clampf(skill - 0.10 - 0.05 * float(mini(_losses, 4) - 1), -1.0, 1.0)
	recent_kills = 0.0
	since_damage = 0.0


func on_mission_start() -> void:
	low_hp = 1.0


func on_complete() -> void:
	var up := 0.03
	if _fails == 0:
		_wins += 1
		up = 0.08 + 0.03 * float(mini(_wins, 4))
		if low_hp > 0.6:
			up += 0.06
		elif low_hp < 0.2:
			up -= 0.06
	skill = clampf(skill + up, -1.0, 1.0)
	_losses = 0
	_fails = 0
	on_mission_start()


func pressure() -> float:
	if not Settings.adaptive_difficulty:
		return 0.0
	var momentum := recent_kills * 0.08 * clampf(since_damage / 12.0, 0.0, 1.0)
	var strain := (1.0 - _health) * 0.45
	return clampf(skill + momentum - strain, -1.0, 1.0)


func spawn_rate() -> float:
	return _preset_multiplier() * (1.0 + pressure() * 0.25)


func accuracy() -> float:
	return _preset_multiplier() * (1.0 + pressure() * 0.20)


func aggression() -> float:
	return 1.0 + pressure() * 0.20


func count(base: int) -> int:
	return maxi(1, roundi(float(base) * spawn_rate())) if base > 0 else 0


func hp_mult() -> float:
	return 1.0 + pressure() * 0.35


func dmg_mult() -> float:
	return _preset_multiplier() * (1.0 + pressure() * 0.30)


func _preset_multiplier() -> float:
	match Settings.difficulty:
		Settings.Difficulty.EASY:
			return 0.75
		Settings.Difficulty.HARD:
			return 1.25
	return 1.0


func to_dict() -> Dictionary:
	return {"skill": skill, "deaths": deaths, "losses": _losses, "wins": _wins, "fails": _fails}


func from_dict(data: Dictionary) -> void:
	skill = clampf(float(data.get("skill", 0.0)), -1.0, 1.0)
	deaths = maxi(int(data.get("deaths", 0)), 0)
	_losses = clampi(int(data.get("losses", 0)), 0, 4)
	_wins = clampi(int(data.get("wins", 0)), 0, 4)
	_fails = maxi(int(data.get("fails", 0)), 0)
	recent_kills = 0.0
	since_damage = 0.0
	_health = 1.0
	_armor = 0.0
	on_mission_start()
