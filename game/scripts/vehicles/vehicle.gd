class_name Vehicle
extends RigidBody3D

@export var kind := "car"
@export var body_color := Color(0.7, 0.1, 0.1)
@export var variant := 0
@export var length := 4.4
@export var width := 1.9
@export var body_height := 1.5
@export var wheelbase := 2.7
@export var vehicle_mass := 1200.0
@export var engine_force := 7200.0
@export var reverse_force := 4500.0
@export var max_speed := 42.0
@export var max_reverse := 9.0
@export var brake_force := 14000.0
@export var grip := 1.15
@export var rear_grip_factor := 1.0
@export var handbrake_grip := 0.42
@export var cornering := 9.0
@export var steer_max := 0.6
@export var steer_speed := 3.2
@export var rear_drive := true
@export var drag := 0.42
@export var rolling := 0.012

var throttle := 0.0
var brake := 0.0
var steer_input := 0.0
var handbrake := false
var driver: Node = null
var steer := 0.0
var sliding := 0.0

var _sprite: Sprite3D


func _ready() -> void:
	add_to_group("vehicles")
	mass = vehicle_mass
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	linear_damp = 0.0
	angular_damp = 1.2
	continuous_cd = true
	can_sleep = false
	collision_layer = 2
	collision_mask = 1 | 2 | 4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.35
	pm.bounce = 0.15
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, body_height, length)
	cs.shape = shape
	cs.position = Vector3(0, body_height * 0.5, 0)
	add_child(cs)
	_sprite = Sprite3D.new()
	var tex: Texture2D = ProcTex.bus(body_color) if kind == "bus" else ProcTex.car(body_color, variant)
	_sprite.texture = tex
	_sprite.pixel_size = length / float(tex.get_height() - 4)
	_sprite.rotation_degrees = Vector3(-90, 0, 0)
	_sprite.position = Vector3(0, body_height, 0)
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_sprite)


func forward() -> Vector3:
	return -global_transform.basis.z


func speed() -> float:
	return linear_velocity.dot(forward())


func set_controls(t: float, b: float, s: float, hb: bool) -> void:
	throttle = clampf(t, 0.0, 1.0)
	brake = clampf(b, 0.0, 1.0)
	steer_input = clampf(s, -1.0, 1.0)
	handbrake = hb


func clear_controls() -> void:
	set_controls(0, 0, 0, false)


func exit_point(side: int = -1) -> Vector3:
	var right := global_transform.basis.x
	return global_position + right * side * (width * 0.5 + 0.9)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	var fwd := -state.transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var v := state.linear_velocity
	var spd := v.length()
	var vlong_body := v.dot(fwd)

	var steer_limit := steer_max * lerpf(1.0, 0.32, clampf(absf(vlong_body) / 32.0, 0.0, 1.0))
	steer = move_toward(steer, steer_input * steer_limit, steer_speed * dt)

	var drive := 0.0
	var braking := 0.0
	if throttle > 0.0:
		if vlong_body < -0.5:
			braking = throttle
		else:
			var f := 1.0 - pow(clampf(vlong_body / max_speed, 0.0, 1.0), 2.0)
			drive = throttle * engine_force * f
	if brake > 0.0:
		if vlong_body > 0.5:
			braking = maxf(braking, brake)
		else:
			var fr := 1.0 - clampf(-vlong_body / max_reverse, 0.0, 1.0)
			drive = -brake * reverse_force * fr

	var fz := vehicle_mass * 9.81 * 0.5
	var c_lat := vehicle_mass * 0.5 * cornering
	var total_slide := 0.0
	for axle in 2:
		var is_front := axle == 0
		var r := fwd * (wheelbase * 0.5 if is_front else -wheelbase * 0.5)
		var pv := v + state.angular_velocity.cross(r)
		pv.y = 0
		var a_fwd := fwd.rotated(Vector3.UP, -steer) if is_front else fwd
		var a_right := a_fwd.cross(Vector3.UP)
		var vlat := pv.dot(a_right)
		var vlong := pv.dot(a_fwd)
		var mu := grip * (1.0 if is_front else rear_grip_factor)
		var f_long := 0.0
		var driven := (not is_front) if rear_drive else is_front
		if driven:
			f_long += drive
		if braking > 0.0:
			var bf := brake_force * 0.5 * braking
			f_long += clampf(-vlong * vehicle_mass * 0.5 / dt * 0.5, -bf, bf)
		if handbrake and not is_front:
			mu *= handbrake_grip
			var hbf := brake_force * 0.35
			f_long += clampf(-vlong * vehicle_mass * 0.5 / dt * 0.5, -hbf, hbf)
		var max_f := mu * fz
		var f_lat := -vlat * c_lat
		var slide := 0.0
		var total := Vector2(f_long, f_lat).length()
		if total > max_f:
			slide = clampf((total - max_f) / max_f, 0.0, 1.0)
			var k := max_f / total * (1.0 - 0.15 * slide)
			f_long *= k
			f_lat *= k
		total_slide = maxf(total_slide, slide)
		var force := a_fwd * f_long + a_right * f_lat
		state.apply_force(force, r)
	sliding = total_slide

	var resist := -v * (rolling * vehicle_mass * 9.81 / maxf(spd, 1.0)) - v * spd * drag
	if spd < 0.3 and throttle == 0.0 and brake == 0.0:
		resist = -v * vehicle_mass / dt * 0.5
	state.apply_central_force(resist)
