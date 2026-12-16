class_name CloudLayer
extends Node3D

const BASE := 240.0
const WIND_K := 1.5
const SHADOW_STRENGTH := 0.26
const SUN_DIP := 0.2
const PLANE_SIZE := 3600.0
const SHOW_ABOVE := 20.0
const FULL_ABOVE := 110.0

static var _cover := 0.4
static var _offset := Vector2.ZERO
static var _sun_factor := 1.0
static var _shadow_k := 0.0

var camera: Camera3D
var atmosphere: Atmosphere
var focus: Node3D

var _shadow_mat: ShaderMaterial
var _shadow: MeshInstance3D
var _plane: MeshInstance3D
var _plane_mat: ShaderMaterial
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _seed_phase := 0.0


static func coverage() -> float:
	return _cover


static func cloud_base() -> float:
	return BASE


static func sun_factor() -> float:
	return _sun_factor


static func offset() -> Vector2:
	return _offset


static func density_at(xz: Vector2, cover := -1.0) -> float:
	var c := _cover if cover < 0.0 else cover
	var thr := lerpf(0.78, 0.3, clampf(c, 0.0, 1.0))
	return smoothstep(thr, thr + 0.16, _field(xz))


static func _fract(x: float) -> float:
	return x - floorf(x)


static func _hash(p: Vector2) -> float:
	var a := _fract(p.x * 0.1031)
	var b := _fract(p.y * 0.1031)
	var c := _fract(p.x * 0.1031)
	var d := a * (b + 33.33) + b * (c + 33.33) + c * (a + 33.33)
	var a2 := a + d
	var b2 := b + d
	var c2 := c + d
	return _fract((a2 + b2) * c2)


static func _vnoise(p: Vector2) -> float:
	var ix := floorf(p.x)
	var iy := floorf(p.y)
	var fx := p.x - ix
	var fy := p.y - iy
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var x0 := fposmod(ix, 256.0)
	var y0 := fposmod(iy, 256.0)
	var x1 := fposmod(ix + 1.0, 256.0)
	var y1 := fposmod(iy + 1.0, 256.0)
	var a := _hash(Vector2(x0, y0))
	var b := _hash(Vector2(x1, y0))
	var c := _hash(Vector2(x0, y1))
	var d := _hash(Vector2(x1, y1))
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


static func _field(xz: Vector2) -> float:
	var q := (xz - _offset) * 0.0032
	return _vnoise(q) * 0.52 + _vnoise(q * 2.17 + Vector2(11.3, 5.9)) * 0.3 + _vnoise(q * 4.6 + Vector2(3.1, 17.7)) * 0.18


static func reset_state() -> void:
	_cover = 0.4
	_offset = Vector2.ZERO
	_sun_factor = 1.0
	_shadow_k = 0.0


func setup(cam: Camera3D, atm: Atmosphere, f: Node3D) -> void:
	camera = cam
	atmosphere = atm
	focus = f
	_rng.randomize()
	_seed_phase = _rng.randf() * 100.0
	_cover = _target_cover()
	_build_shadow()
	_build_plane()
	_push_globals()


func _build_shadow() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = load("res://shaders/cloud_shadow.gdshader") as Shader
	_shadow_mat.render_priority = -100
	_shadow = MeshInstance3D.new()
	_shadow.name = "CloudShadow"
	_shadow.mesh = quad
	_shadow.material_override = _shadow_mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.extra_cull_margin = 16384.0
	_shadow.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	_shadow.position = Vector3(0, 0, -1)
	_shadow.visible = false
	camera.add_child(_shadow)


func _build_plane() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(PLANE_SIZE, PLANE_SIZE)
	_plane_mat = ShaderMaterial.new()
	_plane_mat.shader = load("res://shaders/cloud_plane.gdshader") as Shader
	_plane_mat.render_priority = 5
	_plane = MeshInstance3D.new()
	_plane.name = "CloudPlane"
	_plane.mesh = pm
	_plane.material_override = _plane_mat
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plane.extra_cull_margin = 2000.0
	_plane.top_level = true
	_plane.visible = false
	add_child(_plane)


func _target_cover() -> float:
	var t := _t * 0.02 + _seed_phase
	var base := 0.42 + 0.22 * sin(t * 0.37) + 0.12 * sin(t * 1.13 + 1.0)
	base = clampf(base, 0.12, 0.72)
	var rain := Atmosphere.rain
	var storm := clampf(float(WindField.level() - 1) * 0.08, 0.0, 0.16)
	return clampf(lerpf(base + storm, 0.97, clampf(maxf(rain, Atmosphere.gloom) * 1.3, 0.0, 1.0)), 0.05, 0.98)


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_t += delta
	var want := _target_cover()
	_cover = move_toward(_cover, want, delta * 0.03)
	var s := maxf(WindField.speed(), 1.0) * WIND_K
	_offset += WindField.dir() * s * delta
	var day := 1.0 - clampf(Atmosphere.night, 0.0, 1.0)
	var rain := clampf(Atmosphere.rain, 0.0, 1.0)
	_shadow_k = SHADOW_STRENGTH * day * day * (1.0 - 0.45 * rain)
	var sun_dir := Vector3(0.3, -0.8, 0.3)
	if atmosphere != null and atmosphere.sun != null:
		sun_dir = -atmosphere.sun.global_transform.basis.z
	var slant := Vector2(sun_dir.x, sun_dir.z) / maxf(-sun_dir.y, 0.25)
	if focus != null and is_instance_valid(focus):
		var fp := focus.global_position
		var d := density_at(Vector2(fp.x, fp.z) - slant * maxf(BASE - fp.y, 0.0))
		_sun_factor = lerpf(_sun_factor, 1.0 - SUN_DIP * d * day, 1.0 - exp(-delta * 3.0))
	_push_globals()
	_update_shadow(slant)
	_update_plane(slant)
	Prof.add(&"clouds", t0)


func _push_globals() -> void:
	RenderingServer.global_shader_parameter_set(&"cloud_cover", _cover)
	RenderingServer.global_shader_parameter_set(&"cloud_offset", _offset)


func _update_shadow(slant: Vector2) -> void:
	var on := _shadow_k > 0.004
	_shadow.visible = on
	if not on:
		return
	_shadow_mat.set_shader_parameter(&"strength", _shadow_k)
	_shadow_mat.set_shader_parameter(&"base_h", BASE)
	_shadow_mat.set_shader_parameter(&"slant", slant)


func _update_plane(slant: Vector2) -> void:
	if camera == null or not is_instance_valid(camera):
		_plane.visible = false
		return
	var cp := camera.global_position
	var vis := smoothstep(BASE + SHOW_ABOVE, BASE + FULL_ABOVE, cp.y)
	_plane.visible = vis > 0.01
	if not _plane.visible:
		return
	var fp := cp + (-camera.global_transform.basis.z) * 100.0
	if focus != null and is_instance_valid(focus):
		fp = focus.global_position
	if camera is TopDownCamera:
		fp = (camera as TopDownCamera).focus_point()
	_plane.global_position = Vector3(snappedf(fp.x, 100.0), BASE, snappedf(fp.z, 100.0))
	var s := (cp.y - BASE) / maxf(cp.y - fp.y, 1.0)
	var hole := Vector2(cp.x, cp.z) + Vector2(fp.x - cp.x, fp.z - cp.z) * s
	_plane_mat.set_shader_parameter(&"visibility", vis)
	_plane_mat.set_shader_parameter(&"hole", hole)
	_plane_mat.set_shader_parameter(&"hole_r", 50.0 + (cp.y - BASE) * 0.55)
	_plane_mat.set_shader_parameter(&"centre", Vector2(fp.x, fp.z))
	_plane_mat.set_shader_parameter(&"sun_xz", -slant.normalized() if slant.length() > 0.01 else Vector2(0.5, 0.5))
