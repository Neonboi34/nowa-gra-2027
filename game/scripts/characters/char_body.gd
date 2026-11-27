class_name CharBody
extends Node3D

signal settled
signal got_up

enum Gesture { NONE, WAVE, POINT, SHRUG, HANDS_UP, COVER_HEAD, FIST, PHONE, LOOK_AROUND, SCRATCH, STRETCH, WATCH, NOD, CHEER, PUNCH, SWING, THROW, ROLL }

const GESTURE_LEN := {
	Gesture.WAVE: 2.0, Gesture.POINT: 1.6, Gesture.SHRUG: 1.3, Gesture.HANDS_UP: 3.0, Gesture.COVER_HEAD: 2.0,
	Gesture.FIST: 1.4, Gesture.PHONE: 4.0, Gesture.LOOK_AROUND: 2.6, Gesture.SCRATCH: 1.6, Gesture.STRETCH: 2.2,
	Gesture.WATCH: 1.6, Gesture.NOD: 0.7, Gesture.CHEER: 2.0, Gesture.PUNCH: 0.3, Gesture.SWING: 0.42,
	Gesture.THROW: 0.5, Gesture.ROLL: 0.35,
}
const FAST := [Gesture.PUNCH, Gesture.SWING, Gesture.THROW, Gesture.ROLL]
const GETUP_A := 0.55
const GETUP_B := 0.6
const DOWNED_MAX := 24

static var all: Array = []
static var downed: Array = []
static var _view_frame := -1
static var _view_c := Vector3.ZERO
static var _view_half := Vector2(INF, INF)
static var _view_high := false

var look: CharLook
var skel: Skeleton3D
var rig_owner: Node3D
var auto_attention := true
var auto_idle := true
var dead := false

var _jp := PackedVector3Array()
var _rest := PackedVector3Array()
var _s := 1.0
var _eul := PackedVector3Array()
var _hip_off := Vector3.ZERO
var _prev := Vector3.ZERO
var _has_prev := false
var _vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _yaw_prev := 0.0
var _turn := 0.0
var _phase := 0.0
var _walk := 0.0
var _run := 0.0
var _time := 0.0
var _skip_acc := 0.0
var _rng := RandomNumberGenerator.new()

var _look_node: Node3D
var _look_pt := Vector3.ZERO
var _look_on := false
var _look_auto := true
var _look_t := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
var _think_t := 0.0
var _idle_t := 0.0
var _idle_next := 6.0
var _greet_cd := 0.0

var _fear := 0.0
var _anger := 0.0
var _joy := 0.0
var _fear_t := 0.0
var _anger_t := 0.0
var _joy_t := 0.0
var _event_fear := 0.0

var _g := Gesture.NONE
var _g_t := 0.0
var _g_len := 1.0
var _g_w := 0.0
var _g_out := false

var _aim := false
var _aim_two := false
var _aim_w := 0.0

var _sp := Vector2.ZERO
var _spv := Vector2.ZERO

var _rag: CharRagdoll
var _down := false
var _down_t := 0.0
var _getup_after := -1.0
var _getup_t := -1.0
var _snap: Array[Quaternion] = []
var _snap_hips := Vector3.ZERO
var _hand_r: BoneAttachment3D


func setup(l: CharLook) -> void:
	look = l
	_s = l.height / 1.75
	_jp = CharMesh.joints(l)
	_rest.resize(CharMesh.COUNT)
	for i in CharMesh.COUNT:
		var par: int = CharMesh.PARENT[i]
		_rest[i] = _jp[i] - (_jp[par] if par >= 0 else Vector3.ZERO)
	_eul.resize(CharMesh.COUNT)
	skel = CharMesh.build_rig(l)
	add_child(skel)
	_rng.randomize()
	_phase = _rng.randf() * TAU
	_time = _rng.randf() * 10.0
	_idle_next = _rng.randf_range(4.0, 12.0) / maxf(l.energy, 0.3)
	_think_t = _rng.randf() * 0.3


func _enter_tree() -> void:
	if not all.has(self):
		all.append(self)
	rig_owner = get_parent() as Node3D


func _exit_tree() -> void:
	all.erase(self)
	downed.erase(self)


func hand_r() -> BoneAttachment3D:
	if _hand_r == null:
		_hand_r = BoneAttachment3D.new()
		_hand_r.bone_name = "Hand.R"
		skel.add_child(_hand_r)
	return _hand_r


func is_down() -> bool:
	return _down


func is_ragdoll() -> bool:
	return _rag != null


func velocity() -> Vector3:
	return _vel


func ground_pos() -> Vector3:
	if _rag:
		return _rag.pelvis_pos()
	if skel and skel.top_level:
		return (skel.global_transform * skel.get_bone_global_pose(CharMesh.HIPS)).origin
	return global_position


func set_mood(fear: float, anger: float, joy: float) -> void:
	_fear_t = clampf(fear, 0.0, 1.0)
	_anger_t = clampf(anger, 0.0, 1.0)
	_joy_t = clampf(joy, -1.0, 1.0)


func fear_level() -> float:
	return maxf(_fear, _event_fear)


func look_at_point(p: Vector3, hold := 1.5) -> void:
	_look_node = null
	_look_pt = p
	_look_on = true
	_look_auto = false
	_look_t = hold


func look_at_node(n: Node3D, hold := 1.5) -> void:
	_look_node = n
	_look_on = n != null
	_look_auto = false
	_look_t = hold


func clear_look() -> void:
	_look_on = false
	_look_node = null
	_look_auto = true
	_look_t = 0.0


func play(g: Gesture, length := -1.0) -> void:
	if _down:
		return
	if g == _g and not _g_out and g not in FAST:
		_g_len = maxf(_g_len, _g_t + (length if length > 0.0 else float(GESTURE_LEN.get(g, 1.5))))
		return
	_g = g
	_g_t = 0.0
	_g_len = length if length > 0.0 else float(GESTURE_LEN.get(g, 1.5))
	_g_out = false
	if g in FAST:
		_g_w = 1.0


func hold(g: Gesture) -> void:
	play(g, INF)


func stop_gesture(g := Gesture.NONE) -> void:
	if g == Gesture.NONE or g == _g:
		_g_out = true


func gesture() -> Gesture:
	return Gesture.NONE if _g_out else _g


func set_aim(on: bool, two_hands := false) -> void:
	_aim = on
	_aim_two = two_hands


func flinch(from: Vector3, strength: float) -> void:
	var away := global_basis.inverse() * (global_position - from)
	away.y = 0.0
	if away.length() < 0.01:
		away = Vector3(0, 0, 1)
	away = away.normalized() * strength
	_spv += Vector2(away.x, -away.z) * 6.0


func recoil(k: float) -> void:
	_spv.y -= k * 3.0


func ragdoll(push: Vector3, hit_y := 1.0, lift := 0.0, kill := true, getup_delay := 2.0, ignore: PhysicsBody3D = null) -> void:
	if kill:
		dead = true
		_getup_after = -1.0
	if _rag:
		_rag.kick(push, hit_y)
		return
	if skel == null:
		return
	_getup_t = -1.0
	_down = true
	_down_t = 0.0
	if not kill:
		_getup_after = getup_delay
	_g = Gesture.NONE
	_g_w = 0.0
	_aim = false
	_aim_w = 0.0
	var vel := _vel
	var xf := skel.global_transform
	_rag = CharRagdoll.create(self, vel, push, hit_y, lift, ignore)
	skel.top_level = true
	skel.global_transform = xf
	_rag.settled.connect(_on_rag_settled)
	if not downed.has(self):
		downed.append(self)
		while downed.size() > DOWNED_MAX:
			downed.pop_front()


func reset() -> void:
	if _rag and is_instance_valid(_rag):
		_rag.done = true
		_rag.queue_free()
	_rag = null
	dead = false
	_down = false
	_getup_t = -1.0
	_getup_after = -1.0
	_g = Gesture.NONE
	_g_w = 0.0
	_aim_w = 0.0
	_sp = Vector2.ZERO
	_spv = Vector2.ZERO
	_has_prev = false
	_vel = Vector3.ZERO
	downed.erase(self)
	if skel:
		skel.top_level = false
		skel.transform = Transform3D.IDENTITY
		skel.reset_bone_poses()


func _on_rag_settled() -> void:
	_rag = null
	_down_t = 0.0
	settled.emit()


func _begin_getup() -> void:
	var hips_w := skel.global_transform * skel.get_bone_global_pose(CharMesh.HIPS)
	var fwd := -hips_w.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.2:
		fwd = hips_w.basis.y
		fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	if rig_owner:
		rig_owner.global_position = Terrain.at(hips_w.origin)
		rig_owner.rotation.y = atan2(-fwd.x, -fwd.z)
	var frame := global_transform
	var hl := frame.affine_inverse() * hips_w
	_snap.resize(CharMesh.COUNT)
	for b in CharMesh.COUNT:
		_snap[b] = skel.get_bone_pose_rotation(b)
	_snap[CharMesh.HIPS] = hl.basis.orthonormalized().get_rotation_quaternion()
	_snap_hips = hl.origin
	for b in CharMesh.COUNT:
		if b != CharMesh.HIPS:
			skel.set_bone_pose_position(b, _rest[b])
	skel.top_level = false
	skel.transform = Transform3D.IDENTITY
	_getup_t = 0.0
	_has_prev = false
	_vel = Vector3.ZERO
	downed.erase(self)


static func _refresh_view(vp: Viewport) -> void:
	var f := Engine.get_process_frames()
	if f == _view_frame:
		return
	_view_frame = f
	var cam := vp.get_camera_3d()
	if cam == null:
		_view_half = Vector2(INF, INF)
		return
	var cp := cam.global_position
	var h := maxf(cp.y - Terrain.height(cp.x, cp.z), 5.0)
	var t := tan(deg_to_rad(cam.fov) * 0.5) * h
	var sz := vp.get_visible_rect().size
	var asp := sz.x / maxf(sz.y, 1.0)
	_view_c = cp
	_view_half = Vector2(t * asp + 6.0, t + 6.0)
	_view_high = h > 55.0


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_body_step(delta)
	Prof.add(&"char_anim", t0)


func _body_step(delta: float) -> void:
	if skel == null:
		return
	if _rag:
		_rag.apply_pose(skel)
		return
	if _down and _getup_t < 0.0:
		if _getup_after >= 0.0 and not dead:
			_down_t += delta
			if _down_t >= _getup_after:
				_begin_getup()
		return
	if not is_visible_in_tree():
		_has_prev = false
		return
	_refresh_view(get_viewport())
	var gp := global_position
	_motion(delta, gp)
	_greet_cd = maxf(0.0, _greet_cd - delta)
	var on_screen := absf(gp.x - _view_c.x) < _view_half.x and absf(gp.z - _view_c.z) < _view_half.y
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.22 + _rng.randf() * 0.12
		if on_screen and auto_attention:
			_attend()
	if not on_screen and _getup_t < 0.0:
		_skip_acc = 0.0
		return
	if _view_high and _getup_t < 0.0 and (get_instance_id() + Engine.get_process_frames()) % 2 == 1:
		_skip_acc += delta
		return
	var dt := delta + _skip_acc
	_skip_acc = 0.0
	_animate(dt)


func _motion(delta: float, gp: Vector3) -> void:
	var yaw := global_rotation.y
	if not _has_prev:
		_prev = gp
		_yaw_prev = yaw
		_has_prev = true
		return
	var dt := maxf(delta, 0.0001)
	var raw := (gp - _prev) / dt
	_prev = gp
	raw.y = 0.0
	if raw.length() > 25.0:
		raw = _vel
	var old := _vel
	_vel = _vel.lerp(raw, 1.0 - exp(-14.0 * delta))
	var acc := global_basis.inverse() * ((_vel - old) / dt)
	_acc = _acc.lerp(acc, 1.0 - exp(-8.0 * delta))
	var dy := angle_difference(_yaw_prev, yaw) / dt
	_yaw_prev = yaw
	_turn = lerpf(_turn, clampf(dy, -8.0, 8.0), 1.0 - exp(-8.0 * delta))


func _attend() -> void:
	if _look_on and not _look_auto and _look_t > 0.0:
		return
	var me := global_position
	var best_s := 0.0
	var best_p := Vector3.ZERO
	var best_n: Node3D = null
	var ev := CharEvents.strongest_near(me)
	if not ev.is_empty():
		best_s = float(ev[2])
		best_p = ev[0]
		_event_fear = maxf(_event_fear, float(CharEvents.FEAR.get(ev[1], 0.2)) * (0.4 + look.nervous * 0.8) * clampf(1.2 - float(ev[3]) / 30.0, 0.2, 1.0))
	if Combat.inst and Combat.inst.player:
		var pl := Combat.inst.player
		if pl.visible and not pl.dead and pl != rig_owner:
			var d := me.distance_to(pl.global_position)
			if d < 14.0:
				var sc := 0.45 + look.curiosity * 0.5
				if pl.aiming:
					sc += 1.3
				if pl.current_speed() > 5.0:
					sc += 0.4
				sc /= 1.0 + d * 0.12
				if _look_node == pl:
					sc += 0.25
				if sc > best_s:
					best_s = sc
					best_n = pl
				if d < 3.5 and _greet_cd <= 0.0 and _fear < 0.2 and _event_fear < 0.2 and not pl.aiming and _g == Gesture.NONE:
					_greet_cd = _rng.randf_range(12.0, 30.0)
					if _rng.randf() < look.friendly * 0.6:
						play(Gesture.NOD if _rng.randf() < 0.6 else Gesture.WAVE)
	for o in downed:
		if not is_instance_valid(o):
			continue
		var ob := o as CharBody
		if ob == null or ob == self:
			continue
		var dp := ob.ground_pos()
		var d2 := me.distance_to(dp)
		if d2 < 12.0:
			var sc2 := (1.1 + look.curiosity * 0.6) / (1.0 + d2 * 0.08)
			if sc2 > best_s:
				best_s = sc2
				best_n = null
				best_p = dp
	if all.size() > 1:
		for k in 4:
			var o2: Variant = all[_rng.randi() % all.size()]
			if not is_instance_valid(o2):
				continue
			var ob2 := o2 as CharBody
			if ob2 == null or ob2 == self or ob2._down or not ob2.is_visible_in_tree():
				continue
			var d3 := me.distance_to(ob2.global_position)
			if d3 > 7.0:
				continue
			var sc3 := (0.25 + look.friendly * 0.35) * (1.0 - d3 / 7.0)
			if ob2._vel.length() > 3.5:
				sc3 += 0.35
			if ob2._g != Gesture.NONE:
				sc3 += 0.3
			if _look_node == ob2:
				sc3 += 0.2
			if sc3 > best_s:
				best_s = sc3
				best_n = ob2
	if best_s < 0.3:
		if _look_on and _look_t > 0.0:
			return
		if _rng.randf() < 0.15 + look.curiosity * 0.25:
			var a := _rng.randf_range(-1.3, 1.3)
			var f := -global_basis.z.rotated(Vector3.UP, a)
			_look_pt = me + f * 6.0 + Vector3.UP * _rng.randf_range(0.0, 2.5)
			_look_node = null
			_look_on = true
			_look_auto = true
			_look_t = _rng.randf_range(0.6, 1.8)
		else:
			_look_on = false
		return
	_look_node = best_n
	if best_n:
		_look_pt = best_n.global_position
	else:
		_look_pt = best_p
	_look_on = true
	_look_auto = true
	_look_t = _rng.randf_range(0.8, 2.6) * (0.6 + look.curiosity)


func _animate(dt: float) -> void:
	_time += dt
	var k := 1.0 - exp(-3.0 * dt)
	_fear = lerpf(_fear, _fear_t, k)
	_anger = lerpf(_anger, _anger_t, k)
	_joy = lerpf(_joy, _joy_t, k)
	_event_fear = move_toward(_event_fear, 0.0, 0.2 * dt)
	var fear := maxf(_fear, _event_fear)
	var anger := _anger
	var joy := _joy
	var sad := maxf(-joy, 0.0)
	var spd := Vector2(_vel.x, _vel.z).length()
	_walk = lerpf(_walk, clampf((spd - 0.1) / 0.9, 0.0, 1.0), 1.0 - exp(-10.0 * dt))
	_run = lerpf(_run, clampf((spd - 2.6) / 2.6, 0.0, 1.0), 1.0 - exp(-6.0 * dt))
	var w := _walk
	var r := _run
	var stride := lerpf(0.62, 1.15, r) * _s * look.stride * (1.0 + joy * 0.08 - fear * 0.05)
	if spd > 0.05:
		_phase = fmod(_phase + spd / (2.0 * stride) * TAU * dt, TAU)
	var sn := sin(_phase)
	var cs := cos(_phase)
	var lv := global_basis.inverse() * _vel
	var md := Vector2(lv.x, lv.z)
	md = md / md.length() if md.length() > 0.2 else Vector2(0, -1)
	var ax := Vector3(-md.y, 0, md.x)
	var force := -90.0 * _sp - 11.0 * _spv + Vector2(-_acc.x * 0.8, 0.0)
	_spv += force * dt
	_sp += _spv * dt
	_sp = _sp.limit_length(0.45)
	var elder := maxf(look.age - 0.6, 0.0)
	var crouch := fear * 0.22 + elder * 0.1
	var leg_amp := lerpf(0.42, 0.78, r) * w * look.stride
	var kn_amp := lerpf(0.5, 1.4, r)
	var sw_l := sn * leg_amp
	var sw_r := -sn * leg_amp
	var kn_l := w * (0.06 + kn_amp * maxf(0.0, cs)) + crouch * 2.0
	var kn_r := w * (0.06 + kn_amp * maxf(0.0, -cs)) + crouch * 2.0
	var idle := 1.0 - w
	var sway := sin(_time * 0.55) * idle
	_eul[CharMesh.ULEG_L] = ax * sw_l + Vector3(crouch, 0, -0.02 - sway * 0.03)
	_eul[CharMesh.ULEG_R] = ax * sw_r + Vector3(crouch, 0, 0.02 - sway * 0.03)
	_eul[CharMesh.LLEG_L] = Vector3(-kn_l, 0, 0)
	_eul[CharMesh.LLEG_R] = Vector3(-kn_r, 0, 0)
	_eul[CharMesh.FOOT_L] = Vector3((kn_l - sw_l * ax.x - crouch) * 0.7, 0, 0)
	_eul[CharMesh.FOOT_R] = Vector3((kn_r - sw_r * ax.x - crouch) * 0.7, 0, 0)
	var bob := lerpf(0.025, 0.06, r) * look.bounce * w * _s * (1.0 + joy * 0.5 + anger * 0.3)
	_hip_off = Vector3(sway * 0.025 * _s, -bob * absf(sn) - crouch * 0.2 * _s - elder * 0.03 * _s, 0)
	_eul[CharMesh.HIPS] = Vector3(0, sn * 0.12 * w, cs * 0.035 * w + sway * 0.03)
	var lean := r * 0.2 + fear * 0.3 - look.posture * 0.07 + elder * 0.4 - anger * 0.04 + sad * 0.12
	lean += clampf(-_acc.z * 0.02, -0.15, 0.2) + _sp.y
	var roll := clampf(_turn * spd * 0.03, -0.25, 0.25) - _sp.x - sway * 0.03
	var breathe := sin(_time * TAU * 0.25 * (1.0 + fear + r)) * (0.015 + r * 0.02)
	_eul[CharMesh.SPINE] = Vector3(-lean * 0.45, -sn * 0.08 * w, roll * 0.5)
	_eul[CharMesh.CHEST] = Vector3(-lean * 0.45 + breathe, -sn * 0.12 * w, roll * 0.5)
	_eul[CharMesh.NECK] = Vector3(lean * 0.45 - sad * 0.25 + anger * -0.1, 0, 0)
	_eul[CharMesh.HEAD] = Vector3(lean * 0.3 - sad * 0.3, 0, -roll * 0.3)
	var arm_amp := lerpf(0.3, 0.85, r) * w * look.arm_swing * (1.0 + anger * 0.3 - fear * 0.4 - sad * 0.3)
	var out := 0.07 + look.belly * 0.08 + anger * 0.18 - fear * 0.03
	var elbow := 0.12 + lerpf(0.1, 1.35, r) * w + fear * 0.6 + anger * 0.2
	var dangle := -_sp.y * 0.8
	_eul[CharMesh.UARM_L] = Vector3(-sn * arm_amp + fear * 0.3 + dangle, 0, -out + _sp.x * 0.5)
	_eul[CharMesh.UARM_R] = Vector3(sn * arm_amp + fear * 0.3 + dangle, 0, out + _sp.x * 0.5)
	_eul[CharMesh.LARM_L] = Vector3(elbow + maxf(0.0, -sn) * 0.3 * w, 0, 0)
	_eul[CharMesh.LARM_R] = Vector3(elbow + maxf(0.0, sn) * 0.3 * w, 0, 0)
	_eul[CharMesh.HAND_L] = Vector3(0.1, 0, 0)
	_eul[CharMesh.HAND_R] = Vector3(0.1, 0, 0)
	_aim_w = move_toward(_aim_w, 1.0 if _aim else 0.0, dt * 8.0)
	if _aim_w > 0.0:
		_blend(CharMesh.UARM_R, Vector3(1.5, 0.0, 0.05), _aim_w)
		_blend(CharMesh.LARM_R, Vector3(0.05, 0, 0), _aim_w)
		_blend(CharMesh.HAND_R, Vector3.ZERO, _aim_w)
		if _aim_two:
			_blend(CharMesh.UARM_L, Vector3(1.35, -0.55, 0.0), _aim_w)
			_blend(CharMesh.LARM_L, Vector3(0.5, 0, 0), _aim_w)
		_eul[CharMesh.CHEST].x += 0.05 * _aim_w
	_look_t -= dt
	if _look_t <= 0.0 and _look_on:
		_look_on = false
		_look_auto = true
	var ty := 0.0
	var tp := 0.0
	if _look_on:
		if _look_node and is_instance_valid(_look_node):
			_look_pt = _look_node.global_position + Vector3.UP * 1.4
		elif _look_node:
			_look_node = null
			_look_on = false
		var loc := global_basis.inverse() * (_look_pt - (global_position + Vector3.UP * 1.55 * _s))
		ty = clampf(atan2(-loc.x, -loc.z), -1.5, 1.5)
		tp = clampf(atan2(loc.y, Vector2(loc.x, loc.z).length()), -0.6, 0.5)
	var lk := 1.0 - exp(-(7.0 + fear * 6.0) * dt)
	_look_yaw = lerpf(_look_yaw, ty, lk)
	_look_pitch = lerpf(_look_pitch, tp, lk)
	_eul[CharMesh.CHEST].y += _look_yaw * 0.22
	_eul[CharMesh.NECK].y += _look_yaw * 0.3
	_eul[CharMesh.HEAD].y += _look_yaw * 0.48
	_eul[CharMesh.NECK].x += _look_pitch * 0.3
	_eul[CharMesh.HEAD].x += _look_pitch * 0.6
	_gestures(dt)
	if auto_idle and w < 0.1 and _g == Gesture.NONE and not _aim and fear < 0.3:
		_idle_t += dt
		if _idle_t > _idle_next:
			_idle_t = 0.0
			_idle_next = _rng.randf_range(5.0, 14.0) / maxf(look.energy, 0.3)
			_idle_fidget()
	else:
		_idle_t = 0.0
	_write(dt)


func _idle_fidget() -> void:
	var roll := _rng.randf()
	if roll < 0.2 + look.nervous * 0.25:
		play(Gesture.LOOK_AROUND)
	elif roll < 0.45 + look.nervous * 0.2:
		play(Gesture.WATCH)
	elif roll < 0.65:
		play(Gesture.SCRATCH)
	elif roll < 0.8 and look.energy > 0.8:
		play(Gesture.STRETCH)
	else:
		play(Gesture.SHRUG if _rng.randf() < 0.4 else Gesture.LOOK_AROUND)


func _blend(b: int, v: Vector3, wt: float) -> void:
	_eul[b] = _eul[b].lerp(v, clampf(wt, 0.0, 1.0))


func _arms(ua: Vector3, la: Vector3, wt: float) -> void:
	_blend(CharMesh.UARM_R, ua, wt)
	_blend(CharMesh.LARM_R, la, wt)
	_blend(CharMesh.UARM_L, Vector3(ua.x, -ua.y, -ua.z), wt)
	_blend(CharMesh.LARM_L, Vector3(la.x, -la.y, -la.z), wt)


func _gestures(dt: float) -> void:
	if _g == Gesture.NONE:
		return
	_g_t += dt
	if not _g_out and _g_t >= _g_len:
		_g_out = true
	var rate := 14.0 if _g in FAST else 5.0
	_g_w = move_toward(_g_w, 0.0 if _g_out else 1.0, dt * rate)
	if _g_out and _g_w <= 0.0:
		_g = Gesture.NONE
		return
	var t := _g_t
	var u := clampf(t / _g_len, 0.0, 1.0) if _g_len < INF else 0.0
	var wt := _g_w
	match _g:
		Gesture.WAVE:
			_blend(CharMesh.UARM_R, Vector3(0.25, 0, 2.5), wt)
			_blend(CharMesh.LARM_R, Vector3(0, 0, 0.45 + sin(t * 10.0) * 0.45), wt)
		Gesture.POINT:
			_blend(CharMesh.UARM_R, Vector3(1.45, clampf(_look_yaw * 0.8, -1.0, 1.0), 0.05), wt)
			_blend(CharMesh.LARM_R, Vector3(0.05, 0, 0), wt)
		Gesture.SHRUG:
			_arms(Vector3(0.15, 0, 0.35), Vector3(1.3, 0, 0.5), wt * sin(u * PI))
			_eul[CharMesh.HEAD].z += 0.18 * wt * sin(u * PI)
		Gesture.HANDS_UP:
			_arms(Vector3(0.15, 0, 2.75), Vector3(0.0, 0, -0.3), wt)
		Gesture.COVER_HEAD:
			_arms(Vector3(2.3, 0, -0.5), Vector3(2.2, 0, 0), wt)
			_eul[CharMesh.SPINE].x -= 0.3 * wt
			_eul[CharMesh.HEAD].x -= 0.3 * wt
		Gesture.FIST:
			_blend(CharMesh.UARM_R, Vector3(2.0 + sin(t * 13.0) * 0.3, 0, 0.3), wt)
			_blend(CharMesh.LARM_R, Vector3(1.2, 0, 0), wt)
			_eul[CharMesh.NECK].x -= 0.12 * wt
		Gesture.PHONE:
			_blend(CharMesh.UARM_R, Vector3(0.9, 0, 0.35), wt)
			_blend(CharMesh.LARM_R, Vector3(2.35, 0, 0), wt)
			_eul[CharMesh.HEAD].z -= 0.15 * wt
		Gesture.LOOK_AROUND:
			var a := sin(t * 2.4) * 1.1 * wt
			_eul[CharMesh.HEAD].y += a * 0.6
			_eul[CharMesh.NECK].y += a * 0.25
			_eul[CharMesh.CHEST].y += a * 0.15
		Gesture.SCRATCH:
			_blend(CharMesh.UARM_R, Vector3(2.0, 0, 0.75), wt)
			_blend(CharMesh.LARM_R, Vector3(2.4 + sin(t * 18.0) * 0.15, 0, 0), wt)
			_eul[CharMesh.HEAD].x -= 0.1 * wt
		Gesture.STRETCH:
			var e := wt * sin(u * PI)
			_arms(Vector3(0.3, 0, 2.85), Vector3(0.1, 0, 0), e)
			_eul[CharMesh.SPINE].x += 0.15 * e
			_eul[CharMesh.CHEST].x += 0.1 * e
			_eul[CharMesh.HEAD].x += 0.25 * e
		Gesture.WATCH:
			_blend(CharMesh.UARM_L, Vector3(0.5, 0, 0), wt)
			_blend(CharMesh.LARM_L, Vector3(1.25, 0, 0), wt)
			_eul[CharMesh.HEAD].x -= 0.45 * wt
			_eul[CharMesh.HEAD].y += 0.3 * wt
		Gesture.NOD:
			_eul[CharMesh.HEAD].x += sin(t * 12.0) * 0.22 * wt
		Gesture.CHEER:
			_arms(Vector3(0.2, 0, 2.6 + sin(t * 9.0) * 0.25), Vector3(0.3, 0, 0), wt)
		Gesture.PUNCH:
			var e2 := sin(u * PI)
			_blend(CharMesh.UARM_R, Vector3(lerpf(0.6, 1.55, e2), 0.15, 0.1), wt)
			_blend(CharMesh.LARM_R, Vector3(lerpf(1.8, 0.05, e2), 0, 0), wt)
			_blend(CharMesh.UARM_L, Vector3(0.8, 0, -0.1), wt)
			_blend(CharMesh.LARM_L, Vector3(1.8, 0, 0), wt)
			_eul[CharMesh.CHEST].y += 0.35 * e2 * wt
		Gesture.SWING:
			var e3 := smoothstep(0.0, 1.0, u)
			_blend(CharMesh.UARM_R, Vector3(1.3, lerpf(1.3, -1.2, e3), 0.2), wt)
			_blend(CharMesh.LARM_R, Vector3(0.3, 0, 0), wt)
			_blend(CharMesh.UARM_L, Vector3(1.2, lerpf(0.9, -1.0, e3), -0.1), wt)
			_blend(CharMesh.LARM_L, Vector3(0.6, 0, 0), wt)
			_eul[CharMesh.CHEST].y += lerpf(0.5, -0.6, e3) * wt
		Gesture.THROW:
			var e4 := smoothstep(0.35, 1.0, u)
			_blend(CharMesh.UARM_R, Vector3(lerpf(3.0, 1.3, e4), 0, lerpf(0.4, 0.2, e4)), wt)
			_blend(CharMesh.LARM_R, Vector3(lerpf(1.2, 0.1, e4), 0, 0), wt)
			_eul[CharMesh.CHEST].y += lerpf(-0.4, 0.4, e4) * wt
		Gesture.ROLL:
			var e5 := sin(u * PI)
			_eul[CharMesh.HIPS].x -= TAU * u
			_hip_off.y -= 0.42 * _s * e5
			_blend(CharMesh.SPINE, Vector3(-0.6, 0, 0), e5)
			_blend(CharMesh.CHEST, Vector3(-0.5, 0, 0), e5)
			_blend(CharMesh.HEAD, Vector3(-0.5, 0, 0), e5)
			for b in [CharMesh.ULEG_L, CharMesh.ULEG_R]:
				_blend(b, Vector3(1.7, 0, 0), e5)
			for b in [CharMesh.LLEG_L, CharMesh.LLEG_R]:
				_blend(b, Vector3(-2.1, 0, 0), e5)
			_arms(Vector3(1.2, 0, 0.1), Vector3(1.8, 0, 0), e5)


func _kneel(b: int) -> Vector3:
	match b:
		CharMesh.SPINE:
			return Vector3(-0.35, 0, 0)
		CharMesh.CHEST:
			return Vector3(-0.25, 0, 0)
		CharMesh.NECK:
			return Vector3(0.2, 0, 0)
		CharMesh.HEAD:
			return Vector3(0.15, 0, 0)
		CharMesh.ULEG_L:
			return Vector3(1.5, 0, 0)
		CharMesh.LLEG_L:
			return Vector3(-1.5, 0, 0)
		CharMesh.ULEG_R:
			return Vector3(-0.1, 0, 0)
		CharMesh.LLEG_R:
			return Vector3(-1.55, 0, 0)
		CharMesh.FOOT_R:
			return Vector3(0.6, 0, 0)
		CharMesh.UARM_L:
			return Vector3(0.6, 0, -0.1)
		CharMesh.LARM_L:
			return Vector3(0.3, 0, 0)
		CharMesh.UARM_R:
			return Vector3(0.9, 0, 0.15)
		CharMesh.LARM_R:
			return Vector3(0.2, 0, 0)
	return Vector3.ZERO


func _write(dt: float) -> void:
	var hips := _rest[CharMesh.HIPS] + _hip_off
	if _getup_t < 0.0:
		for i in CharMesh.COUNT:
			skel.set_bone_pose_rotation(i, Quaternion.from_euler(_eul[i]))
		skel.set_bone_pose_position(CharMesh.HIPS, hips)
		return
	_getup_t += dt
	var kneel_hips := _rest[CharMesh.HIPS] + Vector3(0, -0.42, 0.05) * _s
	var a := smoothstep(0.0, 1.0, clampf(_getup_t / GETUP_A, 0.0, 1.0))
	var bb := smoothstep(0.0, 1.0, clampf((_getup_t - GETUP_A) / GETUP_B, 0.0, 1.0))
	for i in CharMesh.COUNT:
		var kq := Quaternion.from_euler(_kneel(i))
		var q := _snap[i].slerp(kq, a) if bb <= 0.0 else kq.slerp(Quaternion.from_euler(_eul[i]), bb)
		skel.set_bone_pose_rotation(i, q)
	var hp := _snap_hips.lerp(kneel_hips, a) if bb <= 0.0 else kneel_hips.lerp(hips, bb)
	skel.set_bone_pose_position(CharMesh.HIPS, hp)
	if _getup_t >= GETUP_A + GETUP_B:
		_getup_t = -1.0
		_down = false
		_has_prev = false
		got_up.emit()
