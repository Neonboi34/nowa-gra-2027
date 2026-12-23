class_name Atmosphere
extends Node3D

static var night := 0.0
var _window_pools_on := false
static var wetness := 0.0
static var rain := 0.0
static var gloom := 0.0
static var hour := 9.0
static var lights_on := false
static var pollution := 0.0

@export var day_minutes := 24.0
@export var start_hour := 9.0

var camera: Camera3D
var env: Environment
var sun: DirectionalLight3D
var raining := false
var gloomy := false
var indoors := false
var air: AirLife

var _weather_t := 0.0
var _places: TrafficMix
var _poll_t := 0.0
var _poll_goal := 0.0
var _rng := RandomNumberGenerator.new()
var _rain_fx: GPUParticles3D
var _rain_mat: ParticleProcessMaterial

const MOON := Color(0.5, 0.66, 1.0)
const MOON_ENERGY := 0.42
const FOG_BASE := 0.0006
const EXPOSURE := 1.0
const SHADOW_STEP := 24.0

static var grade_lift := Color(0.0, 0.0, 0.0)
static var grade_gain := Color(1.0, 1.0, 1.0)
static var grade_gamma := 1.0
static var grade_green := 1.0
static var grade_curve := 0.0
static var split_light := Color(1.0, 1.0, 1.0)
static var split_shade := Color(0.5, 0.5, 0.5)
static var split_k := 0.0
static var halation := 0.0

var _shadow_max := 160.0
var _style_rev := -1
var _style_sat := 1.0
var _style_con := 1.0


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
	env.fog_enabled = true
	env.fog_density = FOG_BASE
	env.fog_sky_affect = 0.0
	env.fog_light_energy = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.3
	env.ssao_intensity = 1.5
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.9
	env.ssao_light_affect = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = _shadow_max
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.5
	sun.shadow_blur = 1.0
	sun.light_angular_distance = 0.0
	add_child(sun)
	_make_rain()
	air = AirLife.new()
	add_child(air)
	_apply(0.0)


func setup_places(region: Dictionary) -> void:
	_places = TrafficMix.new()
	_places.setup(region)
	snap_pollution()


func pollution_target() -> float:
	if _places == null or camera == null:
		return 0.0
	var p := camera.global_position
	if camera is TopDownCamera:
		p = (camera as TopDownCamera).focus_point()
	return _places.glow_at(Vector2(p.x, p.z))


func snap_pollution() -> void:
	pollution = pollution_target()
	_poll_t = 0.0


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
	_poll_t -= delta
	if _poll_t <= 0.0:
		_poll_t = 0.3
		_poll_goal = pollution_target()
	pollution = move_toward(pollution, _poll_goal, delta * 0.35)
	_weather_t -= delta
	if _weather_t <= 0.0:
		raining = _rng.randf() < (0.35 if not raining else 0.45)
		gloomy = not raining and _rng.randf() < 0.3
		_weather_t = _rng.randf_range(180.0, 540.0)
	gloom = move_toward(gloom, 1.0 if gloomy else 0.0, delta / 25.0)
	rain = move_toward(rain, 1.0 if raining else 0.0, delta / 25.0)
	if rain > 0.05:
		wetness = minf(1.0, wetness + delta * rain / 40.0)
	else:
		wetness = maxf(0.0, wetness - delta / 150.0)
	_apply(delta)
	if camera is TopDownCamera:
		air.update(delta, (camera as TopDownCamera).focus_point(), AtmosphereGrade.sun_warm(hour), indoors)


func _apply_style() -> void:
	_style_rev = LookStyle.rev
	var p := LookStyle.params(LookStyle.current)
	env.ssao_radius = float(p["ssao_radius"])
	env.ssao_intensity = float(p["ssao_intensity"])
	env.ssao_power = float(p["ssao_power"])
	env.ssao_light_affect = float(p["ssao_light_affect"])
	env.glow_intensity = float(p["glow"])
	env.tonemap_exposure = EXPOSURE * float(p["exposure"])
	sun.shadow_blur = float(p["shadow_blur"])
	_style_sat = float(p["env_sat"])
	_style_con = float(p["env_con"])


const SKY_STEP: Array[float] = [0.002, 0.01, 0.01, 0.01, 0.01, 0.004, 0.0, 0.0, 0.0, 0.0, 0.0]
var _sky := PackedFloat64Array()


func _sky_moved() -> bool:
	var now := PackedFloat64Array([hour, rain, gloom, pollution, wetness, CloudLayer.sun_factor(), _shadow_max,
		GameDate.day, float(Settings.look), float(Settings.sun_beams), float(indoors)])
	if _sky.size() == now.size():
		var moved := false
		for i in now.size():
			if absf(now[i] - _sky[i]) > SKY_STEP[i]:
				moved = true
				break
		if not moved:
			return false
	_sky = now
	return true


func _apply(delta: float) -> void:
	_update_shadow_range()
	if _style_rev != LookStyle.rev:
		_apply_style()
		_sky.clear()
	if _sky_moved() or delta == 0.0:
		_apply_sky()
	if _rain_fx:
		_follow_rain()


func _follow_rain() -> void:
	var wet := rain > 0.03
	if _rain_fx.emitting != wet:
		_rain_fx.emitting = wet
	if not wet:
		return
	var rw := WindField.dir() * minf(WindField.speed() * 0.9, 22.0)
	_rain_mat.direction = Vector3(rw.x, -44.0, rw.y).normalized()
	_rain_fx.amount_ratio = clampf(rain, 0.05, 1.0)
	if camera:
		var cp := camera.global_position
		if camera is TopDownCamera:
			var fp := (camera as TopDownCamera).focus_point()
			cp = Vector3(fp.x, cp.y, fp.z)
		_rain_fx.global_position = Vector3(cp.x, maxf(cp.y - 4.0, 8.0), cp.z)


func _apply_sky() -> void:
	var day_t := (hour - 6.0) / 12.0
	var elev := sin(day_t * PI)
	var light := clampf(elev * 2.2 + 0.25, 0.0, 1.0)
	night = 1.0 - smoothstep(0.0, 0.55, light)
	var overcast := maxf(rain * 0.7, gloom * 0.75)
	var lk := 1.0 if Settings.look else 0.0
	var g := DayMood.apply(AtmosphereGrade.sample(hour), hour, GameDate.day)
	var depth := AtmosphereGrade.night_depth(hour)
	var warm := AtmosphereGrade.sun_warm(hour)
	g = AtmosphereGrade.place_glow(g, depth, pollution * night)
	var sun_e := float(g[AtmosphereGrade.K.SUN_ENERGY]) * lerpf(0.72, 1.0, lk) * (1.0 - overcast * 0.9) * CloudLayer.sun_factor()
	var moon_e := MOON_ENERGY * night * (1.0 - overcast * 0.7) * (1.0 - warm) * lerpf(1.0, 0.55, depth * (1.0 - pollution))
	if sun_e >= moon_e:
		var az := lerpf(-100.0, 100.0, clampf(day_t, 0.0, 1.0))
		sun.rotation_degrees = Vector3(-AtmosphereGrade.sun_pitch(hour, elev), az, 0.0)
		sun.light_color = g[AtmosphereGrade.K.SUN_COLOR]
		sun.light_energy = sun_e
	else:
		sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
		sun.light_color = MOON
		sun.light_energy = moon_e
	sun.shadow_enabled = sun.light_energy > 0.05
	sun.shadow_opacity = lerpf(0.92, 0.5, clampf(overcast * 1.2, 0.0, 1.0))
	var day := 1.0 - night
	var amb: Color = g[AtmosphereGrade.K.AMB_COLOR]
	amb = amb.lerp(Color(0.52, 0.57, 0.66), overcast * day)
	env.ambient_light_color = amb
	var amb_e := float(g[AtmosphereGrade.K.AMB_ENERGY]) * lerpf(1.3, 1.0, lk)
	env.ambient_light_energy = amb_e * (1.0 + overcast * 0.35 * day + gloom * 0.3 * day)
	var haze: Color = g[AtmosphereGrade.K.HAZE_COLOR]
	var hl := haze.get_luminance()
	haze = haze.lerp(Color(hl * 0.96, hl, hl * 1.06), overcast)
	env.fog_light_color = haze
	env.background_color = haze * lerpf(0.7, 1.0, night)
	var mist := float(g[AtmosphereGrade.K.HAZE_K])
	mist = lerpf(mist, 1.0 + (mist - 1.0) * 0.3, minf(overcast * 1.4, 1.0))
	env.fog_density = FOG_BASE * mist * (1.0 + rain * 0.7 * 3.2 + gloom * 0.5)
	env.adjustment_saturation = float(g[AtmosphereGrade.K.SAT]) * (1.0 - 0.36 * overcast) * _style_sat
	env.adjustment_contrast = (1.0 + (float(g[AtmosphereGrade.K.CON]) - 1.0) * (1.0 - 0.5 * overcast)) * _style_con
	grade_lift = g[AtmosphereGrade.K.LIFT]
	grade_gain = g[AtmosphereGrade.K.GAIN]
	grade_gamma = float(g[AtmosphereGrade.K.GAMMA]) * (1.0 + 0.04 * overcast)
	grade_green = float(g[AtmosphereGrade.K.GREEN]) * (1.0 - 0.1 * overcast) if night < 0.9 else 1.0
	grade_curve = float(g[AtmosphereGrade.K.CURVE]) * (1.0 - 0.5 * overcast)
	split_light = DayMood.split_light(hour, GameDate.day)
	split_shade = DayMood.split_shade(hour, GameDate.day)
	split_k = DayMood.split_amount(hour) * (1.0 - 0.65 * overcast)
	halation = lerpf(0.16, 0.34, maxf(warm, night)) * (1.0 - 0.3 * overcast)
	_update_beams(warm, overcast, g[AtmosphereGrade.K.SUN_COLOR])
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
	var glow_a := warm * (1.0 - overcast * 0.85) * clampf(sun_e * 1.2, 0.0, 1.0)
	var glow_c: Color = g[AtmosphereGrade.K.SUN_COLOR]
	RenderingServer.global_shader_parameter_set("sun_glow", Vector4(glow_c.r, glow_c.g, glow_c.b, glow_a))
	RenderingServer.global_shader_parameter_set("sun_dir", sun.global_transform.basis.z)
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("wetness", wetness)
	RenderingServer.global_shader_parameter_set("rain", rain)


func _update_beams(warm: float, overcast: float, tint: Color) -> void:
	var misty := DayMood.mist(GameDate.day, hour)
	var k := maxf(warm, misty) * (1.0 - overcast)
	var on := k > 0.04 and Settings.sun_beams and not indoors
	if env.volumetric_fog_enabled != on:
		env.volumetric_fog_enabled = on
	if not on:
		return
	env.volumetric_fog_density = 0.0035 * k + 0.004 * misty
	env.volumetric_fog_albedo = Color(1.0, 0.94, 0.88)
	env.volumetric_fog_emission = tint
	env.volumetric_fog_emission_energy = 0.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_length = clampf(_shadow_max * 0.8, 64.0, 220.0)
	env.volumetric_fog_detail_spread = 1.4
	env.volumetric_fog_temporal_reprojection_enabled = true


func _update_shadow_range() -> void:
	if camera == null:
		return
	var dist := 100.0
	if camera is TopDownCamera:
		var tc := camera as TopDownCamera
		dist = camera.global_position.distance_to(tc.focus_point())
	var want := clampf(ceilf((dist * 1.7 + 40.0) / SHADOW_STEP) * SHADOW_STEP, 120.0, 420.0)
	if want > _shadow_max or want < _shadow_max - SHADOW_STEP * 1.5:
		_shadow_max = want
		sun.directional_shadow_max_distance = want


func set_indoors(on: bool) -> void:
	indoors = on
	CharMesh.set_inside(on)
	sun.visible = not on
	if _rain_fx != null:
		_rain_fx.visible = not on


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
