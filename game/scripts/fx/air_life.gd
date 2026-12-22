class_name AirLife
extends Node3D

const REACH := 26.0

var motes: GPUParticles3D
var flies: GPUParticles3D
var leaves: GPUParticles3D
var _mote_mat: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	_mote_mat = _material(Color(1.0, 0.86, 0.56, 0.7))
	motes = _emitter(150, 7.0, 0.06, _mote_mat, Vector3(REACH, 2.6, REACH), 0.18)
	var glow := _material(Color(1.9, 2.8, 0.45, 0.95))
	glow.vertex_color_use_as_albedo = true
	flies = _emitter(70, 6.0, 0.15, glow, Vector3(REACH, 1.3, REACH), 0.45)
	var blink := Gradient.new()
	blink.offsets = PackedFloat32Array([0.0, 0.18, 0.28, 0.42, 0.56, 0.68, 0.84, 1.0])
	blink.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.05), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = blink
	(flies.process_material as ParticleProcessMaterial).color_ramp = ramp
	var leaf := _material(Color(0.86, 0.46, 0.14, 1.0))
	leaf.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	leaf.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves = _emitter(60, 9.0, 0.2, leaf, Vector3(REACH, 4.0, REACH), 0.5)
	var lm := leaves.process_material as ParticleProcessMaterial
	lm.gravity = Vector3(0.0, -0.55, 0.0)
	lm.particle_flag_rotate_y = true
	lm.angular_velocity_min = -140.0
	lm.angular_velocity_max = 140.0


func _material(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = tint
	return m


func _emitter(count: int, life: float, size: float, mat: Material, box: Vector3, speed: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.visibility_aabb = AABB(-box * 1.4 - Vector3.UP * 4.0, box * 2.8 + Vector3.UP * 8.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = Vector3(1.0, 0.25, 0.3)
	pm.spread = 180.0
	pm.initial_velocity_min = speed * 0.3
	pm.initial_velocity_max = speed
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.35
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.09
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	p.draw_pass_1 = q
	p.emitting = false
	add_child(p)
	return p


func _show(p: GPUParticles3D, k: float) -> void:
	var on := k > 0.03
	if p.emitting != on:
		p.emitting = on
	if on:
		p.amount_ratio = clampf(k, 0.05, 1.0)


func update(delta: float, focus: Vector3, warm: float, indoors: bool) -> void:
	visible = not indoors
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.2
	var ground := Terrain.height(focus.x, focus.z)
	global_position = Vector3(focus.x, ground, focus.z)
	motes.position.y = 2.6
	flies.position.y = 1.5
	leaves.position.y = 5.0
	var dry := 1.0 - clampf(Atmosphere.rain * 2.0 + Atmosphere.wetness * 0.5, 0.0, 1.0)
	var season := GameDate.season_index()
	var calm := 1.0 - smoothstep(6.0, 12.0, WindField.speed())
	_show(motes, warm * dry if season != GameDate.WINTER else 0.0)
	var warm_night := 1.0 if season == GameDate.SUMMER or (season == GameDate.SPRING and GameDate.month() == 5) else 0.0
	_show(flies, warm_night * smoothstep(0.55, 0.95, Atmosphere.night) * dry * calm * (1.0 - smoothstep(0.35, 0.8, Atmosphere.pollution)))
	_show(leaves, 0.35 + 0.65 * smoothstep(2.0, 9.0, WindField.speed()) if season == GameDate.AUTUMN else 0.0)
	var wind := WindField.dir() * minf(WindField.speed() * 0.12, 1.6)
	(motes.process_material as ParticleProcessMaterial).gravity = Vector3(wind.x, 0.02, wind.y) * 0.12
	(leaves.process_material as ParticleProcessMaterial).gravity = Vector3(wind.x, -0.55, wind.y)
