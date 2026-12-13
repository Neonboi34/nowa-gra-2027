class_name Atmosphere
extends Node3D

static var night := 0.0
var _window_pools_on := false
static var wetness := 0.0
static var rain := 0.0
static var hour := 9.0
static var lights_on := false

@export var day_minutes := 24.0
@export var start_hour := 9.0

var camera: Camera3D
var env: Environment
var sun: DirectionalLight3D
var raining := false

var _weather_t := 0.0
var _rng := RandomNumberGenerator.new()
var _rain_fx: GPUParticles3D
var _rain_mat: ParticleProcessMaterial

const SKY_DAY := Color(0.5, 0.52, 0.46)
const SKY_NIGHT := Color(0.04, 0.05, 0.09)
const AMB_DAY := Color(0.56, 0.64, 0.78)
const AMB_GOLD := Color(0.72, 0.6, 0.56)
const AMB_NIGHT := Color(0.2, 0.25, 0.4)
const SUN_DAY := Color(1.0, 0.85, 0.68)
const SUN_LOW := Color(1.0, 0.52, 0.27)
const MOON := Color(0.5, 0.58, 0.85)
const HAZE_DAY := Color(0.74, 0.68, 0.58)
const HAZE_NIGHT := Color(0.04, 0.05, 0.08)
const SUN_ENERGY := 1.0
const EXPOSURE := 1.0


func _ready() -> void:
	_rng.randomize()
	hour = start_hour
	_weather_t = _rng.randf_range(240.0, 480.0)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = EXPOSURE
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.88
	env.adjustment_contrast = 1.08
	env.fog_enabled = true
	env.fog_density = 0.0006
	env.fog_sky_affect = 0.0
	env.fog_light_energy = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	_make_rain()
	_apply(0.0)


func skip_hours(h: float) -> void:
	var total := hour + h
	GameDate.advance(int(floorf(total / 24.0)))
	hour = fposmod(total, 24.0)


func toggle_rain() -> void:
	raining = not raining
	_weather_t = _rng.randf_range(240.0, 600.0)


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]


func weather_text() -> String:
	if rain > 0.5:
		return "Rain"
	if rain > 0.05:
		return "Drizzle"
	if wetness > 0.2:
		return "Wet"
	return "Clear"


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_atmosphere_step(delta)
	Prof.add(&"atmosphere", t0)


func _atmosphere_step(delta: float) -> void:
	var prev_hour := hour
	hour = fposmod(hour + delta * 24.0 / (day_minutes * 60.0), 24.0)
	if hour < prev_hour:
		GameDate.advance()
	_weather_t -= delta
	if _weather_t <= 0.0:
		raining = _rng.randf() < (0.35 if not raining else 0.45)
		_weather_t = _rng.randf_range(180.0, 540.0)
	rain = move_toward(rain, 1.0 if raining else 0.0, delta / 25.0)
	if rain > 0.05:
		wetness = minf(1.0, wetness + delta * rain / 40.0)
	else:
		wetness = maxf(0.0, wetness - delta / 150.0)
	_apply(delta)


func _apply(_delta: float) -> void:
	var day_t := (hour - 6.0) / 12.0
	var elev := sin(day_t * PI)
	var light := clampf(elev * 2.2 + 0.25, 0.0, 1.0)
	night = 1.0 - smoothstep(0.0, 0.55, light)
	var overcast := rain * 0.6
	var low := 1.0 - smoothstep(0.0, 0.55, elev)
	var lk := 1.0 if Settings.look else 0.0
	var sun_e := lerpf(SUN_ENERGY, 1.4, lk) * smoothstep(0.0, 0.5, light) * (1.0 - overcast)
	var moon_e := 0.22 * night * (1.0 - overcast)
	if sun_e >= moon_e:
		var az := lerpf(-110.0, 110.0, clampf(day_t, 0.0, 1.0))
		sun.rotation_degrees = Vector3(-lerpf(14.0, 62.0, clampf(elev, 0.0, 1.0)), az, 0.0)
		sun.light_color = SUN_DAY.lerp(SUN_LOW, low * 0.95)
		sun.light_energy = sun_e
	else:
		sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
		sun.light_color = MOON
		sun.light_energy = moon_e
	sun.shadow_enabled = sun.light_energy > 0.05
	var amb := AMB_DAY.lerp(Color(0.5, 0.6, 0.82), lk).lerp(AMB_GOLD, low * 0.4).lerp(AMB_NIGHT, night)
	amb = amb.lerp(Color(0.52, 0.55, 0.6), overcast * (1.0 - night))
	env.ambient_light_color = amb
	env.ambient_light_energy = lerpf(lerpf(0.42, 0.32, lk), 0.28, night) + overcast * 0.2 * (1.0 - night)
	var sky := SKY_DAY.lerp(SKY_NIGHT, night).lerp(Color(0.34, 0.35, 0.36), overcast * (1.0 - night))
	env.background_color = sky
	env.adjustment_saturation = lerpf(lerpf(0.88, 1.08, lk), lerpf(0.7, 0.85, lk), maxf(night * 0.6, overcast))
	env.adjustment_contrast = lerpf(1.08, 1.15, lk)
	var haze := HAZE_DAY.lerp(Color(0.6, 0.62, 0.64), overcast).lerp(HAZE_NIGHT, night)
	env.fog_light_color = haze
	env.fog_density = lerpf(0.0006, 0.0011, overcast * (1.0 - night))
	var want_lights := night > 0.2
	if want_lights != lights_on:
		lights_on = want_lights
		for n in get_tree().get_nodes_in_group("light_pools"):
			(n as Node3D).visible = lights_on
	var window_pools_on := night > 0.15
	if window_pools_on != _window_pools_on:
		_window_pools_on = window_pools_on
		for pool: MeshInstance3D in get_tree().get_nodes_in_group("window_light_pools"):
			pool.visible = window_pools_on
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("wetness", wetness)
	RenderingServer.global_shader_parameter_set("rain", rain)
	if _rain_fx:
		_rain_fx.emitting = rain > 0.03
		_rain_fx.amount_ratio = clampf(rain, 0.05, 1.0)
		if camera:
			var cp := camera.global_position
			if camera is TopDownCamera:
				var fp := (camera as TopDownCamera).focus_point()
				cp = Vector3(fp.x, cp.y, fp.z)
			_rain_fx.global_position = Vector3(cp.x, maxf(cp.y - 4.0, 8.0), cp.z)


func _make_rain() -> void:
	_rain_fx = GPUParticles3D.new()
	_rain_fx.amount = 3500
	_rain_fx.lifetime = 1.1
	_rain_fx.visibility_aabb = AABB(Vector3(-90, -120, -60), Vector3(180, 130, 120))
	_rain_fx.local_coords = false
	_rain_mat = ParticleProcessMaterial.new()
	_rain_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_mat.emission_box_extents = Vector3(75, 2, 48)
	_rain_mat.direction = Vector3(0.12, -1, 0.05)
	_rain_mat.spread = 2.0
	_rain_mat.initial_velocity_min = 38.0
	_rain_mat.initial_velocity_max = 46.0
	_rain_mat.gravity = Vector3.ZERO
	_rain_mat.particle_flag_align_y = true
	_rain_fx.process_material = _rain_mat
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 1.3)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.78, 0.84, 0.95, 0.32)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	q.material = m
	_rain_fx.draw_pass_1 = q
	_rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_fx.emitting = false
	add_child(_rain_fx)
