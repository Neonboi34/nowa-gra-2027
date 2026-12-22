class_name VehicleFx
extends RefCounted

const RANGE_SQ := 3600.0

enum { DUST, SPRAY, GRASS, SMOKE }

var _ground: Array[CPUParticles3D] = []
var _exhaust: CPUParticles3D
var _mode := -1
var _start_t := 0.0
var _had_driver := false
var _timer := 0.0


func stop() -> void:
	for fx in _ground:
		fx.emitting = false
	if _exhaust:
		_exhaust.emitting = false


func update(v: Vehicle, delta: float) -> void:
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
	if mode < 0:
		for fx in _ground:
			fx.emitting = false
		return
	var wind := WindField.dir() * WindField.speed()
	var k := clampf(spd / 21.0, 0.16, 1.0)
	var slip := 1.0 if v.handbrake else maxf(v.wheel_slip[2], v.wheel_slip[3])
	var axle: Dictionary = v._spec["axles"][1]
	var count := 1 if v.two_wheel else 2
	for i in count:
		var side := 0.0 if v.two_wheel else (-1.0 if i == 0 else 1.0)
		if _ground.size() <= i:
			var emitter := _build(v, 24, 0.9)
			emitter.emission_box_extents = Vector3(0.064, 0.024, 0.05)
			v.add_child(emitter)
			_ground.append(emitter)
		var fx := _ground[i]
		if mode != _mode:
			var tint: Color = [Color(0.65,0.56,0.43,0.61), Color(0.76,0.87,0.98,0.53),
				Color(0.38,0.52,0.2,0.75), Color(0.83,0.84,0.87,0.52)][mode]
			var gradient := Gradient.new()
			gradient.set_color(0, Color(tint, 0.0))
			gradient.add_point(0.09, tint)
			gradient.set_color(2, Color(tint, 0.0))
			fx.color_ramp = gradient
			fx.lifetime = [1.13, 0.54, 0.43, 1.32][mode]
			var size: float = [1.36, 0.82, 0.28, 1.78][mode]
			fx.scale_amount_max = size * (0.65 if v.two_wheel else 1.0)
			fx.scale_amount_min = fx.scale_amount_max * 0.39
			fx.spread = 21.0 if mode == SPRAY else 38.0
		fx.position = Vector3(side * float(axle["x"]), 0.16 + v._ground_dy, axle["z"])
		var lift: float = [0.58, -4.6, -7.5, 0.95][mode]
		fx.gravity = Vector3(wind.x * 0.38, lift, wind.y * 0.38)
		fx.direction = Vector3(side * (0.25 if mode == SMOKE else 0.42), 0.65, -1.0 if v.speed() < 0.0 else 1.0)
		fx.initial_velocity_max = 1.1 + k * (5.2 if mode == SPRAY else 2.2)
		fx.initial_velocity_min = fx.initial_velocity_max * 0.42
		var alpha := k
		if mode == SMOKE:
			alpha = slip * (0.54 + 0.46 * k)
		elif mode == SPRAY:
			alpha *= Atmosphere.wetness
		elif mode == DUST:
			alpha *= 1.0 - Atmosphere.wetness * 0.82
		fx.color = Color(1,1,1,alpha)
		fx.emitting = v.parts == null or v.parts.missing_wheels[2+i] == 0
	_mode = mode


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
		_exhaust = _build(v, 10, 0.8)
		_exhaust.position = Vector3(-v.width * 0.3, 0.3, v.length * 0.49)
		if v.two_wheel:
			_exhaust.position = Vector3(v.width * 0.2, v.cg_height * 0.7, v.length * 0.46)
		_exhaust.emission_box_extents = Vector3(0.03, 0.03, 0.03)
		_exhaust.direction = Vector3(0, 0.2, 1)
		_exhaust.spread = 20.0
		_exhaust.initial_velocity_min = 0.6
		_exhaust.initial_velocity_max = 1.4
		_exhaust.scale_amount_min = 0.3
		_exhaust.scale_amount_max = 0.6
		v.add_child(_exhaust)
	var ev := WindField.dir() * WindField.speed()
	_exhaust.gravity = Vector3(ev.x * 0.6, 0.4, ev.y * 0.6)
	var cold := clampf(Atmosphere.night * 0.6 + (1.0 if Atmosphere.hour < 7.0 else 0.0) * 0.2, 0.0, 0.7)
	var a := 0.18 + cold * 0.5 + (0.15 if _start_t > 0.0 else 0.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.8, 0.8, 0.82, a))
	grad.set_color(1, Color(0.8, 0.8, 0.82, 0.0))
	_exhaust.color_ramp = grad
	_exhaust.emitting = true


func _build(v: Vehicle, amount: int, life: float) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	fx.amount = amount
	fx.lifetime = life
	fx.local_coords = false
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fx.direction = Vector3.UP
	fx.spread = 50.0
	var curve := Curve.new()
	curve.max_value = 1.7
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.6))
	fx.scale_amount_curve = curve
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = ProcTex.puff()
	q.material = m
	fx.mesh = q
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.emitting = false
	return fx
