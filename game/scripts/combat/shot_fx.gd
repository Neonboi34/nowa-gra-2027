extends Node3D

const LIGHTS := 3
const LIGHT_ENERGY := 15.0
const LIGHT_TIME := 0.13
const BRASS_COUNT := 12
const BRASS_LIFE := 9.0
const FLASH_FRAMES := 3
const HIT_STOP := 0.045

static var stopping := false

var lights: Array[OmniLight3D] = []
var _light_t := PackedFloat32Array()
var _next_light := 0
var _flash: MeshInstance3D
var _flash_frames := 0
var _flash_at := Callable()
var _flash_roll := 0.0
var _flash_size := 1.0
var _pools: Dictionary = {}
var _used: Dictionary = {}
var _brass: Array[Dictionary] = []
var _next_brass := 0
var _barrel: CPUParticles3D
var _barrel_t := 0.0
var _barrel_at := Callable()
var _rng := RandomNumberGenerator.new()
var _puff_mats: Dictionary = {}


func _ready() -> void:
	process_priority = 10
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.randomize()
	_light_t.resize(LIGHTS)
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.72, 0.4)
		light.omni_range = 14.0
		light.omni_attenuation = 1.3
		light.shadow_enabled = true
		light.visible = false
		add_child(light)
		lights.append(light)
	_flash = MeshInstance3D.new()
	_flash.mesh = _flash_mesh()
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)
	var round_mesh := CylinderMesh.new()
	round_mesh.top_radius = 0.022
	round_mesh.bottom_radius = 0.026
	round_mesh.height = 0.13
	round_mesh.radial_segments = 8
	var brass := StandardMaterial3D.new()
	brass.albedo_color = RifleMesh.BRASS
	brass.metallic = 0.7
	brass.roughness = 0.25
	brass.emission_enabled = true
	brass.emission = Color(0.16, 0.1, 0.03)
	round_mesh.material = brass
	for i in BRASS_COUNT:
		var mi := MeshInstance3D.new()
		mi.mesh = round_mesh
		mi.visible = false
		add_child(mi)
		_brass.append({"node": mi, "vel": Vector3.ZERO, "life": 0.0, "roll": 0.0, "yaw": 0.0, "rang": false})
	_barrel = _particles(16, 0.9, Color(0.75, 0.75, 0.74, 0.3), 0.16, 0.4, 0.8, 14.0, Vector3(0, 0.5, 0))
	_barrel.one_shot = false
	_barrel.explosiveness = 0.0
	_barrel.emitting = false


func _flash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var core := Color(1.0, 0.96, 0.82, 1.0)
	var mid := Color(1.0, 0.68, 0.22, 0.85)
	var edge := Color(1.0, 0.32, 0.05, 0.0)
	var tri := func(a: Vector3, ca: Color, b: Vector3, cb: Color, c: Vector3, cc: Color) -> void:
		st.set_color(ca)
		st.add_vertex(a)
		st.set_color(cb)
		st.add_vertex(b)
		st.set_color(cc)
		st.add_vertex(c)
	for i in 7:
		var a := TAU * i / 7.0
		var reach := 0.75 if i % 2 == 0 else 0.48
		var tip := Vector3(cos(a) * reach, sin(a) * reach, -0.18)
		var side := Vector3(-sin(a), cos(a), 0.0) * 0.13
		tri.call(side, mid, tip, edge, -side, mid)
		tri.call(side, core, -side, core, Vector3(0, 0, -0.16), core)
	for blade: Vector3 in [Vector3.UP, Vector3.RIGHT]:
		for tip: Vector3 in [Vector3(0, 0, -1.15), blade * 0.55 + Vector3(0, 0, -0.55), blade * -0.55 + Vector3(0, 0, -0.55),
				blade * 0.38 + Vector3(0, 0, -0.05), blade * -0.38 + Vector3(0, 0, -0.05)]:
			var side := tip.cross(blade.cross(Vector3.BACK)).normalized() * 0.11
			var root := Vector3(0, 0, -0.14)
			tri.call(root + side, mid, tip, edge, root - side, mid)
			tri.call(Vector3.ZERO, core, root + side, mid, root - side, mid)
	for i in 8:
		var a0 := TAU * i / 8.0
		var a1 := TAU * (i + 1) / 8.0
		var r0 := Vector3(cos(a0), sin(a0), 0.0) * 0.23
		var r1 := Vector3(cos(a1), sin(a1), 0.0) * 0.23
		var mid_z := Vector3(0, 0, -0.45)
		tri.call(Vector3.ZERO, core, r0 + mid_z, mid, r1 + mid_z, mid)
		tri.call(r0 + mid_z, mid, Vector3(0, 0, -1.55), edge, r1 + mid_z, mid)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.5, 1.4, 1.3, 1.0)
	st.set_material(m)
	return st.commit()


func _particles(amount: int, life: float, col: Color, size: float, vmin: float, vmax: float, spread: float, gravity: Vector3) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	fx.emitting = false
	fx.one_shot = true
	fx.explosiveness = 0.95
	fx.amount = amount
	fx.lifetime = life
	fx.spread = spread
	fx.initial_velocity_min = vmin
	fx.initial_velocity_max = vmax
	fx.damping_min = vmax * 1.4
	fx.damping_max = vmax * 2.0
	fx.gravity = gravity
	fx.scale_amount_min = size * 0.6
	fx.scale_amount_max = size * 1.5
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(0.3, 0.85))
	grow.add_point(Vector2(1.0, 1.0))
	fx.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, col)
	fade.set_color(1, Color(col, 0.0))
	fx.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = ProcTex.puff()
	q.material = m
	fx.mesh = q
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fx)
	return fx


func _make(kind: String) -> CPUParticles3D:
	match kind:
		"smoke":
			return _particles(20, 1.5, Color(0.72, 0.7, 0.68, 0.5), 0.75, 1.0, 7.0, 18.0, Vector3(0, 0.45, 0))
		"dust":
			return _particles(18, 1.1, Color(0.62, 0.55, 0.43, 0.55), 0.7, 1.5, 4.5, 85.0, Vector3(0, -0.6, 0))
		"wall":
			return _particles(14, 0.9, Color(0.82, 0.78, 0.7, 0.85), 0.45, 1.0, 5.0, 45.0, Vector3(0, -1.5, 0))
		"spark":
			return _particles(18, 0.35, Color(1.0, 0.8, 0.35, 1.0), 0.13, 4.0, 11.0, 55.0, Vector3(0, -9.0, 0))
		_:
			return _particles(14, 0.6, Color(0.55, 0.38, 0.2, 1.0), 0.17, 2.0, 6.0, 60.0, Vector3(0, -9.0, 0))


func puff(kind: String, at: Vector3, dir: Vector3) -> void:
	if not _pools.has(kind):
		_pools[kind] = []
		_used[kind] = 0
	var pool: Array = _pools[kind]
	if pool.size() < 3:
		pool.append(_make(kind))
	var fx: CPUParticles3D = pool[int(_used[kind]) % pool.size()]
	_used[kind] = int(_used[kind]) + 1
	fx.global_position = at
	fx.direction = dir.normalized()
	fx.restart()
	fx.emitting = true


func flash_position() -> Vector3:
	return _flash.global_position


func flashing() -> bool:
	return _flash.visible


func _place_flash(at: Vector3, dir: Vector3) -> void:
	_flash.global_transform = Transform3D(Basis.looking_at(dir.normalized()) * Basis(Vector3.BACK, _flash_roll), at)
	_flash.scale = Vector3.ONE * _flash_size


func shot(muzzle: Vector3, dir: Vector3, barrel: Callable = Callable(), follow: Callable = Callable()) -> void:
	var i := _next_light
	_next_light = (_next_light + 1) % LIGHTS
	lights[i].global_position = muzzle + dir * 0.5 + Vector3(0, 0.15, 0)
	lights[i].light_energy = LIGHT_ENERGY
	lights[i].visible = true
	_light_t[i] = LIGHT_TIME
	_flash_at = follow
	_flash_roll = _rng.randf() * TAU
	_flash_size = _rng.randf_range(0.95, 1.2)
	_place_flash(muzzle, dir)
	_flash.visible = true
	_flash_frames = FLASH_FRAMES
	puff("smoke", muzzle + dir * 0.35, dir)
	var ground := InteriorState.ground(muzzle.x + dir.x, muzzle.z + dir.z)
	puff("dust", Vector3(muzzle.x + dir.x * 0.6, ground + 0.12, muzzle.z + dir.z * 0.6), Vector3(dir.x, 0.35, dir.z))
	_barrel_at = barrel
	_barrel_t = 1.4 if barrel.is_valid() else 0.0


func eject(at: Vector3, right: Vector3) -> void:
	var b: Dictionary = _brass[_next_brass]
	_next_brass = (_next_brass + 1) % BRASS_COUNT
	var node: MeshInstance3D = b["node"]
	node.visible = true
	node.global_position = at
	b["vel"] = right * _rng.randf_range(1.6, 2.4) + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(2.2, 3.0), _rng.randf_range(-0.4, 0.4))
	b["life"] = BRASS_LIFE
	b["yaw"] = _rng.randf() * TAU
	b["roll"] = 0.0
	b["rang"] = false


func brass_alive() -> int:
	var n := 0
	for b in _brass:
		if float(b["life"]) > 0.0:
			n += 1
	return n


func hit_stop() -> void:
	if stopping or not is_inside_tree():
		return
	stopping = true
	var before := Engine.time_scale
	Engine.time_scale = 0.05
	get_tree().create_timer(HIT_STOP, true, false, true).timeout.connect(func() -> void:
		Engine.time_scale = before
		stopping = false)


func _process(delta: float) -> void:
	for i in LIGHTS:
		if _light_t[i] > 0.0:
			_light_t[i] -= delta
			var k := clampf(_light_t[i] / LIGHT_TIME, 0.0, 1.0)
			lights[i].light_energy = LIGHT_ENERGY * k * k
			lights[i].visible = k > 0.0
	if _flash.visible:
		_flash_frames -= 1
		if _flash_frames <= 0:
			_flash.visible = false
		elif _flash_frames == 1:
			_flash_size *= 0.7
			_flash.scale = Vector3.ONE * _flash_size
		if _flash.visible and _flash_at.is_valid():
			var xf: Transform3D = _flash_at.call()
			_place_flash(xf.origin, -xf.basis.z)
	if _barrel_t > 0.0:
		_barrel_t -= delta
		var live := _barrel_t > 0.0 and _barrel_at.is_valid() and _barrel_t < 1.25
		if live:
			_barrel.global_position = _barrel_at.call()
		_barrel.emitting = live
	for b in _brass:
		if float(b["life"]) <= 0.0:
			continue
		b["life"] = float(b["life"]) - delta
		var node: MeshInstance3D = b["node"]
		if float(b["life"]) <= 0.0:
			node.visible = false
			continue
		var vel: Vector3 = b["vel"]
		if vel == Vector3.ZERO:
			continue
		vel.y -= 12.0 * delta
		var p := node.global_position + vel * delta
		var floor_y := InteriorState.ground(p.x, p.z) + 0.03
		if p.y <= floor_y:
			p.y = floor_y
			if not b["rang"]:
				b["rang"] = true
				Sfx.play_at("brass", p, -10.0)
			vel = Vector3(vel.x * 0.62, -vel.y * 0.35 if vel.y < -1.0 else 0.0, vel.z * 0.62)
			if Vector2(vel.x, vel.z).length() < 0.08 and vel.y == 0.0:
				vel = Vector3.ZERO
		b["vel"] = vel
		b["roll"] = float(b["roll"]) + Vector2(vel.x, vel.z).length() * delta * 30.0
		node.global_position = p
		node.global_basis = Basis(Vector3.UP, float(b["yaw"])) * Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, float(b["roll"]))


func _exit_tree() -> void:
	if stopping:
		Engine.time_scale = 1.0
		stopping = false
