class_name Debris
extends MeshInstance3D

const MAX_PIECES := 160
const LIFETIME := 75.0

static var _pieces: Array = []

var vel := Vector3.ZERO
var spin := Vector3.ZERO
var rest_y := 0.05
var radius := 0.0
var _age := 0.0
var _resting := false
var _wheel := false
var _half := 0.1
var _mount := Basis()
var _yaw := 0.0
var _lean := 0.0
var _lean_v := 0.0
var _turn := 0.0


static func spawn(parent: Node, mesh_res: Mesh, mat: Material, xf: Transform3D, v: Vector3, lie_y: float, source: Node = null) -> Debris:
	if parent == null:
		return null
	while _pieces.size() >= MAX_PIECES:
		var old: Variant = _pieces.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	var d := Debris.new()
	d.mesh = mesh_res
	d.material_override = mat
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.vel = v
	d.spin = Vector3(randf_range(-9, 9), randf_range(-6, 6), randf_range(-9, 9))
	d.rest_y = lie_y
	parent.add_child(d)
	d.global_transform = xf
	_pieces.append(d)
	if source != null and is_instance_valid(source):
		source.tree_exited.connect(d.queue_free, CONNECT_ONE_SHOT)
	return d


func roll_free(r: float, half_width: float, axle: Vector3) -> void:
	_wheel = true
	radius = r
	_half = half_width
	rest_y = half_width
	_mount = Basis() if axle == Vector3.RIGHT else Basis(Vector3.BACK, -PI * 0.5)
	var dir := (global_basis * axle).normalized()
	_yaw = atan2(-dir.z, dir.x)
	_lean = asin(clampf(dir.y, -1.0, 1.0))
	_lean_v = randf_range(-0.6, 0.6)


func _wheel_step(delta: float) -> void:
	vel.y -= 9.81 * delta
	var p := global_position + vel * delta
	var floor_y := WorldChunk.ground_height(p.x, p.z) + radius * cos(_lean) + _half * absf(sin(_lean))
	var across := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var ahead := Vector3.UP.cross(across)
	var along := vel.dot(ahead)
	if p.y <= floor_y:
		p.y = floor_y
		if vel.y < -1.6:
			vel.y *= -0.32
			vel.x *= 0.82
			vel.z *= 0.82
			_lean_v += randf_range(-0.8, 0.8)
		else:
			vel.y = 0.0
		var side := vel.dot(across) * exp(-7.0 * delta)
		along = move_toward(along, 0.0, (0.9 + absf(along) * 0.12) * delta)
		vel = ahead * along + across * side + Vector3.UP * vel.y
		var upright := smoothstep(0.8, 4.5, absf(along))
		_lean_v += (sin(_lean) * 9.81 / radius * 0.35 * (1.0 - upright) - _lean * 14.0 * upright - _lean_v * 1.8) * delta
		if absf(along) < 1.5 and absf(_lean) < 0.04:
			_lean_v += signf(_lean_v + 0.001) * 0.9 * delta
		_yaw += clampf(_lean * 2.2 / maxf(absf(along), 1.0), -2.5, 2.5) * signf(along) * delta
	_lean = clampf(_lean + _lean_v * delta, -PI * 0.5, PI * 0.5)
	_turn = fposmod(_turn - along / radius * delta, TAU)
	var flat := absf(_lean) > 1.45
	if flat:
		_lean = signf(_lean) * PI * 0.5
		_lean_v = 0.0
	p.y = maxf(p.y, WorldChunk.ground_height(p.x, p.z) + radius * cos(_lean) + _half * absf(sin(_lean)))
	var aim := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var forward_axis := Vector3.UP.cross(aim)
	var tilt := Basis(forward_axis, _lean if forward_axis.cross(aim).y > 0.0 else -_lean)
	global_transform = Transform3D(tilt * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _turn) * _mount, p)
	if flat and vel.length() < 0.8:
		p.y = WorldChunk.ground_height(p.x, p.z) + _half
		global_position = p
		_rest()


func _rest() -> void:
	_resting = true
	set_physics_process(false)
	get_tree().create_timer(maxf(LIFETIME - _age, 0.1)).timeout.connect(queue_free)


func _exit_tree() -> void:
	_pieces.erase(self)


func _physics_process(delta: float) -> void:
	var t0 := Prof.t()
	_debris_step(delta)
	Prof.add(&"debris", t0)


func _debris_step(delta: float) -> void:
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return
	if _resting:
		return
	if _wheel:
		_wheel_step(delta)
		return
	vel.y -= 9.81 * delta
	var rel := WindField.velocity_at(global_position) - vel
	vel += rel * (minf(1.0, delta * 0.35 * minf(rel.length() * 0.15, 1.0)))
	global_position += vel * delta
	rotate_object_local(Vector3.RIGHT, spin.x * delta)
	rotate_object_local(Vector3.UP, spin.y * delta)
	rotate_object_local(Vector3.FORWARD, spin.z * delta)
	var ground := WorldChunk.ground_height(global_position.x, global_position.z)
	var floor_y := ground + rest_y
	if global_position.y < floor_y:
		global_position.y = floor_y
		vel.y = -vel.y * 0.3
		vel.x *= 0.55
		vel.z *= 0.55
		spin *= 0.5
		if vel.length() < 0.6:
			var b := global_transform.basis.orthonormalized()
			var up := b.y if absf(b.y.y) > 0.5 else (b.x if absf(b.x.y) > absf(b.z.y) else b.z)
			if up.y < 0.0:
				up = -up
			var q := Quaternion(up, Vector3.UP)
			global_transform.basis = Basis(q) * b
			_rest()
