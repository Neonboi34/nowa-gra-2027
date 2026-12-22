class_name TopDownCamera
extends Camera3D

signal zoom_changed(z: float)

@export var base_height := 34.0
@export var vehicle_height := 46.0
@export var speed_height := 0.9
@export var max_height := 95.0
@export var follow_sharpness := 7.0
@export var height_sharpness := 1.6
@export var lead := 0.55
@export var zoom_min := 0.45
@export var zoom_max := 2.6
@export var iso_pitch := -38.0
@export var iso_yaw := 45.0
@export var iso_fov := 32.0
@export var iso_dist := 1.1
@export var iso_time := 0.6

const TOP_FOV := 55.0
const CHASE_PITCH := -58.0
const CHASE_FOV := 42.0
const CHASE_DIST := 0.72
const CHASE_AHEAD := 0.13
const CHASE_MAX_PITCH := 70.0
const CHASE_OMEGA_FOOT := 4.3
const FOOT_TURN_DELAY := 0.19
const FOOT_BACK_DELAY := 0.42
const FOOT_TURN_LIMIT := 138.0
const CHASE_OMEGA_VEH := 3.6
const CHASE_FOOT_SPEED := 1.2
const CHASE_VEH_SPEED := 1.5
const CHASE_TIME := 0.6
const MIN_RAY_Y := -0.14
const ROT_TIME := 0.45
const AUTO_CHECK := 0.18
const AUTO_BLOCK_SCORE := 0.5
const AUTO_BLOCK_TIME := 0.7
const AUTO_GAIN := 0.3
const AUTO_COOLDOWN := 3.0
const MANUAL_SUPPRESS := 8.0
const WORLD_MASK := 1
const EGG_CHECK := 0.06
const GROUND_CLEAR := 2.4
const LIFT_AHEAD: Array[float] = [0.2, 0.4, 0.6]
const LIFT_RISE := 7.0
const SOON_STEP := 0.05
const LIFT_HOLD := 0.6
const MODE_SETTLE := 0.5
const LIFT_DROP := 13.0
const LIFT_RATE := 70.0
const TELEPORT := 20.0
const CLEARANCE_RATE := 75.0
const EGG_CULL_RADIUS := 36.0
const TILT_SPEED := 0.6
const TILT_EASE := 3.0
const STEEP_MAX_PITCH := 82.0
const STEEP_MARGIN := 8.0
const STEEP_EYE := 1.5
const STEEP_MIN_H := 8.0
const STEEP_FULL_H := 18.0
const STEEP_CHECK := 0.15
const LIFT_MAX := 1.8
const LIFT_NEAR := 14.0
const LIFT_MIN_H := 14.0
const STEEP_STEP := 0.04
const STEEP_HOLD := 1.4
const STEEP_RISE := 1.3
const STEEP_FALL := 0.7
const STEEP_DISTS: Array[float] = [2.0, 4.0, 6.0, 9.0, 13.0, 18.0, 25.0, 32.0]
const STEEP_ANGLES: Array[float] = [-32.0, 0.0, 32.0]
const AIR_BASE_HEIGHT := 60.0
const AIR_SPEED_K := 0.7
const AIR_ALT_K := 0.55
const AIR_MAX_HEIGHT := 360.0
const AIR_LEAD := 0.9
const AIR_FAR_MIN := 900.0
const AIR_FAR_MAX := 4200.0
const LOW_FROM := 0.95
const LOW_PITCH := 35.0
const LOW_TILT := 10.0
const LOW_FOV := 48.0
const LOW_DIST := 0.92
const LOW_AHEAD := 0.07
const LOW_RISE := 2.2
const LOW_FALL := 3.5
const SAMPLE_FRACS: Array[float] = [0.0, 0.34, 0.67, 1.0]
const SAMPLE_WEIGHTS: Array[float] = [2.0, 1.5, 1.0, 0.7]

var _stride := Vector2.ZERO
var _stride_time := 0.0
var _frame_ahead := 0.0
var _clearance_pitch := 0.0
var _roof_lift := 0.0
var _roof_hold := 0.0
var _soon := 0.0
var _soon_t := 0.0
var _eye_raw := Vector3.INF
var _focus_last := Vector3.ZERO
var target: Node3D
var zoom := 1.0
var _zoom_s := 1.0
var _height := 34.0
var _lead := Vector3.ZERO
var aim_lead := Vector3.ZERO
var _aim_lead := Vector3.ZERO
var _kick := Vector3.ZERO
var _shake := 0.0
var _fxz := Vector2.ZERO
var _iso_goal := 0.0
var _iso_p := 0.0
var _chase := false
var _chase_p := 0.0
var _drive_mix := 0.0
var _road_pitch := -48.0
var _drive_zoom := 0.0
var _drive_trim := 0.0
var _drive_side := 0.0
var _chase_goal := 45.0
var _yaw_vel := 0.0
var _e := 0.0
var _dist := 34.0
var _yaw := 45.0
var _yaw_from := 45.0
var _yaw_goal := 45.0
var _yaw_p := 1.0
var _suppress := 0.0
var _cooldown := 0.0
var _check_t := 0.0
var _blocked := false
var _blocked_t := 0.0
var _best_turn := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var egg_values: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _tilt := 0.0
var _egg_k := 0.0
var _egg_t := 0.0
var _egg_hold := 0.0
var _egg_blocked := false
var _egg_extent := 0.0
var _tilt_dirty := false
var _low := 0.0
var _low_block := 0.0
var _low_hold := 0.0
var _steep := 0.0
var _steep_raw := 0.0
var _steep_hold := 0.0
var _steep_t := 0.0
var _lift := 0.0
var _lift_raw := 0.0
var _lift_hold := 0.0
var _lift_s := 0.0
var _rng := RandomNumberGenerator.new()
var _air_alt := 0.0
var _flying := false
var interior := false
var interior_height := 15.0


func _ready() -> void:
	_yaw = iso_yaw
	_yaw_from = iso_yaw
	_yaw_goal = iso_yaw
	rotation_degrees = Vector3(-90, 0, 0)
	fov = TOP_FOV
	near = 0.5
	far = 900.0
	current = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cull_mask &= ~Hud.LABEL_LAYER


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		zoom = clampf(zoom / 1.12, zoom_min, zoom_max)
		zoom_changed.emit(zoom)
	elif event.is_action_pressed("zoom_out"):
		zoom = clampf(zoom * 1.12, zoom_min, zoom_max)
		zoom_changed.emit(zoom)


func add_shake(amount: float) -> void:
	_shake = clampf(_shake + amount, 0.0, 1.5)


func kick(push: Vector3) -> void:
	_kick = (_kick + push).limit_length(1.4)


var _ground := 0.0


func effective_zoom() -> float:
	return _zoom_s


func focus_height() -> float:
	return _ground


func focus_point() -> Vector3:
	return Vector3(_fxz.x, _ground, _fxz.y)


func iso_blend() -> float:
	return _e


func is_iso() -> bool:
	return _iso_goal > 0.5


func is_chase() -> bool:
	return _chase and _iso_goal > 0.5


func mode() -> int:
	if is_chase():
		return Settings.CamMode.CHASE
	return Settings.CamMode.ISO if is_iso() else Settings.CamMode.TOP


func set_mode(m: int, instant := false) -> void:
	_soon = 0.0
	_soon_t = MODE_SETTLE
	_roof_hold = 0.0
	var was_iso := is_iso()
	_chase = m == Settings.CamMode.CHASE
	if _chase:
		if instant and target != null:
			var src: Node3D = _current_vehicle() if _current_vehicle() else target
			_yaw = chase_heading_deg(src)
			_yaw_from = _yaw
			_yaw_goal = _yaw
		_chase_goal = _yaw
		_yaw_vel = 0.0
	if instant:
		_chase_p = 1.0 if _chase else 0.0
	elif not was_iso and _chase:
		_chase_p = 1.0
	_set_iso_goal(m != Settings.CamMode.TOP, instant)


func _base_pitch() -> float:
	return lerpf(iso_pitch, lerpf(CHASE_PITCH, _road_pitch, _drive_mix), smoothstep(0.0, 1.0, _chase_p))


func _base_fov() -> float:
	return lerpf(iso_fov, CHASE_FOV, smoothstep(0.0, 1.0, _chase_p))


func _base_dist() -> float:
	return lerpf(iso_dist, CHASE_DIST, smoothstep(0.0, 1.0, _chase_p))


func low_amount() -> float:
	return _low


func _low_pitch() -> float:
	return LOW_PITCH + LOW_TILT * Settings.iso_tilt


func _low_goal() -> float:
	if target == null or not is_iso() or interior or _flying or _current_vehicle() != null:
		return 0.0
	var close := 1.0 - smoothstep(zoom_min, LOW_FROM, _zoom_s)
	return close * (1.0 - _low_block) * (1.0 - smoothstep(0.75, 1.0, Settings.iso_tilt))


func _view_pitch() -> float:
	var pitch := pitch_for(_tilt, _base_pitch())
	return lerpf(pitch, maxf(pitch, -_low_pitch()), _low)


func _view_dist() -> float:
	return lerpf(lerpf(_base_dist(), 1.0, _tilt), LOW_DIST, _low)


static func low_block_for(need: float, low: float, normal: float) -> float:
	return clampf((need - low) / maxf(normal - low, 1.0), 0.0, 1.0)


func _low_need() -> float:
	var tp := _tpos()
	var yaw := deg_to_rad(_yaw_goal)
	var back := Vector2(sin(yaw), cos(yaw))
	var reach := _height * _zoom_s * LOW_DIST * cos(deg_to_rad(LOW_PITCH)) + 2.0
	var need := 0.0
	for ang in STEEP_ANGLES:
		var dir := back.rotated(deg_to_rad(ang))
		for d in STEEP_DISTS:
			if d > reach:
				break
			var h := Sight.height_at(Vector2(tp.x, tp.z) + dir * d)
			if h > 0.0:
				need = maxf(need, rad_to_deg(atan2(h, maxf(d - 1.0, 0.5))))
	return need


func input_yaw() -> float:
	return deg_to_rad(_yaw) * _e


func tilt() -> float:
	return _tilt


func steep_amount() -> float:
	return _steep


func adjust_tilt(amount: float) -> void:
	if is_chase() and _drive_mix > 0.5:
		_drive_trim = clampf(_drive_trim + amount * 32.0, -9.0, 12.0)
		return
	Settings.iso_tilt = clampf(Settings.iso_tilt + amount, 0.0, 1.0)
	_tilt_dirty = true


static func occlusion_deg(height: float, dist: float) -> float:
	var f := clampf((height - STEEP_MIN_H) / (STEEP_FULL_H - STEEP_MIN_H), 0.0, 1.0)
	return rad_to_deg(atan2(maxf(height - STEEP_EYE, 0.0), maxf(dist, 0.1))) * f


static func steep_for(elev_deg: float, base_pitch: float, max_pitch := STEEP_MAX_PITCH) -> float:
	var b := absf(base_pitch)
	var want := minf(elev_deg + STEEP_MARGIN, max_pitch)
	if want <= b:
		return 0.0
	return clampf((want - b) / (90.0 - b), 0.0, 1.0)


static func steep_goal_step(goal: float, raw: float, hold: float, delta: float) -> Vector2:
	if raw > goal + STEEP_STEP * 0.5:
		return Vector2(raw, 0.0)
	if raw < goal - STEEP_STEP:
		hold += delta
		if hold >= STEEP_HOLD:
			return Vector2(raw, 0.0)
		return Vector2(goal, hold)
	return Vector2(goal, 0.0)


static func pitch_for(tilt_amount: float, base_pitch: float) -> float:
	return lerpf(base_pitch, -90.0, clampf(tilt_amount, 0.0, 1.0))


func yaw_deg() -> float:
	return _yaw


func yaw_goal_deg() -> float:
	return _yaw_goal


func is_rotating() -> bool:
	return _yaw_p < 1.0


func view_forward() -> Vector2:
	var f := -global_basis.z
	return Vector2(f.x, f.z).normalized()


func rotate_view(dir: int) -> bool:
	if not is_iso() or _chase or dir == 0:
		return false
	_turn(signf(float(dir)) * 90.0)
	_suppress = MANUAL_SUPPRESS
	return true


func _turn(deg: float) -> void:
	_yaw_from = _yaw
	_yaw_goal += deg
	_yaw_p = 0.0


func _settle_yaw() -> void:
	_yaw = wrapf(_yaw_goal, -180.0, 180.0)
	_yaw_from = _yaw
	_yaw_goal = _yaw
	_yaw_p = 1.0


func set_iso(on: bool, instant := false) -> void:
	_chase = false
	if instant:
		_chase_p = 0.0
	_set_iso_goal(on, instant)


func _set_iso_goal(on: bool, instant: bool) -> void:
	_iso_goal = 1.0 if on else 0.0
	if not on:
		_settle_yaw()
		_blocked = false
		_blocked_t = 0.0
	if instant:
		_iso_p = _iso_goal
		_e = _iso_goal
		_tilt = _tilt_goal()
		_low = _low_goal()
		_place(Vector2.ZERO)


func toggle_iso() -> bool:
	set_iso(not is_iso())
	return is_iso()


func view_height() -> float:
	var top := global_position.y - Terrain.height(global_position.x, global_position.z) - _air_alt
	if _e <= 0.0:
		return top
	return lerpf(top, _dist * 1.05, _e)


static func view_height_of(cam: Camera3D) -> float:
	if cam is TopDownCamera:
		return (cam as TopDownCamera).view_height()
	return cam.global_position.y - Terrain.height(cam.global_position.x, cam.global_position.z)


func ground_rect(ground_y: float) -> Rect2:
	var vs := get_viewport().get_visible_rect().size
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c: Vector2 in [Vector2.ZERO, Vector2(vs.x, 0.0), Vector2(0.0, vs.y), vs]:
		var o := project_ray_origin(c)
		var n := project_ray_normal(c)
		if n.y > MIN_RAY_Y:
			n = Vector3(n.x, MIN_RAY_Y, n.z).normalized()
		var t := (ground_y - o.y) / n.y
		var q := Vector2(o.x + n.x * t, o.z + n.z * t)
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	return Rect2(lo, hi - lo)


func _tpos() -> Vector3:
	return target.get_global_transform_interpolated().origin


func snap() -> void:
	_roof_lift = 0.0
	_eye_raw = Vector3.INF
	_clearance_pitch = 0.0
	_hold_heading()
	_frame_ahead = CHASE_AHEAD if _current_vehicle() else 0.035
	_shake = 0.0
	_lead = Vector3.ZERO
	_kick = Vector3.ZERO
	_aim_lead = Vector3.ZERO
	_low = _low_goal()
	if target:
		var pos := target.global_position
		_ground = pos.y
		_fxz = Vector2(pos.x, pos.z)
		_place(Vector2.ZERO, 0.0, true)


func _building_limit(actor: Vector3, eye: Vector3) -> float:
	var span := Vector2(eye.x - actor.x, eye.z - actor.z)
	var length := span.length()
	if length < 0.1:
		return INF
	var origin := Vector2(actor.x, actor.z)
	var steps := clampi(ceili(length / 0.45), 1, 96)
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var point := origin + span * t
		var h := Sight.height_at(point)
		if h <= 0.0:
			continue
		var roof := Terrain.height(point.x, point.y) + h + 1.0
		if roof > lerpf(actor.y, eye.y, t):
			var gap := maxf(length * (i - 1.0) / steps - 2.1, 0.0)
			return gap
	return INF


func _place(shake_off: Vector2, delta := 0.0, instant := false) -> void:
	var e := _e
	var pitch := lerpf(-90.0, _view_pitch(), e)
	var yaw := lerpf(0.0, _yaw, e)
	rotation_degrees = Vector3(pitch, yaw, 0.0)
	fov = lerpf(TOP_FOV, lerpf(lerpf(_base_fov(), TOP_FOV, _tilt), LOW_FOV, _low), e)
	_dist = _height * _zoom_s * lerpf(1.0, _view_dist(), e)
	if _lift_s > 0.0 and e > 0.0:
		var alt := maxf(_dist * sin(deg_to_rad(-pitch)), 1.0)
		_dist *= lerpf(1.0, clampf(_lift_s / alt, 1.0, LIFT_MAX), e)
	var f := Vector3(_fxz.x + shake_off.x, _ground, _fxz.y + shake_off.y)
	var ahead := maxf(_frame_ahead * smoothstep(0.0, 1.0, _chase_p) * (1.0 - _tilt), LOW_AHEAD * _low) * _dist * e
	if ahead > 0.0:
		var yr := deg_to_rad(yaw)
		f += Vector3(-sin(yr), 0.0, -cos(yr)) * ahead
	var eye := f + global_basis.z * _dist
	if target and e > 0.0 and not interior and not _flying:
		var actor := target.global_position if instant else _tpos()
		var limit := _building_limit(actor + Vector3.UP, eye)
		var offset := eye - actor
		var span := Vector2(offset.x, offset.z).length()
		if span > 0.001:
			var ratio := minf(limit / span, 1.0)
			var required := rad_to_deg(acos(cos(deg_to_rad(pitch)) * ratio)) if ratio < 1.0 else 0.0
			if instant:
				_clearance_pitch = maxf(required, _clearance_pitch - 32.0 * delta)
			elif required > _clearance_pitch:
				var eased := (required - _clearance_pitch) * (1.0 - exp(-5.0 * delta))
				_clearance_pitch += minf(eased, CLEARANCE_RATE * delta)
			else:
				_clearance_pitch = maxf(required, _clearance_pitch - 32.0 * delta)
			if _clearance_pitch > -pitch + 0.001 and pitch > -89.999:
				var scale_xz := cos(deg_to_rad(_clearance_pitch)) / cos(deg_to_rad(pitch))
				rotation_degrees = Vector3(-_clearance_pitch, yaw, 0.0)
				eye = actor + offset * Vector3(scale_xz, 1.0, scale_xz)
				eye.y += _dist * (sin(deg_to_rad(_clearance_pitch)) - sin(deg_to_rad(-pitch)))
	else:
		_clearance_pitch = 0.0
	if target and not interior:
		var wanted := eye
		_roof_lift = _lift_step(eye, f, delta, instant)
		if not instant and _eye_raw.is_finite() and f.distance_to(_focus_last) < TELEPORT and _eye_need(eye) > _roof_lift:
			_roof_lift = maxf(_roof_lift, _eye_need(_eye_raw))
			var low := 0.0
			var high := 1.0
			for i in 7:
				var mid := (low + high) * 0.5
				if _eye_need(_eye_raw.lerp(wanted, mid)) > _roof_lift:
					high = mid
				else:
					low = mid
			eye = _eye_raw.lerp(wanted, low)
		_roof_lift = maxf(_roof_lift, _eye_need(eye))
		_eye_raw = eye
		_focus_last = f
		if _roof_lift > 0.0 or eye != wanted:
			var boom := eye - f + Vector3.UP * _roof_lift
			eye.y += _roof_lift
			_dist = boom.length()
			var turn := yaw if eye.is_equal_approx(wanted + Vector3.UP * _roof_lift) or Vector2(boom.x, boom.z).length() < 0.5 else rad_to_deg(atan2(boom.x, boom.z))
			rotation_degrees = Vector3(-rad_to_deg(asin(clampf(boom.y / _dist, 0.0, 1.0))), turn, 0.0)
	else:
		_roof_lift = 0.0
		_eye_raw = Vector3.INF
	global_position = eye


func _eye_need(eye: Vector3) -> float:
	return maxf(Sight.camera_lift(eye), Terrain.height(eye.x, eye.z) + GROUND_CLEAR - eye.y)


func _lift_step(eye: Vector3, focus: Vector3, delta: float, instant: bool) -> float:
	var now := maxf(_eye_need(eye), 0.0)
	if instant or not _eye_raw.is_finite() or focus.distance_to(_focus_last) >= TELEPORT:
		_roof_hold = LIFT_HOLD
		return now
	_soon_t -= delta
	if _soon_t > 0.0:
		return _lift_toward(maxf(now, _soon), delta)
	_soon_t = SOON_STEP
	var soon := now
	if delta > 0.0 and eye.distance_to(_eye_raw) < 200.0 * delta:
		var pan := (focus - _focus_last) / delta
		var side := Vector3(eye.z - focus.z, 0.0, focus.x - eye.x).normalized()
		var drift := pan + side * ((eye - _eye_raw) / delta - pan).dot(side)
		for t in LIFT_AHEAD:
			soon = maxf(soon, _eye_need(eye + drift * t))
	var left := deg_to_rad(_yaw_goal - _yaw) * _e
	var grow := maxf(zoom, _drive_zoom) / maxf(_zoom_s, 0.01)
	if _yaw_p < 1.0 or absf(grow - 1.0) > 0.02:
		for k in [0.2, 0.4, 0.6, 0.8, 1.0]:
			soon = maxf(soon, _eye_need(focus + (eye - focus).rotated(Vector3.UP, left * k) * lerpf(1.0, grow, k)))
	_soon = soon
	return _lift_toward(soon, delta)


func _lift_toward(soon: float, delta: float) -> float:
	var lift := _roof_lift
	if soon >= lift - 0.05:
		_roof_hold = LIFT_HOLD
		lift += clampf((soon - lift) * (1.0 - exp(-LIFT_RISE * delta)), 0.0, LIFT_RATE * delta)
	else:
		_roof_hold -= delta
		if _roof_hold <= 0.0:
			lift = maxf(move_toward(lift, soon, minf(LIFT_DROP, (lift - soon) * 5.0 + 0.5) * delta), soon)
	return lift


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_camera_step(delta)
	_auto_step(delta)
	_update_egg(delta)
	Prof.add(&"camera", t0)


var view_speed := 0.0


func settle_interior() -> void:
	_height = interior_height
	_zoom_s = zoom
	_place(Vector2.ZERO)


func _update_egg(delta: float) -> void:
	var iso_on := target != null and _e > 0.5 and not interior
	var actor := _egg_actor()
	if not iso_on:
		_egg_blocked = false
		_egg_hold = 0.0
		_egg_t = 0.0
	else:
		_egg_hold = maxf(_egg_hold - delta, 0.0)
		_egg_t -= delta
		if _egg_t <= 0.0:
			_egg_t = EGG_CHECK
			_egg_blocked = _player_hidden(actor)
			if _egg_blocked:
				_egg_hold = EggMath.HOLD_TIME
	_egg_k = EggMath.step_strength(_egg_k, _egg_blocked, _egg_hold, delta)
	var en := _e * _egg_k if target != null else 0.0
	var b := global_basis
	var p := global_position
	var rel := Vector3.ZERO
	var foot := 0.0
	if target != null:
		rel = actor["chest"] - p
		foot = actor["foot"]
	var right := b.x
	var up := b.y
	var fwd := -b.z
	var yaw := deg_to_rad(lerpf(0.0, _yaw, _e))
	var fh := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var steep := EggMath.steepness(rotation_degrees.x)
	var radius := EggMath.radius_for(_zoom_s, _egg_extent)
	egg_values = [Vector4(p.x, p.y, p.z, en), Vector4(right.x, right.y, right.z, radius),
		Vector4(up.x, up.y, up.z, foot), Vector4(fwd.x, fwd.y, fwd.z, steep),
		Vector4(rel.dot(right), rel.dot(up), maxf(rel.dot(fwd), 1.0), smoothstep(0.1, 0.5, _low * _e) if target != null else 0.0),
		Vector4(fh.x, fh.y, fh.z, rel.dot(fh))]
	var names := [&"egg_cam", &"egg_r", &"egg_u", &"egg_f", &"egg_p", &"egg_h"]
	for i in 6:
		RenderingServer.global_shader_parameter_set(names[i], egg_values[i])


func _current_vehicle() -> Vehicle:
	if target is Player and (target as Player).vehicle:
		return (target as Player).vehicle
	if target is Player and (target as Player).riding:
		return (target as Player).riding
	if target is Vehicle:
		return target as Vehicle
	return null


func _egg_actor() -> Dictionary:
	var pts: Array[Vector3] = []
	var chest := Vector3.ZERO
	var foot := 0.0
	_egg_extent = 0.0
	if target == null:
		return {"points": pts, "chest": chest, "foot": foot}
	var hr := Vector3(global_basis.x.x, 0.0, global_basis.x.z).normalized()
	var v := _current_vehicle()
	if v:
		var vp := v.global_position
		var vb := v.global_basis
		var hw := v.width * 0.5
		var hl := v.length * 0.45
		var top := maxf(v.roof_height * 0.85, 0.8)
		foot = vp.y
		chest = vp + Vector3(0.0, top * 0.6, 0.0)
		pts.append(vp + Vector3(0.0, top, 0.0))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				pts.append(vp + vb.x * (hw * sx) + vb.z * (hl * sz) + Vector3(0.0, top, 0.0))
		_egg_extent = maxf(v.length, v.width) * 0.5
	else:
		var tp := _tpos()
		foot = tp.y
		chest = tp + Vector3(0.0, 0.9, 0.0)
		pts.append(tp + Vector3(0.0, 1.65, 0.0))
		pts.append(tp + Vector3(0.0, 1.0, 0.0))
		pts.append(tp + Vector3(0.0, 0.55, 0.0))
		pts.append(tp + hr * 0.3 + Vector3(0.0, 1.3, 0.0))
		pts.append(tp - hr * 0.3 + Vector3(0.0, 1.3, 0.0))
	return {"points": pts, "chest": chest, "foot": foot}


func _player_hidden(actor: Dictionary) -> bool:
	var pts: Array[Vector3] = actor["points"]
	if pts.is_empty():
		return false
	var space := get_world_3d().direct_space_state
	var cp := global_position
	var hit := PackedByteArray()
	hit.resize(pts.size())
	for i in pts.size():
		if _ray_blocked(space, pts[i], cp, 0.0):
			hit[i] = 1
	var chest: Vector3 = actor["chest"]
	var reach := minf(Vector2(cp.x - chest.x, cp.z - chest.z).length() + 4.0, EGG_CULL_RADIUS)
	var crowns := TreeCrowns.collect(Vector2(chest.x, chest.z), reach)
	var tree_hit := EggMath.blocked_points(pts, cp, crowns)
	var n := 0
	for i in pts.size():
		if hit[i] != 0 or tree_hit[i] != 0:
			n += 1
	return n >= EggMath.BLOCK_POINTS


static func drive_zoom_floor(two_wheel: bool, speed: float) -> float:
	var base := lerpf(0.48 if two_wheel else 0.64, 0.76, smoothstep(1.0, 14.0 if two_wheel else 10.0, speed))
	return base + 0.12 * smoothstep(3.0, 22.0, speed)


func _camera_step(delta: float) -> void:
	if target == null:
		return
	if Input.is_action_pressed("zoom_in") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_WHEEL_UP):
		zoom = clampf(zoom - delta * 0.8, zoom_min, zoom_max)
	elif Input.is_action_pressed("zoom_out") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_WHEEL_DOWN):
		zoom = clampf(zoom + delta * 0.8, zoom_min, zoom_max)
	var v := _current_vehicle()
	var driving := v != null and not (v is Aircraft) and not interior
	var speed := Vector2(v.linear_velocity.x, v.linear_velocity.z).length() if driving else 0.0
	view_speed = speed
	var cruise := smoothstep(3.0, 22.0, speed)
	if driving:
		var turn := smoothstep(0.22, 1.05, absf(v.angular_velocity.y))
		var backing := smoothstep(0.0, 3.0, v.linear_velocity.dot(v.global_basis.z))
		var desired := lerpf(lerpf(-46.0, -40.0, cruise), -57.0, maxf(turn, backing))
		desired = clampf(desired - _drive_trim, -64.0, -36.0)
		_road_pitch = lerpf(_road_pitch, desired, 1.0 - exp(-2.8 * delta))
	else:
		_drive_trim = 0.0
		_drive_side = 0.0
	_drive_mix = lerpf(_drive_mix, 1.0 if driving and _chase else 0.0, 1.0 - exp(-3.5 * delta))
	_drive_zoom = lerpf(_drive_zoom, drive_zoom_floor(v.two_wheel, speed) if driving else 0.0, 1.0 - exp(-4.0 * delta))
	_zoom_s = lerpf(_zoom_s, maxf(zoom, _drive_zoom), 1.0 - exp(-8.0 * delta))
	_tilt_step(delta)
	var low := _low_goal()
	_low = lerpf(_low, low, 1.0 - exp(-(LOW_RISE if low > _low else LOW_FALL) * delta))
	_iso_p = move_toward(_iso_p, _iso_goal, delta / maxf(iso_time, 0.01))
	_e = smoothstep(0.0, 1.0, _iso_p)
	if _yaw_p < 1.0:
		_yaw_p = minf(_yaw_p + delta / ROT_TIME, 1.0)
		_yaw = lerpf(_yaw_from, _yaw_goal, smoothstep(0.0, 1.0, _yaw_p))
	_chase_p = move_toward(_chase_p, 1.0 if _chase else 0.0, delta / CHASE_TIME)
	_chase_yaw_step(delta)
	var vel := Vector3.ZERO
	var want_h := base_height
	var ac := v as Aircraft
	var cap := max_height
	var lead_k := lead
	if ac:
		vel = ac.linear_velocity
		var alt := maxf(ac.altitude, 0.0)
		want_h = AIR_BASE_HEIGHT + vel.length() * AIR_SPEED_K + alt * AIR_ALT_K
		cap = AIR_MAX_HEIGHT
		lead_k = AIR_LEAD
	elif v:
		vel = v.linear_velocity
		want_h = vehicle_height + Vector2(vel.x, vel.z).length() * speed_height
	_flying = ac != null and ac.airborne
	_air_alt = lerpf(_air_alt, maxf(ac.altitude, 0.0) if ac else 0.0, 1.0 - exp(-3.0 * delta))
	if interior:
		want_h = interior_height
	want_h = minf(want_h, cap)
	_height = lerpf(_height, want_h, 1.0 - exp(-(height_sharpness * (0.8 if ac else 1.0)) * delta))
	var ahead := Vector3(vel.x, 0, vel.z) * lead_k
	var framing := CHASE_AHEAD if v else 0.035
	if driving:
		framing = lerpf(0.06, CHASE_AHEAD, cruise) * (1.0 - smoothstep(0.0, 3.0, vel.dot(v.global_basis.z)))
	var response := 3.5
	var follow := follow_sharpness
	if not v and target is Player:
		var player := target as Player
		if not player.dead and not player.rolling() and not player.velocity.is_zero_approx():
			var actual := player.get_real_velocity()
			var planar := Vector3(actual.x, 0, actual.z).limit_length(player.run_speed)
			ahead = planar * (0.12 if player.aiming or interior else 0.26)
			if not player.aiming and not interior:
				framing += 0.035 * smoothstep(player.walk_speed, player.run_speed, planar.length())
		response = 10.0 if ahead.dot(_lead) <= 0.0 else 6.0
		follow = 18.0
	_frame_ahead = lerpf(_frame_ahead, framing, 1.0 - exp(-4.0 * delta))
	if not ac:
		var visible_span := 2.0 * _dist * tan(deg_to_rad(fov * 0.5))
		ahead = ahead.limit_length(visible_span * (0.20 if v else 0.10))
	_lead = _lead.lerp(ahead, 1.0 - exp(-response * delta))
	var goal := _tpos() + _lead
	var k := 1.0 - exp(-follow * delta)
	var shake_off := Vector2.ZERO
	if _shake > 0.01:
		shake_off = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake * 0.6
		_shake = maxf(0.0, _shake - delta * 2.5)
	_kick *= exp(-14.0 * delta)
	_aim_lead = _aim_lead.lerp(Vector3.ZERO if v else aim_lead, 1.0 - exp(-3.0 * delta))
	shake_off += Vector2(_kick.x + _aim_lead.x, _kick.z + _aim_lead.z)
	_ground = lerpf(_ground, _tpos().y, 1.0 - exp(-(6.0 if ac else 3.0) * delta))
	_fxz = Vector2(lerpf(_fxz.x, goal.x, k), lerpf(_fxz.y, goal.z, k))
	_place(shake_off, delta)
	var want_far := AIR_FAR_MIN
	if ac:
		want_far = clampf((_dist + _air_alt) * 2.4 + 400.0, AIR_FAR_MIN, AIR_FAR_MAX)
	far = lerpf(far, want_far, 1.0 - exp(-2.0 * delta))


static func chase_heading_deg(src: Node3D) -> float:
	var f := -src.global_basis.z
	return rad_to_deg(atan2(-f.x, -f.z))


static func chase_goal_for(vel: Vector2, fwd: Vector2, cur_deg: float, goal_deg: float, vehicle_mode: bool, aiming: bool) -> float:
	var speed := vel.length()
	if aiming:
		return goal_deg
	if vehicle_mode:
		if fwd == Vector2.ZERO:
			return goal_deg
		if speed < CHASE_VEH_SPEED or vel.dot(fwd) < 0.0:
			return goal_deg
		return rad_to_deg(atan2(-fwd.x, -fwd.y))
	if speed < CHASE_FOOT_SPEED:
		return goal_deg
	return rad_to_deg(atan2(-vel.x, -vel.y))


static func spring_angle(cur: float, vel: float, goal: float, omega: float, delta: float) -> Vector2:
	var d := wrapf(goal - cur, -180.0, 180.0)
	var decay := exp(-omega * delta)
	var c := vel - omega * d
	return Vector2(cur + d + (c * delta - d) * decay, (vel - omega * c * delta) * decay)


func _hold_heading() -> void:
	_stride = Vector2.ZERO
	_stride_time = 0.0
	_chase_goal = _yaw
	_yaw_vel = 0.0


func _follow_stride(player: Player, delta: float) -> bool:
	var intent := player.move_intent
	if player.aiming or player.dead or player.rolling() or intent.length() < 0.25:
		_hold_heading()
		return false
	var direction := intent.normalized()
	if _stride.dot(direction) < 0.86:
		_hold_heading()
		_stride = direction
	var actual := player.get_real_velocity()
	if Vector2(actual.x, actual.z).dot(direction) < CHASE_FOOT_SPEED:
		_hold_heading()
		return false
	_stride_time += delta
	var forward := Vector2.UP.rotated(-deg_to_rad(_yaw))
	var delay := FOOT_BACK_DELAY if forward.dot(direction) < -0.5 else FOOT_TURN_DELAY
	return _stride_time >= delay


func _chase_yaw_step(delta: float) -> void:
	if not _chase or target == null or interior or _yaw_p < 1.0 or _iso_goal < 0.5:
		_hold_heading()
		return
	var v := _current_vehicle()
	var vel := Vector2.ZERO
	var fwd := Vector2.ZERO
	if v:
		_stride = Vector2.ZERO
		vel = Vector2(v.linear_velocity.x, v.linear_velocity.z)
		var f := -v.global_basis.z
		fwd = Vector2(f.x, f.z).normalized()
		if vel.dot(fwd) < -0.15:
			_hold_heading()
			return
	elif target is Player:
		var player := target as Player
		if not _follow_stride(player, delta):
			return
		vel = player.move_intent.normalized() * player.walk_speed
	elif target is CharacterBody3D:
		var b := target as CharacterBody3D
		vel = Vector2(b.velocity.x, b.velocity.z)
	var omega := CHASE_OMEGA_VEH if v else CHASE_OMEGA_FOOT
	_chase_goal = chase_goal_for(vel, fwd, _yaw, _chase_goal, v != null, false)
	if v and not (v is Aircraft) and not fwd.is_zero_approx():
		var heading := rad_to_deg(atan2(-fwd.x, -fwd.y))
		if _drive_side == 0.0:
			_drive_side = -1.0 if wrapf(_yaw - heading, -180.0, 180.0) < 0.0 else 1.0
		var quarter := 23.0 * (1.0 - smoothstep(2.0, 11.0, vel.length()))
		_chase_goal = heading + _drive_side * quarter
	var r := spring_angle(_yaw, _yaw_vel, _chase_goal, omega, minf(delta, 0.1))
	if not v:
		r.x = clampf(r.x, _yaw - FOOT_TURN_LIMIT * delta, _yaw + FOOT_TURN_LIMIT * delta)
		r.y = clampf(r.y, -FOOT_TURN_LIMIT, FOOT_TURN_LIMIT)
	_yaw = r.x
	_yaw_vel = r.y
	_yaw_goal = _yaw
	_yaw_from = _yaw


func _tilt_goal() -> float:
	var g := Settings.iso_tilt * (1.0 - _drive_mix)
	if Settings.iso_auto_tilt:
		g = maxf(g, _steep)
	return g


func _tilt_step(delta: float) -> void:
	var up := Input.is_action_pressed("tilt_up")
	var down := Input.is_action_pressed("tilt_down")
	if is_iso() and up != down:
		adjust_tilt(TILT_SPEED * delta * (1.0 if up else -1.0))
	elif _tilt_dirty and not up and not down:
		_tilt_dirty = false
		Settings.save_all()
	if not (up or down):
		_steep_step(delta)
	var goal := _tilt_goal()
	var rate := TILT_EASE if (up or down) else (STEEP_RISE if goal > _tilt else STEEP_FALL)
	_tilt = lerpf(_tilt, goal, 1.0 - exp(-rate * delta))
	_lift_s = lerpf(_lift_s, _lift if Settings.iso_auto_tilt else 0.0, 1.0 - exp(-(STEEP_RISE if _lift > _lift_s else STEEP_FALL) * delta))
	if absf(_tilt - goal) < 0.0005:
		_tilt = goal


func _steep_step(delta: float) -> void:
	if not Settings.iso_auto_tilt or not is_iso() or _flying or interior or target == null:
		_steep = 0.0
		_steep_raw = 0.0
		_steep_hold = 0.0
		_lift = 0.0
		_lift_hold = 0.0
		_low_block = 0.0
		_low_hold = 0.0
		return
	_steep_t -= delta
	if _steep_t > 0.0:
		return
	_steep_t = STEEP_CHECK
	var scan := _scan_occluders()
	_steep_raw = steep_for(scan.x, _base_pitch(), lerpf(STEEP_MAX_PITCH, lerpf(CHASE_MAX_PITCH, 59.0, _drive_mix), smoothstep(0.0, 1.0, _chase_p)))
	_lift_raw = scan.y
	var r := steep_goal_step(_steep, _steep_raw, _steep_hold, STEEP_CHECK)
	_steep = r.x
	_steep_hold = r.y
	var l := steep_goal_step(_lift * 0.01, _lift_raw * 0.01, _lift_hold, STEEP_CHECK)
	_lift = l.x * 100.0
	_lift_hold = l.y
	var need := low_block_for(_low_need(), _low_pitch(), -pitch_for(_tilt_goal(), _base_pitch()))
	var b := steep_goal_step(_low_block, need, _low_hold, STEEP_CHECK)
	_low_block = b.x
	_low_hold = b.y


func _scan_occluders() -> Vector2:
	var tp := _tpos()
	var p := Vector2(tp.x, tp.z)
	var yaw := deg_to_rad(_yaw_goal)
	var back := Vector2(sin(yaw), cos(yaw))
	var motion := _motion()
	var speed := motion.length()
	var origins: Array[Vector2] = [p]
	if speed > 1.0:
		origins.append(p + motion.normalized() * clampf(3.0 + speed * 1.2, 0.0, 40.0))
	var worst := 0.0
	var lift := 0.0
	for o in origins:
		for ang in STEEP_ANGLES:
			var dir := back.rotated(deg_to_rad(ang))
			for d in STEEP_DISTS:
				var h := Sight.height_at(o + dir * d)
				if h > 0.0:
					worst = maxf(worst, occlusion_deg(h, d))
					if d <= LIFT_NEAR and h >= LIFT_MIN_H:
						lift = maxf(lift, h * 1.1 + 4.0)
	return Vector2(worst, lift)


func _auto_step(delta: float) -> void:
	_suppress = maxf(_suppress - delta, 0.0)
	_cooldown = maxf(_cooldown - delta, 0.0)
	if target == null or not Settings.iso_auto_rotate or not is_iso() or _chase or _e < 0.99 or _yaw_p < 1.0 or _tilt > 0.9 or _flying or interior:
		_blocked = false
		_blocked_t = 0.0
		return
	if _blocked:
		_blocked_t += delta
		if _blocked_t >= AUTO_BLOCK_TIME and _suppress <= 0.0 and _cooldown <= 0.0:
			_turn(_best_turn)
			_cooldown = AUTO_COOLDOWN
			_blocked = false
			_blocked_t = 0.0
			return
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = AUTO_CHECK
	var best := _best_turn_deg()
	if best == 0.0:
		_blocked = false
		_blocked_t = 0.0
	else:
		_blocked = true
		_best_turn = best


func _motion() -> Vector2:
	var vel := Vector3.ZERO
	var v: Vehicle = null
	if target is Player and (target as Player).vehicle:
		v = (target as Player).vehicle
	elif target is Player and (target as Player).riding:
		v = (target as Player).riding
	elif target is Vehicle:
		v = target as Vehicle
	if v:
		vel = v.linear_velocity
	elif target is CharacterBody3D:
		vel = (target as CharacterBody3D).velocity
	var m := Vector2(vel.x, vel.z)
	if m.length() > 1.5:
		return m
	var src: Node3D = v if v else target
	var f := -src.global_basis.z
	return Vector2(f.x, f.z).normalized() * m.length()


func _best_turn_deg() -> float:
	var space := get_world_3d().direct_space_state
	var motion := _motion()
	var speed := motion.length()
	var dir := motion.normalized() if speed > 0.01 else Vector2.ZERO
	if dir == Vector2.ZERO:
		var f := -target.global_basis.z
		dir = Vector2(f.x, f.z).normalized()
	var look := clampf(6.0 + speed * 1.6, 6.0, 45.0)
	var tp := _tpos()
	var points: Array[Vector3] = []
	for fr in SAMPLE_FRACS:
		var x := tp.x + dir.x * look * fr
		var z := tp.z + dir.y * look * fr
		points.append(Vector3(x, tp.y + 1.0 if fr == 0.0 else Terrain.height(x, z) + 1.0, z))
	var cur := _view_score(space, points, _yaw_goal)
	if cur >= AUTO_BLOCK_SCORE:
		return 0.0
	var best_turn := 0.0
	var best_score := cur + AUTO_GAIN - 0.0001
	for turn: float in [90.0, -90.0, 180.0]:
		var sc := _view_score(space, points, _yaw_goal + turn)
		if sc >= best_score and (best_turn == 0.0 or sc > best_score + 0.05):
			best_score = sc
			best_turn = turn
	return best_turn


func _cam_pos_for(yaw_deg_v: float) -> Vector3:
	var b := Basis.from_euler(Vector3(deg_to_rad(_view_pitch()), deg_to_rad(yaw_deg_v), 0.0))
	var d := _height * _zoom_s * _view_dist()
	return Vector3(_fxz.x, _ground, _fxz.y) + b.z * d


func _view_score(space: PhysicsDirectSpaceState3D, points: Array[Vector3], yaw_deg_v: float) -> float:
	var cp := _cam_pos_for(yaw_deg_v)
	var egg_r := EggMath.radius_for(_zoom_s, _egg_extent) * 0.7
	var clear := 0.0
	var total := 0.0
	for i in points.size():
		var w := SAMPLE_WEIGHTS[i]
		total += w
		if not _ray_blocked(space, points[i], cp, egg_r if i == 0 else 0.0):
			clear += w
	return clear / maxf(total, 0.001)


func _ray_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, ignore_r: float) -> bool:
	var excl: Array[RID] = []
	var origin := from
	for i in 4:
		_ray.from = origin
		_ray.to = to
		_ray.collision_mask = WORLD_MASK
		_ray.exclude = excl
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			return false
		var pos: Vector3 = hit["position"]
		var solid := hit["collider"] is StaticBody3D
		if solid and (ignore_r <= 0.0 or pos.distance_to(from) > ignore_r):
			return true
		excl.append(hit["rid"])
		origin = pos
	return false
