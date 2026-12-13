class_name HeavyUnit
extends PoliceDriver

const RANGE := 37.5
const TOP_SPEED := 16.5
const SHELL_SPEED := 35.0
const SHELL_RADIUS := 7.0
const SHELL_DAMAGE := 150.0

var _turret := Node3D.new()
var _round: MeshInstance3D
var _flight := Vector3.ZERO
var _remaining := 0.0
var _fire_cd := 0.0
var _fire_ray := PhysicsRayQueryParameters3D.new()


static func make_car(rng: RandomNumberGenerator) -> Vehicle:
	var tank := VehicleFactory.make("van_small", rng, "", Color(0.35, 0.41, 0.24), 0)
	tank.police = true
	tank.length = 4.5
	tank.width = 2.6
	tank.body_height = 1.65
	tank.roof_height = 1.92
	tank.track = 2.1
	tank.max_hp = 3000.0
	tank.vehicle_mass = 8000.0
	tank.ai_vmax = TOP_SPEED / 1.55
	tank.peak_torque *= 4.5
	tank.brake_torque_force *= 3.8
	tank.uses_fuel = false
	tank.heavy = true
	tank.crash_k *= 0.35
	return tank


func fit_tank() -> void:
	var mount := vehicle.get_node("Tilt") as Node3D
	for child in mount.get_children():
		if child is Node3D:
			(child as Node3D).hide()
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.35, 0.41, 0.24)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.13, 0.15, 0.12)
	PoliceHelicopter.box(mount, Vector3(0, 0.81, 0), Vector3(2.07, 0.85, 4.5), green)
	for side in [-1.0, 1.0]:
		PoliceHelicopter.box(mount, Vector3(float(side) * 1.03, 0.37, 0), Vector3(0.54, 0.67, 4.3), dark)
	_turret.position.y = 1.42
	mount.add_child(_turret)
	PoliceHelicopter.box(_turret, Vector3.ZERO, Vector3(1.43, 0.64, 1.55), green)
	PoliceHelicopter.box(_turret, Vector3(0, 0.02, -1.78), Vector3(0.22, 0.22, 2.7), dark)
	_fire_ray.collision_mask = 1 | 2 | 4 | 8
	_fire_ray.exclude = [vehicle.get_rid()]
	var shell := StandardMaterial3D.new()
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell.albedo_color = Color(1.0, 0.68, 0.22)
	_round = PoliceHelicopter.box(vehicle, Vector3.ZERO, Vector3(0.17, 0.17, 0.7), shell)
	_round.top_level = true
	_round.hide()


func _deploy_here() -> bool:
	return false


func _drive_direct(delta: float, tp: Vector3, dist: float) -> void:
	var direction := Vector2(tp.x - vehicle.global_position.x, tp.z - vehicle.global_position.z)
	var angle := heading().angle_to(direction)
	if _rev_t > 0.0:
		_rev_t -= delta
		vehicle.set_controls(0.0, 0.75, _rev_steer, false)
		return
	var current := vehicle.speed()
	if (absf(angle) > 1.8 or _stuck_c > 1.2) and absf(current) < 1.5:
		_rev_t = 0.9
		_rev_steer = -signf(angle) if absf(angle) > 0.05 else 1.0
		_stuck_c = 0.0
		vehicle.auto_reverse = true
		return
	_scan_ahead(delta, current)
	var limit := vehicle.ai_vmax * aggression * clampf(1.0 - absf(angle) * 0.6, 0.28, 1.0)
	if _pa_gap < dist:
		limit = minf(limit, maxf(0.0, _pa_speed + (_pa_gap - 2.0) * 0.6))
	_stuck_c = _stuck_c + delta if limit > 3.0 and absf(current) < 1.5 else 0.0
	vehicle.set_controls(clampf((limit - current) * 0.4, 0.0, 1.0),
			clampf((current - limit) * 0.4, 0.0, 1.0), clampf(angle * 1.8, -1.0, 1.0), limit < 0.5)


func _physics_process(delta: float) -> void:
	super(delta)
	if _round == null:
		return
	var combat := Combat.inst
	if combat == null:
		return
	if _remaining > 0.0:
		var travel := minf(_remaining, SHELL_SPEED * delta)
		_fire_ray.from = _round.global_position
		_fire_ray.to = _fire_ray.from + _flight * travel
		var hit := vehicle.get_world_3d().direct_space_state.intersect_ray(_fire_ray)
		_remaining -= travel
		_round.global_position = hit.get("position", _fire_ray.to)
		if not hit.is_empty():
			_remaining = 0.0
			combat.explode(_round.global_position, SHELL_RADIUS, SHELL_DAMAGE, vehicle)
		elif _remaining <= 0.0:
			combat.explode(_round.global_position, SHELL_RADIUS, SHELL_DAMAGE, vehicle)
		if _remaining <= 0.0:
			_round.hide()
	if not active() or vehicle.wrecked or vehicle.driver != self:
		return
	_fire_cd -= delta
	var pp := target.target_position() + Vector3.UP
	var diff := pp - _turret.global_position
	var mount := _turret.get_parent() as Node3D
	var bearing := mount.global_basis.inverse() * diff
	var yaw := atan2(-bearing.x, -bearing.z)
	_turret.rotation.y = rotate_toward(_turret.rotation.y, yaw, delta * 1.5)
	if _fire_cd > 0.0 or diff.length_squared() >= RANGE * RANGE or diff.length_squared() < 9.0:
		return
	if absf(angle_difference(_turret.rotation.y, yaw)) > 0.10:
		return
	_fire_cd = 0.2
	var muzzle := _turret.to_global(Vector3(0, 0.02, -3.0))
	_fire_ray.from = _turret.global_position
	_fire_ray.to = pp
	var obstacle := vehicle.get_world_3d().direct_space_state.intersect_ray(_fire_ray)
	var target_car: Vehicle = target.vehicle if target.vehicle else target.riding
	if not obstacle.is_empty() and obstacle["collider"] != target and (target_car == null or obstacle["collider"] != target_car):
		return
	_fire_cd = 3.0
	_flight = (pp - muzzle).normalized()
	_remaining = minf(muzzle.distance_to(pp) + 1.0, RANGE)
	_round.global_position = muzzle
	_round.look_at(muzzle + _flight)
	_round.show()
	Sfx.play_at("boom", muzzle, -4.0)
