class_name WindField
extends Node

const LEVEL_NAMES := ["calm", "breeze", "windy", "storm"]
const BANDS := [Vector2(0.2, 1.2), Vector2(2.5, 5.0), Vector2(7.0, 11.0), Vector2(14.0, 21.0)]
const GUST_K := [0.25, 0.5, 0.7, 0.85]
const NORM_SPEED := 18.0
const AIR_K := 0.6
const ACTIVE_RADIUS := 90.0
const GUST_FREQ := 0.017
const FRONT_SPEED := 0.7
const REF_HEIGHT := 10.0
const ROUGHNESS := 0.3
const MAX_PROFILE := 1.6
const WALK_PUSH_MAX := 0.9

static var _dir := Vector2(0.83, 0.56).normalized()
static var _speed := 3.5
static var _level := 1
static var _gust := 0.4
static var _offset := Vector2.ZERO
static var _time := 0.0
static var _noise: FastNoiseLite
static var _noise_v: FastNoiseLite
static var _loose: Array[RigidBody3D] = []

var focus: Node3D
var rain_source: Atmosphere

var _rng := RandomNumberGenerator.new()
var _target_speed := 3.5
var _level_t := 0.0
var _wander_t := 0.0
var _veer := 0.0
var _hud: Hud


static func dir() -> Vector2:
	return _dir


static func speed() -> float:
	return _speed


static func gust() -> float:
	return _gust


static func level() -> int:
	return _level


static func level_name() -> String:
	return LEVEL_NAMES[_level]


static func front_at(x: float, z: float) -> float:
	_ensure_noise()
	var n := _noise.get_noise_2d(x - _offset.x, z - _offset.y)
	return clampf(0.5 + 0.9 * n, 0.0, 1.0)


static func height_profile(h: float) -> float:
	var hh := maxf(h, 0.6)
	return clampf(log(hh / ROUGHNESS) / log(REF_HEIGHT / ROUGHNESS), 0.35, MAX_PROFILE)


static func velocity_at(p: Vector3) -> Vector3:
	_ensure_noise()
	var g := front_at(p.x, p.z)
	var gk: float = GUST_K[_level]
	var m := lerpf(1.0 - gk * 0.5, 1.0 + gk * 0.9, g)
	var h := p.y - WorldChunk.ground_height(p.x, p.z)
	var s := _speed * m * height_profile(h)
	var v := Vector3(_dir.x * s, 0.0, _dir.y * s)
	v.y = _noise_v.get_noise_3d(p.x, p.z, _time * 7.0) * 0.14 * s
	return v


static func surface_wind(x: float, z: float) -> Vector2:
	var g := front_at(x, z)
	var gk: float = GUST_K[_level]
	return _dir * (_speed * lerpf(1.0 - gk * 0.5, 1.0 + gk * 0.9, g) * 0.75)


static func shader_norm() -> float:
	return clampf(_speed / NORM_SPEED, 0.0, 1.0)


static func drag_force(rel: Vector3, area: float) -> Vector3:
	return rel * (rel.length() * AIR_K * area)


static func register(body: RigidBody3D, area := 0.1, pressure_point := Vector3.ZERO) -> void:
	if body == null or body.has_meta(&"wind_area"):
		return
	body.set_meta(&"wind_area", area)
	if pressure_point != Vector3.ZERO:
		body.set_meta(&"wind_cp", pressure_point)
	_loose.append(body)


static func loose_count() -> int:
	return _loose.size()


static func walk_push(p: Vector3) -> Vector3:
	var k := clampf((_speed - 13.0) / 8.0, 0.0, 1.0)
	if k <= 0.0:
		return Vector3.ZERO
	var v := velocity_at(p)
	var push := Vector3(v.x, 0.0, v.z) * 0.05 * k
	return push.limit_length(WALK_PUSH_MAX)


static func crosswind_accel(p: Vector3, right: Vector3, mass: float, side_area: float) -> float:
	var v := velocity_at(p)
	var lateral := v.x * right.x + v.z * right.z
	return clampf(lateral * absf(lateral) * AIR_K * side_area / maxf(mass, 1.0), -2.5, 2.5)


static func reset_state() -> void:
	_dir = Vector2(0.83, 0.56).normalized()
	_speed = 3.5
	_level = 1
	_gust = 0.4
	_offset = Vector2.ZERO
	_time = 0.0
	_loose.clear()


static func _ensure_noise() -> void:
	if _noise != null:
		return
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = GUST_FREQ
	_noise.seed = 1207
	_noise_v = FastNoiseLite.new()
	_noise_v.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_v.frequency = 0.08
	_noise_v.seed = 441


func setup(f: Node3D, a: Atmosphere, h: Hud) -> void:
	focus = f
	rain_source = a
	_hud = h
	_rng.randomize()
	_ensure_noise()
	_dir = Vector2.from_angle(_rng.randf() * TAU)
	_level = 1
	_pick_target()
	_speed = _target_speed
	_push_globals()


func set_hud(h: Hud) -> void:
	_hud = h


func cycle_level() -> String:
	_level = (_level + 1) % 4
	_level_t = _rng.randf_range(150.0, 360.0)
	_pick_target()
	return "Wind: " + LEVEL_NAMES[_level]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("wind_cycle"):
		var msg := cycle_level()
		if _hud != null and is_instance_valid(_hud):
			_hud.toast(msg)


func _pick_target() -> void:
	var band: Vector2 = BANDS[_level]
	_target_speed = _rng.randf_range(band.x, band.y)


func _pick_level() -> void:
	var rain := 0.0
	if rain_source != null:
		rain = rain_source.rain
	var w := [0.34, 0.4, 0.2, 0.06]
	if rain > 0.3:
		w = [0.05, 0.28, 0.4, 0.27]
	if _level > 0:
		w[_level] *= 1.5
	var total := 0.0
	for x: float in w:
		total += x
	var r := _rng.randf() * total
	var next := 0
	for i in 4:
		r -= float(w[i])
		if r <= 0.0:
			next = i
			break
	if absi(next - _level) > 1:
		next = _level + signi(next - _level)
	_level = next


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_time += delta
	_level_t -= delta
	if _level_t <= 0.0:
		_level_t = _rng.randf_range(150.0, 400.0)
		_pick_level()
		_pick_target()
	_wander_t -= delta
	if _wander_t <= 0.0:
		_wander_t = _rng.randf_range(10.0, 25.0)
		_pick_target()
		_veer = _rng.randf_range(-0.012, 0.012)
	_dir = _dir.rotated(_veer * delta).normalized()
	_speed = move_toward(_speed, _target_speed, (1.0 + _speed * 0.15) * delta)
	_offset += _dir * (maxf(_speed, 0.8) * FRONT_SPEED * delta)
	if focus != null and is_instance_valid(focus):
		var fp := focus.global_position
		_gust = front_at(fp.x, fp.z)
	_push_globals()
	Prof.add(&"wind", t0)


func _push_globals() -> void:
	RenderingServer.global_shader_parameter_set(&"wind_dir", _dir)
	RenderingServer.global_shader_parameter_set(&"wind_speed", shader_norm())
	RenderingServer.global_shader_parameter_set(&"wind_mps", _speed)
	RenderingServer.global_shader_parameter_set(&"wind_offset", _offset)
	RenderingServer.global_shader_parameter_set(&"wind_gust", _gust)


func _physics_process(_delta: float) -> void:
	if _loose.is_empty():
		return
	var t0 := Prof.t()
	var c := Vector3.ZERO
	if focus != null and is_instance_valid(focus):
		c = focus.global_position
	var r2 := ACTIVE_RADIUS * ACTIVE_RADIUS
	var i := _loose.size() - 1
	while i >= 0:
		var b := _loose[i]
		if not is_instance_valid(b):
			_loose[i] = _loose[_loose.size() - 1]
			_loose.pop_back()
			i -= 1
			continue
		i -= 1
		if b.freeze or not b.is_inside_tree():
			continue
		var pos := b.global_position
		var dx := pos.x - c.x
		var dz := pos.z - c.z
		if dx * dx + dz * dz > r2:
			continue
		var rel := velocity_at(pos) - b.linear_velocity
		var f := drag_force(rel, float(b.get_meta(&"wind_area")))
		if b.sleeping and f.length() < b.mass * 9.81 * 0.35:
			continue
		if b.has_meta(&"wind_cp"):
			b.apply_force(f, b.global_transform.basis * (b.get_meta(&"wind_cp") as Vector3))
		else:
			b.apply_central_force(f)
	Prof.add(&"wind_loose", t0)
