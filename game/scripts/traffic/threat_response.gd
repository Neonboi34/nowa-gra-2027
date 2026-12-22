extends RefCounted

const CrashResponse := preload("res://scripts/traffic/crash_response.gd")

enum Act { NOTICE, RAM, REVERSE, TURN, ESCAPE, SWERVE, FREEZE, DONE }

const RANGE := 25.0
const AIM_WIDTH := 1.3
const MIRRORS := 9.0
const AWAY := 40.0
const SIDE_STEP := 2.6

var act := Act.NOTICE
var player: Player
var delay := 0.5
var elapsed := 0.0
var cool := 0.0

var _still := 0.0
var _aimed := 0.0
var _back_t := 0.0
var _back_free := true
var _side := 0.0


static func sees(v: Vehicle, from: Vector2, aim: Vector2) -> bool:
	var rel := Vector2(v.global_position.x, v.global_position.z) - from
	var dist := rel.length()
	if dist > RANGE or dist < 1.5 or rel.dot(aim) <= 0.0 or absf(rel.cross(aim)) > AIM_WIDTH:
		return false
	var f := v.forward()
	return dist < MIRRORS or Vector2(f.x, f.z).normalized().dot(-rel / dist) > -0.35


static func choose(mood: CrashResponse.Temper, boldness: float, ahead: float, free_back: bool) -> Act:
	if boldness < 0.22 or (mood == CrashResponse.Temper.COWARD and boldness < 0.55):
		return Act.FREEZE
	if ahead > 0.35:
		if mood == CrashResponse.Temper.AGGRESSIVE or boldness > 0.72:
			return Act.RAM
		return Act.REVERSE if free_back else Act.SWERVE
	if ahead > -0.5:
		return Act.SWERVE
	return Act.ESCAPE


func start(driver: TrafficDriver, who: Player) -> void:
	player = who
	act = Act.NOTICE
	elapsed = 0.0
	delay = driver.rng.randf_range(0.3, 0.9) - 0.15 * driver.boldness
	delay = clampf(delay, 0.3, 0.9)


func _aimed_at(v: Vehicle) -> bool:
	if not player.aiming or player.vehicle != null or not player.rifle_selected():
		return false
	var p := player.global_position
	return sees(v, Vector2(p.x, p.z), player._aim_dir)


func _clear_view(v: Vehicle) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(v.global_position + Vector3.UP * 1.2, player.global_position + Vector3.UP * 1.2, 1, [v.get_rid()])
	return v.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func tick(driver: TrafficDriver, delta: float) -> bool:
	if act == Act.DONE:
		cool -= delta
		return false
	if not is_instance_valid(player) or player.dead:
		if act != Act.NOTICE:
			_finish(driver, 0.0)
		act = Act.DONE
		return false
	var v := driver.vehicle
	elapsed += delta
	if act == Act.NOTICE:
		if not _aimed_at(v) or not _clear_view(v):
			act = Act.DONE
			cool = 0.0
		elif elapsed >= delay:
			_react(driver)
			return true
		return false
	driver.blocked_by = null
	driver.stopped_t = 0.0
	driver._stuck_t = 0.0
	driver._no_progress_t = 0.0
	var fwd := driver.heading()
	var pos := Vector2(v.global_position.x, v.global_position.z)
	var at := Vector2(player.global_position.x, player.global_position.z)
	var to := at - pos
	var dist := to.length()
	var spd := v.speed()
	_still = _still + delta if absf(spd) < 0.8 else 0.0
	match act:
		Act.FREEZE:
			_aimed = 2.5 if _aimed_at(v) else _aimed - delta
			v.set_controls(0.0, 1.0 if absf(spd) > 0.4 else 0.0, 0.0, absf(spd) <= 0.4)
			if _aimed <= 0.0 or dist > RANGE + 10.0:
				_finish(driver, 2.0)
		Act.RAM:
			if to.dot(fwd) <= 0.0 or elapsed > 5.0 or player.vehicle != null:
				_go(driver, Act.ESCAPE)
			elif _still > 1.2:
				_go(driver, Act.REVERSE if driver.manager.free_behind(v, 3.0) else Act.FREEZE)
			else:
				v.set_controls(1.0, 0.0, clampf(fwd.angle_to(to) / maxf(v.steer_cap, 0.1), -1.0, 1.0), false)
		Act.REVERSE:
			v.auto_reverse = true
			_back_t -= delta
			if _back_t <= 0.0:
				_back_t = 0.2
				_back_free = driver.manager.free_behind(v, 2.0)
			v.set_controls(0.0, 1.0, -_side, false)
			if not _back_free or elapsed > 2.2:
				_go(driver, Act.TURN)
		Act.TURN:
			var away := -to.normalized()
			var turn := fwd.angle_to(away)
			v.set_controls(0.8 if spd < 6.0 else 0.0, 0.0, _side if absf(turn) > 2.6 else clampf(turn / maxf(v.steer_cap, 0.1), -1.0, 1.0), false)
			if fwd.dot(away) > 0.5 or elapsed > 3.0 or _still > 1.0:
				_go(driver, Act.ESCAPE)
		_:
			_flee(driver, delta, fwd, spd)
			if (dist > AWAY and elapsed > 2.0) or elapsed > 9.0:
				_finish(driver, 4.0)
	return true


func _react(driver: TrafficDriver) -> void:
	var v := driver.vehicle
	var fwd := driver.heading()
	var to := Vector2(player.global_position.x - v.global_position.x, player.global_position.z - v.global_position.z)
	var mood := CrashResponse.personality(driver.rng.seed)
	var next := choose(mood, driver.boldness, fwd.dot(to.normalized()), driver.manager.free_behind(v, 4.0))
	_side = 1.0 if fwd.cross(to) <= 0.0 else -1.0
	driver.response.cancel()
	driver.manager.release_all(driver)
	v.set_indicator(0)
	_aimed = 2.5
	_go(driver, next)


func _go(driver: TrafficDriver, next: Act) -> void:
	var v := driver.vehicle
	act = next
	elapsed = 0.0
	_still = 0.0
	_back_t = 0.0
	v.auto_reverse = next == Act.REVERSE
	if next == Act.FREEZE:
		CarOccupants.hands_up(v, true)
		_aimed = 2.5
	elif next == Act.ESCAPE or next == Act.SWERVE:
		driver.resync()


func _flee(driver: TrafficDriver, delta: float, fwd: Vector2, spd: float) -> void:
	var v := driver.vehicle
	var wb := v.cg_to_front + v.cg_to_rear
	var rear := Vector2(v.global_position.x, v.global_position.z) - fwd * v.cg_to_rear
	driver.progress = driver._project(rear, driver.progress)
	if rear.distance_squared_to(driver.point_at(driver.progress)) > 49.0 and driver.resync():
		driver.progress = driver._project(rear, driver.progress)
	driver._extend()
	driver._rebase()
	if act == Act.SWERVE:
		var to := Vector2(player.global_position.x, player.global_position.z) - rear
		var near := to.dot(fwd) > -3.0 and to.length() < 18.0
		driver._evade_target = SIDE_STEP * _side if near else 0.0
		driver._evade_t = 0.5
		driver._evade_off = move_toward(driver._evade_off, driver._evade_target, 3.5 * delta)
	if driver.path.size() < 2:
		v.set_controls(0.0, 1.0, 0.0, false)
		return
	var steer := driver._steer_to_path(rear, fwd, wb, spd)
	var front := v.cg_to_rear + v.length * 0.5
	var want := minf(driver._curve_speed(spd, front) * 1.25, minf(16.0, v.ai_vmax))
	driver._scan_lead(front)
	if driver._lead_gap < INF and driver._lead_obj != player:
		want = minf(want, sqrt(maxf(0.0, 8.0 * (driver._lead_gap - 1.5))) + maxf(driver._lead_speed, 0.0))
	var push := 1.0 if spd < want - 0.3 else 0.0
	var slow := clampf((spd - want) * 0.35, 0.1, 1.0) if spd > want + 0.4 else 0.0
	v.set_controls(push, slow, steer, false)


func _finish(driver: TrafficDriver, pause: float) -> void:
	var v := driver.vehicle
	if act == Act.FREEZE:
		CarOccupants.hands_up(v, false)
	act = Act.DONE
	cool = pause
	v.auto_reverse = false
	v.clear_controls()
	v.set_indicator(0)
	driver._evade_target = 0.0
	driver._recover_t = 0.0
	driver.resync()
	driver.response.panic = 4.0
