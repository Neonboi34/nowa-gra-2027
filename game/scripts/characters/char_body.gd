class_name CharBody
extends Node3D

signal settled
signal got_up

enum Gesture { NONE, WAVE, POINT, SHRUG, HANDS_UP, COVER_HEAD, FIST, PHONE, LOOK_AROUND, SCRATCH, STRETCH, WATCH, NOD, CHEER, PUNCH, SWING, THROW, ROLL, CROSS_ARMS, HANDS_HIPS }

const GESTURE_LEN := {
	Gesture.WAVE: 2.6, Gesture.POINT: 1.8, Gesture.SHRUG: 1.6, Gesture.HANDS_UP: 3.0, Gesture.COVER_HEAD: 2.0,
	Gesture.FIST: 1.8, Gesture.PHONE: 4.0, Gesture.LOOK_AROUND: 3.4, Gesture.SCRATCH: 2.0, Gesture.STRETCH: 3.0,
	Gesture.WATCH: 2.0, Gesture.NOD: 0.9, Gesture.CHEER: 2.4, Gesture.PUNCH: 0.32, Gesture.SWING: 0.45,
	Gesture.THROW: 0.55, Gesture.ROLL: 0.35, Gesture.CROSS_ARMS: 8.0, Gesture.HANDS_HIPS: 5.0,
}
const FAST := [Gesture.PUNCH, Gesture.SWING, Gesture.THROW, Gesture.ROLL]
const BLEND_IN := 0.45
const GETUP_A := 0.85
const GETUP_B := 0.95
const RATE := [20.0, 12.0, 10.0, 8.0, 7.0, 8.0, 10.0, 11.0, 12.0, 8.0, 10.0, 11.0, 12.0, 22.0, 22.0, 22.0, 22.0, 22.0, 22.0]
const FREQ := [0.0, 15.0, 13.0, 12.0, 11.0, 13.0, 11.5, 12.5, 15.0, 13.0, 11.5, 12.5, 15.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
const ZETA := [1.0, 0.7, 0.62, 0.55, 0.5, 0.6, 0.48, 0.42, 0.36, 0.6, 0.48, 0.42, 0.36, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
const P_CROSS_L := [Vector3(0.35, -1.0, -0.1), Vector3(1.7, 0, 0)]
const P_CROSS_R := [Vector3(0.45, -1.05, -0.08), Vector3(1.6, 0, 0)]
const P_HIPS := [Vector3(-0.53, -1.26, 0.03), Vector3(1.28, 0, 0)]
const P_POCKETS := [Vector3(-0.11, -0.44, 0.0), Vector3(0.5, 0, 0)]
const P_BEHIND := [Vector3(-0.13, -1.72, 0.36), Vector3(1.03, 0, 0)]
const P_PHONE := [Vector3(0.42, -0.73, -0.58), Vector3(2.6, 0, 0)]
const P_WAVE := [Vector3(1.48, 0.0, -1.19), Vector3(1.59, 0, 0)]
const P_WATCH := [Vector3(0.37, -0.68, -0.1), Vector3(1.32, 0, 0)]
const P_GUARD := [Vector3(0.56, -0.43, -0.19), Vector3(1.9, 0, 0)]
const P_FIST := [Vector3(1.95, -0.3, -0.25), Vector3(1.45, 0, 0)]
const P_SHRUG := [Vector3(0.09, 0.6, -0.06), Vector3(1.24, 0, 0)]
const P_SURRENDER := [Vector3(2.05, 1.44, 0.02), Vector3(1.11, 0, 0)]
const P_SCRATCH := [Vector3(2.1, 1.37, 0.27), Vector3(2.23, 0, 0)]
const P_TEXTING := [Vector3(0.23, -0.39, 0.01), Vector3(1.28, 0, 0)]
const P_COVER := [Vector3(2.43, 0.57, 0.38), Vector3(1.99, 0, 0)]
const P_CHEER := [Vector3(2.63, 0.94, -0.14), Vector3(0.28, 0, 0)]
const P_UP := [Vector3(3.0, 0.0, -0.2), Vector3(0.1, 0, 0)]
const P_BAG := [Vector3(0.02, 0.0, -0.13), Vector3(0.12, 0, 0)]
const P_TUCK := [Vector3(1.2, 0.0, -0.1), Vector3(1.8, 0, 0)]
const DOWNED_MAX := 24

static var all: Array = []
static var downed: Array = []
static var _view_frame := -1
static var _view_c := Vector3.ZERO
static var _view_half := Vector2(INF, INF)
static var _view_high := false
static var _anim_now := 0
static var _anim_last := 0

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
var _q: Array[Quaternion] = []
var _tq: Array[Quaternion] = []
var _av := PackedVector3Array()
var _kick := PackedVector3Array()
var _gs := 1.0
var _ls := 1.0
var _hips_cur := Vector3.ZERO
var _pose_snap := true
var _vis_yaw := 0.0
var _vis_init := false
var _lead := 0.0
var _look_yaw_c := 0.0
var _ws := 0.0
var _ws_t := 1.0
var _ws_timer := 2.0
var _nph := PackedFloat32Array()
var _g_lin := 0.0
var _style_w := 0.0
var _rate_mul := 1.0
var _ride := false
var _r_kind := ""
var _r_seat := Vector2.ZERO
var _r_bars := Vector3.ZERO
var _r_feet := Vector3.ZERO
var _r_lean := 0.0
var _r_crank_r := 0.17
var _r_down := 0.0
var _r_think := 0.0


func setup(l: CharLook) -> void:
	look = l
	_s = l.body_scale()
	var real := l.height / 1.75
	_gs = real * pow(CharLook.VIS, CharLook.GAIT_CAD)
	_ls = real * pow(CharLook.VIS, CharLook.GAIT_AMP)
	_av.resize(CharMesh.COUNT)
	_kick.resize(CharMesh.COUNT)
	_jp = CharMesh.joints(l)
	_rest.resize(CharMesh.COUNT)
	for i in CharMesh.COUNT:
		var par: int = CharMesh.PARENT[i]
		_rest[i] = _jp[i] - (_jp[par] if par >= 0 else Vector3.ZERO)
	_eul.resize(CharMesh.COUNT)
	_q.resize(CharMesh.COUNT)
	_tq.resize(CharMesh.COUNT)
	for i in CharMesh.COUNT:
		_q[i] = Quaternion.IDENTITY
		_tq[i] = Quaternion.IDENTITY
	skel = CharMesh.build_rig(l)
	add_child(skel)
	_rng.randomize()
	_phase = _rng.randf() * TAU
	_time = _rng.randf() * 10.0
	_idle_next = _rng.randf_range(4.0, 12.0) / maxf(l.energy, 0.3)
	_nph.resize(16)
	for i in 16:
		_nph[i] = _rng.randf() * TAU
	_ws_t = 1.0 if _rng.randf() < 0.5 else -1.0
	_ws_timer = _rng.randf_range(1.0, 6.0)
	_style_w = 1.0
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


func is_riding() -> bool:
	return _ride


func set_ride(cfg: Dictionary) -> void:
	_ride = true
	_r_kind = String(cfg["kind"])
	var seat: Array = cfg["seat"]
	var bars: Array = cfg["bars"]
	var feet: Array = cfg["feet"]
	_r_seat = Vector2(float(seat[0]), float(seat[1]))
	_r_bars = Vector3(float(bars[0]), float(bars[1]), float(bars[2]))
	_r_feet = Vector3(float(feet[0]), float(feet[1]), float(feet[2]))
	_r_lean = float(cfg["lean"])
	_r_crank_r = float(cfg.get("crank", 0.17))
	_r_down = 0.0
	_g = Gesture.NONE
	_g_lin = 0.0
	_aim = false
	_aim_w = 0.0
	_ride_pose(0.0, 0.0)


func clear_ride() -> void:
	_ride = false
	_pose_snap = true
	_vis_init = false
	_has_prev = false


func ride_tick(dt: float, crank: float, speed: float, steer: float) -> void:
	if not _ride or skel == null or _rag or not is_inside_tree() or not is_visible_in_tree():
		return
	_refresh_view(get_viewport())
	var gp := global_position
	if absf(gp.x - _view_c.x) > _view_half.x or absf(gp.z - _view_c.z) > _view_half.y:
		return
	_time += dt
	_r_think -= dt
	if _r_think <= 0.0:
		_r_think = 0.22 + _rng.randf() * 0.12
		if auto_attention:
			_attend()
	_update_look(dt, 0.0)
	_r_down = move_toward(_r_down, 1.0 if absf(speed) < 0.8 else 0.0, dt * 4.0)
	_ride_pose(crank, steer)


func _ride_pose(crank: float, steer: float) -> void:
	var s := _s
	var lean := _r_lean
	var br := sin(_time * 1.4 + _nph[2]) * 0.012
	skel.set_bone_pose_position(CharMesh.HIPS, Vector3(0.0, _r_seat.x, _r_seat.y))
	skel.set_bone_pose_rotation(CharMesh.HIPS, Quaternion.from_euler(Vector3(-lean * 0.3, 0.0, 0.0)))
	skel.set_bone_pose_rotation(CharMesh.SPINE, Quaternion.from_euler(Vector3(-lean * 0.35, 0.0, -steer * 0.04)))
	skel.set_bone_pose_rotation(CharMesh.CHEST, Quaternion.from_euler(Vector3(-lean * 0.35 + br, 0.0, -steer * 0.04)))
	skel.set_bone_pose_rotation(CharMesh.NECK, Quaternion.from_euler(Vector3(lean * 0.45 + _look_pitch * 0.3, _look_yaw * 0.3, 0.0)))
	skel.set_bone_pose_rotation(CharMesh.HEAD, Quaternion.from_euler(Vector3(lean * 0.45 + _look_pitch * 0.55, _look_yaw * 0.45, 0.0)))
	skel.set_bone_pose_rotation(CharMesh.CLAV_L, Quaternion.IDENTITY)
	skel.set_bone_pose_rotation(CharMesh.CLAV_R, Quaternion.IDENTITY)
	var ang := -steer * 0.45
	var bx := Vector3(cos(ang), 0.0, -sin(ang)) * _r_bars.z
	var bc := Vector3(0.0, _r_bars.x, _r_bars.y)
	_ik(CharMesh.UARM_L, bc - bx, Vector3(-0.8, -0.2, 0.6), Quaternion.IDENTITY, true)
	_ik(CharMesh.UARM_R, bc + bx, Vector3(0.8, -0.2, 0.6), Quaternion.IDENTITY, true)
	var ankle := Vector3(0.0, 0.075 * s, 0.0)
	for side in 2:
		var left := side == 0
		var sg := -1.0 if left else 1.0
		var fp := Vector3(sg * _r_feet.z, _r_feet.x, _r_feet.y)
		if _r_kind == "pedal":
			var th := crank + (PI if left else 0.0)
			fp = Vector3(sg * _r_feet.z, _r_feet.x - sin(th) * _r_crank_r, _r_feet.y - cos(th) * _r_crank_r)
		if left and _r_down > 0.0:
			var gd := Vector3(sg * (_r_feet.z + 0.12), 0.0, _r_feet.y - 0.1)
			fp = fp.lerp(gd, smoothstep(0.0, 1.0, _r_down))
		_ik(CharMesh.ULEG_L if left else CharMesh.ULEG_R, fp + ankle, Vector3(sg * 0.25, 0.0, -1.0), Quaternion.IDENTITY, false)


func _ik(root: int, target: Vector3, pole: Vector3, end_q: Quaternion, follow: bool) -> void:
	var pg := skel.get_bone_global_pose(CharMesh.PARENT[root])
	var p0 := pg.origin + pg.basis * _rest[root]
	var l1 := _rest[root + 1].length()
	var l2 := _rest[root + 2].length()
	var d := target - p0
	var dir := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var dist := clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var pl := pole - dir * pole.dot(dir)
	pl = pl.normalized() if pl.length() > 0.001 else Vector3.BACK
	var knee := p0 + dir * (l1 * cos_a) + pl * (l1 * sqrt(1.0 - cos_a * cos_a))
	var tip := p0 + dir * dist
	var g1 := Quaternion(Vector3.DOWN, (knee - p0).normalized())
	var g2 := Quaternion(Vector3.DOWN, (tip - knee).normalized())
	skel.set_bone_pose_rotation(root, pg.basis.get_rotation_quaternion().inverse() * g1)
	skel.set_bone_pose_rotation(root + 1, g1.inverse() * g2)
	skel.set_bone_pose_rotation(root + 2, g2.inverse() * (g2 if follow else end_q))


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
		_g_lin = 1.0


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
	_ride = false
	_getup_t = -1.0
	_down = true
	_down_t = 0.0
	if not kill:
		_getup_after = getup_delay
	_g = Gesture.NONE
	_g_lin = 0.0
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
	_g_lin = 0.0
	_aim_w = 0.0
	_pose_snap = true
	_vis_init = false
	rotation.y = 0.0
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
	rotation.y = 0.0
	_vis_init = false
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
	_anim_last = _anim_now
	_anim_now = 0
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
	if _ride:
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
	var edge := maxf(absf(gp.x - _view_c.x) / _view_half.x, absf(gp.z - _view_c.z) / _view_half.y)
	var thin := _view_high or (_anim_last > 24 and edge > 0.6)
	if thin and _getup_t < 0.0 and (get_instance_id() + Engine.get_process_frames()) % 2 == 1:
		_skip_acc += delta
		return
	_anim_now += 1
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
		var busy := 0.25 if look.arms == CharLook.Arms.TEXTING else 1.0
		if _rng.randf() < (0.15 + look.curiosity * 0.25) * busy:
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


func _nz(i: int, f: float) -> float:
	return sin(_time * f + _nph[i]) * 0.6 + sin(_time * f * 2.31 + _nph[i + 1]) * 0.4


func _bump(p: float, c: float, wdt: float) -> float:
	var d := absf(angle_difference(p, c))
	return exp(-(d * d) / (wdt * wdt))


func _update_vis_yaw(dt: float) -> void:
	if rig_owner == null:
		return
	var target := rig_owner.global_rotation.y
	if not _vis_init:
		_vis_yaw = target
		_vis_init = true
	var rate := 6.5 + _walk * 3.5 + _run * 6.0 + _fear * 6.0
	if _aim:
		rate = 26.0
	if _g in FAST and not _g_out:
		rate = 30.0
	_vis_yaw = lerp_angle(_vis_yaw, target, 1.0 - exp(-rate * dt))
	rotation.y = angle_difference(target, _vis_yaw)
	_lead = angle_difference(_vis_yaw, target)


func _layer(b: int, e: Vector3, wt: float) -> void:
	if wt <= 0.001:
		return
	_tq[b] = _tq[b].slerp(Quaternion.from_euler(e), minf(wt, 1.0))


func _addq(b: int, e: Vector3) -> void:
	_tq[b] = _tq[b] * Quaternion.from_euler(e)


func _arm(left: bool, pose: Array, wt: float, add_ua := Vector3.ZERO, add_la := Vector3.ZERO) -> void:
	var ua: Vector3 = pose[0] + add_ua
	var la: Vector3 = pose[1] + add_la
	if left:
		_layer(CharMesh.UARM_L, ua, wt)
		_layer(CharMesh.LARM_L, la, wt)
	else:
		_layer(CharMesh.UARM_R, Vector3(ua.x, -ua.y, -ua.z), wt)
		_layer(CharMesh.LARM_R, Vector3(la.x, -la.y, -la.z), wt)


func _arms2(pose: Array, wt: float, add_ua := Vector3.ZERO, add_la := Vector3.ZERO) -> void:
	_arm(true, pose, wt, add_ua, add_la)
	_arm(false, pose, wt, add_ua, add_la)


func _animate(dt: float) -> void:
	_time += dt
	var k := 1.0 - exp(-2.0 * dt)
	_fear = lerpf(_fear, _fear_t, 1.0 - exp(-3.5 * dt))
	_anger = lerpf(_anger, _anger_t, k)
	_joy = lerpf(_joy, _joy_t, k)
	_event_fear = move_toward(_event_fear, 0.0, 0.15 * dt)
	var fear := maxf(_fear, _event_fear)
	var anger := _anger
	var joy := maxf(_joy, 0.0)
	var sad := maxf(-_joy, 0.0)
	_update_vis_yaw(dt)
	var spd := Vector2(_vel.x, _vel.z).length()
	_walk = lerpf(_walk, clampf((spd - 0.12) / 0.8, 0.0, 1.0), 1.0 - exp(-7.0 * dt))
	_run = lerpf(_run, clampf((spd - 2.4) / 2.6, 0.0, 1.0), 1.0 - exp(-4.0 * dt))
	var turn_step := clampf((absf(_lead) - 0.3) * 2.5, 0.0, 1.0) * (1.0 - _walk)
	var w := maxf(_walk, turn_step * 0.55)
	var r := _run
	var idle := 1.0 - w
	var eff := maxf(spd, turn_step * 0.9)
	var step := _gs * clampf(0.42 + 0.2 * eff, 0.5, 1.45) * look.stride * (1.0 + joy * 0.06 - fear * 0.1 - sad * 0.15)
	var prate := eff / (2.0 * step) * TAU if eff > 0.05 else 0.0
	_phase = fposmod(_phase + prate * dt, TAU)
	var leg_len := 0.86 * _ls
	var amp := asin(clampf(step / (2.0 * leg_len), 0.0, 0.75)) * w * lerpf(0.86, 0.9, _run)
	var lv := global_basis.inverse() * _vel
	var md := Vector2(lv.x, lv.z)
	md = md / md.length() if md.length() > 0.25 else Vector2(0, -1)
	var ax := Vector3(-md.y, 0, md.x)
	var elder := maxf(look.age - 0.6, 0.0)
	var crouch := fear * 0.2 + elder * 0.08
	for i in CharMesh.COUNT:
		_eul[i] = Vector3.ZERO
	_ws_timer -= dt
	if _ws_timer <= 0.0:
		_ws_timer = _rng.randf_range(3.5, 10.0) / maxf(look.energy * (0.7 + look.nervous * 0.6), 0.3)
		_ws_t = (-1.0 if _ws_t > 0.0 else 1.0) * _rng.randf_range(0.5, 1.0)
	_ws = lerpf(_ws, _ws_t * idle, 1.0 - exp(-1.4 * dt))
	var bob := lerpf(0.045, 0.05, r) * _s * look.bounce * w * (1.0 + joy * 0.4 + anger * 0.2 - sad * 0.3)
	var hy := -bob * 0.5 * (1.0 + cos(2.0 * _phase - r * 2.2))
	var hx := -0.022 * _s * sin(_phase) * w * (1.0 - r * 0.6) + _ws * 0.035 * _s + _nz(0, 0.35) * 0.006 * _s * idle
	var hroll := -0.06 * sin(_phase) * w * (1.0 - r * 0.5) + _ws * 0.05
	_hip_off = Vector3(hx, hy - crouch * 0.2 * _s - elder * 0.03 * _s - absf(_ws) * 0.006 * _s, 0)
	_eul[CharMesh.HIPS] = Vector3(-0.05 * r, -cos(_phase) * 0.12 * w * (1.0 + float(look.fem) * 0.4), hroll)
	for side in 2:
		var left := side == 0
		var p := fposmod(_phase + (0.0 if left else PI), TAU)
		var hip := cos(p) * amp + r * 0.12 * w + crouch
		var knee := (lerpf(0.28, 0.6, r) * _bump(p, 0.1 * TAU, 0.07 * TAU) + lerpf(1.15, 1.95, r) * _bump(p, lerpf(0.72, 0.66, r) * TAU, 0.12 * TAU)) * w
		knee += 0.06 + crouch * 2.0
		var foot := (0.22 * _bump(p, 0.0, 0.06 * TAU) - lerpf(0.4, 0.55, r) * _bump(p, 0.6 * TAU, 0.08 * TAU) + 0.12 * _bump(p, 0.82 * TAU, 0.1 * TAU)) * w
		var free := maxf(0.0, _ws if left else -_ws)
		knee += free * 0.3
		hip += free * 0.1
		var sgn := -1.0 if left else 1.0
		var turnout := -sgn * (0.06 + free * 0.14) * idle
		var ul := CharMesh.ULEG_L if left else CharMesh.ULEG_R
		_eul[ul] = ax * (hip - crouch) + Vector3(crouch, turnout, -hx / leg_len - hroll + sgn * 0.015)
		_eul[ul + 1] = Vector3(-knee, 0, 0)
		_eul[ul + 2] = Vector3(foot - (hip - crouch) * ax.x - crouch + knee, 0, 0)
	var lean := r * 0.18 + fear * 0.32 - look.posture * 0.07 + elder * 0.35 - anger * 0.03 + sad * 0.14
	lean += clampf(-_acc.z * 0.02, -0.12, 0.18) + _sp.y
	var roll := clampf(_turn * spd * 0.03, -0.22, 0.22) - _sp.x
	var br := sin(_time * TAU * 0.23 * (1.0 + fear * 1.2 + r * 1.5) + _nph[2])
	var br_amp := 0.02 + r * 0.02 + fear * 0.012
	var twist := cos(_phase) * w
	_eul[CharMesh.SPINE] = Vector3(-lean * 0.4, twist * 0.1, roll * 0.4 - hroll * 1.1)
	_eul[CharMesh.CHEST] = Vector3(-lean * 0.45 + br * br_amp + anger * 0.08 + look.posture * 0.04, twist * 0.2, roll * 0.4 - _ws * 0.025 + hroll * 0.3)
	var gaze := lean * 0.8 - sad * 0.35 - fear * 0.12 + joy * 0.08
	_eul[CharMesh.NECK] = Vector3(gaze * 0.5 - anger * 0.12 - fear * 0.08, -twist * 0.06 + _nz(4, 0.4) * 0.04 * idle, _nz(6, 0.3) * 0.03 * idle)
	_eul[CharMesh.HEAD] = Vector3(gaze * 0.45 + anger * 0.1 + _nz(8, 0.55) * 0.035, -twist * 0.06 + _nz(10, 0.7) * 0.06 * idle,
		-roll * 0.3 + sin(_phase) * 0.035 * w * joy)
	var arm_amp := lerpf(0.4, 0.85, r) * w * look.arm_swing * (1.0 + anger * 0.25 + joy * 0.25 - fear * 0.5 - sad * 0.45 - elder * 0.4)
	var lagp := _phase + 0.1
	var a_l := -cos(lagp) * arm_amp
	var a_r := cos(lagp) * arm_amp
	var raise := fear * 0.2 + anger * 0.05 + br * 0.012 * (1.0 + fear) - sad * 0.05
	var prot := fear * 0.16 + sad * 0.14 - look.posture * 0.07 + elder * 0.12 - anger * 0.06
	_eul[CharMesh.CLAV_L] = Vector3(0, -prot - a_l * 0.15, -raise)
	_eul[CharMesh.CLAV_R] = Vector3(0, prot + a_r * 0.15, raise)
	var outw := 0.07 + look.belly * 0.1 + anger * 0.16 - fear * 0.04 + (0.0 if look.fem else 0.02)
	var elbow := 0.28 + lerpf(0.1, 1.3, r) * w + fear * 0.75 + anger * 0.15
	var sway := _nz(12, 0.45) * 0.03 * idle
	_eul[CharMesh.UARM_L] = Vector3(a_l + 0.05 + fear * 0.35 + sway, -0.12, -outw - absf(a_l) * 0.07)
	_eul[CharMesh.UARM_R] = Vector3(a_r + 0.05 + fear * 0.35 - sway, 0.12, outw + absf(a_r) * 0.07)
	_eul[CharMesh.LARM_L] = Vector3(elbow + maxf(0.0, a_l) * 0.8, 0, 0)
	_eul[CharMesh.LARM_R] = Vector3(elbow + maxf(0.0, a_r) * 0.8, 0, 0)
	_eul[CharMesh.HAND_L] = Vector3(0.12 + r * 0.2 - a_l * 0.15, 0, 0)
	_eul[CharMesh.HAND_R] = Vector3(0.12 + r * 0.2 - a_r * 0.15, 0, 0)
	var th := prate * 2.0
	var va := clampf(bob * 0.5 * cos(2.0 * _phase - r * 2.2) * th * th, -12.0, 12.0)
	var fa := clampf(_acc.z, -10.0, 10.0)
	var sa := clampf(_acc.x, -10.0, 10.0)
	for i in CharMesh.COUNT:
		_kick[i] = Vector3.ZERO
	_kick[CharMesh.SPINE] = Vector3(-fa * 0.5, 0, -sa * 0.3)
	_kick[CharMesh.CHEST] = Vector3(-va * 0.15 - fa * 0.7, 0, -sa * 0.3)
	_kick[CharMesh.NECK] = Vector3(-va * 0.25 - fa * 0.5, 0, 0)
	_kick[CharMesh.HEAD] = Vector3(-va * 0.5 - fa * 1.1, 0, -sa * 0.4)
	_kick[CharMesh.CLAV_L] = Vector3(0, 0, va * 0.2)
	_kick[CharMesh.CLAV_R] = Vector3(0, 0, -va * 0.2)
	for side in 2:
		var ua := CharMesh.UARM_L if side == 0 else CharMesh.UARM_R
		_kick[ua] = Vector3(fa * 1.4, 0, -sa * 1.0)
		_kick[ua + 1] = Vector3(-va * 0.8 + fa * 1.0, 0, 0)
		_kick[ua + 2] = Vector3(-va * 0.6 + fa * 0.8, 0, 0)
	_update_look(dt, fear)
	var lead := clampf(_lead, -1.0, 1.0)
	_eul[CharMesh.SPINE].y += _look_yaw_c * 0.1 + lead * 0.15
	_eul[CharMesh.CHEST].y += _look_yaw_c * 0.18 + lead * 0.15
	_eul[CharMesh.NECK].y += _look_yaw * 0.3 + lead * 0.2
	_eul[CharMesh.HEAD].y += _look_yaw * 0.45 - _look_yaw_c * 0.15 + lead * 0.25
	_eul[CharMesh.NECK].x += _look_pitch * 0.3
	_eul[CharMesh.HEAD].x += _look_pitch * 0.55
	for i in CharMesh.COUNT:
		_tq[i] = Quaternion.from_euler(_eul[i])
	var style := look.arms
	var st := 1.0 if style != CharLook.Arms.FREE else 0.0
	st *= (1.0 - r) * (1.0 - clampf(fear * 1.6, 0.0, 1.0))
	if _aim:
		st = 0.0
	_style_w = move_toward(_style_w, st, dt * 1.6)
	var sw := smoothstep(0.0, 1.0, _style_w)
	match style:
		CharLook.Arms.POCKETS:
			_arm(true, P_POCKETS, sw, Vector3(a_l * 0.3, 0, 0))
			_arm(false, P_POCKETS, sw, Vector3(a_r * 0.3, 0, 0))
		CharLook.Arms.TEXTING:
			_arms2(P_TEXTING, sw, Vector3(br * 0.02, 0, 0))
			_addq(CharMesh.NECK, Vector3(-0.2 * sw, 0, 0))
			_addq(CharMesh.HEAD, Vector3(-0.35 * sw, 0, 0))
		CharLook.Arms.BEHIND:
			_arms2(P_BEHIND, sw)
	if look.bag and not _aim:
		_arm(true, P_BAG, 1.0 - _g_w_of(true), Vector3(a_l * 0.35, 0, 0))
	_gestures(dt)
	_aim_w = move_toward(_aim_w, 1.0 if _aim else 0.0, dt * 7.0)
	if _aim_w > 0.0:
		var aw := smoothstep(0.0, 1.0, _aim_w)
		_layer(CharMesh.UARM_R, Vector3(1.5, 0.0, 0.05), aw)
		_layer(CharMesh.LARM_R, Vector3(0.05, 0, 0), aw)
		_layer(CharMesh.HAND_R, Vector3.ZERO, aw)
		_layer(CharMesh.CLAV_R, Vector3(0, 0.12, 0.02), aw)
		if _aim_two:
			_layer(CharMesh.UARM_L, Vector3(1.35, -0.55, 0.0), aw)
			_layer(CharMesh.LARM_L, Vector3(0.5, 0, 0), aw)
			_layer(CharMesh.CLAV_L, Vector3(0, -0.12, 0), aw)
	if auto_idle and w < 0.1 and _g == Gesture.NONE and not _aim and fear < 0.3:
		_idle_t += dt
		if _idle_t > _idle_next:
			_idle_t = 0.0
			_idle_next = _rng.randf_range(5.0, 14.0) / maxf(look.energy, 0.3)
			_idle_fidget()
	else:
		_idle_t = 0.0
		if w > 0.5 and _g in [Gesture.CROSS_ARMS, Gesture.HANDS_HIPS, Gesture.STRETCH, Gesture.WATCH]:
			_g_out = true
	_write(dt)


func _update_look(dt: float, fear: float) -> void:
	_look_t -= dt
	if _look_t <= 0.0 and _look_on:
		_look_on = false
		_look_auto = true
	var ty := 0.0
	var tp := 0.0
	if _look_on:
		if _look_node and is_instance_valid(_look_node):
			_look_pt = _look_node.global_position + Vector3.UP * 1.45 * CharLook.VIS
		elif _look_node:
			_look_node = null
			_look_on = false
		var loc := global_basis.inverse() * (_look_pt - (global_position + Vector3.UP * 1.6 * _s))
		ty = clampf(atan2(-loc.x, -loc.z), -1.45, 1.45)
		tp = clampf(atan2(loc.y, Vector2(loc.x, loc.z).length()), -0.6, 0.45)
	var hk := 1.0 - exp(-(4.5 + fear * 6.0) * dt)
	_look_yaw = lerpf(_look_yaw, ty, hk)
	_look_pitch = lerpf(_look_pitch, tp, hk)
	_look_yaw_c = lerpf(_look_yaw_c, ty, 1.0 - exp(-1.8 * dt))


func _g_w_of(left: bool) -> float:
	if _g == Gesture.NONE:
		return 0.0
	var one_r := _g in [Gesture.WAVE, Gesture.POINT, Gesture.FIST, Gesture.PHONE, Gesture.SCRATCH, Gesture.PUNCH, Gesture.THROW]
	if left and one_r:
		return 0.0
	return smoothstep(0.0, 1.0, _g_lin)


func _idle_fidget() -> void:
	var roll := _rng.randf()
	var free_arms := look.arms == CharLook.Arms.FREE and not look.bag
	if roll < 0.18 + look.nervous * 0.2:
		play(Gesture.LOOK_AROUND)
	elif roll < 0.34 + look.nervous * 0.15:
		play(Gesture.WATCH)
	elif roll < 0.5 and free_arms:
		play(Gesture.CROSS_ARMS, _rng.randf_range(5.0, 12.0))
	elif roll < 0.62 and free_arms:
		play(Gesture.HANDS_HIPS, _rng.randf_range(3.0, 7.0))
	elif roll < 0.74:
		play(Gesture.SCRATCH)
	elif roll < 0.84 and look.energy > 0.8:
		play(Gesture.STRETCH)
	elif roll < 0.92:
		play(Gesture.SHRUG)
	else:
		play(Gesture.LOOK_AROUND)


func _gestures(dt: float) -> void:
	_rate_mul = 1.0
	if _g == Gesture.NONE:
		_g_lin = 0.0
		return
	_g_t += dt
	if not _g_out and _g_t >= _g_len:
		_g_out = true
	var fast := _g in FAST
	var blend := 0.08 if fast else BLEND_IN
	_g_lin = move_toward(_g_lin, 0.0 if _g_out else 1.0, dt / blend)
	if _g_out and _g_lin <= 0.0:
		_g = Gesture.NONE
		return
	if fast:
		_rate_mul = 3.5
	var t := _g_t
	var u := clampf(t / _g_len, 0.0, 1.0) if _g_len < INF else 0.0
	var wt := smoothstep(0.0, 1.0, _g_lin)
	match _g:
		Gesture.WAVE:
			var osc := sin(t * 11.0) * 0.38 * smoothstep(0.15, 0.35, u)
			_arm(false, P_WAVE, wt, Vector3.ZERO, Vector3(0, 0, osc))
			_layer(CharMesh.CLAV_R, Vector3(0, 0.05, 0.12), wt)
			_addq(CharMesh.HEAD, Vector3(0.05, 0, -0.1) * wt)
			_addq(CharMesh.CHEST, Vector3(0, 0, -0.04) * wt)
		Gesture.POINT:
			var yaw := clampf(_look_yaw * 0.8, -1.0, 1.0)
			_layer(CharMesh.UARM_R, Vector3(1.42, yaw, 0.05), wt)
			_layer(CharMesh.LARM_R, Vector3(0.08, 0, 0), wt)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.15, 0.04), wt)
			_addq(CharMesh.CHEST, Vector3(0, yaw * 0.25, 0) * wt)
		Gesture.SHRUG:
			var e := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.65, 1.0, u))
			_arms2(P_SHRUG, wt * e)
			_layer(CharMesh.CLAV_L, Vector3(0, 0.05, -0.32), wt * e)
			_layer(CharMesh.CLAV_R, Vector3(0, -0.05, 0.32), wt * e)
			_addq(CharMesh.HEAD, Vector3(0.06, 0, 0.16) * wt * e)
			_addq(CharMesh.NECK, Vector3(-0.08, 0, 0) * wt * e)
		Gesture.HANDS_UP:
			_arms2(P_SURRENDER, wt, Vector3(sin(t * 1.7) * 0.03, 0, 0))
			_layer(CharMesh.CLAV_L, Vector3(0, 0, -0.18), wt)
			_layer(CharMesh.CLAV_R, Vector3(0, 0, 0.18), wt)
			_addq(CharMesh.HEAD, Vector3(-0.15, 0, 0) * wt)
		Gesture.COVER_HEAD:
			_arms2(P_COVER, wt)
			_layer(CharMesh.CLAV_L, Vector3(0, -0.2, -0.25), wt)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.2, 0.25), wt)
			_addq(CharMesh.SPINE, Vector3(-0.3, 0, 0) * wt)
			_addq(CharMesh.HEAD, Vector3(-0.35, 0, 0) * wt)
		Gesture.FIST:
			var sh := sin(t * 17.0) * 0.14 * smoothstep(0.2, 0.4, u)
			_arm(false, P_FIST, wt, Vector3(sh, 0, 0), Vector3(sh * 0.6, 0, 0))
			_arm(true, P_GUARD, wt * 0.5)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.12, 0.1), wt)
			_addq(CharMesh.CHEST, Vector3(-0.08, 0.15, 0) * wt)
			_addq(CharMesh.NECK, Vector3(-0.15, 0, 0) * wt)
			_addq(CharMesh.HEAD, Vector3(0.12, 0, 0) * wt)
		Gesture.PHONE:
			_arm(false, P_PHONE, wt)
			_arm(true, P_CROSS_L, wt * 0.8)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.08, 0.08), wt)
			_addq(CharMesh.HEAD, Vector3(-0.08, sin(t * 0.8) * 0.15, -0.16) * wt)
		Gesture.LOOK_AROUND:
			var a := sin(t * 1.5) * 1.05 * wt
			_addq(CharMesh.HEAD, Vector3(0, a * 0.55, 0))
			_addq(CharMesh.NECK, Vector3(0, a * 0.25, 0))
			_addq(CharMesh.CHEST, Vector3(0, a * 0.14, 0))
		Gesture.SCRATCH:
			_arm(false, P_SCRATCH, wt, Vector3.ZERO, Vector3(sin(t * 14.0) * 0.12 * smoothstep(0.2, 0.35, u), 0, 0))
			_layer(CharMesh.CLAV_R, Vector3(0, 0.05, 0.12), wt)
			_addq(CharMesh.HEAD, Vector3(-0.12, 0, -0.12) * wt)
		Gesture.STRETCH:
			var e2 := smoothstep(0.0, 0.35, u) * (1.0 - smoothstep(0.7, 1.0, u))
			_arms2(P_UP, wt * e2)
			_layer(CharMesh.CLAV_L, Vector3(0, 0.05, -0.25), wt * e2)
			_layer(CharMesh.CLAV_R, Vector3(0, -0.05, 0.25), wt * e2)
			_addq(CharMesh.SPINE, Vector3(0.12, 0, 0) * wt * e2)
			_addq(CharMesh.CHEST, Vector3(0.1, 0, 0) * wt * e2)
			_addq(CharMesh.HEAD, Vector3(0.3, 0, 0) * wt * e2)
		Gesture.WATCH:
			_arm(true, P_WATCH, wt)
			_addq(CharMesh.HEAD, Vector3(-0.45, 0.3, 0) * wt)
			_addq(CharMesh.NECK, Vector3(-0.1, 0.1, 0) * wt)
		Gesture.NOD:
			_addq(CharMesh.HEAD, Vector3(-absf(sin(t * 7.0)) * 0.22, 0, 0) * wt)
		Gesture.CHEER:
			_arms2(P_CHEER, wt, Vector3(sin(t * 10.0) * 0.2, 0, 0))
			_addq(CharMesh.HEAD, Vector3(0.25, 0, 0) * wt)
		Gesture.CROSS_ARMS:
			_arm(true, P_CROSS_L, wt)
			_arm(false, P_CROSS_R, wt)
			_layer(CharMesh.CLAV_L, Vector3(0, -0.08, 0), wt)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.08, 0), wt)
			_addq(CharMesh.HEAD, Vector3(0.04, 0, sin(t * 0.3) * 0.06) * wt)
		Gesture.HANDS_HIPS:
			_arms2(P_HIPS, wt)
			_addq(CharMesh.CHEST, Vector3(0.06, 0, 0) * wt)
			_layer(CharMesh.CLAV_L, Vector3(0, 0.08, -0.04), wt)
			_layer(CharMesh.CLAV_R, Vector3(0, -0.08, 0.04), wt)
		Gesture.PUNCH:
			var e3 := pow(sin(u * PI), 0.7)
			_arm(true, P_GUARD, wt)
			var gu: Vector3 = P_GUARD[0]
			var gl: Vector3 = P_GUARD[1]
			_arm(false, [gu.lerp(Vector3(1.55, -0.1, -0.1), e3), gl.lerp(Vector3(0.05, 0, 0), e3)], wt)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.25 * e3, 0.05), wt)
			_addq(CharMesh.CHEST, Vector3(-0.05, 0.4 * e3, 0) * wt)
			_addq(CharMesh.SPINE, Vector3(0, 0.15 * e3, 0) * wt)
		Gesture.SWING:
			var e4 := smoothstep(0.0, 1.0, u)
			_layer(CharMesh.UARM_R, Vector3(1.3, lerpf(1.3, -1.2, e4), 0.2), wt)
			_layer(CharMesh.LARM_R, Vector3(0.3, 0, 0), wt)
			_layer(CharMesh.UARM_L, Vector3(1.2, lerpf(0.9, -1.0, e4), -0.1), wt)
			_layer(CharMesh.LARM_L, Vector3(0.6, 0, 0), wt)
			_addq(CharMesh.CHEST, Vector3(0, lerpf(0.5, -0.6, e4), 0) * wt)
			_addq(CharMesh.SPINE, Vector3(0, lerpf(0.2, -0.25, e4), 0) * wt)
		Gesture.THROW:
			var e5 := smoothstep(0.35, 1.0, u)
			_layer(CharMesh.UARM_R, Vector3(lerpf(3.0, 1.3, e5), 0, lerpf(0.4, 0.2, e5)), wt)
			_layer(CharMesh.LARM_R, Vector3(lerpf(1.2, 0.1, e5), 0, 0), wt)
			_addq(CharMesh.CHEST, Vector3(lerpf(0.1, -0.15, e5), lerpf(-0.4, 0.4, e5), 0) * wt)
		Gesture.ROLL:
			var e6 := sin(u * PI)
			_hip_off.y -= 0.42 * _s * e6
			_layer(CharMesh.SPINE, Vector3(-0.6, 0, 0), e6)
			_layer(CharMesh.CHEST, Vector3(-0.5, 0, 0), e6)
			_layer(CharMesh.HEAD, Vector3(-0.5, 0, 0), e6)
			for b in [CharMesh.ULEG_L, CharMesh.ULEG_R]:
				_layer(b, Vector3(1.7, 0, 0), e6)
			for b in [CharMesh.LLEG_L, CharMesh.LLEG_R]:
				_layer(b, Vector3(-2.1, 0, 0), e6)
			_arms2(P_TUCK, e6)
			_addq(CharMesh.HIPS, Vector3(-TAU * u, 0, 0))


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
		CharMesh.CLAV_L:
			return Vector3(0, -0.1, -0.05)
		CharMesh.CLAV_R:
			return Vector3(0, 0.1, 0.05)
	return Vector3.ZERO


func _write(dt: float) -> void:
	var hips := _rest[CharMesh.HIPS] + _hip_off
	if _getup_t < 0.0:
		var wmul := _rate_mul * (1.0 + _run * 0.5)
		var steady := 0.9 * _aim_w
		for i in CharMesh.COUNT:
			if _pose_snap:
				_q[i] = _tq[i]
				_av[i] = Vector3.ZERO
			elif float(FREQ[i]) > 0.0:
				var right := i >= CharMesh.CLAV_R and i <= CharMesh.HAND_R
				_spring(i, dt, wmul, steady if right else 0.0)
			else:
				_q[i] = _q[i].slerp(_tq[i], 1.0 - exp(-float(RATE[i]) * _rate_mul * dt))
			skel.set_bone_pose_rotation(i, _q[i])
		_hips_cur = hips if _pose_snap else _hips_cur.lerp(hips, 1.0 - exp(-18.0 * _rate_mul * dt))
		skel.set_bone_pose_position(CharMesh.HIPS, _hips_cur)
		_pose_snap = false
		return
	_getup_t += dt
	var kneel_hips := _rest[CharMesh.HIPS] + Vector3(0, -0.42, 0.05) * _s
	var a := smoothstep(0.0, 1.0, clampf(_getup_t / GETUP_A, 0.0, 1.0))
	var bb := smoothstep(0.0, 1.0, clampf((_getup_t - GETUP_A) / GETUP_B, 0.0, 1.0))
	for i in CharMesh.COUNT:
		var kq := Quaternion.from_euler(_kneel(i))
		var q := _snap[i].slerp(kq, a) if bb <= 0.0 else kq.slerp(_tq[i], bb)
		_q[i] = q
		skel.set_bone_pose_rotation(i, q)
	var hp := _snap_hips.lerp(kneel_hips, a) if bb <= 0.0 else kneel_hips.lerp(hips, bb)
	_hips_cur = hp
	skel.set_bone_pose_position(CharMesh.HIPS, hp)
	_pose_snap = false
	if _getup_t >= GETUP_A + GETUP_B:
		_getup_t = -1.0
		for i in CharMesh.COUNT:
			_av[i] = Vector3.ZERO
		_down = false
		_has_prev = false
		got_up.emit()


func _spring(i: int, dt: float, wmul: float, zmin: float) -> void:
	var w := float(FREQ[i]) * wmul
	var z := clampf(maxf(float(ZETA[i]), zmin), 0.05, 0.98)
	var e := _qlog(_q[i] * _tq[i].inverse())
	var v := _av[i] + _kick[i] * dt
	var wd := w * sqrt(1.0 - z * z)
	var ex := exp(-z * w * dt)
	var c := cos(wd * dt)
	var sn := sin(wd * dt) / wd
	var e1 := (e * c + (v + e * (z * w)) * sn) * ex
	var v1 := (v * c - (e * (w * w) + v * (z * w)) * sn) * ex
	if e1.length() > 2.6:
		e1 = e1.normalized() * 2.6
		v1 = Vector3.ZERO
	_av[i] = v1.limit_length(40.0)
	_q[i] = (_qexp(e1) * _tq[i]).normalized()


static func _qlog(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	var sl := v.length()
	if sl < 1e-7:
		return v * 2.0
	return v / sl * (2.0 * atan2(sl, q.w))


static func _qexp(r: Vector3) -> Quaternion:
	var a := r.length()
	if a < 1e-7:
		return Quaternion(r.x * 0.5, r.y * 0.5, r.z * 0.5, 1.0).normalized()
	return Quaternion(r / a, a)
