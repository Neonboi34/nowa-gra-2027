class_name VehicleFx
extends RefCounted

const RANGE_SQ := 3600.0

enum { DUST, SPRAY, GRASS, SMOKE }
const GROUND_PRESETS := ["dry_dust", "wet_spray", "mud_clods", "tyre_smoke"]

var _ground: Array[ParticleStream] = []
var _exhaust: ParticleStream
var _stones: Array[ParticleStream] = []
var _mode := -1
var _start_t := 0.0
var _had_driver := false
var _timer := 0.0
var _hooked := false


func stop() -> void:
	for fx in _ground + _stones:
		fx.emitting = false
	if _exhaust:
		_exhaust.emitting = false


func update(v: Vehicle, delta: float) -> void:
	if not _hooked:
		_hooked = true
		v.impact.connect(_on_impact.bind(v))
	var d := Vector2(v.global_position.x - Vehicle.focus.x, v.global_position.z - Vehicle.focus.z)
	if d.length_squared() > RANGE_SQ:
		stop()
		return
	var has_driver := v.driver != null and is_instance_valid(v.driver)
	if has_driver and not _had_driver:
		_start_t = 0.7
	_had_driver = has_driver
	_start_t = maxf(0.0, _start_t - delta)
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.1
	_update_ground(v)
	_update_exhaust(v, has_driver)


func _ground_mode(v: Vehicle, spd: float) -> int:
	if v.freeze or v.track_airborne or v.roll.wheels_down == 0:
		return -1
	if v.surface_name == "asphalt":
		if Atmosphere.wetness > 0.32:
			return SPRAY if spd > 4.5 else -1
		var slip := maxf(v.wheel_slip[2], v.wheel_slip[3])
		return SMOKE if (v.handbrake or slip > 0.38) and spd > 3.0 else -1
	if v.surface_name in ["grass", "forest"]:
		return GRASS if spd > 1.0 and (v.sliding > 0.22 or v.throttle > 0.8 or spd > 12.0) else -1
	return DUST if spd > 2.5 else -1


func _update_ground(v: Vehicle) -> void:
	var spd := absf(v.speed())
	var mode := _ground_mode(v, spd)
	if mode != DUST:
		for fx in _stones:
			fx.emitting = false
	if mode < 0:
		for fx in _ground:
			fx.emitting = false
		return
	var k := clampf(spd / 21.0, 0.16, 1.0)
	var slip := 1.0 if v.handbrake else maxf(v.wheel_slip[2], v.wheel_slip[3])
	var axle: Dictionary = v._spec["axles"][1]
	var count := 1 if v.two_wheel else 2
	for i in count:
		var side := 0.0 if v.two_wheel else (-1.0 if i == 0 else 1.0)
		if _ground.size() <= i:
			var emitter := ParticleKit.stream(GROUND_PRESETS[mode], v)
			emitter.extent = Vector3(0.09, 0.03, 0.12)
			_ground.append(emitter)
		var fx := _ground[i]
		fx.preset = GROUND_PRESETS[mode]
		fx.position = Vector3(side * float(axle["x"]), 0.16 + v._ground_dy, axle["z"])
		fx.direction = Vector3(side * (0.25 if mode == SMOKE else 0.42), 0.65, -1.0 if v.speed() < 0.0 else 1.0)
		fx.size_scale = 0.7 if v.two_wheel else 1.0
		fx.speed_scale = 0.55 + k * 0.75
		var alpha := k
		if mode == SMOKE:
			alpha = slip * (0.54 + 0.46 * k)
		elif mode == SPRAY:
			alpha = clampf(k * 1.5, 0.0, 1.0) * Atmosphere.wetness
		elif mode == DUST:
			alpha = clampf(k * 1.3, 0.0, 1.0) * (1.0 - Atmosphere.wetness * 0.82)
		else:
			alpha = clampf(k * 1.4, 0.0, 1.0)
		fx.strength = alpha
		fx.emitting = v.parts == null or v.parts.missing_wheels[2+i] == 0
		if mode == DUST:
			_loose(v, fx, i)
	_mode = mode


func _loose(v: Vehicle, dust: ParticleStream, i: int) -> void:
	if _stones.size() <= i:
		var s := ParticleKit.stream("gravel", v)
		s.extent = dust.extent
		_stones.append(s)
	var stone := _stones[i]
	stone.position = dust.position
	stone.direction = dust.direction
	stone.strength = dust.strength
	stone.emitting = dust.emitting and absf(v.speed()) > 5.0


func _on_impact(force: float, v: Vehicle) -> void:
	if force < 3.0:
		return
	ParticleKit.burst("crash_dust", v.global_position + Vector3(0, 0.3, 0), Vector3.UP, clampf(force / 8.0, 0.3, 2.0))


func _update_exhaust(v: Vehicle, has_driver: bool) -> void:
	if not v.uses_fuel:
		return
	var hard := has_driver and not v.freeze and v.throttle > 0.7 and absf(v.speed()) < 22.0
	var on := hard or _start_t > 0.0
	if not on:
		if _exhaust:
			_exhaust.emitting = false
		return
	if _exhaust == null:
		_exhaust = ParticleKit.stream("exhaust", v)
		_exhaust.position = Vector3(-v.width * 0.3, 0.3, v.length * 0.49)
		if v.two_wheel:
			_exhaust.position = Vector3(v.width * 0.2, v.cg_height * 0.7, v.length * 0.46)
		_exhaust.direction = Vector3(0, 0.2, 1)
	var cold := clampf(Atmosphere.night * 0.6 + (1.0 if Atmosphere.hour < 7.0 else 0.0) * 0.2, 0.0, 0.7)
	_exhaust.strength = clampf(0.5 + cold * 0.6 + (0.2 if _start_t > 0.0 else 0.0), 0.0, 1.0)
	_exhaust.emitting = true
