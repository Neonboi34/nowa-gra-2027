extends Node3D

const BACK_AT := Vector3(0.1, -0.16, 0.215)
const BACK_DIR := Vector3(-0.54, 0.84, 0.0)
const STRAP := [Vector3(-0.19, 0.22, 0.2), Vector3(-0.15, 0.3, 0.07), Vector3(-0.12, 0.27, -0.08), Vector3(-0.05, 0.13, -0.138),
	Vector3(0.07, -0.04, -0.132), Vector3(0.17, -0.19, -0.095), Vector3(0.23, -0.29, 0.04), Vector3(0.24, -0.37, 0.18)]

var body: CharBody
var draw := 0.0
var aim := 0.0
var cycle_t := -1.0
var reloading := false
var owned := false
var unit := 1.0
var model: Node3D
var strap: BoneAttachment3D
var _lever: Node3D
var _dot: Node3D
var _sling: Node3D
var _shell: MeshInstance3D
var _kick := 0.0
var _reload_w := 0.0
var _lag := Vector3.ZERO
var _lag_v := Vector3.ZERO
var _prev_motion := Vector3.ZERO
var _time := 0.0
var _posed := -10


static func lever_at(t: float) -> float:
	if t < 0.0:
		return 0.0
	return smoothstep(0.17, 0.34, t) * (1.0 - smoothstep(0.52, 0.72, t))


func setup(b: CharBody, mods: Dictionary = {}) -> void:
	body = b
	unit = body.look.body_scale()
	body.skel.add_child(self)
	body.pose_hook = pose
	strap = BoneAttachment3D.new()
	strap.bone_name = body.skel.get_bone_name(CharMesh.CHEST)
	body.skel.add_child(strap)
	strap.add_child(_strap_mesh())
	_shell = MeshInstance3D.new()
	var round_mesh := CylinderMesh.new()
	round_mesh.top_radius = 0.012
	round_mesh.bottom_radius = 0.012
	round_mesh.height = 0.075
	round_mesh.radial_segments = 8
	var brass := StandardMaterial3D.new()
	brass.albedo_color = RifleMesh.BRASS
	brass.metallic = 0.6
	brass.roughness = 0.3
	round_mesh.material = brass
	_shell.mesh = round_mesh
	_shell.rotation.x = PI * 0.5
	add_child(_shell)
	rebuild(mods)
	visible = false
	strap.visible = false
	_shell.visible = false


func rebuild(mods: Dictionary) -> void:
	if model:
		model.free()
	model = RifleMesh.make(mods)
	add_child(model)
	_lever = model.get_node("Lever")
	_dot = model.get_node_or_null("Optic/Dot")
	_sling = model.get_node_or_null("Sling")


func _strap_mesh() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(RifleMesh.LEATHER)
	for i in STRAP.size() - 1:
		var a: Vector3 = STRAP[i]
		var b: Vector3 = STRAP[i + 1]
		var side := (b - a).cross(Vector3(a.x, 0.0, a.z)).normalized() * 0.017
		var normal := side.cross(b - a).normalized()
		if normal.dot(Vector3(a.x, 0.0, a.z)) < 0.0:
			normal = -normal
		st.set_normal(normal)
		for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
			st.add_vertex(v)
	st.set_material(RifleMesh.material("leather"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.scale = Vector3.ONE * unit
	return mi


func kick() -> void:
	_kick = 1.0


func muzzle() -> Vector3:
	return body.skel.global_transform * (transform * RifleMesh.MUZZLE)


func port() -> Vector3:
	return body.skel.global_transform * (transform * RifleMesh.PORT)


func right_axis() -> Vector3:
	return (body.skel.global_transform.basis * transform.basis.x).normalized()


func set_state(has: bool, motion: Vector3, delta: float) -> void:
	owned = has
	visible = has
	strap.visible = has and draw < 0.45
	motion.y = 0.0
	_lag_v -= (motion - _prev_motion).limit_length(6.0) * 0.07
	_prev_motion = motion
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 0.01)
		_lag_v += (-_lag * 170.0 - _lag_v * 13.0) * dt
		_lag += _lag_v * dt
		left -= dt
	_kick *= exp(-9.0 * delta)


func _process(_delta: float) -> void:
	if owned and Engine.get_process_frames() - _posed > 1:
		_place(_back(_bone(CharMesh.CHEST)))


func _bone(i: int) -> Transform3D:
	var t := body.skel.get_bone_global_pose(i)
	t.origin /= unit
	return t


func _place(xf: Transform3D) -> void:
	transform = Transform3D(xf.basis.scaled(Vector3.ONE * unit), xf.origin * unit)


func _turn(i: int, q: Quaternion) -> void:
	body.skel.set_bone_pose_rotation(i, body.skel.get_bone_pose_rotation(i) * q)


func _back(chest: Transform3D) -> Transform3D:
	var z := -BACK_DIR.normalized()
	var x := Vector3(0.0, 0.0, -1.0)
	var basis := Basis(x, z.cross(x).normalized(), z)
	return chest * Transform3D(basis, BACK_AT + _lag * Vector3(1.0, 0.4, 0.6))


func _look(dir: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(dir.normalized()), at)


func _held(chest: Transform3D, s: float) -> Transform3D:
	var low := _look(chest.basis * Vector3(-0.5, -0.2, -0.85), chest * Vector3(0.14, -0.1, -0.23))
	if s <= 0.0:
		return low
	var shoulder := _bone(CharMesh.UARM_R).origin
	var head := _bone(CharMesh.HEAD)
	var eye := head * Vector3(0.0, 0.09, -0.08)
	var grip := Vector3(eye.x + 0.05, eye.y - RifleMesh.SIGHT_Y + 0.045, shoulder.z - 0.33)
	var turn := Basis(Vector3.UP, body._aim_yaw * 0.5) * Basis(Vector3.RIGHT, body._aim_pitch)
	var sway := Basis(Vector3.RIGHT, sin(_time * 1.7) * 0.012) * Basis(Vector3.UP, sin(_time * 1.1) * 0.008)
	var at := shoulder + turn * (grip - shoulder)
	return low.interpolate_with(Transform3D(turn * sway, at), s)


func pose(dt: float) -> void:
	if not owned:
		return
	_posed = Engine.get_process_frames()
	_time += dt
	var s := smoothstep(0.0, 1.0, aim)
	var lever := lever_at(cycle_t)
	_reload_w = move_toward(_reload_w, 1.0 if reloading else 0.0, dt * 4.5)
	var rw := smoothstep(0.0, 1.0, _reload_w) * smoothstep(0.8, 1.0, draw)
	_lever.rotation.x = lever * 0.85
	if _dot:
		_dot.visible = s > 0.6 and draw >= 1.0
	if _sling:
		_sling.visible = draw >= 0.45
	_shell.visible = rw > 0.7
	if draw <= 0.0:
		_place(_back(_bone(CharMesh.CHEST)))
		return
	var ready := s * (1.0 - rw)
	_turn(CharMesh.CHEST, Quaternion(Vector3.UP, -0.3 * ready))
	_turn(CharMesh.HEAD, Quaternion(Vector3.UP, 0.24 * ready) * Quaternion(Vector3.BACK, -0.22 * ready) * Quaternion(Vector3.RIGHT, -0.1 * ready))
	var chest := _bone(CharMesh.CHEST)
	var held := _held(chest, ready)
	held.origin += held.basis.z * 0.09 * _kick + Vector3(0.0, -0.05, 0.05) * rw
	held.basis = held.basis * Basis(Vector3.RIGHT, 0.3 * _kick + 0.12 * rw) * Basis(Vector3.BACK, 0.28 * lever + 0.55 * rw)
	var lift := smoothstep(0.38, 1.0, draw)
	var xf := _back(chest)
	if lift > 0.0:
		var over := chest * Transform3D(Basis.looking_at(Vector3(-0.2, 0.9, -0.35).normalized()), Vector3(0.27, 0.3, 0.06))
		xf = xf.interpolate_with(over, lift).interpolate_with(over.interpolate_with(held, lift), lift)
	_place(xf)
	var right := xf * (Vector3(0.0, -0.02, 0.045) + Vector3(0.0, -0.065, -0.01) * lever)
	if rw > 0.0:
		var feed := fposmod(_time * 1.8, 1.0)
		var in_hand := RifleMesh.GATE + Vector3(0.045, -0.05, 0.08).lerp(Vector3(0.0, 0.0, -0.02), feed)
		_shell.position = in_hand
		right = right.lerp(xf * (in_hand + Vector3(0.04, -0.015, 0.05)), rw)
	var pole := Vector3(1.0, 0.6, -0.2).lerp(Vector3(1.0, -0.8, 0.45), smoothstep(0.35, 0.95, draw))
	body._ik(CharMesh.UARM_R, right * unit, pole, Quaternion.IDENTITY, true, smoothstep(0.0, 0.36, draw))
	var support := smoothstep(0.62, 1.0, draw)
	if support > 0.0:
		body._ik(CharMesh.UARM_L, (xf * (RifleMesh.FORE + Vector3(-0.015, -0.035, 0.01))) * unit, Vector3(-0.6, -1.0, 0.25),
			Quaternion.IDENTITY, true, support)
