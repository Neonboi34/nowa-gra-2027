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
	vel.y -= 9.81 * delta
	var rel := WindField.velocity_at(global_position) - vel
	vel += rel * (minf(1.0, delta * 0.35 * minf(rel.length() * 0.15, 1.0)))
	global_position += vel * delta
	rotate_object_local(Vector3.RIGHT, spin.x * delta)
	rotate_object_local(Vector3.UP, spin.y * delta)
	rotate_object_local(Vector3.FORWARD, spin.z * delta)
	var ground := WorldChunk.ground_height(global_position.x, global_position.z)
	var floor_y := ground + rest_y
	if radius > 0.0:
		var y := absf(global_basis.x.normalized().y)
		floor_y = ground + rest_y * y + radius * sqrt(maxf(0.0, 1.0 - y * y))
	if global_position.y < floor_y:
		global_position.y = floor_y
		vel.y = -vel.y * 0.3
		vel.x *= 0.55
		vel.z *= 0.55
		spin *= 0.5
		if vel.length() < 0.6:
			_resting = true
			var b := global_transform.basis.orthonormalized()
			var up := b.y if absf(b.y.y) > 0.5 else (b.x if absf(b.x.y) > absf(b.z.y) else b.z)
			if radius > 0.0:
				up = b.x
				global_position.y = ground + rest_y
			if up.y < 0.0:
				up = -up
			var q := Quaternion(up, Vector3.UP)
			global_transform.basis = Basis(q) * b
			set_physics_process(false)
			get_tree().create_timer(maxf(LIFETIME - _age, 0.1)).timeout.connect(queue_free)
