class_name Vehicle
extends RigidBody3D

signal impact(strength: float)
signal hit_vehicle(other: Vehicle, dv: float)
signal exploded

@export var kind := "car"
@export var body_color := Color(0.7, 0.1, 0.1)
@export var variant := 0
@export var length := 4.4
@export var width := 1.85
@export var body_height := 1.45
@export var roof_height := 1.1
@export var track := 1.55
@export var cg_to_front := 1.25
@export var cg_to_rear := 1.35
@export var cg_height := 0.55
@export var cg_rear_offset := 0.0
@export var vehicle_mass := 1350.0
@export var tire_mu := 1.28
@export var slip_peak := 0.14
@export var tire_shape := 1.45
@export var rear_grip_factor := 1.05
@export var brake_torque_force := 15000.0
@export var brake_front_bias := 0.64
@export var handbrake_force := 7000.0
@export var steer_max := 0.62
@export var steer_rate := 3.2
@export var steer_return := 5.0
@export var cornering_drag := 0.07
@export var slide_drag := 0.15
@export var yaw_inertia_k := 1.05
@export var traction_control := true
@export var stability := 1.75
@export var rear_drive := true
@export var drag_coef := 0.42
@export var rolling_coef := 0.013
@export var wheel_radius := 0.31
@export var final_drive := 3.9
@export var gears: PackedFloat32Array = PackedFloat32Array([3.3, 2.1, 1.45, 1.1, 0.88])
@export var reverse_ratio := 3.2
@export var idle_rpm := 900.0
@export var peak_torque := 225.0
@export var accel_k := 1.0
@export var peak_rpm := 3800.0
@export var redline := 6500.0
@export var shift_time := 0.2
@export var drivetrain_eff := 0.85
@export var self_align := 0.55
@export var drift_stability_cut := 0.65
@export var player_grip := 1.2
@export var spin_limit := 2.3
@export var max_hp := 700.0
@export var police := false
var radio_station := -1
@export var fuel_capacity := 50.0
@export var model := "sedan"
@export var livery := ""
@export var paint2 := Color(0.1, 0.1, 0.1)
@export var wear := Vector4.ZERO
@export var ai_vmax := INF
@export var engine_cyl := 4
@export var engine_sound := "petrol"
@export var uses_fuel := true
@export var two_wheel := false
@export var heavy := false
@export var part_hp_k := 1.0
@export var stiff_k := 1.0
@export var crash_k := 1.0
@export var beam_width := 9.0
@export var beam_reach := 18.0
@export var bottom := 0.26
@export var quirk_tail := 0.0
@export var quirk_hop := 0.0
@export var quirk_lean := 1.0
@export var quirk_soft := 1.0
var engine_tune: Dictionary = {}
var _hop_phase := 0.0
const PEDAL_POWER := 420.0
const SPRINT_POWER := 900.0

var throttle := 0.0
var brake := 0.0
var steer_input := 0.0
var handbrake := false
var sprint_want := false
var sprint := 0.0
var auto_reverse := true
var driver: Node = null
var entry_user: Node
var jack_claim: Node
var jack_hint := 0.0
var _entry_geometry: Dictionary
var _door: MeshInstance3D
var _passenger_door: MeshInstance3D
var _door_angle := 0.0
var steer := 0.0
var steer_cap := 0.6
var sliding := 0.0
var rpm := 900.0
var gear := 1
var surface_grip := 1.0
var surface_roll := 1.0
var surface_name := "asphalt"
var wheel_slip := PackedFloat32Array([0, 0, 0, 0])
var fuel := 50.0
var horn := false

var rider: BikeRider
var occupants: CarOccupants
var _spec: Dictionary
var _eject_dv := 0.0
var _throw: Array = []
var _bar_kind := ""
var _body: MeshInstance3D
var _shift_timer := 0.0
var _accel_long := 0.0
var _accel_lat := 0.0
var _prev_vel := Vector3.ZERO
var _impact_cool := 0.0
var surface_query: Callable
var _surface_timer := 0.0
var _skids: SkidMarks
var _skid_keys: PackedStringArray = []
var _tc := 1.0
var _scrub_long := 0.0
var _vfx: VehicleFx
var _tails: Array[MeshInstance3D] = []
var _heads: Array[MeshInstance3D] = []
var indicator := 0
var _ind_l: Array[MeshInstance3D] = []
var _ind_r: Array[MeshInstance3D] = []
var _ind_t := 0.0
var _ind_lit := false
var _ind_armed := false
var _ind_yaw0 := 0.0
var _spot: SpotLight3D
var _lamp_state := -1
var _was_lying := false
var _scrape_t := 0.0
var _scorch := 0
static var _cone_mat: ShaderMaterial
var _cone: MeshInstance3D
var _cone_reach := 18.0
var _cone_key := Vector3(INF, 0.0, 0.0)
static var _lamp_shader: Shader
static var _lamp_mat: ShaderMaterial
var _beta := 0.0
var hp := 700.0
var wrecked := false
var siren := false
var last_attacker: Node = null
var _burn_t := 0.0
var _fused := false
var _wreck_t := 0.0
var _explode_pending := false
var _crash_dmg := 0.0
var _crash_other: Vehicle = null
var _crash_dv := 0.0
var _crime_cd := 0.0
var _dmg_smoke: ParticleStream
var _dmg_fire: ParticleStream
var _bar_mats: Array[StandardMaterial3D] = []
var _siren_t := 0.0
var parts: CarParts
var _broken_lamps: Dictionary = {}
var _part_hits: Array = []
var deform: CarDeform
var _col: CollisionShape3D
var _col_box: BoxShape3D
var _rest_shape: Shape3D
var _bike_half := 0.3
var _hull_reach := 0.0
var _hull_manned := false
var _sag := Vector3.ZERO
var _sag_v := Vector3.ZERO
var _sag_moving := false
var systems: CarSystems
var _wob := 0.0
var _lamp_home: Dictionary = {}
var _dent_hit: Array = []
var roll: CarRoll
var _tilt: Node3D
var _side_f := 0.0
var _fwd_f := 0.0
var _shove := 0.0
var _lod_k := 1
var _skid_on := false
var _tilt_key := Vector4.ZERO
var _ground_key := Vector3(INF, 0.0, 0.0)
var _ground_b := Basis()
var _ground_dy := 0.0
var deck := 0.0
var _on_slab := false
var _slab_t := 0.0
var _rise := 0.0
var _fall_y := 0.0
var _fall_v := 0.0
var _lod_tick := 0
var _tilt_pos := Vector3(INF, 0.0, 0.0)
var _tilt_fwd := Vector3.ZERO
var _tilt_age := 0
var _susp_moving := false
var _step_acc := 0.0
var _step_n := 0
var _vis_acc := 0.0
var _vis_n := 0
var _step_phase := 0
var _susp_ready := false
var _hy_x := INF
var _hy_z := 0.0
var _hy := 0.0
var _hy_age := 0
var track_airborne := false
var _track_vy := 0.0
var _suspension := preload("res://scripts/vehicles/car_suspension.gd").new()
var _tick_vel := Vector3.ZERO
var _tick_spin := Vector3.ZERO
var _lowside := 0.0
var _lowside_side := 0.0
var _still_t := 0.0
var _crash_frame := -1000
var _crash_level := 0.0
var _scrape_frame := -1000
var _pre_impact_velocity := Vector3.ZERO
var _impact_frame := -1
var flooded := false
var _flood_t := 0.0
var _soak_t := 0.0
var _wet_drag := 0.0
var _wd_t := 0.0
var _sink_dy := 0.0
var _skip_air := false
var _skip_y := 0.0
var _skip_vy := 0.0
var _skip_v := Vector3.ZERO
var _skip_dy := 0.0
var skip_hops := 0
var _tilt_sink := 0.0
var _splash_t := 0.0
var _bub_t := 0.0
static var focus := Vector3.ZERO
static var all: Array[Vehicle] = []
var sight_hidden := false


func _enter_tree() -> void:
	if not all.has(self):
		all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func _ready() -> void:
	add_to_group("vehicles")
	if police:
		add_to_group("police_cars")
	hp = max_hp
	_step_phase = get_instance_id() % 12
	_spec = VehicleModels.spec(model)
	_eject_dv = float(_spec.get("eject_dv", 0.0))
	fuel = fuel_capacity * randf_range(0.35, 0.95)
	mass = vehicle_mass
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.4
	continuous_cd = two_wheel
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = 2
	collision_mask = 1 | 2
	inertia = Vector3(0, vehicle_mass * (length * length + width * width) / 12.0 * yaw_inertia_k, 0)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.0
	pm.absorbent = true
	physics_material_override = pm
	_col = CollisionShape3D.new()
	_col_box = BoxShape3D.new()
	_col_box.size = Vector3(width, body_height, length)
	_col.shape = _col_box
	_col.position = Vector3(0, body_height * 0.5, 0)
	_rest_shape = _col_box
	if two_wheel:
		_fit_bike_hull(0.0, false)
	add_child(_col)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, body_height * 0.5, cg_rear_offset * (cg_to_front + cg_to_rear))
	_tilt = Node3D.new()
	_tilt.name = "Tilt"
	add_child(_tilt)
	if not (self is Aircraft):
		var shade := ContactShade.make_blob(width * 0.68, length * 0.62, 0.7)
		shade.position.y = 0.05
		add_child(shade)
	roll = CarRoll.new()
	roll.setup(self)
	_body = MeshInstance3D.new()
	_entry_geometry = VehicleBody.entry_meshes(model, livery, variant)
	_body.mesh = _entry_geometry["body"]
	_body.material_override = VehicleBody.material()
	_tilt.add_child(_body)
	if _entry_geometry.has("door"):
		_door = MeshInstance3D.new()
		_door.name = "DriverDoor"
		_door.mesh = _entry_geometry["door"]
		_door.material_override = VehicleBody.material()
		_tilt.add_child(_door)
		if _entry_geometry["paired"]:
			_passenger_door = MeshInstance3D.new()
			_passenger_door.name = "PassengerDoor"
			_passenger_door.mesh = _door.mesh
			_passenger_door.material_override = _door.material_override
			_passenger_door.transform = Transform3D.FLIP_X
			_tilt.add_child(_passenger_door)
	_apply_paint()
	_make_lights()
	_bar_kind = VehicleModels.bar_kind(_spec, livery, variant)
	if _bar_kind != "":
		_make_lightbar()
	parts = CarParts.new()
	parts.name = "Parts"
	_tilt.add_child(parts)
	parts.setup(self)
	deform = CarDeform.new(self)
	if kind != "bike":
		systems = CarSystems.new()
		systems.setup(self)
	_settle_ground.call_deferred()


func _settle_ground() -> void:
	if not is_inside_tree():
		return
	var p := global_position
	var gy := Terrain.height(p.x, p.z)
	if absf(p.y - gy) > 0.001:
		global_position = Vector3(p.x, gy, p.z)
	_update_tilt(true)


func _ground_tilt() -> bool:
	var p := global_position
	var f := -global_transform.basis.z
	if freeze:
		_suspension.active = false
	if _suspension.active:
		var a := _suspension.angles
		var dy := _suspension.heave
		if not track_airborne:
			dy += _floor_rise(p)
			a.x += _deck_pitch(p, f)
		var pose := Vector3(a.x, a.y, dy)
		if pose.is_equal_approx(_ground_key):
			return false
		_ground_key = pose
		_ground_b = Basis.from_euler(Vector3(a.x, 0.0, a.y))
		_ground_dy = dy
		return true
	_tilt_age += 1
	if _tilt_age < 30 and p.distance_squared_to(_tilt_pos) < 0.0025 and f.distance_squared_to(_tilt_fwd) < 0.00001:
		return false
	_tilt_age = 0
	_tilt_pos = p
	_tilt_fwd = f
	f.y = 0.0
	f = f.normalized()
	var r := Vector3(-f.z, 0.0, f.x)
	var hl := length * 0.4
	var hw := width * 0.45
	if track_airborne:
		_ground_key = Vector3(atan2(_track_vy, maxf(linear_velocity.length(), 1.0)) * signf(f.dot(linear_velocity)), 0, 0)
		_ground_b = Basis.from_euler(_ground_key)
		_ground_dy = 0.08
		return true
	var h_f := Terrain.height(p.x + f.x * hl, p.z + f.z * hl)
	var h_b := Terrain.height(p.x - f.x * hl, p.z - f.z * hl)
	var h_r := Terrain.height(p.x + r.x * hw, p.z + r.z * hw)
	var h_l := Terrain.height(p.x - r.x * hw, p.z - r.z * hw)
	var key := Vector3(atan2(h_f - h_b, 2.0 * hl), atan2(h_r - h_l, 2.0 * hw), (h_f + h_b + h_r + h_l) * 0.25 - p.y)
	var rise := _floor_rise(p)
	if not two_wheel:
		key.z += rise
		key.x += _deck_pitch(p, f)
	if key.is_equal_approx(_ground_key):
		return false
	_ground_key = key
	_ground_b = Basis.from_euler(Vector3(key.x, 0.0, key.y))
	_ground_dy = key.z
	return true


func _floor_rise(p: Vector3) -> float:
	var rise := WorldChunk._ground_offset(p.x, p.z)
	if _rise - rise > 0.4 and not freeze:
		_fall_y = _rise - rise
		_fall_v = 0.0
	_rise = rise
	return rise


func _deck_pitch(p: Vector3, f: Vector3) -> float:
	if deck <= 0.0:
		return 0.0
	var hl := length * 0.4
	var climb := RailNetwork.surface_offset(p.x + f.x * hl, p.z + f.z * hl) - RailNetwork.surface_offset(p.x - f.x * hl, p.z - f.z * hl)
	return atan2(clampf(climb, -0.6, 0.6), 2.0 * hl)


func _deck_step(delta: float) -> void:
	_slab_t -= delta
	if _slab_t > 0.0:
		return
	_slab_t = 0.1
	var net := RailNetwork.inst
	if net == null or net.slabs.is_empty():
		return
	var p := global_position
	deck = RailNetwork.surface_offset(p.x, p.z)
	var on := deck > 0.0
	if on == _on_slab:
		return
	if not on:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var c := global_transform * Vector3(sx * (width * 0.5 + 0.1), 0.0, sz * (length * 0.5 + 0.1))
				if RailNetwork.surface_offset(c.x, c.z) > 0.0:
					return
	_on_slab = on
	for slab in net.slabs:
		if not is_instance_valid(slab):
			continue
		if on:
			add_collision_exception_with(slab)
		else:
			remove_collision_exception_with(slab)


func _update_tilt(force := false, delta := 0.0) -> void:
	if _tilt == null or roll == null:
		return
	var moved := _ground_tilt()
	if force:
		_fall_y = 0.0
	elif _fall_y > 0.0:
		_fall_v += 9.8 * delta
		_fall_y = maxf(_fall_y - _fall_v * delta, 0.0)
	var key := Vector4(roll.phi, roll.lean, roll.pitch, roll.cg_now)
	var dy := _sink_dy + _skip_dy + _fall_y
	_step_sag(force, delta)
	var same := not force and not moved and not _sag_moving and key.is_equal_approx(_tilt_key) and is_equal_approx(dy, _tilt_sink)
	if not same or two_wheel:
		_tilt_key = key
		_tilt_sink = dy
		var b := roll.visual_basis()
		var base := _ground_b * Basis.from_euler(Vector3(_sag.x, 0.0, _sag.y))
		_tilt.transform = Transform3D(base * b, base * roll.visual_origin(b) + Vector3(0.0, _ground_dy + dy - _sag.z, 0.0))
		if two_wheel and parts and not track_airborne:
			_tilt.position.y += parts.seat_cycle(_tilt.global_transform, dy, roll.wheels_down == 2)
	if parts and not two_wheel and (force or not same or _susp_moving) and (force or _lod_k <= 2):
		_susp_moving = parts.suspend(_tilt.global_transform, delta, force or not _susp_ready)
		_susp_ready = true


func sag_target() -> Vector3:
	var out := Vector3.ZERO
	if two_wheel or parts == null:
		return out
	var drop := clampf(bottom - 0.05, 0.12, minf(wheel_radius * 0.7, 0.22))
	var wb := cg_to_front + cg_to_rear
	for i in 4:
		if parts.missing_wheels[i] == 0:
			continue
		out.x += (-1.0 if i < 2 else 1.0) * 0.75 * drop / wb
		out.y += (1.0 if i % 2 == 0 else -1.0) * 0.75 * drop / track
		out.z += 0.25 * drop
	out.z = minf(out.z, drop)
	return out


func _step_sag(snap: bool, delta: float) -> void:
	var target := sag_target()
	_sag_moving = not _sag.is_equal_approx(target) or _sag_v.length_squared() > 1e-5
	if not _sag_moving:
		return
	if snap:
		_sag = target
		_sag_v = Vector3.ZERO
		return
	var step := minf(delta, 0.05)
	_sag_v += ((target - _sag) * 120.0 - _sag_v * 11.0) * step
	_sag += _sag_v * step
	if _sag.distance_squared_to(target) < 1e-6 and _sag_v.length_squared() < 1e-4:
		_sag = target
		_sag_v = Vector3.ZERO


func lamp_heads() -> Array[MeshInstance3D]:
	return _heads


func lamp_tails() -> Array[MeshInstance3D]:
	return _tails


func _fit_bike_hull(reach: float, manned: bool) -> void:
	_hull_reach = reach
	_hull_manned = manned
	var sp := VehicleModels.spec(model)
	var axles: Array = sp["axles"]
	var front: Dictionary = axles[0]
	var rear: Dictionary = axles[axles.size() - 1]
	var tyre := maxf(float(front["w"]), float(rear["w"])) * 0.5 + 0.04
	_bike_half = clampf(width * 0.26, tyre + 0.05, 0.38)
	var top := roof_height if manned else float(sp["ride"]["bars"][0]) + 0.05
	var rows := [Vector2(tyre, float(front["z"]) - float(front["r"]) - 0.05), Vector2(_bike_half, float(front["z"]) * 0.45),
		Vector2(_bike_half, float(rear["z"]) * 0.65), Vector2(tyre, float(rear["z"]) + float(rear["r"]) + 0.05),
		Vector2(width * 0.5, float(sp["ride"]["bars"][1]))]
	var points := PackedVector3Array()
	for row: Vector2 in rows:
		for side: float in [-1.0, 1.0]:
			var half := row.x
			if side == signf(reach):
				half = maxf(half, absf(reach))
			points.append(Vector3(side * half, 0.08, row.y))
			points.append(Vector3(side * half, top, row.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_col.shape = shape
	_col.position = Vector3.ZERO
	_rest_shape = shape


func set_collision_hull(shape: Shape3D) -> void:
	_col.shape = shape


func clear_mount() -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _col.shape
	query.collision_mask = 1 | 2
	query.exclude = [get_rid()]
	query.transform = _col.global_transform
	query.margin = 0.06
	var space := get_world_3d().direct_space_state
	var hit := space.get_rest_info(query)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	normal.y = 0.0
	normal = normal.normalized()
	var start := query.transform
	var directions: Array[Vector3] = [normal, -normal, global_basis.x, -global_basis.x, global_basis.z, -global_basis.z]
	for step in range(1, 26):
		for dir in directions:
			var shift := dir * (0.05 * step)
			query.transform = start.translated(shift)
			if space.intersect_shape(query, 1).is_empty():
				if absf(dir.dot(global_basis.x)) > 0.7:
					for extra in 7:
						query.transform = query.transform.translated(dir * 0.05)
						if not space.intersect_shape(query, 1).is_empty():
							break
						shift += dir * 0.05
				global_position += shift
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO
				reset_physics_interpolation()
				return


func restore_collision() -> void:
	if _col and _rest_shape and _col.shape != _rest_shape:
		_col.shape = _rest_shape


func lod() -> int:
	return _lod_k


func refresh_lamps() -> void:
	_lamp_state = -1


func lamp_nodes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	out.append_array(_heads)
	out.append_array(_tails)
	out.append_array(_ind_l)
	out.append_array(_ind_r)
	return out


func lamp_home(lamp: MeshInstance3D) -> Vector3:
	return _lamp_home.get(lamp, lamp.position)


func body_node() -> MeshInstance3D:
	return _body


func lamp_is_broken(lamp: MeshInstance3D) -> bool:
	return _broken_lamps.has(lamp)


func engine_running() -> bool:
	return not wrecked and not flooded and (not uses_fuel or fuel > 0.0) and (systems == null or systems.alive())


func _restore_lamps() -> void:
	_broken_lamps.clear()
	for l in _lamp_home:
		var m := l as MeshInstance3D
		m.position = _lamp_home[l]
		m.visible = true
		m.set_instance_shader_parameter("power", 0.0)
	for h in _heads:
		h.set_instance_shader_parameter("lamp_col", Vector3(1.0, 0.95, 0.8))
	_cone.scale = Vector3.ONE
	_cone.position.x = 0.0
	_lamp_state = -1


func lamp_broken(lamp: MeshInstance3D, _head: bool) -> void:
	_broken_lamps[lamp] = true
	lamp.set_instance_shader_parameter("lamp_col", Vector3(0.03, 0.03, 0.03))
	lamp.set_instance_shader_parameter("power", 0.0)
	_lamp_state = -1


func _make_lightbar() -> void:
	var anchor: Array = _spec["anchors"].get("roof", [])
	var cx := 0.0
	var cz := 0.0
	var ry := roof_height
	var half := 0.32
	if anchor.size() == 5:
		cx = (float(anchor[0]) + float(anchor[2])) * 0.5
		cz = (float(anchor[1]) + float(anchor[3])) * 0.5
		ry = anchor[4]
		half = clampf((float(anchor[2]) - float(anchor[0])) * 0.25, 0.32, 0.6)
	var amber := _bar_kind == "amber"
	var anchor_pos: Vector3 = _entry_geometry.get("lightbar", Vector3(cx, ry+0.01, cz))
	if _entry_geometry.has("lightbar"):
		half = 0.32
	var bq := BoxMesh.new()
	bq.size = Vector3(0.22, 0.14, 0.22) if amber else Vector3(0.55, 0.12, 0.26)
	for sx in ([0.0] if amber else [-1.0, 1.0]):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = _bar_idle()
		var mi := MeshInstance3D.new()
		mi.mesh = bq
		mi.material_override = m
		mi.position = anchor_pos + Vector3(sx * half, bq.size.y * 0.5, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tilt.add_child(mi)
		_bar_mats.append(m)


func _bar_idle() -> Color:
	return Color(0.4, 0.25, 0.03) if _bar_kind == "amber" else Color(0.1, 0.14, 0.3)


func _update_lightbar(delta: float) -> void:
	if _bar_mats.is_empty():
		return
	if _bar_kind == "amber":
		if driver == null or wrecked:
			_bar_mats[0].albedo_color = _bar_idle()
			return
		_siren_t += delta
		_bar_mats[0].albedo_color = Color(3.2, 1.9, 0.2) if int(_siren_t * 3.0) % 2 == 0 else _bar_idle()
		return
	if not siren or wrecked:
		for m in _bar_mats:
			m.albedo_color = _bar_idle()
		return
	_siren_t += delta
	var step := int(_siren_t * 8.0) % 8
	for i in _bar_mats.size():
		var on := step < 3 and step != 1 if i == 0 else step >= 4 and step != 5 and step < 7
		_bar_mats[i].albedo_color = Color(0.35, 0.55, 3.2) if on else _bar_idle()


func take_damage(amount: float, info: Dictionary) -> void:
	if wrecked or flooded:
		return
	var crash: bool = info.get("kind", "") == "crash"
	if crash:
		# A fall can damage these frames without making them unrideable.
		var floor_hp := minf(hp, max_hp * 0.25) if _keeps_wheels_in_crashes() else 1.0
		hp = maxf(hp - amount, floor_hp)
	else:
		hp -= amount
	if parts and info.has("from") and not crash:
		var struck: Vector3 = info.get("at", info["from"])
		parts.hit_from(struck, amount / 12.0)
		if systems:
			var lf := to_local(struck)
			var k := minf((width * 0.5) / maxf(absf(lf.x), 0.01), (length * 0.5) / maxf(absf(lf.z), 0.01))
			systems.shot(Vector2(lf.x, lf.z) * minf(k, 1.0), amount)
	var src: Variant = info.get("source")
	if src is Player:
		last_attacker = src as Player
		if police and _crime_cd <= 0.0 and driver != src:
			_crime_cd = 1.0
			Wanted.crime_at(0.5, global_position)
	if uses_fuel and hp <= max_hp * 0.15 and _burn_t <= 0.0:
		_burn_t = 0.001
	if hp <= 0.0:
		_explode_pending = true


func health_ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0)


func fuel_ratio() -> float:
	return clampf(fuel / fuel_capacity, 0.0, 1.0)


func repair() -> void:
	if wrecked or flooded:
		return
	hp = max_hp
	_burn_t = 0.0
	_fused = false
	_explode_pending = false
	_scorch = 0
	if deform:
		deform.reset()
	if systems:
		systems.reset()
	_restore_lamps()
	if parts:
		parts.rebuild()
	if roll:
		roll.reset()


func repair_part(part: int, target: float) -> void:
	if systems == null or wrecked or flooded:
		return
	systems.repair_part(part, target)
	if part == CarSystems.FUEL and _burn_t > 0.0 and hp > max_hp * 0.15:
		_burn_t = 0.0
		_explode_pending = false
		_fused = false


func repaint(col: Color) -> void:
	body_color = col
	if deform:
		deform.reset()
	if parts:
		parts.rebuild()
	_body.mesh = VehicleBody.entry_meshes(model, livery, variant)["body"]
	_apply_paint()


func _apply_paint() -> void:
	_paint_mesh(_body)
	if _door:
		_paint_mesh(_door)
	if _passenger_door:
		_paint_mesh(_passenger_door)


func _paint_mesh(mesh: MeshInstance3D) -> void:
	mesh.set_instance_shader_parameter("paint", Vector3(body_color.r, body_color.g, body_color.b))
	mesh.set_instance_shader_parameter("paint2", Vector3(paint2.r, paint2.g, paint2.b))
	mesh.set_instance_shader_parameter("wear", wear)
	if _spec["cat"] == "car":
		var axle: Array = _spec["axles"]
		mesh.set_instance_shader_parameter("arches", Vector4(axle[0]["z"], axle[1]["z"], wheel_radius, float(axle[0]["x"]) - float(axle[0]["w"]) * 0.53))
	mesh.set_instance_shader_parameter("dims", Vector4(width * 0.5, length * 0.5, 1.0 if wrecked else 0.0, 0.0))


func _burn_fuel(delta: float) -> void:
	if wrecked or fuel <= 0.0 or not uses_fuel or not (driver is Player):
		return
	var load_k := maxf(throttle, brake if gear < 0 else 0.0) * (0.35 + 0.65 * rpm / redline)
	var rate := (0.004 + 0.05 * load_k) * (2.5 if heavy else 1.0)
	fuel = maxf(0.0, fuel - rate * delta)


func explode() -> void:
	if wrecked:
		return
	wrecked = true
	_explode_pending = false
	hp = 0.0
	siren = false
	_burn_t = 0.0
	_wreck_t = 12.0
	_apply_paint()
	var drv := driver
	if drv is Player:
		(drv as Player).kill_in_vehicle()
	elif drv and drv.has_method("release"):
		drv.call("release")
	driver = null
	if Combat.inst and Combat.inst.player and Combat.inst.player.riding == self:
		Combat.inst.player.kill_in_vehicle()
	clear_controls()
	handbrake = true
	_cone.visible = false
	for t in _tails:
		t.set_instance_shader_parameter("power", 0.0)
	for h in _heads:
		h.visible = false
	if _spot:
		_spot.visible = false
	if parts:
		parts.blow_off()
	if Combat.inst:
		Combat.inst.wrecks += 1
		Combat.inst.explode(global_position + Vector3(0, 0.6, 0), 6.5, 110.0, last_attacker)
	exploded.emit()


func _update_damage(delta: float) -> void:
	_crime_cd = maxf(0.0, _crime_cd - delta)
	if not _throw.is_empty():
		var pend := _throw
		_throw = []
		_throw_rider(float(pend[0]), pend[1] as Vector3)
		if _lowside_side != 0.0:
			roll.lay_down(_lowside_side)
			_lowside_side = 0.0
	if _crash_dmg > 0.0:
		var src: Node = driver
		var d := _crash_dmg
		_crash_dmg = 0.0
		take_damage(d, {"source": src, "kind": "crash"})
	if _crash_other and is_instance_valid(_crash_other):
		hit_vehicle.emit(_crash_other, _crash_dv)
	_crash_other = null
	if systems and not wrecked:
		systems.tick(delta, engine_running() and driver != null, throttle)
		var lk := systems.leak()
		if lk > 0.0:
			fuel = maxf(0.0, fuel - lk * delta)
		if systems.tank_ruptured and _burn_t <= 0.0 and not flooded:
			_burn_t = 0.001
	if _burn_t > 0.0 and not wrecked:
		var held := driver is Player and Growth.has("long_fuse")
		_fused = _fused or held
		var drain := max_hp * 0.015 * delta
		hp = maxf(hp - drain, minf(hp, 1.0)) if _fused else hp - drain
		if not held:
			_burn_t += delta
			if _burn_t > 8.0 or hp <= 0.0:
				_explode_pending = true
	if _explode_pending and not wrecked:
		explode()
	if wrecked:
		_wreck_t -= delta
	var r := health_ratio()
	_update_scorch(r)
	var eng := 1.0 if systems == null else minf(systems.hp[CarSystems.ENGINE], 1.0 if not systems.steaming() else 0.45)
	var smoking := (((r < 0.4 or eng < 0.5) and not wrecked and uses_fuel) or (wrecked and _wreck_t > -60.0)) and not flooded
	var burning := (_burn_t > 0.0 and not wrecked) or (wrecked and _wreck_t > 0.0)
	if smoking and _dmg_smoke == null:
		_dmg_smoke = _make_fx(false)
	if _dmg_smoke:
		_dmg_smoke.emitting = smoking
		_dmg_smoke.color = Color(0.12, 0.12, 0.12, 0.6) if r < 0.2 or wrecked or eng < 0.2 else (Color(0.85, 0.87, 0.9, 0.4) if r >= 0.4 and systems != null and systems.steaming() else Color(0.55, 0.55, 0.55, 0.45))
	if burning and _dmg_fire == null:
		_dmg_fire = _make_fx(true)
	if _dmg_fire:
		_dmg_fire.emitting = burning


func _bike_fall_damage(delta: float) -> void:
	var lying := roll.wheels_down == 0 and not wrecked
	var s := speed()
	var side := signf(roll.phi)
	if lying and not _was_lying and s > 1.2:
		_bike_scrape(side, s, 1.0)
	elif lying and s > 2.0:
		_scrape_t -= delta
		if _scrape_t <= 0.0:
			_scrape_t = 0.25
			_bike_scrape(side, s, 0.25)
	_was_lying = lying


func _bike_scrape(side: float, s: float, k: float) -> void:
	var amt := clampf(s / 9.0, 0.12, 1.0) * k
	if deform:
		deform.scrape(side, amt)
	if parts:
		parts.hit(Vector3(side * width * 0.5, 0.0, 0.0), s * 0.5 * k, true)
		parts.bend_bars(side * 0.1 * amt)
	_crash_dmg += minf(s * 1.1 * k * crash_k, max_hp * 0.07)
	crash_sound(s, Sfx.Hit.SCRAPE)


func _update_scorch(r: float) -> void:
	if deform == null or not two_wheel:
		return
	var level := 0 if r > 0.6 else (1 if r > 0.35 else 2)
	if level > _scorch:
		deform.blacken(0.18 * float(level - _scorch))
		_scorch = level


func skip_air_y() -> float:
	return _skip_y if _skip_air else NAN


func is_skipping() -> bool:
	return _skip_air


func _skip_contact() -> Vector3:
	var p := global_position
	var v := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var dir := v.normalized() if v.length_squared() > 0.01 else forward()
	var best := Vector3(p.x, 0.0, p.z)
	var best_d := Terrain.water_depth(p.x, p.z)
	var q := p + dir * length * 0.4
	var dq := Terrain.water_depth(q.x, q.z)
	if dq > best_d:
		best_d = dq
		best = Vector3(q.x, 0.0, q.z)
	best.y = best_d
	return best


func _skip_try() -> bool:
	if wrecked or flooded or heavy or _lod_k != 1 or not Terrain.has_water():
		return false
	var v := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var spd := v.length()
	if spd < WaterState.skip_speed(vehicle_mass):
		return false
	var f := forward()
	if v.dot(f) < spd * 0.7 or global_basis.y.y < 0.8:
		return false
	if roll != null and roll.tipped:
		return false
	var c := _skip_contact()
	if c.y < WaterState.SKIP_DEPTH:
		return false
	var lv := Terrain.water_level(c.x, c.z)
	_skip_v = Vector3(v.x * WaterState.SKIP_KEEP, 0.0, v.z * WaterState.SKIP_KEEP)
	linear_velocity = _skip_v
	angular_velocity.y += randf_range(-0.3, 0.3)
	_skip_air = true
	_skip_y = lv
	_skip_vy = WaterState.skip_lift(spd)
	_soak_t = 0.0
	_wet_drag = 0.0
	skip_hops += 1
	Splash.burst(c.x, c.z, Splash.Kind.BIG, 1.0, lv)
	Splash.burst(c.x, c.z, Splash.Kind.RIPPLE, 1.0, lv)
	var wp := wheel_positions()
	for i in 2:
		Splash.burst(wp[i].x, wp[i].z, Splash.Kind.SPLASH, 1.0, lv)
	return true


func _skip_step(delta: float) -> void:
	var p := global_position
	if _skip_air:
		_skip_vy -= WaterState.SKIP_GRAVITY * delta
		linear_velocity = Vector3(_skip_v.x, linear_velocity.y, _skip_v.z)
		_skip_y += _skip_vy * delta
		var gy := Terrain.height(p.x, p.z)
		var lv := Terrain.water_level(p.x, p.z)
		var floor_y := gy if lv < Terrain.NO_WATER * 0.5 else maxf(gy, lv)
		if _skip_y <= floor_y and _skip_vy < 0.0:
			_skip_y = floor_y
			_skip_air = false
			_wd_t = 0.0
			_skip_try()
		_skip_dy = _skip_y - gy if _skip_air else maxf(_skip_y - gy, 0.0)
		return
	if _skip_dy > 0.0:
		_skip_dy = move_toward(_skip_dy, 0.0, 4.0 * delta)
	_skip_try()


func _water_step(delta: float) -> void:
	if wrecked or not Terrain.has_water():
		return
	if flooded:
		_flood_tick(delta)
		return
	if _skip_air:
		_soak_t = 0.0
		_wet_drag = 0.0
		return
	_wd_t -= delta
	if _wd_t > 0.0:
		return
	_wd_t = 0.1
	var p := global_position
	var f := forward()
	var dc := Terrain.water_depth(p.x, p.z)
	_soak_t = WaterState.soak_step(_soak_t, dc, body_height, 0.1)
	if _soak_t >= WaterState.CAR_FLOOD_DELAY:
		_start_flood()
		return
	var df := Terrain.water_depth(p.x + f.x * length * 0.4, p.z + f.z * length * 0.4)
	_wet_drag = WaterState.vehicle_drag(maxf(dc, df), body_height)
	if _wet_drag <= 0.0 or _lod_k != 1 or absf(speed()) < 2.0:
		return
	_splash_t -= 0.1
	if _splash_t > 0.0:
		return
	_splash_t = 0.18
	var k := clampf(absf(speed()) / 16.0, 0.0, 1.0)
	var wp := wheel_positions()
	for i in 2:
		if Terrain.water_depth(wp[i].x, wp[i].z) > 0.1:
			Splash.burst(wp[i].x, wp[i].z, Splash.Kind.SPLASH, k)


func _start_flood() -> void:
	flooded = true
	_flood_t = 0.0
	_wet_drag = 3.0
	_explode_pending = false
	_burn_t = 0.0
	siren = false
	horn = false
	if systems:
		systems.damage(CarSystems.ENGINE, 2.0)
	_cone.visible = false
	for t in _tails:
		t.set_instance_shader_parameter("power", 0.0)
	for h in _heads:
		h.visible = false
	if _spot:
		_spot.visible = false
	clear_controls()
	var p := global_position
	Splash.burst(p.x, p.z, Splash.Kind.BIG, 1.0)
	Splash.burst(p.x, p.z, Splash.Kind.RIPPLE, 1.0)


func _flood_tick(delta: float) -> void:
	_flood_t += delta
	var p := global_position
	var lv := Terrain.water_level(p.x, p.z)
	var depth := Terrain.water_depth(p.x, p.z)
	var wet := depth > WaterState.CAR_WET
	var target := 0.0
	if wet and lv > Terrain.NO_WATER * 0.5:
		target = WaterState.sink_target(lv, Terrain.height(p.x, p.z), depth)
	var sink_v := maxf(absf(target), WaterState.CAR_SINK_DROP * 0.5) / WaterState.CAR_SINK_TIME
	_sink_dy = move_toward(_sink_dy, target, (sink_v if target < _sink_dy else 3.0) * delta)
	_wet_drag = 3.0 if wet else 0.3
	_bub_t -= delta
	if _bub_t <= 0.0:
		_bub_t = 0.5
		if wet and _lod_k == 1 and _flood_t < 12.0:
			Splash.burst(p.x, p.z, Splash.Kind.BUBBLE, 0.5)
	if driver != null and _flood_t >= WaterState.CAR_EJECT_DELAY and (wet or not (driver is Player)):
		_eject_driver()
	if _flood_t > 40.0 and driver == null and Vector2(p.x - focus.x, p.z - focus.z).length() > 90.0:
		queue_free()


func _water_exit_side() -> int:
	var a := exit_point(-1)
	var b := exit_point(1)
	return -1 if Terrain.water_depth(a.x, a.z) <= Terrain.water_depth(b.x, b.z) else 1


func _eject_driver() -> void:
	var drv := driver
	driver = null
	clear_controls()
	var spot := exit_point(_water_exit_side())
	Splash.burst(spot.x, spot.z, Splash.Kind.BIG, 0.6)
	var pl: Player = null
	if Combat.inst and is_instance_valid(Combat.inst.player):
		pl = Combat.inst.player
	if pl != null and (pl.vehicle == self or pl.riding == self):
		pl.water_eject(self, spot)
	if drv == null or not is_instance_valid(drv) or drv is Player:
		return
	if drv.has_method("release"):
		drv.call("release")
	var seated := CarOccupants.take_driver(self)
	CarOccupants.clear(self)
	if seated and (Combat.inst == null or drv is PoliceDriver or Combat.inst.pedestrians == null):
		seated.queue_free()
	if Combat.inst == null:
		return
	if drv is PoliceDriver:
		Combat.inst.spawn_fighter("police", Terrain.at(spot), WeaponDefs.PISTOL, 70.0, 0.0)
	elif Combat.inst.pedestrians:
		CarOccupants.hand_over(Combat.inst.pedestrians.spawn_loose(Vector2(spot.x, spot.z), Vector2(global_position.x, global_position.z), seated), seated)


func _throw_rider(dv: float, dir: Vector3) -> Node3D:
	var drv := driver
	if drv == null or not is_instance_valid(drv):
		return null
	var lv := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var push := lv * 0.8 + Vector3.UP * 2.0 + dir * dv * 0.4
	var spot := global_position
	if is_instance_valid(entry_user):
		spot += dir * (width * 0.5 + 0.15)
	push = _clear_of_walls(push)
	clear_controls()
	handbrake = true
	if drv is Player:
		(drv as Player).knock_off(push, clampf((dv - 2.0) * 3.0, 3.0, 70.0))
		return drv
	driver = null
	if drv.has_method("release"):
		drv.call("release")
	var body: CharBody = null
	if rider != null and is_instance_valid(rider):
		body = rider.take_body()
		rider = null
	if Combat.inst == null or drv is PoliceDriver or Combat.inst.pedestrians == null:
		if body:
			body.queue_free()
		if Combat.inst and drv is PoliceDriver:
			var cop := Combat.inst.spawn_fighter("police", Terrain.at(spot), WeaponDefs.PISTOL, 70.0, 0.0)
			cop.body.ragdoll(push, 0.8, 0.75, false, 1.4, self)
			return cop
		return null
	else:
		var ped := Combat.inst.pedestrians.spawn_loose(Vector2(spot.x, spot.z), Vector2(spot.x, spot.z) - Vector2(dir.x, dir.z), body)
		ped.thrown(push, dv, self)
		return ped
	return null


func _clear_of_walls(push: Vector3) -> Vector3:
	if not is_inside_tree():
		return push
	var space := get_world_3d().direct_space_state
	for i in 2:
		var flat := Vector3(push.x, 0.0, push.z)
		if flat.length() < 0.5:
			break
		var from := global_position + Vector3.UP * 1.1
		var ray := PhysicsRayQueryParameters3D.create(from, from + flat.normalized() * (1.4 + flat.length() * 0.25), 1, [get_rid()])
		var found := space.intersect_ray(ray)
		if found.is_empty():
			break
		var normal: Vector3 = found["normal"]
		normal.y = 0.0
		normal = normal.normalized()
		push -= normal * minf(0.0, push.dot(normal)) * 1.25
	return push


func knock_rider(dv: float, from: Vector3) -> Node3D:
	var away := global_position - from
	away.y = 0.0
	return _throw_rider(dv, away.normalized() if away.length() > 0.01 else Vector3.ZERO)


func _mount_rider() -> void:
	var r := BikeRider.make(self)
	if r == null:
		return
	rider = r
	_tilt.add_child(r)


func _make_fx(fire: bool) -> ParticleStream:
	var fx := ParticleKit.stream("fire" if fire else "engine_smoke", self)
	fx.extent = Vector3(width * 0.3, 0.1, 0.4)
	fx.position = Vector3(0, roof_height + 0.1, -length * 0.32)
	return fx


func is_tipped() -> bool:
	return roll != null and roll.tipped


func _seat_light(node: MeshInstance3D, pos: Vector3, quad: QuadMesh, signal_lamp: bool) -> void:
	if _entry_geometry.has("lenses"):
		var key := Vector3i(int(signf(pos.x)), int(signal_lamp), int(signf(pos.z)))
		var lens: Array = _entry_geometry["lenses"][key]
		node.mesh = lens[0]
		node.position = lens[1]
	else:
		node.position = LampSeat.seat(_entry_geometry["body"], pos, quad.size * 0.5)


func _make_lights() -> void:
	if _cone_mat == null:
		_cone_mat = ShaderMaterial.new()
		_cone_mat.shader = load("res://shaders/headlight.gdshader")
		_lamp_shader = load("res://shaders/car_lamp.gdshader")
	var reach := beam_reach
	var cone := MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(beam_width, 10.0, reach)
	cone.mesh = q
	cone.material_override = _cone_mat
	cone.set_instance_shader_parameter("beam_size", Vector2(beam_width, reach))
	cone.position = Vector3(0, 0.3, -(length * 0.5 + reach * 0.5 - 0.3))
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.extra_cull_margin = 4.0
	_cone_reach = reach
	cone.visible = false
	add_child(cone)
	_cone = cone
	if _lamp_mat == null:
		_lamp_mat = ShaderMaterial.new()
		_lamp_mat.shader = _lamp_shader
	var lamps: Dictionary = _spec["lamps"]
	var lsz: Array = lamps["size"]
	var lq := QuadMesh.new()
	lq.size = Vector2(float(lsz[0]), float(lsz[1]))
	lq.orientation = PlaneMesh.FACE_Y
	for lp in lamps["tail"]:
		var t := MeshInstance3D.new()
		t.mesh = lq
		t.material_override = _lamp_mat
		_seat_light(t, Vector3(lp[0], lp[1], lp[2]), lq, false)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tilt.add_child(t)
		_tails.append(t)
		_lamp_home[t] = t.position
	for lp in lamps["head"]:
		var h := MeshInstance3D.new()
		h.mesh = lq
		h.material_override = _lamp_mat
		_seat_light(h, Vector3(lp[0], lp[1], lp[2]), lq, false)
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.set_instance_shader_parameter("lamp_col", Vector3(1.0, 0.95, 0.8))
		_tilt.add_child(h)
		_heads.append(h)
		_lamp_home[h] = h.position
	var iq := QuadMesh.new()
	iq.size = Vector2(lq.size.x * 0.6, lq.size.y * 0.75)
	iq.orientation = PlaneMesh.FACE_Y
	for key in ["head", "tail"]:
		var inward := 0.16 if key == "head" else -0.16
		var points: Array = lamps[key]
		if two_wheel and not points.is_empty():
			var center: Array = points[0]
			var offset := width * 0.28
			var half := VehicleModels.surface_half(_spec, float(center[2]), float(center[1]))
			if half > 0.0:
				offset = clampf(half - iq.size.x * 0.5, 0.06, offset)
			points = [[-offset, center[1], center[2]], [offset, center[1], center[2]]]
			inward = 0.0
		for lp in points:
			if absf(float(lp[0])) < 0.3:
				continue
			var il := MeshInstance3D.new()
			il.mesh = iq
			il.material_override = _lamp_mat
			_seat_light(il, Vector3(lp[0], float(lp[1]) + 0.015, float(lp[2]) + inward), iq, true)
			il.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_tilt.add_child(il)
			if float(lp[0]) > 0.0:
				_ind_r.append(il)
			else:
				_ind_l.append(il)
			_ind_paint(il, false)
			_lamp_home[il] = il.position


func set_indicator(mode: int) -> void:
	if mode == indicator:
		return
	indicator = mode
	_ind_t = 0.0
	_ind_armed = false
	_ind_yaw0 = global_rotation.y
	if _ind_lit:
		_ind_set(false, 0)


func toggle_indicator(mode: int) -> void:
	set_indicator(0 if indicator == mode else mode)


func _ind_paint(l: MeshInstance3D, lit: bool) -> void:
	l.set_instance_shader_parameter("lamp_col", Vector3(1.0, 0.6, 0.05) if lit else Vector3(0.5, 0.25, 0.02))
	l.set_instance_shader_parameter("power", 1.0 if lit else 0.0)


func _ind_set(on: bool, mode: int) -> void:
	for l in _ind_l:
		_ind_paint(l, on and mode != 1)
	for l in _ind_r:
		_ind_paint(l, on and mode != -1)
	_ind_lit = on


func _update_indicators(delta: float) -> void:
	var mode := 2 if wrecked and not driver is Player else indicator
	if mode == 0:
		if _ind_lit:
			_ind_set(false, 0)
		return
	_ind_t += delta
	var on := fmod(_ind_t, 0.667) < 0.333
	if on != _ind_lit:
		_ind_set(on, mode)
		if driver is Player:
			Sfx.play_at("tick" if on else "tock", global_position, -8.0)
	if driver is Player and (mode == -1 or mode == 1):
		var turned := -float(mode) * wrapf(global_rotation.y - _ind_yaw0, -PI, PI)
		if turned > 0.5:
			_ind_armed = true
		if _ind_armed and absf(steer_input) < 0.1 and absf(steer) < 0.08:
			set_indicator(0)


func _update_lights() -> void:
	var braking := brake > 0.1 and gear > 0 and speed() > 0.3
	var reversing := gear < 0 and speed() < -0.2
	var st := 2 if reversing else (1 if braking else 0)
	if st != _lamp_state:
		_lamp_state = st
		for t in _tails:
			if _broken_lamps.has(t):
				continue
			if reversing:
				t.set_instance_shader_parameter("lamp_col", Vector3(1.0, 1.0, 0.95))
				t.set_instance_shader_parameter("power", 0.6)
			else:
				t.set_instance_shader_parameter("lamp_col", Vector3(0.65, 0.04, 0.03))
				t.set_instance_shader_parameter("power", 1.0 if braking else 0.0)
	var dark := maxf(Atmosphere.night, Atmosphere.rain * 0.5)
	var heads_ok := _heads.size() if parts == null else parts.heads_left
	var beams := dark > 0.2 and driver != null and heads_ok > 0 and roll.wheels_down > 0
	if _cone.visible != beams:
		_cone.visible = beams
		_cone_key = Vector3(INF, 0.0, 0.0)
	if beams and heads_ok == 1 and _heads.size() > 1 and _cone.scale.x > 0.9:
		var side := 1.0
		for h in _heads:
			if not _broken_lamps.has(h):
				side = signf(h.position.x)
		_cone.scale = Vector3(0.55, 1.0, 0.85)
		_cone.position.x = side * width * 0.3
		_cone_key = Vector3(INF, 0.0, 0.0)
	if beams:
		_fit_cone()
	var want_spot := driver is Player and Atmosphere.night > 0.25 and heads_ok > 0 and roll.wheels_down > 0
	if want_spot and _spot == null:
		_spot = SpotLight3D.new()
		_spot.light_color = Color(1.0, 0.94, 0.8)
		_spot.light_energy = 6.0
		_spot.spot_range = 30.0
		_spot.spot_angle = 38.0
		_spot.spot_attenuation = 0.8
		_spot.shadow_enabled = false
		_spot.position = Vector3(0, 1.4, -length * 0.5)
		_spot.rotation_degrees = Vector3(-14, 0, 0)
		add_child(_spot)
	if _spot:
		_spot.visible = want_spot
		_spot.light_energy = 6.0 if heads_ok >= mini(2, _heads.size()) else 3.2


func _fit_cone() -> void:
	var p := global_position
	var f := -global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var key := Vector3(p.x, p.z, f.x * 7.0 + f.z * 13.0)
	if key.distance_squared_to(_cone_key) < 0.09:
		return
	_cone_key = key
	var r := Vector3(-f.z, 0.0, f.x)
	var base := global_transform * _cone.position
	var reach := _cone_reach * _cone.scale.z
	var up := global_transform.basis.y
	var hs := PackedFloat32Array()
	for i in 5:
		var k := float(i) / 4.0
		var c := base - global_transform.basis.z * reach * (k - 0.5)
		var hw := beam_width * 0.5 * _cone.scale.x * lerpf(0.4, 1.0, k)
		var h := (Terrain.height(c.x, c.z)
			+ Terrain.height(c.x + r.x * hw, c.z + r.z * hw)
			+ Terrain.height(c.x - r.x * hw, c.z - r.z * hw)) / 3.0
		hs.append(clampf((h + Mats.LAYER_HEIGHT["road"] - c.y) / maxf(up.y, 0.5), -3.0, 3.0))
	_cone.set_instance_shader_parameter("h0", hs[0])
	_cone.set_instance_shader_parameter("hgt", Vector4(hs[1], hs[2], hs[3], hs[4]))


func forward() -> Vector3:
	return -global_transform.basis.z


func speed() -> float:
	return linear_velocity.dot(forward())


func jack_active() -> bool:
	if jack_claim == null:
		return false
	if not is_instance_valid(jack_claim):
		jack_claim = null
		return false
	if jack_claim is Player and (jack_claim as Player).entry_target() != self:
		jack_claim = null
		return false
	return true


func set_controls(t: float, b: float, s: float, hb: bool) -> void:
	if jack_active():
		t = 0.0
		b = 1.0
		s = 0.0
		hb = linear_velocity.length() < 0.5
	if is_instance_valid(entry_user):
		t = 0.0
		b = 1.0
		s = 0.0
		hb = true
	if wrecked:
		t = 0.0
		b = 1.0
		hb = true
	if flooded:
		t = 0.0
		b = 0.0
		s = 0.0
		hb = false
	throttle = clampf(t, 0.0, 1.0)
	brake = clampf(b, 0.0, 1.0)
	steer_input = clampf(s, -1.0, 1.0)
	handbrake = hb


func clear_controls() -> void:
	sprint_want = false
	set_controls(0, 0, 0, false)


func entry_side(from: Vector3) -> float:
	return -1.0 if to_local(from).x <= 0.0 else 1.0


func mount_height(body: CharBody) -> float:
	return float(_spec["ride"]["seat"][0]) - (0.94 - 0.32 * 0.49) * body.look.body_scale()


func door_step(side: float, t: float, crouch: float, mount: float) -> Vector3:
	var step := smoothstep(0.23, 0.58, t) * (1.0 - smoothstep(0.0, 0.85, crouch))
	var rear := global_basis.z * (0.32 * step + 0.13 * sin(PI * mount))
	var out := global_basis.x * side * (0.21 * step)
	return rear + out + Vector3.UP * (0.045 * sin(PI * step) - 0.075 * sin(PI * mount))


func entry_stand(side: float) -> Vector3:
	var z: float = _entry_geometry["handle"].z + 0.12 if _door else _spec.get("ride", {}).get("seat", [0.0, 0.0])[1]
	return Vector3(side * (width * 0.5 + 0.5), 0.0, z)


func entry_sill(side: float) -> Vector3:
	if _door:
		var hinge: Vector3 = _entry_geometry["hinge"]
		var middle := (float(_entry_geometry["front"]) + float(_entry_geometry["rear"])) * 0.5
		return Vector3(side * absf(hinge.x) - side * 0.15, hinge.y, middle)
	return Vector3(0.0, 0.0, entry_stand(side).z)


func entry_roof_height(side: float) -> float:
	var sill := entry_sill(side)
	sill.y = minf(float(_entry_geometry["top"]), roof_height)
	return _tilt.to_global(sill).y


func has_entry_door(side := 0.0) -> bool:
	return _door != null and (_passenger_door != null or side == 0.0 or is_equal_approx(side, float(_entry_geometry["side"])))


func entry_grip(angle: float, side: float) -> Vector3:
	if _door:
		var handle: Vector3 = _entry_geometry["handle"]
		if _passenger_door and side > 0.0:
			return _tilt.to_global(Transform3D.FLIP_X * (_door_transform(angle) * handle))
		if not has_entry_door(side):
			return _tilt.to_global(Vector3(side * absf(handle.x), handle.y, handle.z))
		return _tilt.to_global(_door_transform(angle) * handle)
	var ride: Dictionary = _spec.get("ride", {})
	var bars: Array = ride.get("bars", [1.0, -0.5, 0.22])
	return _tilt.to_global(Vector3(side * float(bars[2]), float(bars[0]), float(bars[1])))


func _door_transform(angle: float) -> Transform3D:
	var pivot: Vector3 = _entry_geometry["hinge"]
	var swing := Basis(Vector3.UP, float(_entry_geometry["side"]) * angle)
	return Transform3D(swing, pivot - swing * pivot)


func set_entry_door(angle: float, side := 0.0) -> void:
	if not _door:
		return
	_door_angle = angle
	var passenger := _passenger_door != null and side > 0.0
	_door.transform = Transform3D.IDENTITY if passenger else _door_transform(angle)
	if _passenger_door:
		_passenger_door.transform = Transform3D.FLIP_X * _door_transform(angle if passenger else 0.0)


func entry_driver_position(side: float) -> Vector3:
	if two_wheel:
		if is_instance_valid(rider) and rider.body:
			return rider.chest_position()
		var ride: Dictionary = _spec["ride"]
		var seat: Array = ride["seat"]
		return _tilt.to_global(Vector3(0.0, float(seat[0]) + 0.28 * CharLook.VIS, float(seat[1])))
	var p := entry_sill(side)
	p.x = side * (width * 0.5 - 0.03)
	return _tilt.to_global(p)


func exit_point(side: int = -1) -> Vector3:
	var right := global_transform.basis.x
	var origin := to_global(Vector3(0.0, 0.0, entry_stand(side).z)) if two_wheel else global_position
	return origin + right * side * (width * 0.5 + 0.9)


func set_surface(grip_mul: float, roll_mul: float, name_s: String) -> void:
	surface_grip = grip_mul
	surface_roll = roll_mul
	surface_name = name_s


func wheel_positions() -> Array[Vector3]:
	var b := global_transform.basis
	var f := -b.z
	var r := b.x
	var c := global_position + Vector3(0, 0.05, 0)
	if two_wheel:
		var wf := c + f * cg_to_front
		var wr := c - f * cg_to_rear
		return [wf, wf, wr, wr]
	return [c + f * cg_to_front - r * track * 0.5, c + f * cg_to_front + r * track * 0.5,
		c - f * cg_to_rear - r * track * 0.5, c - f * cg_to_rear + r * track * 0.5]


func gear_label() -> String:
	if gear < 0:
		return "R"
	return str(gear)


func _torque_at(r: float) -> float:
	var x := clampf(r, idle_rpm, redline)
	var t: float
	if x < peak_rpm:
		t = lerpf(0.55, 1.0, (x - idle_rpm) / (peak_rpm - idle_rpm))
	else:
		t = lerpf(1.0, 0.72, (x - peak_rpm) / (redline - peak_rpm))
	return peak_torque * t


func _eject_k() -> float:
	return Growth.mod("bike_eject") if driver is Player else 1.0


func _engine_k() -> float:
	if wrecked or flooded or (uses_fuel and fuel <= 0.0):
		return 0.0
	var r := health_ratio()
	var k := 1.0 if r > 0.4 else lerpf(0.5, 1.0, r / 0.4)
	return k * systems.power() if systems else k


func _pedal_drive(t: float, v: float, reverse: bool) -> float:
	if t <= 0.0 or not engine_running() or roll.wheels_down < 2:
		return 0.0
	if reverse:
		return -70.0 * t if v > -1.5 else 0.0
	var power := lerpf(PEDAL_POWER, SPRINT_POWER, sprint) * _engine_k()
	power *= 1.0 + lerpf(0.65, 1.0, sprint) * (1.0 - smoothstep(5.0, 9.0, v))
	return minf(lerpf(250.0, 380.0, sprint), power / maxf(v, 1.2)) * t


func _tire_curve(alpha: float) -> float:
	var b := tan(PI / (2.0 * tire_shape)) / slip_peak
	return sin(tire_shape * atan(b * alpha))


func can_rest() -> bool:
	return not track_airborne and driver == null and not is_instance_valid(entry_user) and not flooded and _burn_t <= 0.0 and not _explode_pending and _crash_dmg <= 0.0 and linear_velocity.length_squared() < 0.04 and angular_velocity.length_squared() < 0.01 and roll != null and not roll.tipped and roll.resting_upright()


func _resting() -> bool:
	return freeze and not wrecked and not flooded and _burn_t <= 0.0 and not _explode_pending and _crash_dmg <= 0.0 and hp > max_hp * 0.4


func _physics_process(delta: float) -> void:
	if can_sleep and (driver != null or is_instance_valid(entry_user)):
		can_sleep = false
		sleeping = false
	if _resting():
		return
	var gap := maxi(_lod_k, 4) if settled() else _lod_k
	if gap > 1:
		_step_acc += delta
		_step_n += 1
		if (_step_n + _step_phase) % gap != 0:
			return
		delta = _step_acc
		_step_acc = 0.0
	var t0 := Prof.t()
	_vehicle_step(delta)
	Prof.add(&"vehicle_phys", t0)


func set_sight_hidden(h: bool) -> void:
	sight_hidden = h
	visible = not h
	if not h and is_inside_tree():
		reset_physics_interpolation()


func cabin_layout() -> Dictionary:
	return _entry_geometry if _door else {}


func tilt_node() -> Node3D:
	return _tilt


func _process(delta: float) -> void:
	CarOccupants.tick(self)
	if sight_hidden or _resting():
		if not sight_hidden and (Engine.get_process_frames() + _step_phase) % 60 == 0:
			_tilt_age = 30
			_update_tilt(true)
		if _vfx:
			_vfx.stop()
		return
	var gap := maxi(_lod_k, 3) if settled() else _lod_k
	if gap > 1 and not freeze:
		_vis_acc += delta
		_vis_n += 1
		if (_vis_n + _step_phase) % gap != 0:
			return
		delta = _vis_acc
		_vis_acc = 0.0
	var t0 := Prof.t()
	_vehicle_visuals(delta)
	Prof.add(&"vehicle_vis", t0)


func _vehicle_visuals(delta: float) -> void:
	if parts:
		var rolled := 0.0
		if not freeze and not (two_wheel and roll.wheels_down == 0):
			rolled = linear_velocity.dot(forward()) * delta
			if absf(rolled) < 0.0005:
				rolled = 0.0
		parts.steer_wheels(steer, rolled)
		parts.update_sparks(linear_velocity.length() if parts.axle_missing(true) + parts.axle_missing(false) > 0 else 0.0)
	_update_lightbar(delta)
	_update_indicators(delta)
	if freeze:
		if _vfx:
			_vfx.stop()
		return
	_update_skids()
	if _vfx == null:
		_vfx = VehicleFx.new()
	if wrecked or flooded:
		_vfx.stop()
	else:
		_vfx.update(self, delta)
	if not wrecked and not flooded:
		_update_lights()
	_update_tilt(false, delta)
	if two_wheel and driver != null and is_instance_valid(driver) and (rider == null or not is_instance_valid(rider)) and not wrecked and not flooded:
		_mount_rider()


func _vehicle_step(delta: float) -> void:
	var human := driver is Player
	var use_ccd := human or two_wheel
	if continuous_cd != use_ccd:
		continuous_cd = use_ccd
	if two_wheel:
		var reach := sin(roll.phi) * roof_height * smoothstep(0.7, 1.4, absf(roll.phi))
		var manned := driver != null
		if absf(reach - _hull_reach) > 0.02 or manned != _hull_manned or (reach == 0.0 and _hull_reach != 0.0):
			_fit_bike_hull(reach, manned)
	var lk := 1
	if not human:
		var d2 := Vector2(global_position.x - focus.x, global_position.z - focus.z).length_squared()
		lk = 1 if d2 < 2025.0 else (2 if d2 < 12100.0 else 3)
		if sight_hidden:
			lk = 3
	if lk != _lod_k:
		if parts and (lk >= 3) != (_lod_k >= 3):
			parts.set_far(lk >= 3)
		_lod_k = lk
		_lod_tick = get_instance_id() % lk
	if freeze:
		_update_damage(delta)
		return
	_impact_cool = maxf(0.0, _impact_cool - delta)
	_deck_step(delta)
	_surface_timer -= delta
	if _surface_timer <= 0.0 and surface_query.is_valid():
		_surface_timer = 0.12
		var s: Dictionary = surface_query.call(global_position)
		set_surface(s.get("grip", 1.0), s.get("roll", 1.0), s.get("name", "asphalt"))
	_skip_step(delta)
	_water_step(delta)
	_update_damage(delta)
	_burn_fuel(delta)
	if parts:
		var keep_wheels := _keeps_wheels_in_crashes()
		for h in _part_hits:
			parts.hit(h[0], h[1], keep_wheels)
	_part_hits.clear()
	if two_wheel:
		_bike_fall_damage(delta)
	if deform and not _dent_hit.is_empty():
		deform.dent(_dent_hit[0], _dent_hit[1], _body)
	_dent_hit.clear()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _resting():
		return
	var t0 := Prof.t()
	_vehicle_forces_step(state)
	Prof.add(&"vehicle_forces", t0)


const SETTLE_TICKS := 75
var _still_n := 0
var _ride_dt := 0.0
var _perch := 0.0

const LODGE_STEP := 0.05
const LODGE_SPEED := 1.2
const FILTER_HZ := 120.0
const LOWSIDE_SPEED := 6.5
const LOWSIDE_SLIP := 0.62
const LOWSIDE_HOLD := 0.2
const LOWSIDE_PUSH := 3.0
const BARRIER_KEEP := 0.985
const WALL_SLOPE := 0.84
const WALL_STEP := 0.3
const WALL_POINTS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1),
	Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]


func _resolve_bank(state: PhysicsDirectBodyState3D) -> void:
	var pose := state.transform
	var normal := Vector3.ZERO
	var depth := 0.0
	var hit := Vector3.ZERO
	var half := Vector2(_bike_half if two_wheel else width * 0.5, length * 0.5)
	for unit in WALL_POINTS:
		var corner := Vector3(unit.x * half.x, WALL_STEP, unit.y * half.y)
		var q := pose * corner
		var rise := Terrain.height(q.x, q.z) - q.y
		if rise <= 0.0:
			continue
		var grade := Terrain.slope(q.x, q.z, 0.2)
		if grade.length_squared() < WALL_SLOPE * WALL_SLOPE:
			continue
		var penetration := rise / grade.length()
		if penetration > depth:
			depth = penetration
			normal = Vector3(grade.x, 0, grade.y).normalized()
			hit = corner
	if depth <= 0.0:
		return
	pose.origin -= normal * minf(depth, 0.4)
	state.transform = pose
	var v := state.linear_velocity
	var closing := v.dot(normal)
	if closing <= 0.0:
		return
	var along := Vector3(v.x, 0.0, v.z) - normal * closing
	var bounce := clampf(closing * 0.22, 0.0, 2.2) if closing > 1.0 else 0.0
	v -= normal * (closing + bounce)
	if along.length_squared() > 0.01:
		v -= along.normalized() * minf(along.length(), closing * 0.2)
	state.linear_velocity = v
	if closing > 1.0:
		var lever := pose.basis * Vector3(hit.x, 0.0, hit.z)
		var yaw := clampf(lever.cross(-normal * closing).y * 0.12, -1.6, 1.6)
		state.angular_velocity = Vector3(0.0, state.angular_velocity.y * 0.55 + yaw, 0.0)
	if closing > 1.5 and _impact_cool <= 0.0:
		_impact_cool = 0.25
		var side := pose.basis.x
		side.y = 0.0
		roll.crash(-normal.dot(side.normalized()) * closing, 0.3)
		if two_wheel and driver != null and _throw.is_empty() and closing > maxf(_eject_dv, 4.0) * _eject_k():
			_throw = [closing, normal]
		impact.emit(closing)
		crash_sound(closing, Sfx.Hit.SOLID)
		_body_hit(hit, closing)


func crash_sound(strength: float, what: Sfx.Hit) -> void:
	var sound := Sfx.crash_name(strength, what)
	if sound == "":
		return
	var frame := Engine.get_physics_frames()
	var gap := Engine.physics_ticks_per_second / 60.0
	if what == Sfx.Hit.SCRAPE:
		if frame - _scrape_frame < int(18.0 * gap):
			return
		_scrape_frame = frame
	else:
		if frame - _crash_frame < int(10.0 * gap) and strength < _crash_level * 1.5:
			return
		_crash_frame = frame
		_crash_level = strength
	var k := clampf((strength - 1.0) / 10.0, 0.0, 1.0)
	Sfx.play_at(sound, global_position, lerpf(-12.0, 4.0, k), lerpf(1.08, 0.88, k))


func _touchdown(state: PhysicsDirectBodyState3D, speed_y: float) -> void:
	var severity := speed_y - 2.5
	state.linear_velocity *= 1.0 - minf(0.32, severity * 0.033)
	state.angular_velocity *= 1.0 - minf(0.5, severity * 0.06)
	impact.emit(severity)
	crash_sound(speed_y, Sfx.Hit.SOLID)
	var excess := maxf(0.0, speed_y - 5.5)
	_crash_dmg += minf(excess * excess * 2.5 * crash_k, max_hp * 0.2)


func settled() -> bool:
	return _still_n >= SETTLE_TICKS and driver != null and not is_instance_valid(entry_user)


func _hold_still(state: PhysicsDirectBodyState3D) -> bool:
	if throttle > 0.01 or (brake < 0.05 and not handbrake) or state.get_contact_count() > 0 \
			or state.linear_velocity.length_squared() > 0.0036 or absf(state.angular_velocity.y) > 0.03:
		_still_n = 0
		return false
	_still_n += 1
	if _still_n < SETTLE_TICKS or _still_n % 8 == 0:
		return false
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	_tick_vel = Vector3.ZERO
	_tick_spin = Vector3.ZERO
	_ride_dt = 0.0
	return true


func _vehicle_forces_step(state: PhysicsDirectBodyState3D) -> void:
	var o := state.transform.origin
	var local := Vector2(o.x, o.z) - Terrain.track_center
	var on_course := Terrain.Track.COURSE.has_point(local)
	var relaxed := driver is TrafficDriver and not driver is PoliceDriver and not two_wheel and not flooded and not on_course
	if not relaxed:
		_still_n = 0
	elif _hold_still(state):
		return
	var every := 2 if relaxed else mini(_lod_k, 2)
	_ride_dt += state.step
	if not on_course and not track_airborne and (_lod_k >= 3 or relaxed) and _lod_tick + 1 < every and state.get_contact_count() == 0:
		_lod_tick += 1
		_tick_vel = state.linear_velocity
		_tick_spin = state.angular_velocity
		if _lod_k < 3:
			var level := Terrain.height(o.x, o.z) + _perch
			if absf(o.y - level) > 0.0005:
				state.transform = Transform3D(state.transform.basis, Vector3(o.x, level, o.z))
		else:
			_ride_dt = 0.0
		return
	var ride_dt := _ride_dt
	_ride_dt = 0.0
	_hy_age += 1
	var detailed := not two_wheel and not flooded and not is_skipping() and (_lod_k < 3 or on_course or track_airborne)
	if detailed or on_course or _hy_age > 30 or absf(o.x - _hy_x) > 0.05 or absf(o.z - _hy_z) > 0.05:
		_hy_age = 0
		_hy_x = o.x
		_hy_z = o.z
		_hy = Terrain.height(o.x, o.z)
	var gy := _hy
	if detailed or (two_wheel and (on_course or track_airborne)):
		if on_course or Terrain.steep_near(o.x, o.z):
			_resolve_bank(state)
		if state.transform.origin != o:
			o = state.transform.origin
			gy = Terrain.height(o.x, o.z)
	if detailed:
		var flat_y := gy
		gy = _suspension.step(self, state.transform, state.linear_velocity.length(), gy, ride_dt)
		_perch = gy - flat_y
		track_airborne = _suspension.airborne
		if _suspension.landing_speed > 2.5:
			_touchdown(state, _suspension.landing_speed)
	elif two_wheel and (on_course or track_airborne):
		var dt_y := state.step
		var next_y := o.y + (_track_vy - 4.905 * dt_y) * dt_y
		if (track_airborne or _track_vy > 0.45) and next_y > gy + 0.004 and absf(o.y-gy) < 15.0:
			track_airborne = true
			_track_vy -= 9.81 * dt_y
			gy = next_y
		else:
			_track_vy = 0.0
			if not track_airborne and on_course and Terrain.Track.relief(local.x, local.y) > 0:
				_track_vy = clampf((gy-o.y)/dt_y, 0.0, minf(10.0, state.linear_velocity.length()*0.35))
			track_airborne = false
	else:
		_track_vy = 0.0
		_suspension.active = false
		track_airborne = false
	if absf(o.y - gy) > 0.0005:
		state.transform = Transform3D(state.transform.basis, Vector3(o.x, gy, o.z))
	var v := state.linear_velocity
	var dvt := v - _tick_vel
	var fwd := -state.transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	if track_airborne:
		_impacts(state, dvt, right)
		sliding = 0.0
		return
	_lod_tick += 1
	if _lod_tick < every:
		_impacts(state, dvt, right)
		return
	_lod_tick = 0
	var fk := float(every)
	var dt := state.step * fk
	var ticks := dt * FILTER_HZ
	var soft := 1.0 - pow(0.85, ticks)
	var spd := v.length()
	var vlong_body := v.dot(fwd)

	var acc := (v - _prev_vel) / dt
	_prev_vel = v
	_accel_long = lerpf(_accel_long, acc.dot(fwd), soft)
	_accel_lat = lerpf(_accel_lat, acc.dot(right), soft)

	var wb := cg_to_front + cg_to_rear
	var g := 9.81
	var wet_grip := 1.0 - Atmosphere.wetness * (0.17 if surface_name == "asphalt" else 0.22)
	var human := driver is Player
	var grip := surface_grip * wet_grip * (player_grip if human else 1.0)
	var v2 := maxf(vlong_body * vlong_body, 1.0)
	var steer_lim := minf(steer_max, atan(wb * tire_mu * grip * g / v2) + slip_peak * 1.6)
	if handbrake:
		steer_lim = minf(steer_max, steer_lim * 1.7 + 0.06)
	if kind == "bike":
		sprint = move_toward(sprint, 1.0 if sprint_want and throttle > 0.1 and not wrecked else 0.0, dt * 2.2)
		steer_lim *= lerpf(1.0, 0.62, sprint)
	steer_cap = steer_lim
	var target_steer := steer_input * steer_lim
	if systems:
		target_steer = clampf(target_steer + systems.pull, -steer_max, steer_max)
	var vel_n := v.normalized() if spd > 0.5 else fwd
	_beta = atan2(vel_n.dot(right), maxf(vel_n.dot(fwd), 0.05)) if spd > 3.0 and vlong_body > 0.0 else 0.0
	if human and absf(_beta) > 0.08:
		var align := clampf(_beta, -steer_max, steer_max) * self_align
		if absf(steer_input) < 0.1:
			target_steer = align
		elif signf(steer_input) == signf(align):
			target_steer = clampf(target_steer + align * 0.5, -steer_max, steer_max)
	var steer_lost: bool = parts != null and parts.axle_missing(true) >= (1 if two_wheel else 2)
	if flooded or steer_lost:
		target_steer = 0.0
	if steer_lost:
		_wob = fmod(_wob + dt * 3.0, TAU)
		steer = sin(_wob) * 0.04 * clampf(spd / 8.0, 0.0, 1.0)
	var rate := steer_rate if absf(target_steer) > absf(steer) else steer_return
	if human:
		rate /= 1.0 + absf(vlong_body) / 50.0
	if kind == "bike":
		rate *= 1.0 + 0.7 * sprint
	if systems:
		rate *= systems.steer_rate_k()
	if human and not two_wheel and kind != "plane":
		rate *= Growth.mod("car_steer_rate")
	steer = move_toward(steer, target_steer, rate * dt)

	var entering := is_instance_valid(entry_user)
	var want_reverse := not entering and auto_reverse and brake > 0.1 and vlong_body < 0.8 and throttle < 0.1
	if want_reverse and gear > 0:
		gear = -1
	elif gear < 0 and ((throttle > 0.1 and vlong_body > -0.8) or (not auto_reverse and not human)):
		gear = 1
	var braking := 0.0
	var throttle_eff := throttle
	if gear < 0 and not entering:
		throttle_eff = brake
		braking = throttle
	else:
		braking = brake

	var ratio := (reverse_ratio if gear < 0 else gears[gear - 1]) * final_drive
	var wheel_rpm := absf(vlong_body) / wheel_radius * 60.0 / TAU
	var engine_rpm := wheel_rpm * ratio
	if gear > 0 and _shift_timer <= 0.0:
		if engine_rpm > redline * 0.93 and gear < (gears.size() if systems == null else systems.max_gear(gears.size())):
			gear += 1
			_shift_timer = shift_time
		elif gear > 1:
			var lower := wheel_rpm * gears[gear - 2] * final_drive
			if lower < redline * 0.62:
				gear -= 1
				_shift_timer = shift_time * 0.7
	_shift_timer = maxf(0.0, _shift_timer - dt)
	var clutch_rpm := lerpf(idle_rpm, minf(peak_rpm * 1.15, redline * 0.85), throttle_eff)
	var target_rpm := maxf(engine_rpm, clutch_rpm if absi(gear) == 1 and engine_rpm < clutch_rpm else idle_rpm)
	if not engine_running():
		target_rpm = 0.0
	rpm = lerpf(rpm, minf(target_rpm, redline + 150.0), 1.0 - exp(-12.0 * dt))

	var drive := 0.0
	if _shift_timer <= 0.0:
		if throttle_eff > 0.0 and not (gear < 0 and vlong_body < -9.0):
			var limiter := clampf((redline - engine_rpm) / (redline * 0.05), 0.0, 1.0)
			drive = _torque_at(rpm) * throttle_eff * ratio * drivetrain_eff / wheel_radius * limiter * _tc * _engine_k() * accel_k
			if gear > 0 and model in ["scooter", "moto_old", "junak"]:
				var scooter := model == "scooter"
				var boost := 3.8 if scooter else 4.8
				var fade := smoothstep(9.0, 12.5, spd) if scooter else smoothstep(14.0, 23.0, spd)
				drive += vehicle_mass * boost * throttle_eff * limiter * _tc * _engine_k() * (1.0 - fade)
			if gear < 0:
				drive = -drive
		elif throttle_eff <= 0.0 and absf(vlong_body) > 1.0:
			drive = -signf(vlong_body) * _torque_at(rpm) * 0.09 * (rpm / redline) * ratio / wheel_radius

	if kind == "bike":
		drive = _pedal_drive(throttle_eff, vlong_body, gear < 0)

	if human and two_wheel and gear < 0 and roll.wheels_down == 2 and not wrecked and not flooded and brake > 0.1 and throttle < 0.1 and not handbrake:
		drive = -vehicle_mass * brake * clampf((1.6 + vlong_body) * 3.0, 0.0, 2.2)

	var transfer := vehicle_mass * clampf(_accel_long + _scrub_long, -10.0, 10.0) * cg_height / wb
	var fz_front := maxf(vehicle_mass * g * (cg_to_rear - center_of_mass.z) / wb - transfer, vehicle_mass * g * 0.1)
	var fz_rear := maxf(vehicle_mass * g * (cg_to_front + center_of_mass.z) / wb + transfer, vehicle_mass * g * 0.1)
	var fz_static := vehicle_mass * g * 0.5

	if quirk_hop > 0.0 and throttle_eff > 0.7 and absf(vlong_body) < 9.0 and drive != 0.0:
		_hop_phase = fmod(_hop_phase + dt * TAU * 7.5, TAU)
		var shake := sin(_hop_phase) * quirk_hop * (1.0 - absf(vlong_body) / 9.0)
		drive *= 1.0 - maxf(shake, 0.0) * 0.7
		roll.pitch_v += shake * 0.9 * dt * 10.0

	var total_slide := 0.0
	var drive_slide := 0.0
	var tipped := roll.tipped or (two_wheel and roll.wheels_down == 0)
	var f_side := 0.0
	var f_fwd := 0.0
	for axle in 2:
		if tipped or (detailed and _suspension.axle_grip[axle] <= 0.0):
			wheel_slip[axle * 2] = 0.0
			wheel_slip[axle * 2 + 1] = 0.0
			continue
		var is_front := axle == 0
		var r := fwd * (cg_to_front if is_front else -cg_to_rear)
		var pv := v + state.angular_velocity.cross(r + fwd * center_of_mass.z)
		pv.y = 0
		var toe := 0.0
		var bent := 0.0
		if parts:
			toe = parts.axle_toe(is_front)
			bent = minf(parts.axle_bend(is_front) / 0.3, 1.0)
		var a_fwd := fwd.rotated(Vector3.UP, (-steer if is_front else 0.0) + toe)
		var a_right := a_fwd.cross(Vector3.UP)
		var vlat := pv.dot(a_right)
		var vlong := pv.dot(a_fwd)
		var fz := fz_front if is_front else fz_rear
		var load_k := 1.0 - 0.08 * (fz / fz_static - 1.0)
		var miss := 0 if parts == null else parts.axle_missing(is_front)
		var mu := tire_mu * grip * load_k * (1.0 if is_front else rear_grip_factor) * (1.0 - 0.3 * miss) * (1.0 - 0.3 * bent)
		var max_f := mu * fz * roll.grip_k * (1.0 - 0.65 * _shove)
		if detailed:
			max_f *= _suspension.axle_grip[axle]


		var alpha := atan2(vlat, maxf(absf(vlong), 4.0))
		var f_lat_peak := -max_f * _tire_curve(alpha)
		var f_lat_low := clampf(-vlat * vehicle_mass * 0.5 * 9.0, -max_f, max_f)
		var blend := clampf(pv.length() / 4.0, 0.0, 1.0)
		var f_lat := lerpf(f_lat_low, f_lat_peak, blend)

		var f_long := 0.0
		var driven := (not is_front) if rear_drive else is_front
		if quirk_tail > 0.0 and human and not is_front:
			max_f *= 1.0 - quirk_tail * clampf(absf(_accel_lat) / 7.0, 0.0, 1.0) * (1.0 - throttle_eff)
		if driven:
			f_long += drive * ((0.0 if miss > 0 else 1.0) if two_wheel else 1.0 - 0.35 * miss)
		if braking > 0.0:
			var bf := brake_torque_force * braking * (brake_front_bias if is_front else 1.0 - brake_front_bias)
			f_long += clampf(-vlong * vehicle_mass * 0.5 / dt * 0.5, -bf, bf)
		var locked := false
		if handbrake and not is_front:
			locked = absf(vlong) > 0.5
			f_long += clampf(-vlong * vehicle_mass * 0.5 / dt * 0.5, -handbrake_force, handbrake_force)
		f_long += -vlong * rolling_coef * surface_roll * fz / maxf(absf(vlong), 1.0)
		if bent > 0.0:
			f_long -= clampf(vlong, -1.0, 1.0) * fz * 0.3 * bent

		var slide := 0.0
		var combined := Vector2(f_long * (0.5 if two_wheel else 1.0) / max_f, f_lat / max_f).length()
		if combined > 1.0 or locked:
			var kin := 0.82 if not locked else 0.7
			var s := (1.0 / maxf(combined, 1.0)) * (kin if locked else lerpf(1.0, kin, clampf(combined - 1.0, 0.0, 1.0)))
			f_long *= s
			f_lat *= s
			slide = clampf(combined - 0.9, 0.0, 1.0) if not locked else 1.0
		slide = maxf(slide, clampf((absf(alpha) - slip_peak) / (slip_peak * 2.0), 0.0, 1.0) * blend)
		total_slide = maxf(total_slide, slide)
		if driven:
			drive_slide = slide
		wheel_slip[axle * 2] = slide
		wheel_slip[axle * 2 + 1] = slide
		var tf := a_fwd * f_long + a_right * f_lat
		f_side += tf.dot(right)
		f_fwd += tf.dot(fwd)
		state.apply_force(tf * fk, r)
	sliding = total_slide
	if two_wheel and driver == null and not tipped and spd > 0.5 and not is_instance_valid(entry_user):
		state.apply_central_force((-v / spd * vehicle_mass * 1.8) * fk)
	if tipped and spd > 0.2:
		var fr := -v / spd * vehicle_mass * g * (0.48 if surface_name == "asphalt" else 0.62)
		state.apply_central_force(fr * fk)
		f_side += fr.dot(right)
		f_fwd += fr.dot(fwd)
	if tipped:
		state.apply_torque((Vector3(0, -state.angular_velocity.y * inertia.y * 2.2, 0)) * fk)
	if traction_control and not handbrake and throttle_eff > 0.0 and drive_slide > 0.3:
		_tc = move_toward(_tc, 0.6, 4.0 * dt)
	else:
		_tc = move_toward(_tc, 1.0, 2.0 * dt)

	state.apply_central_force((-v * spd * drag_coef) * fk)
	if WindField.speed() > 6.0 and spd > 3.0:
		state.apply_central_force(right * (WindField.crosswind_accel(o, right, vehicle_mass, length * 1.4) * vehicle_mass) * fk)
	if _wet_drag > 0.0:
		state.apply_central_force((-v * vehicle_mass * _wet_drag) * fk)
		state.apply_torque(Vector3(0, -state.angular_velocity.y * inertia.y * _wet_drag, 0) * fk)
	if parts and spd > 2.0:
		var wob := parts.axle_bend(true) + parts.axle_bend(false)
		if wob > 0.02:
			_wob = fmod(_wob + spd * 0.55 * dt, TAU)
			state.apply_torque((Vector3(0, inertia.y * minf(wob, 0.6) * 4.0 * sin(_wob) * minf(spd / 10.0, 1.0), 0)) * fk)
	if parts and spd > 0.5 and not tipped:
		for wi in 4:
			if parts.missing_wheels[wi] == 0:
				continue
			var corner := fwd * (cg_to_front if wi < 2 else -cg_to_rear) + right * track * 0.5 * (-1.0 if wi % 2 == 0 else 1.0)
			var cv := v + state.angular_velocity.cross(corner)
			cv.y = 0.0
			if cv.length() > 0.3:
				state.apply_force((-cv.normalized() * vehicle_mass * 9.81 * (0.025 if two_wheel else 0.22)) * fk, corner)
	if human and two_wheel and not tipped and spd < 2.0 and not handbrake:
		var walking := maxf(absf(vlong_body), 0.65 * throttle_eff) * (-1.0 if gear < 0 else 1.0)
		var yaw := -walking * tan(steer) / wb
		state.apply_torque(Vector3.UP * (yaw - state.angular_velocity.y) * inertia.y * 8.0 * (1.0 - smoothstep(1.0, 2.0, spd)) * fk)
	if stability > 0.0 and not handbrake and absf(vlong_body) > 4.0 and not tipped:
		var yaw_cap := tire_mu * grip * g / absf(vlong_body)
		var yaw_ref := clampf(-vlong_body * tan(steer) / wb, -yaw_cap, yaw_cap)
		var err := state.angular_velocity.y - yaw_ref
		var stab := stability * (1.0 - 0.55 * sprint)
		if driver is Player and throttle_eff > 0.5:
			stab *= 1.0 - drift_stability_cut * clampf(absf(_beta) / 0.35, 0.0, 1.0)
		state.apply_torque((Vector3(0, -err * inertia.y * stab, 0)) * fk)
	if human and not tipped and spd > 1.5:
		var wy := state.angular_velocity.y
		var lim := spin_limit * (1.0 if handbrake else 1.25)
		if absf(wy) > lim:
			state.apply_torque((Vector3(0, -signf(wy) * (absf(wy) - lim) * inertia.y * 6.0, 0)) * fk)
	var scrub_long := 0.0
	if spd > 2.0 and not tipped:
		var scrub := minf(absf(_accel_lat) * cornering_drag + total_slide * slide_drag * spd, 9.0) * (0.35 if two_wheel else 1.0)
		state.apply_central_force((-v / spd * vehicle_mass * scrub) * fk)
		scrub_long = scrub * v.dot(fwd) / spd
		f_side -= scrub * v.dot(right) / spd * vehicle_mass
		f_fwd -= scrub_long * vehicle_mass
	_scrub_long = lerpf(_scrub_long, scrub_long, soft)
	_shove = maxf(0.0, _shove - dt * 1.3)
	_side_f = lerpf(_side_f, f_side / vehicle_mass, 1.0 - pow(0.65, ticks))
	_fwd_f = lerpf(_fwd_f, f_fwd / vehicle_mass, 1.0 - pow(0.8, ticks))
	var a_roll := _side_f
	var vlat_b := v.dot(right)
	if roll.wheels_down == 2 and surface_roll > 3.0 and absf(vlat_b) > 7.0:
		a_roll -= signf(vlat_b) * (absf(vlat_b) - 7.0) * 1.4
	var push := 0.0
	if human and roll.wheels_down < 2 and spd < 4.0 and absf(steer_input) > 0.2:
		push = signf(steer_input) * (9.0 if roll.tipped else 5.0)
	roll.rider = is_instance_valid(driver) or (two_wheel and is_instance_valid(entry_user))
	roll.spd = spd
	roll.step(dt, a_roll, _fwd_f, push)
	if spd >= 0.25 or throttle_eff != 0.0:
		var gs := _suspension.slope if detailed else Terrain.slope(o.x, o.z, 1.5)
		gs /= 1.0 + gs.length_squared()
		state.apply_central_force(Vector3(-gs.x, 0.0, -gs.y) * vehicle_mass * g * fk)
	if spd < 0.25 and throttle_eff == 0.0:
		var settle := pow(0.5, ticks)
		state.linear_velocity = v * settle
		state.angular_velocity *= settle

	_impacts(state, dvt, right)
	var down := two_wheel and tipped and driver == null and not is_instance_valid(entry_user)
	if two_wheel and not (down and spd < 1.5) and (driver == null or roll.wheels_down < 2 or (parts and parts.axle_missing(true) + parts.axle_missing(false) > 0)):
		_slide_off(state, fk)
	_depenetrate(state)
	if human and two_wheel and not tipped:
		_lowside_step(state.linear_velocity, fwd, right, dt)
	if down:
		_settle_fallen(state, dt)
	else:
		_still_t = 0.0


func _lowside_step(v: Vector3, fwd: Vector3, right: Vector3, dt: float) -> void:
	var flat := Vector2(v.x, v.z).length()
	var slip := absf(atan2(v.dot(right), v.dot(fwd)))
	if flat > LOWSIDE_SPEED and slip > LOWSIDE_SLIP and sliding > 0.6 and gear > 0 and _lowside_side == 0.0:
		_lowside += dt * (1.0 + (slip - LOWSIDE_SLIP) * 1.5)
	else:
		_lowside = maxf(0.0, _lowside - dt * 2.0)
	if _lowside < LOWSIDE_HOLD or not _throw.is_empty():
		return
	_lowside = 0.0
	_lowside_side = -1.0 if v.dot(right) > 0.0 else 1.0
	_throw = [LOWSIDE_PUSH, Vector3(v.x, 0.0, v.z).normalized()]


func _settle_fallen(state: PhysicsDirectBodyState3D, dt: float) -> void:
	var v := state.linear_velocity
	if Vector2(v.x, v.z).length() > 0.6 or absf(state.angular_velocity.y) > 0.8 or absf(roll.omega) > 0.3:
		_still_t = 0.0
		return
	_still_t += dt
	var calm := pow(0.5, dt * 30.0)
	state.linear_velocity = v * calm
	state.angular_velocity *= calm
	_tick_vel = state.linear_velocity
	if _still_t < 0.3:
		return
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	_tick_vel = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	sliding = 0.0
	wheel_slip.fill(0.0)
	can_sleep = true
	state.sleeping = true


func _depenetrate(state: PhysicsDirectBodyState3D) -> void:
	var push := Vector3.ZERO
	var lodged := 0.0
	var seen: Array[Vehicle] = []
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as Vehicle
		if other == null or other == self or other.vehicle_mass < vehicle_mass * 1.5 or seen.has(other):
			continue
		seen.append(other)
		var lp := other.global_transform.affine_inverse() * state.transform.origin
		var hx := other.width * 0.5 + width * 0.25
		var hz := other.length * 0.5 + length * 0.25
		if absf(lp.x) >= hx or absf(lp.z) >= hz:
			continue
		var px := hx - absf(lp.x)
		var pz := hz - absf(lp.z)
		var local_dir := Vector3(signf(lp.x) if lp.x != 0.0 else 1.0, 0.0, 0.0) if px < pz else Vector3(0.0, 0.0, signf(lp.z) if lp.z != 0.0 else -1.0)
		var dir := other.global_transform.basis * local_dir
		dir.y = 0.0
		var pen := minf(px, pz)
		push += dir.normalized() * pen
		lodged = maxf(lodged, pen)
	if lodged <= 0.0:
		return
	var depth := push.length()
	if depth < lodged * 0.35:
		state.linear_velocity *= 0.8
		return
	var way := push / depth
	state.transform.origin += way * minf(depth, LODGE_STEP)
	var out := state.linear_velocity.dot(way)
	if out < LODGE_SPEED:
		state.linear_velocity += way * (LODGE_SPEED - out)
	elif out > LODGE_SPEED * 2.0 and depth > 0.05:
		state.linear_velocity -= way * (out - LODGE_SPEED * 2.0) * 0.5


func _slide_off(state: PhysicsDirectBodyState3D, fk: float) -> void:
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i) as Vehicle
		if other == null or other == self:
			continue
		var n := state.get_contact_local_normal(i)
		n.y = 0.0
		if n.length_squared() < 0.01:
			continue
		n = n.normalized()
		var t := Vector3(-n.z, 0.0, n.x)
		var off := global_position - other.global_position
		if t.dot(off) < 0.0:
			t = -t
		state.apply_central_force((t * 5.0 + n * 2.5) * vehicle_mass * fk)


func _keeps_wheels_in_crashes() -> bool:
	return kind == "bike" or model == "scooter"


func _impacts(state: PhysicsDirectBodyState3D, dvt: Vector3, right: Vector3) -> void:
	var frame := Engine.get_physics_frames()
	var before := _tick_vel
	_pre_impact_velocity = before
	_impact_frame = frame
	var before_spin := _tick_spin
	_tick_spin = state.angular_velocity
	if state.get_contact_count() == 0:
		_tick_vel = state.linear_velocity
		return
	var snapped := false
	var scraping := 0.0
	var struck := Sfx.Hit.SOLID
	var solved_velocity := state.linear_velocity
	var strongest := 0.0
	var physical_dv := 0.0
	var physical_impulse := 0.0
	var hit := Vector3.ZERO
	var other: Vehicle
	var paid: Array[Breakables.Prop] = []
	var inv := state.transform.affine_inverse()
	for i in state.get_contact_count():
		var normal := state.get_contact_local_normal(i)
		normal.y = 0.0
		if normal.length_squared() < 0.01:
			continue
		normal = normal.normalized()
		var collider := state.get_contact_collider_object(i)
		var body := collider as CollisionObject3D
		var layer := body.collision_layer if is_instance_valid(body) else 0
		var prop := Breakables.lookup(collider, state.get_contact_collider_shape(i))
		var impulse := state.get_contact_impulse(i)
		var impulse_speed := absf(impulse.dot(normal)) / vehicle_mass
		var other_velocity := state.get_contact_collider_velocity_at_position(i)
		var reduced_ratio := 1.0
		if collider is Vehicle:
			var target := collider as Vehicle
			reduced_ratio = target.vehicle_mass / (vehicle_mass + target.vehicle_mass)
			if not target.freeze:
				other_velocity = target._pre_impact_velocity if target._impact_frame == frame else target._tick_vel
		elif collider is RigidBody3D and not (collider as RigidBody3D).freeze:
			var other_mass := (collider as RigidBody3D).mass
			reduced_ratio = other_mass / (vehicle_mass + other_mass)
		var closing := maxf(0.0, -(before - other_velocity).dot(normal))
		var solver_closing := -(solved_velocity - other_velocity).dot(normal) + impulse_speed
		closing = maxf(closing, solver_closing)
		if collider is RailVisuals.Barrier:
			var arm := collider as RailVisuals.Barrier
			var pushing := throttle > 0.25 or (gear < 0 and brake > 0.25)
			if arm.strike(closing, before, pushing):
				snapped = true
				crash_sound(maxf(closing, 2.0), Sfx.Hit.WOOD)
			if arm.broken:
				continue
		if absf(normal.dot(right)) > 0.7:
			var slip := before - other_velocity
			scraping = maxf(scraping, Vector2(slip.x, slip.z).length())
		var stiffness := 1.0
		if prop != null:
			if prop in paid:
				continue
			var energy := Breakables.impact_energy(vehicle_mass, closing)
			if Breakables.strike(prop, energy, before):
				paid.append(prop)
				var loss := minf(energy * 0.8, prop.profile.y * prop.profile.z)
				var exit_speed := sqrt(maxf(0.0, 2.0 * (energy - loss) / vehicle_mass))
				var correction := -exit_speed - state.linear_velocity.dot(normal)
				state.linear_velocity += normal * minf(0.0, correction)
				stiffness = 0.035 if prop.profile.x == Breakables.MaterialClass.SOFT else 0.08
			else:
				stiffness = 0.16 if prop.profile.x == Breakables.MaterialClass.SOFT else 0.32
		if collider is Pedestrian or (layer & (4 | 8 | CharRagdoll.LAYER)) != 0:
			reduced_ratio = minf(reduced_ratio, 75.0 / (vehicle_mass + 75.0))
			stiffness = 0.12
		if prop == null or not prop.broken:
			var response := maxf(impulse_speed, dvt.dot(normal))
			physical_impulse += impulse.length()
			if response <= 0.5:
				continue
			physical_dv = maxf(physical_dv, response)
			if collider is Vehicle:
				other = collider
		var damage_speed := closing * sqrt(reduced_ratio * stiffness)
		if damage_speed > strongest:
			strongest = damage_speed
			hit = inv * state.get_contact_local_position(i)
			struck = Sfx.hit_of(collider, prop)
	if snapped and physical_dv <= 0.5:
		var kept := before * BARRIER_KEEP
		state.linear_velocity = Vector3(kept.x, state.linear_velocity.y, kept.z)
		state.angular_velocity = before_spin
	_tick_vel = state.linear_velocity
	_tick_spin = state.angular_velocity
	if scraping > 3.0:
		crash_sound(scraping * 0.6, Sfx.Hit.SCRAPE)
	if _impact_cool > 0.0:
		return
	physical_dv = maxf(physical_dv, physical_impulse / vehicle_mass)
	crash_sound(maxf(physical_dv, strongest), struck)
	if physical_dv <= 1.5 and strongest <= 3.5:
		return
	_impact_cool = 0.25
	if physical_dv > 1.5:
		impact.emit(physical_dv)
		var hc := other.roof_height * 0.45 if other else 0.5
		var eject_threshold := _eject_dv
		if other:
			eject_threshold = _eject_dv * 0.8 if _keeps_wheels_in_crashes() else 2.5
		if two_wheel and driver != null and _throw.is_empty() and physical_dv > eject_threshold * _eject_k():
			var away := Vector3(-dvt.x, 0.0, -dvt.z)
			_throw = [physical_dv, away.normalized() if away.length() > 0.01 else Vector3.ZERO]
		var dvl := dvt.dot(right) - _side_f * state.step
		roll.crash(dvl, clampf(hc, 0.3, roof_height * 0.9))
		if absf(dvl) > 2.5:
			_shove = maxf(_shove, minf(absf(dvl) * 0.09, 1.0))
		if other:
			_crash_other = other
			_crash_dv = physical_dv
	_body_hit(hit, strongest)


func _body_hit(hit: Vector3, strongest: float) -> void:
	if strongest > 3.5:
		_part_hits.append([hit, strongest])
		_dent_hit = [hit, strongest]
		var excess := strongest - 3.5
		_crash_dmg += minf(excess * excess * 1.4 * crash_k, max_hp * 0.2)


func _update_skids() -> void:
	if _skids == null:
		_skids = get_tree().get_first_node_in_group("skid_marks") as SkidMarks
		if _skids == null:
			return
		var id := str(get_instance_id())
		_skid_keys = PackedStringArray([id + "a", id + "b", id + "c", id + "d"])
	var spd_abs := absf(speed())
	var any := sliding > 0.04 or (handbrake and spd_abs > 2.0) or (throttle > 0.8 and spd_abs < 8.0)
	if parts and not any:
		for i in 4:
			if parts.missing_wheels[i] == 1:
				any = true
	if track_airborne or not any:
		if _skid_on:
			_skid_on = false
			for i in 4:
				_skids.track(_skid_keys[i], Vector3.ZERO, 0.0, 0.0)
		return
	_skid_on = true
	var wp := wheel_positions()
	var paved := surface_name == "asphalt"
	for i in 4:
		var k := wheel_slip[i]
		if i >= 2 and handbrake and absf(speed()) > 2.0:
			k = 1.0
		if i >= 2 and throttle > 0.8 and absf(speed()) < 8.0 and sliding > 0.2:
			k = maxf(k, 0.8)
		if parts and parts.missing_wheels[i] == 1 and absf(speed()) > 1.0:
			k = 0.9
		if two_wheel and i % 2 == 1:
			k = 0.0
		if not paved:
			k *= 0.5
		if paved:
			k *= 1.0 - 0.8 * Atmosphere.wetness
		if roll.wheels_down == 0:
			k = 0.0
		_skids.track(_skid_keys[i], wp[i], k, 0.12 if two_wheel else (0.32 if heavy else 0.24))
