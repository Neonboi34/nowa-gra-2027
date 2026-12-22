class_name Aircraft
extends Vehicle

const S := AircraftMesh.S
const SOFT_VS := 3.0
const WRECK_VS := 8.5
const WRECK_HULL := 9.0
const WRECK_HIT := 11.0
const EXIT_SPEED := 4.0
const AIR_AGL := 3.0
const LEVER_UP := 0.45
const LEVER_DOWN := 0.8
const PITCH_RAMP := 1.8
const PITCH_RETURN := 4.0
const BURN_IDLE := 0.02
const BURN_FULL := 0.07

var flight := AircraftFlight.new()
var lever := 0.0
var pitch_cmd := 0.0
var thr_in := 0.0
var brk_in := 0.0
var bank_in := 0.0
var pitch_axis := 0.0
var scripted := false
var wind_override := Vector3.INF
var altitude := 0.0
var climb := 0.0
var airspeed := 0.0
var stall_warn := false
var buffet := 0.0
var airborne := false
var accent := Color(0.78, 0.12, 0.1)
var body_tint := Color(0.92, 0.91, 0.86)
var duster := false

var _mat: StandardMaterial3D
var _hull: MeshInstance3D
var _elevator: Node3D
var _rudder: Node3D
var _ail_l: Node3D
var _ail_r: Node3D
var _nose: Node3D
var _prop: Node3D
var _disc: MeshInstance3D
var _shadow: MeshInstance3D
var _set_vel := Vector3.ZERO
var _wind := Vector3.ZERO
var _wind_t := 0.0
var _surf_t := 0.0
var _had_driver := false
var _prop_angle := 0.0
var _elev := 0.0
var _rud := 0.0
var _ail := 0.0
var _steer_vis := 0.0
var _hit_cool := 0.0
var _first := true
var _grounded_t := 0.0


func _init() -> void:
	kind = "plane"
	model = "plane"
	length = 12.0
	width = 2.0
	body_height = 2.4
	roof_height = 2.4
	vehicle_mass = 1100.0
	max_hp = 650.0
	fuel_capacity = 100.0
	engine_cyl = 4
	engine_sound = "petrol"
	redline = 2700.0
	cg_to_front = 5.0
	cg_to_rear = 4.0


func _ready() -> void:
	add_to_group("vehicles")
	hp = max_hp
	fuel = fuel_capacity * 0.9
	mass = vehicle_mass
	gravity_scale = 0.0
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 6
	collision_layer = 2
	collision_mask = 1 | 2
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	inertia = Vector3(AircraftFlight.IXX, AircraftFlight.IYY, AircraftFlight.IZZ) * vehicle_mass
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.0
	pm.absorbent = true
	physics_material_override = pm
	_build_collision()
	_build_visuals()
	flight.ground = func(x: float, z: float) -> float: return Terrain.height(x, z)
	_settle_ground.call_deferred()


func _build_collision() -> void:
	_col = CollisionShape3D.new()
	_col_box = BoxShape3D.new()
	_col_box.size = Vector3(1.3 * S, 1.5 * S, 7.3 * S)
	_col.shape = _col_box
	_col.position = Vector3(0.0, 0.7 * S + (0.7 - AircraftMesh.CG_Y) * S, 1.35 * S)
	add_child(_col)
	var wing := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(11.0 * S, 0.3 * S, 1.6 * S)
	wing.shape = wb
	wing.position = AircraftMesh.P(0.0, 2.15, -0.1)
	add_child(wing)


func _meshes() -> Dictionary:
	return AircraftMesh.plane_parts({"body": body_tint, "accent": accent, "duster": duster})


func _build_visuals() -> void:
	var parts := _meshes()
	_mat = AircraftMesh.material()
	_hull = _part(self, parts["hull"], Vector3.ZERO)
	_body = _hull
	_elevator = _pivot(AircraftMesh.P(0.0, 1.39, 4.65))
	_part(_elevator, parts["elevator"], Vector3.ZERO)
	_rudder = _pivot(AircraftMesh.P(0.0, 1.3, 4.85))
	_part(_rudder, parts["rudder"], Vector3.ZERO)
	_ail_l = _pivot(AircraftMesh.P(-4.05, 2.2, 0.2))
	_part(_ail_l, parts["aileron"], Vector3.ZERO)
	_ail_r = _pivot(AircraftMesh.P(4.05, 2.2, 0.2))
	_part(_ail_r, parts["aileron"], Vector3.ZERO)
	_nose = _pivot(AircraftMesh.P(0.0, AircraftMesh.NOSE_WHEEL.y, AircraftMesh.NOSE_WHEEL.z))
	_part(_nose, parts["nose"], Vector3.ZERO)
	_prop = _pivot(AircraftMesh.P(0.0, AircraftMesh.PROP_Y, AircraftMesh.PROP_Z))
	_part(_prop, parts["blades"], Vector3.ZERO)
	_disc = MeshInstance3D.new()
	_disc.mesh = AircraftMesh.disc_mesh(AircraftMesh.PROP_R * S)
	_disc.material_override = AircraftMesh.disc_material(0.22)
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_prop.add_child(_disc)
	_shadow = MeshInstance3D.new()
	_shadow.mesh = AircraftMesh.plane_shadow()
	_shadow.material_override = AircraftMesh.shadow_material()
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	add_child(_shadow)


func _pivot(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	add_child(n)
	return n


func _part(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.position = at
	parent.add_child(mi)
	return mi


func _settle_ground() -> void:
	if not is_inside_tree():
		return
	var p := global_position
	var cg := 1.0 * S
	var gy := Terrain.height(p.x, p.z)
	if absf(p.y - gy - cg) > 0.2 and p.y < gy + cg + 0.5:
		global_position = Vector3(p.x, gy + cg, p.z)


func wheel_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in flight.wheel_pts.size():
		out.append(to_global(flight.wheel_pts[i]) - Vector3(0.0, flight.wheel_rad[i], 0.0))
	out.append(out[1])
	return out


func is_tipped() -> bool:
	return false


func can_rest() -> bool:
	return false


func engine_running() -> bool:
	return not wrecked and fuel > 0.0


func _keeps_wheels_in_crashes() -> bool:
	return false


func gear_label() -> String:
	return "THR %d%%" % roundi(lever * 100.0)


func repaint(col: Color) -> void:
	body_color = col


func repair() -> void:
	if wrecked:
		return
	hp = max_hp
	_burn_t = 0.0
	_explode_pending = false


func refuel(amount: float) -> void:
	fuel = minf(fuel_capacity, fuel + amount)


func speed() -> float:
	return linear_velocity.dot(forward())


func ground_speed() -> float:
	return Vector2(linear_velocity.x, linear_velocity.z).length()


func can_exit() -> bool:
	return not airborne and flight.is_grounded() and ground_speed() < EXIT_SPEED


func is_flying() -> bool:
	return airborne and not wrecked


func entry_stand(side: float) -> Vector3:
	return Vector3(side * (0.64 * S + 0.6), 0.0, -0.3 * S)


func entry_sill(side: float) -> Vector3:
	return Vector3(0.0, 0.0, entry_stand(side).z)


func entry_roof_height(_side: float) -> float:
	return global_position.y + 1.8


func has_entry_door(_side := 0.0) -> bool:
	return false


func set_entry_door(_angle: float, _side := 0.0) -> void:
	pass


func entry_grip(_angle: float, side: float) -> Vector3:
	return to_global(Vector3(side * 0.66 * S, 0.5 * S, -0.5 * S))


func entry_driver_position(_side: float) -> Vector3:
	return to_global(Vector3(0.0, 0.4 * S, -0.3 * S))


func exit_point(side: int = -1) -> Vector3:
	var p := to_global(Vector3(float(side) * (0.64 * S + 1.0), 0.0, -0.3 * S))
	return Terrain.at(p)


func set_controls(t: float, b: float, s: float, hb: bool) -> void:
	if is_instance_valid(entry_user) or wrecked:
		t = 0.0
		b = 0.0
		s = 0.0
	thr_in = clampf(t, 0.0, 1.0)
	brk_in = clampf(b, 0.0, 1.0)
	bank_in = clampf(s, -1.0, 1.0)
	throttle = lever
	handbrake = hb


func clear_controls() -> void:
	thr_in = 0.0
	brk_in = 0.0
	bank_in = 0.0
	pitch_axis = 0.0


func fly(thr_lever: float, pitch: float, bank: float, brake: float) -> void:
	scripted = true
	lever = clampf(thr_lever, 0.0, 1.0)
	pitch_axis = clampf(pitch, -1.0, 1.0)
	pitch_cmd = pitch_axis
	bank_in = clampf(bank, -1.0, 1.0)
	brk_in = clampf(brake, 0.0, 1.0)
	thr_in = 0.0


func _physics_process(delta: float) -> void:
	var t0 := Prof.t()
	_tick(delta)
	Prof.add(&"vehicle_phys", t0)


func _tick(delta: float) -> void:
	var human := driver is Player
	if human and not _had_driver:
		lever = 0.0
		pitch_cmd = 0.0
		freeze = false
	_had_driver = human
	altitude = flight.agl()
	airspeed = flight.airspeed
	climb = linear_velocity.y
	var was_air := airborne
	airborne = altitude > AIR_AGL
	if was_air and not airborne:
		_grounded_t = 0.0
	stall_warn = flight.stall_warn and not wrecked
	buffet = flight.buffet if not wrecked else 0.0
	if human and not scripted and not wrecked:
		pitch_axis = Input.get_action_strength("plane_pitch_up") - Input.get_action_strength("plane_pitch_down")
	if not scripted:
		var rate := PITCH_RAMP if absf(pitch_axis) > absf(pitch_cmd) or signf(pitch_axis) != signf(pitch_cmd) else PITCH_RETURN
		pitch_cmd = move_toward(pitch_cmd, pitch_axis, rate * delta)
		if human and not wrecked:
			lever = clampf(lever + (thr_in * LEVER_UP - brk_in * LEVER_DOWN) * delta, 0.0, 1.0)
		elif not human:
			lever = move_toward(lever, 0.0, 0.3 * delta)
	_hit_cool = maxf(0.0, _hit_cool - delta)
	_surf_t -= delta
	if _surf_t <= 0.0:
		_surf_t = 0.25
		if surface_query.is_valid() and flight.is_grounded():
			var s: Dictionary = surface_query.call(global_position)
			set_surface(s.get("grip", 1.0), s.get("roll", 1.0), s.get("name", "grass"))
	throttle = lever
	rpm = 700.0 + 1900.0 * flight.engine
	gear = 1
	brake = brk_in
	if not wrecked and fuel > 0.0 and (human or lever > 0.01):
		fuel = maxf(0.0, fuel - (BURN_IDLE + BURN_FULL * flight.engine) * delta)
	flight.engine_on = fuel > 0.0
	_events()
	_update_damage(delta)
	_park_check()


func _park_check() -> void:
	if freeze or driver != null or is_instance_valid(entry_user):
		return
	if flight.is_grounded() and ground_speed() < 1.0 and (flight.engine < 0.05 or wrecked) and absf(linear_velocity.y) < 0.6:
		_grounded_t += get_physics_process_delta_time()
		if _grounded_t > 0.6:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			_set_vel = Vector3.ZERO
			freeze = true
	else:
		_grounded_t = 0.0


func _events() -> void:
	var vs := flight.impact_wheel
	var vh := flight.impact_hull
	var sc := flight.scrape
	if vs <= 0.0 and vh <= 0.0 and sc <= 0.0:
		return
	flight.reset_contacts()
	if wrecked:
		return
	var dmg := 0.0
	if vs > SOFT_VS:
		dmg += (vs - SOFT_VS) * 34.0
	if vh > 2.0:
		dmg += (vh - 2.0) * 40.0
	dmg += sc * 600.0
	var worst := maxf(vs, vh)
	if vs > WRECK_VS or vh > WRECK_HULL:
		_wreck(worst)
		return
	if dmg > 0.0:
		hp -= dmg
		if worst > 2.0:
			impact.emit(worst)
		if uses_fuel and hp <= max_hp * 0.15 and _burn_t <= 0.0 and hp > 0.0:
			_burn_t = 0.001
		if hp <= 0.0:
			_wreck(worst)


func _wreck(speed_hit: float) -> void:
	if wrecked:
		return
	var pl := driver as Player
	if pl != null:
		var push := Vector3(linear_velocity.x, 0.0, linear_velocity.z) * 0.35 + Vector3(0.0, 2.0, 0.0)
		pl.knock_off(push, clampf(speed_hit * 4.0, 18.0, 80.0))
	explode()


func _hit(dv: float) -> void:
	if _hit_cool > 0.0 or wrecked:
		return
	_hit_cool = 0.25
	impact.emit(dv)
	if dv > WRECK_HIT:
		_wreck(dv)
		return
	hp -= (dv - 2.5) * 38.0
	if hp <= 0.0:
		_wreck(dv)
	elif uses_fuel and hp <= max_hp * 0.15 and _burn_t <= 0.0:
		_burn_t = 0.001


func explode() -> void:
	if wrecked:
		return
	wrecked = true
	flight.wrecked = true
	_explode_pending = false
	hp = 0.0
	_burn_t = 0.0
	_wreck_t = 12.0
	var drv := driver
	if drv is Player:
		(drv as Player).kill_in_vehicle()
	elif drv != null and drv.has_method("release"):
		drv.call("release")
	driver = null
	clear_controls()
	lever = 0.0
	handbrake = true
	flight.w_b += Vector3(randf_range(-0.4, 0.4), randf_range(-0.6, 0.6), randf_range(-0.8, 0.8))
	if _mat:
		_mat.albedo_color = Color(0.22, 0.2, 0.2)
	if _disc:
		_disc.visible = false
	if Combat.inst:
		Combat.inst.wrecks += 1
		Combat.inst.explode(global_position + Vector3(0, 0.6, 0), 6.5, 110.0, last_attacker)
	exploded.emit()


func _wind_at(p: Vector3) -> Vector3:
	if wind_override.x != INF:
		return wind_override
	return WindField.velocity_at(p)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var t0 := Prof.t()
	var dt := state.step
	var dv := state.linear_velocity - _set_vel
	flight.pos = state.transform.origin
	flight.basis = state.transform.basis.orthonormalized()
	flight.vel = state.linear_velocity
	flight.w_b = flight.basis.inverse() * state.angular_velocity
	_wind_t -= dt
	if _wind_t <= 0.0:
		_wind_t = 0.05
		_wind = _wind_at(flight.pos)
	flight.wind = _wind
	flight.throttle = lever
	flight.pitch_in = pitch_cmd if not wrecked else 0.0
	flight.roll_in = bank_in if not wrecked else 0.0
	flight.steer_in = bank_in if not wrecked else 0.0
	flight.brake_in = 1.0 if (driver == null and not scripted) else (brk_in if flight.is_grounded() else 0.0)
	flight.grip = clampf(surface_grip, 0.3, 1.0) * (1.0 - 0.2 * Atmosphere.wetness)
	flight.crr = clampf(0.012 + 0.006 * (surface_roll - 1.0), 0.012, 0.05)
	flight.accelerate(dt)
	state.linear_velocity = flight.vel
	state.angular_velocity = flight.basis * flight.w_b
	_set_vel = flight.vel
	if not _first and state.get_contact_count() > 0 and dv.length() > 2.5:
		_hit(dv.length())
	_first = false
	Prof.add(&"vehicle_forces", t0)


func _process(delta: float) -> void:
	if sight_hidden:
		return
	var eng := flight.engine
	_prop_angle = fmod(_prop_angle + (4.0 + 70.0 * eng) * delta, TAU)
	_prop.rotation.z = _prop_angle
	_disc.visible = eng > 0.35 and not wrecked
	(_disc.material_override as StandardMaterial3D).albedo_color.a = clampf(eng * 0.26, 0.0, 0.26)
	var k := 1.0 - exp(-10.0 * delta)
	_elev = lerpf(_elev, -pitch_cmd * 0.45, k)
	_ail = lerpf(_ail, bank_in * 0.4, k)
	_rud = lerpf(_rud, -bank_in * 0.3, k)
	_steer_vis = lerpf(_steer_vis, bank_in * 0.55, k)
	_elevator.rotation.x = _elev
	_rudder.rotation.y = _rud
	_ail_l.rotation.x = -_ail
	_ail_r.rotation.x = _ail
	_nose.rotation.y = _steer_vis if flight.wheel_contact[0] else 0.0
	_update_shadow()


func _update_shadow() -> void:
	var p := global_position
	var gy := Terrain.height(p.x, p.z)
	var fwd := -global_transform.basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	_shadow.global_position = Vector3(p.x, gy + 0.14, p.z)
	_shadow.global_rotation = Vector3(0.0, yaw, 0.0)
	_shadow.scale = Vector3(maxf(0.55, absf(cos(flight.bank))), 1.0, maxf(0.6, absf(cos(flight.pitch))))
	_shadow.transparency = clampf(altitude / 700.0, 0.0, 0.7)
