class_name VehicleFx
extends RefCounted

const RANGE_SQ := 3600.0

var _ground: CPUParticles3D
var _exhaust: CPUParticles3D
var _mode := -1
var _start_t := 0.0
var _had_driver := false
var _timer := 0.0


func stop() -> void:
	if _ground:
		_ground.emitting = false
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
	var s := v.surface_name
	if s == "asphalt":
		if Atmosphere.wetness > 0.35 and Atmosphere.rain > 0.1 and spd > 6.0:
			return 1
		return -1
	var spinning := v.sliding > 0.25 or (v.throttle > 0.8 and spd < 8.0)
	if s == "grass" or s == "forest":
		return 2 if spinning and spd > 1.0 else -1
	return 0 if spd > 2.5 else -1


func _update_ground(v: Vehicle) -> void:
	var spd := absf(v.speed())
	var mode := _ground_mode(v, spd)
	if v.roll.wheels_down == 0 or v.freeze:
		mode = -1
	if mode < 0:
		if _ground:
			_ground.emitting = false
		return
	if _ground == null:
		_ground = _build(v, 18, 0.9)
		_ground.position = Vector3(0, 0.15, v.cg_to_rear)
		_ground.emission_box_extents = Vector3(maxf(v.track * 0.5, 0.15), 0.05, 0.15)
		v.add_child(_ground)
	var small := 0.6 if v.two_wheel else 1.0
	var k := clampf(spd / 20.0, 0.2, 1.0)
	if mode != _mode:
		_mode = mode
		var grad := Gradient.new()
		var c := Color(0.62, 0.52, 0.38, 0.5)
		if mode == 1:
			c = Color(0.85, 0.9, 0.95, 0.4)
		elif mode == 2:
			c = Color(0.3, 0.45, 0.18, 0.7)
		grad.set_color(0, c)
		grad.set_color(1, Color(c.r, c.g, c.b, 0.0))
		_ground.color_ramp = grad
		_ground.lifetime = 0.5 if mode == 2 else (0.6 if mode == 1 else 1.1)
		_ground.scale_amount_min = (0.25 if mode == 2 else 0.6) * small
		_ground.scale_amount_max = (0.45 if mode == 2 else 1.4) * small
	var wv := WindField.dir() * WindField.speed()
	var drift := Vector3(wv.x, 0.0, wv.y) * 0.5
	_ground.gravity = Vector3(drift.x, -3.0 if mode == 2 else 0.5, drift.z)
	_ground.color = Color(1.0, 1.0, 1.0, k)
	_ground.initial_velocity_min = 0.3 + k
	_ground.initial_velocity_max = 0.8 + 2.0 * k
	_ground.emitting = true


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
		_exhaust.position = Vector3(-v.width * 0.3, 0.3, v.cg_to_rear + 0.15)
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
