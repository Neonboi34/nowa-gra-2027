class_name Splash
extends Node3D

enum Kind { SPLASH, BIG, RIPPLE, BUBBLE }

const POOL_SIZES := [12, 4, 8, 8]

static var _inst: Splash
static var _pools: Array = []
static var _next := PackedInt32Array([0, 0, 0, 0])
static var _ring: Texture2D


static func burst(x: float, z: float, kind: int, k := 1.0, y := NAN) -> void:
	var s := _holder()
	if s == null:
		return
	var pool: Array = _pools[kind]
	var i := _next[kind]
	if not is_instance_valid(pool[i]):
		return
	_next[kind] = (i + 1) % pool.size()
	var p := pool[i] as CPUParticles3D
	var level := y if not is_nan(y) else Terrain.water_level(x, z)
	if level <= Terrain.NO_WATER * 0.5:
		level = Terrain.height(x, z)
	p.global_position = Vector3(x, level + 0.04, z)
	p.speed_scale = lerpf(0.85, 1.25, clampf(k, 0.0, 1.0))
	p.restart()
	p.emitting = true


static func _holder() -> Splash:
	if is_instance_valid(_inst) and _inst.is_inside_tree():
		return _inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_inst = Splash.new()
	_inst.name = "SplashPool"
	_inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pools = []
	for kind in POOL_SIZES.size():
		var arr: Array = []
		for n in int(POOL_SIZES[kind]):
			var p := _make(kind)
			_inst.add_child(p)
			arr.append(p)
		_pools.append(arr)
	tree.root.add_child(_inst)
	return _inst


static func _ring_tex() -> Texture2D:
	if _ring:
		return _ring
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x + 0.5 - 32.0, y + 0.5 - 32.0).length() / 32.0
			var a := clampf(1.0 - absf(d - 0.82) / 0.14, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_ring = ImageTexture.create_from_image(img)
	return _ring


static func _make(kind: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grad := Gradient.new()
	var curve := Curve.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		Kind.RIPPLE:
			p.amount = 1
			p.lifetime = 1.3
			p.explosiveness = 1.0
			p.initial_velocity_min = 0.0
			p.initial_velocity_max = 0.0
			p.gravity = Vector3.ZERO
			curve.add_point(Vector2(0, 0.3))
			curve.add_point(Vector2(1, 3.2))
			grad.set_color(0, Color(0.9, 0.95, 1.0, 0.7))
			grad.set_color(1, Color(0.9, 0.95, 1.0, 0.0))
			q.orientation = PlaneMesh.FACE_Y
			m.albedo_texture = _ring_tex()
		Kind.BUBBLE:
			p.amount = 6
			p.lifetime = 1.1
			p.explosiveness = 0.4
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.4
			p.direction = Vector3.UP
			p.spread = 20.0
			p.initial_velocity_min = 0.2
			p.initial_velocity_max = 0.5
			p.gravity = Vector3.ZERO
			p.scale_amount_min = 0.06
			p.scale_amount_max = 0.14
			curve.add_point(Vector2(0, 0.8))
			curve.add_point(Vector2(1, 1.2))
			grad.set_color(0, Color(0.9, 0.97, 1.0, 0.7))
			grad.set_color(1, Color(0.9, 0.97, 1.0, 0.0))
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.albedo_texture = ProcTex.puff()
		_:
			var big := kind == Kind.BIG
			p.amount = 42 if big else 16
			p.lifetime = 1.0 if big else 0.7
			p.explosiveness = 0.95
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.5 if big else 0.2
			p.direction = Vector3.UP
			p.spread = 55.0 if big else 38.0
			p.initial_velocity_min = 3.0 if big else 1.8
			p.initial_velocity_max = 8.0 if big else 4.2
			p.gravity = Vector3(0, -9.0, 0)
			p.scale_amount_min = 0.2 if big else 0.12
			p.scale_amount_max = 0.55 if big else 0.28
			curve.add_point(Vector2(0, 1.0))
			curve.add_point(Vector2(1, 0.5))
			grad.set_color(0, Color(0.92, 0.97, 1.0, 0.85))
			grad.set_color(1, Color(0.8, 0.9, 1.0, 0.0))
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.albedo_texture = ProcTex.puff()
	p.scale_amount_curve = curve
	p.color_ramp = grad
	q.material = m
	p.mesh = q
	return p
