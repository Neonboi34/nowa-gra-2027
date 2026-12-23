class_name PoliceHelicopter
extends AnimatableBody3D

const MAX_HP := 260.0
const HEIGHT := 12.0
const SPAWN_DISTANCE := 65.0
const ORBIT_RADIUS := 16.0
const FIRE_RANGE := 32.5
const SPEED := 26.0

var target: Player
var combat: Combat
var hp := MAX_HP
var destroyed := false
var visible_target := false
var _angle := 0.0
var _speed := Vector3.ZERO
var _shot_cd := 0.0
var _sight_cd := 0.0
var _floor_y := 0.0
var _last_seen := Vector3.ZERO
var _rotor: Node3D
var _beam: MeshInstance3D
var _beam_cut := 1.0
var _light: SpotLight3D
var _sound: AudioStreamPlayer3D
var _smoke: CPUParticles3D
var _ray := PhysicsRayQueryParameters3D.new()


func launch(p: Player, c: Combat, angle: float) -> void:
	target = p
	combat = c
	_angle = angle
	var origin := p.target_position()
	_last_seen = origin
	global_position = origin + Vector3(cos(angle) * SPAWN_DISTANCE, HEIGHT, sin(angle) * SPAWN_DISTANCE)


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 16
	collision_mask = 0
	var hull := BoxShape3D.new()
	hull.size = Vector3(1.5, 1.4, 4.5)
	var col := CollisionShape3D.new()
	col.shape = hull
	add_child(col)
	_ray.collision_mask = 1
	_ray.exclude = [get_rid()]
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.76, 0.82, 0.91)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.08, 0.14, 0.23)
	box(self, Vector3.ZERO, hull.size, body)
	box(self, Vector3(0, 0.15, 2.8), Vector3(0.45, 0.44, 2.6), body)
	box(self, Vector3(0, 0.65, 3.8), Vector3(0.18, 1.2, 0.65), trim)
	box(self, Vector3(0, 0.22, -1.87), Vector3(1.38, 0.78, 0.8), trim)
	for side in [-1.0, 1.0]:
		box(self, Vector3(float(side) * 0.9, -0.95, 0), Vector3(0.12, 0.14, 3.4), trim)
		box(self, Vector3(float(side) * 0.62, -0.72, 0), Vector3(0.65, 0.14, 0.24), trim)
	_rotor = Node3D.new()
	_rotor.position.y = 0.9
	add_child(_rotor)
	var disc := CylinderMesh.new()
	disc.top_radius = 2.6
	disc.bottom_radius = 2.6
	disc.height = 0.045
	disc.radial_segments = 24
	var translucent := StandardMaterial3D.new()
	translucent.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	translucent.albedo_color = Color(0.10, 0.13, 0.16, 0.24)
	var blur := MeshInstance3D.new()
	blur.mesh = disc
	blur.material_override = translucent
	blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rotor.add_child(blur)
	box(_rotor, Vector3.ZERO, Vector3(5.2, 0.07, 0.12), trim)
	box(_rotor, Vector3.ZERO, Vector3(0.12, 0.07, 5.2), trim)
	_make_searchlight()
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = Sfx.stream("rotor")
	_sound.unit_size = 12.0
	_sound.max_distance = 95.0
	_sound.volume_db = -8.0
	add_child(_sound)
	if _sound.stream:
		_sound.play()


static func box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = mat
	piece.position = at
	parent.add_child(piece)
	return piece


func _make_searchlight() -> void:
	_light = SpotLight3D.new()
	_light.light_color = Color(0.9, 0.94, 1.0)
	_light.light_energy = 4.0
	_light.spot_angle = 12.0
	_light.spot_range = 40.0
	_light.visible = false
	add_child(_light)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.21
	cone.height = 1.0
	cone.radial_segments = 20
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.76, 0.87, 1.0, 0.085)
	_beam = MeshInstance3D.new()
	_beam.mesh = cone
	_beam.material_override = mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)


func take_damage(amount: float, info: Dictionary) -> void:
	if destroyed or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	if hp <= MAX_HP * 0.4 and _smoke == null:
		_make_smoke()
	if hp > 0.0:
		return
	destroyed = true
	visible_target = false
	_light.hide()
	_beam.hide()
	collision_layer = 0
	if info.get("source") is Player:
		Wanted.crime_at(0.8, global_position)


func _make_smoke() -> void:
	_smoke = CPUParticles3D.new()
	_smoke.amount = 18
	_smoke.lifetime = 1.3
	_smoke.local_coords = false
	_smoke.gravity = Vector3(0, 2.5, 0)
	_smoke.scale_amount_min = 0.35
	_smoke.scale_amount_max = 0.8
	var mesh := SphereMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.19, 0.19, 0.20)
	mesh.material = mat
	_smoke.mesh = mesh
	add_child(_smoke)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		queue_free()
		return
	_rotor.rotate_y(delta * (13.0 if destroyed else 27.0))
	if destroyed:
		_crash(delta)
		return
	var pp := target.target_position()
	_angle = fposmod(_angle + delta * 0.4, TAU)
	var me := global_position
	_aim_light(me, pp + Vector3.UP)
	_shot_cd -= delta
	_sight_cd -= delta
	if _sight_cd <= 0.0:
		_sight_cd += 0.15
		_floor_y = _clearance(me, pp.y)
		_observe(me, pp + Vector3.UP)
		if visible_target:
			_last_seen = pp
	var goal := _last_seen + Vector3(cos(_angle) * ORBIT_RADIUS, HEIGHT, sin(_angle) * ORBIT_RADIUS)
	goal.y = maxf(goal.y, _floor_y)
	_speed = _speed.lerp(((goal - me) * 2.0).limit_length(SPEED), minf(delta * 1.2, 1.0))
	if me.y < _floor_y:
		_speed.y = maxf(_speed.y, minf((_floor_y - me.y) * 2.0, 10.0))
	global_position += _speed * delta
	rotation.y = rotate_toward(rotation.y, atan2(me.x - _last_seen.x, me.z - _last_seen.z), delta * 2.0)
	var offset := pp + Vector3.UP - me
	if visible_target and _shot_cd <= 0.0 and Vector2(offset.x, offset.z).length() < FIRE_RANGE and is_instance_valid(combat):
		_shot_cd = 1.4 if randf() < 0.2 else 0.16
		var acc := Wanted.inst.director.accuracy() if Wanted.inst else 1.0
		combat.fire(self, me, Vector2(offset.x, offset.z), WeaponDefs.SMG, 0.35 * acc, "police", me, pp + Vector3.UP, 75.0)


func _clearance(me: Vector3, target_y: float) -> float:
	var ground := Terrain.height(me.x, me.z)
	var top_y := ground
	var flat := Vector3(_speed.x, 0.0, _speed.z)
	for t in [0.0, 1.0, 2.0, 3.0]:
		var p := me + flat * float(t)
		var g := Terrain.height(p.x, p.z)
		_ray.from = Vector3(p.x, maxf(me.y, g + HEIGHT) + 32.0, p.z)
		_ray.to = Vector3(p.x, g - 0.1, p.z)
		var roof := get_world_3d().direct_space_state.intersect_ray(_ray)
		if not roof.is_empty():
			top_y = maxf(top_y, (roof["position"] as Vector3).y)
	return maxf(maxf(ground, target_y) + HEIGHT, top_y + 4.0)


func _observe(me: Vector3, aim: Vector3) -> void:
	_ray.from = me
	_ray.to = aim
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	var horizontal := Vector2(me.x - aim.x, me.z - aim.z).length()
	visible_target = horizontal < 45.0 and hit.is_empty()
	var lit := Atmosphere.night > 0.2 and horizontal < 35.0
	_light.visible = lit
	_beam.visible = lit
	_beam_cut = 1.0 if hit.is_empty() else me.distance_to(hit["position"]) / maxf(me.distance_to(aim), 0.1)


func _aim_light(me: Vector3, aim: Vector3) -> void:
	if not _light.visible:
		return
	var beam_end := me.lerp(aim, _beam_cut) if _beam_cut < 1.0 else aim - Vector3.UP
	var beam_length := me.distance_to(beam_end)
	if beam_length < 0.1:
		return
	var down := me.direction_to(aim)
	_light.look_at(aim, Vector3.FORWARD if absf(down.y) > 0.95 else Vector3.UP)
	_light.spot_range = beam_length * 1.5
	_beam.global_position = me.lerp(beam_end, 0.5)
	_beam.global_basis = Basis(Quaternion(Vector3.UP, (me - beam_end).normalized())).scaled_local(Vector3(beam_length, beam_length, beam_length))


func _crash(delta: float) -> void:
	var me := global_position
	_speed.y -= 9.81 * delta
	rotation.z = move_toward(rotation.z, 1.1, delta)
	_ray.from = me
	_ray.to = me + _speed * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	var ground := Terrain.height(_ray.to.x, _ray.to.z)
	if hit.is_empty() and _ray.to.y > ground:
		global_position = _ray.to
		return
	global_position = hit.get("position", Vector3(_ray.to.x, ground, _ray.to.z))
	if is_instance_valid(combat):
		combat.explode(global_position, 8.0, 90.0, self)
	queue_free()
