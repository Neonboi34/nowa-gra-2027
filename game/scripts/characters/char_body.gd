class_name CharBody
extends Node3D

signal settled
signal got_up

enum Gesture { NONE, WAVE, POINT, SHRUG, HANDS_UP, COVER_HEAD, FIST, PHONE, LOOK_AROUND, SCRATCH, STRETCH, WATCH, NOD, CHEER, PUNCH, SWING, THROW, ROLL, CROSS_ARMS, HANDS_HIPS, BROOM_CARRY, SWEEP, GRAB_CARRY, PICKUP, SIT, TALK, PET, KICK, SHOVE, GUARD, RELOAD, VAULT, CLIMB }

const GESTURE_LEN := {
	Gesture.WAVE: 2.6, Gesture.POINT: 1.8, Gesture.SHRUG: 1.6, Gesture.HANDS_UP: 3.0, Gesture.COVER_HEAD: 2.0,
	Gesture.FIST: 1.8, Gesture.PHONE: 4.0, Gesture.LOOK_AROUND: 3.4, Gesture.SCRATCH: 2.0, Gesture.STRETCH: 3.0,
	Gesture.WATCH: 2.0, Gesture.NOD: 0.9, Gesture.CHEER: 2.4, Gesture.PUNCH: 0.32, Gesture.SWING: 0.45,
	Gesture.THROW: 0.55, Gesture.ROLL: 0.35, Gesture.CROSS_ARMS: 8.0, Gesture.HANDS_HIPS: 5.0,
	Gesture.PET: 2.4, Gesture.RELOAD: 1.1, Gesture.VAULT: 0.55, Gesture.CLIMB: 0.9,
}
const FAST := [Gesture.PUNCH, Gesture.SWING, Gesture.THROW, Gesture.ROLL, Gesture.KICK, Gesture.SHOVE, Gesture.GUARD, Gesture.VAULT, Gesture.CLIMB]
const BLEND_IN := 0.45
const RATE := [44.0, 12.0, 10.0, 8.0, 7.0, 8.0, 10.0, 11.0, 12.0, 8.0, 10.0, 11.0, 12.0, 44.0, 44.0, 44.0, 44.0, 44.0, 44.0]
const FREQ := [0.0, 15.0, 13.0, 12.0, 11.0, 13.0, 11.5, 12.5, 15.0, 13.0, 11.5, 12.5, 15.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
const ZETA := [1.0, 0.7, 0.62, 0.55, 0.5, 0.6, 0.48, 0.42, 0.36, 0.6, 0.48, 0.42, 0.36, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
const P_CROSS_L := [Vector3(0.35, -1.0, -0.1), Vector3(1.7, 0, 0)]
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
const P_BROOM := [Vector3(0.5, -0.4, -0.3), Vector3(0.45, 0, 0)]
const P_GRAB := [Vector3(0.5, -0.12, -0.1), Vector3(0.55, 0, 0)]
const DOWNED_MAX := 24
const STEP_TURN_AT := 0.75
const STEP_TURN_RATE := 5.5
const MOTION_TAU := 0.1
const SETTLE_CYCLE := 0.5
const SETTLE_AMP := 0.5
const SETTLE_H := 0.22
const MAX_SOLE_TILT := 0.48
const SOLE_DRIFT := 0.04
const BRUSH_TIME := 0.55
const SPRINT_FROM := 5.2
const SPRINT_TO := 7.5
const UPPER_ONLY := [Gesture.TALK, Gesture.PHONE, Gesture.POINT, Gesture.WAVE, Gesture.NOD, Gesture.SHRUG, Gesture.HANDS_UP,
	Gesture.FIST, Gesture.COVER_HEAD, Gesture.CHEER, Gesture.CROSS_ARMS, Gesture.HANDS_HIPS, Gesture.WATCH, Gesture.SCRATCH,
	Gesture.LOOK_AROUND, Gesture.STRETCH, Gesture.BROOM_CARRY, Gesture.GRAB_CARRY, Gesture.GUARD, Gesture.PUNCH, Gesture.SWING,
	Gesture.THROW, Gesture.SHOVE, Gesture.RELOAD]
const LEG_BONES := [CharMesh.HIPS, CharMesh.ULEG_L, CharMesh.LLEG_L, CharMesh.FOOT_L, CharMesh.ULEG_R, CharMesh.LLEG_R, CharMesh.FOOT_R]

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
var _umbrella: Node3D
var _canopy: MeshInstance3D
var wears_shoulder_bag := false
var _next_glance := 5.0
var bag_reach := 0.0
var bag_support := Vector3.ZERO
var slide := 0.0
var _grade := 0.0
var _land := 0.0
var _blink_t := 2.0
var _soft := Vector4.ZERO
var _skin_mesh: MeshInstance3D
var bag_grip := Vector3.ZERO
var pose_hook := Callable()
var ledge_u := -1.0
var ledge_point := Vector3.ZERO
var ledge_normal := Vector3.FORWARD
var ledge_from := Vector3.ZERO
var ledge_to := Vector3.ZERO
var ledge_low := false
var _normals := PackedVector3Array([Vector3.UP, Vector3.UP])
var _normal_goals := PackedVector3Array([Vector3.UP, Vector3.UP])
var _ground_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _lean := Vector2.ZERO
var _lean_goal := Vector2.ZERO
var _brush_t := -1.0
var _brush_side := 1.0
var _brush_full := false
var _brush_k := 1.0
var rifle_aim := 0.0
var stride_k := 1.0
var rig_owner: Node3D
var motion_frame: Node3D:
	set(value):
		motion_frame = value
		_frame_has = false
		_has_prev = false
var _frame_has := false
var _frame_local := Vector3.ZERO
const FAST_VIEW := 7.0
var _frame_acc := Vector3.ZERO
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
var _idle_sample_position := Vector3.INF
var _idle_sample_yaw := INF
var _idle_surfaces := Vector2.ZERO
var _vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _yaw_prev := 0.0
var _turn := 0.0
var _phase := 0.0
var _foot := 0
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

var contact_pause := 0.0
var _g := Gesture.NONE
var _g_t := 0.0
var _g_len := 1.0
var _g_out := false

var _aim := false
var _aim_two := false
var _aim_w := 0.0
var _aim_pt := Vector3.ZERO
var _aim_has := false
var _aim_pitch := 0.0
var _aim_yaw := 0.0
var _reload_w := 0.0
var _crouch_t := 0.0
var _crouch := 0.0
var _stag_t := -1.0
var _stag_dir := Vector2.ZERO
var _stag_k := 0.0
var _swim_on := false
var _swim_w := 0.0
var _swim_c := 0.0
var _swim_chk := 0.0
var _getup_up := false

var _sp := Vector2.ZERO
var _spv := Vector2.ZERO

var _rag: CharRagdoll
var _shade: MeshInstance3D
var _down := false
var _down_t := 0.0
var _getup_after := -1.0
var _getup_t := -1.0
var _snap: Array[Quaternion] = []
var _snap_hips := Vector3.ZERO
var _hand_r: BoneAttachment3D
var _hand_l: BoneAttachment3D
var _q: Array[Quaternion] = []
var _tq: Array[Quaternion] = []
var _av := PackedVector3Array()
var _kick := PackedVector3Array()
var _gs := 1.0
var _hips_cur := Vector3.ZERO
var _pose_snap := true
var lying := false
var _vis_yaw := 0.0
var _vis_init := false
var _vis_w := 0.0
var _stepturn := false
var _turn_w := 0.0
var _lock_t := 0.0
var _gl := 0.0
var _gl_t := 0.0
var _gl_hold := 0.0
var _gl_timer := 3.0
var _lead := 0.0
var _look_yaw_c := 0.0
var _ws := 0.0
var _balance := Vector2.ZERO
var _stride_length := 0.0
var _anchors := PackedVector3Array([Vector3.INF, Vector3.INF])
var _firm := PackedByteArray([0, 0])
var _last_cycle := Vector2(-1, -1)
var _targets := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _soles: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _terrain_pitch := 0.0
var _pelvis_drop := 0.0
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
var _mv_d := Vector3.ZERO
var _mv_t := 0.0
var _gw := 0.0
var _spr := 0.0
var _was_moving := false
var _settling := false
var _landed := false
var _land_kick := false
var _dir_ref := Vector2.ZERO
var _hi_t := 0.0
var _pivot_t := 0.0
var _pivot_side := 0
var _fl_st := PackedInt32Array([0, 0])
var _fl_pos := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _fl_w := PackedFloat32Array([0.0, 0.0])
var _fy_abs := PackedFloat32Array([0.0, 0.0])
var _fy_tgt := PackedFloat32Array([0.0, 0.0])
var _fp_tgt := PackedFloat32Array([0.0, 0.0])
var _fp_cur := PackedFloat32Array([0.0, 0.0])
var _fs_t := PackedFloat32Array([0.0, 0.0])
var _ft_pos := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _fy_ready := false
var _prop_p := Vector2.ZERO
var _prop_v := Vector2.ZERO
var _carry_l := false
var _carry_r := false
var _thin := false
var _g_ankles := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _g_pitches := PackedFloat32Array([0.0, 0.0])
var _g_lifts := PackedFloat32Array([0.0, 0.0])
var _g_progress := PackedFloat32Array([0.0, 0.0])
var _g_swings := PackedFloat32Array([0.0, 0.0])
var _g_heights := PackedFloat32Array([0.0, 0.0])


func setup(l: CharLook) -> void:
	look = l
	_s = l.body_scale()
	var real := l.height / 1.75
	_gs = real * pow(CharLook.VIS, CharLook.GAIT_CAD)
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
	_carry_l = l.carry in [CharLook.Carry.BAG, CharLook.Carry.TWO, CharLook.Carry.NET, CharLook.Carry.CASE]
	_carry_r = l.carry == CharLook.Carry.TWO
	skel = CharMesh.build_rig(l)
	add_child(skel)
	_skin_mesh = skel.get_node("Mesh") as MeshInstance3D
	_shade = ContactShade.make_blob(0.55, 0.55, 0.62)
	_shade.position.y = 0.04
	add_child(_shade)
	if l.carry == CharLook.Carry.UMBRELLA:
		_umbrella = Node3D.new()
		hand_l().add_child(_umbrella)
		_umbrella.position.y = -0.07 * _s
		_umbrella_part(0.012, 0.012, 0.74, 0.33, Color("514743"))
		_canopy = _umbrella_part(0.044, 0.37, 0.16, 0.59, l.hat)
		_update_umbrella()
	_rng.randomize()
	_phase = _rng.randf() * TAU
	_time = _rng.randf() * 10.0
	_next_glance = _time + 5.0
	_idle_next = _rng.randf_range(19.0, 36.0) / maxf(l.energy, 0.3)
	_nph.resize(16)
	for i in 16:
		_nph[i] = _rng.randf() * TAU
	_ws_t = 1.0 if _rng.randf() < 0.5 else -1.0
	_ws_timer = _rng.randf_range(1.0, 6.0)
	_style_w = 1.0
	_think_t = _rng.randf() * 0.3
	_gl_timer = _rng.randf_range(2.0, 8.0)


func _umbrella_part(top: float, bottom: float, length: float, y: float, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.radial_segments = 8
	shape.rings = 0
	shape.top_radius = top * _s
	shape.bottom_radius = bottom * _s
	shape.height = length * _s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	shape.material = mat
	part.mesh = shape
	part.position.y = y * _s
	part.layers = 1 | CharMesh.CHAR_LAYER
	_umbrella.add_child(part)
	return part


func _update_umbrella() -> void:
	var folded := Atmosphere.rain <= 0.1
	_canopy.scale = Vector3(0.13, 3.2, 0.13) if folded else Vector3.ONE
	_canopy.position.y = (0.41 if folded else 0.59) * _s
	_umbrella.basis = skel.get_bone_global_pose(CharMesh.HAND_L).basis.inverse() * Basis(Vector3.RIGHT, PI if folded else -0.18) * Basis(Vector3.RIGHT, _prop_p.x) * Basis(Vector3.BACK, _prop_p.y)


func _enter_tree() -> void:
	if not all.has(self):
		all.append(self)
	rig_owner = get_parent() as Node3D


func _exit_tree() -> void:
	all.erase(self)
	downed.erase(self)


var _entry_active := false
var _entry_grip := Vector3.ZERO
var _entry_reach := 0.0
var _entry_mount := 0.0
var _entry_side := -1.0
var _entry_bike := false
var _entry_pull := 0.0
var _entry_duck := 0.0
var _entry_roof := INF
var _entry_step_height := 0.0
var _entry_clip_normal := Vector3.ZERO
var _entry_clip_point := Vector3.ZERO
var _entry_previous_material: Material


func entry_pose(grip: Vector3, reach: float, mount: float, side: float, bike: bool, pull: float,
		duck := 0.0, roof := INF, step_height := 0.0) -> void:
	_entry_active = true
	_entry_grip = grip
	_entry_reach = reach
	_entry_mount = mount
	_entry_side = side
	_entry_bike = bike
	_entry_pull = pull
	_entry_duck = duck
	_entry_roof = roof
	_entry_step_height = step_height


func set_entry_clip(normal: Vector3, point: Vector3) -> void:
	_entry_clip_normal = normal
	_entry_clip_point = point
	var mesh := skel.get_node("Mesh") as MeshInstance3D
	if normal == Vector3.ZERO:
		if _entry_previous_material != null:
			mesh.material_override = _entry_previous_material
			mesh.set_instance_shader_parameter("entry_plane", Vector4(0, 0, 0, 1))
			_entry_previous_material = null
	elif _entry_previous_material == null:
		_entry_previous_material = mesh.material_override
		mesh.material_override = CharMesh.entry_material()


func clear_entry_pose() -> void:
	_entry_active = false
	if _entry_previous_material != null:
		set_entry_clip(Vector3.ZERO, Vector3.ZERO)


func hand_r() -> BoneAttachment3D:
	if _hand_r == null:
		_hand_r = BoneAttachment3D.new()
		_hand_r.bone_name = "Hand.R"
		skel.add_child(_hand_r)
	return _hand_r


func hand_l() -> BoneAttachment3D:
	if _hand_l == null:
		_hand_l = BoneAttachment3D.new()
		_hand_l.bone_name = "Hand.L"
		skel.add_child(_hand_l)
	return _hand_l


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
	skel.set_bone_pose_position(CharMesh.HIPS, Vector3(-0.025 * _r_down, _r_seat.x - 0.035 * _r_down, _r_seat.y))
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
			var gd := Vector3(sg * maxf(_r_feet.z, 0.26), 0.0, _r_seat.y - 0.06)
			fp = fp.lerp(gd, smoothstep(0.0, 1.0, _r_down))
		_ik(CharMesh.ULEG_L if left else CharMesh.ULEG_R, fp + ankle, Vector3(sg * 0.25, 0.0, -1.0), Quaternion.IDENTITY, false)


func _ik(root: int, target: Vector3, pole: Vector3, end_q: Quaternion, follow: bool, weight := 1.0) -> void:
	var pg := skel.get_bone_global_pose(CharMesh.PARENT[root])
	var pose := _limb_pose(root, target, pole, pg, end_q, follow)
	for i in 3:
		var q := pose[i] if weight >= 1.0 else skel.get_bone_pose_rotation(root + i).slerp(pose[i], weight)
		skel.set_bone_pose_rotation(root + i, q)


func _limb_pose(root: int, target: Vector3, pole: Vector3, parent: Transform3D, end_q: Quaternion, follow := false) -> Array[Quaternion]:
	var p0 := parent * _rest[root]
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
	var g1 := Quaternion(_rest[root + 1] / l1, (knee - p0).normalized())
	var g2 := Quaternion(_rest[root + 2] / l2, (tip - knee).normalized())
	return [parent.basis.get_rotation_quaternion().inverse() * g1, g1.inverse() * g2,
		Quaternion.IDENTITY if follow else g2.inverse() * end_q]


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
	if look and (look.carry != CharLook.Carry.NONE or look.bag or wears_shoulder_bag or look.arms != CharLook.Arms.FREE):
		if g in [Gesture.SCRATCH, Gesture.STRETCH, Gesture.WATCH, Gesture.CROSS_ARMS, Gesture.HANDS_HIPS, Gesture.SHRUG] or (_carry_r and g in [Gesture.WAVE, Gesture.POINT, Gesture.PHONE, Gesture.TALK, Gesture.FIST]):
			g = Gesture.NOD
			length = 0.9
	if look and look.carry == CharLook.Carry.PHONE and g == Gesture.PHONE:
		g = Gesture.NOD
		length = 0.9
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


func set_aim_target(p: Vector3) -> void:
	_aim_pt = p
	_aim_has = true


func clear_aim_target() -> void:
	_aim_has = false


func aim_pitch() -> float:
	return _aim_pitch


func set_crouch(k: float) -> void:
	_crouch_t = clampf(k, 0.0, 1.0)


func crouch_level() -> float:
	return _crouch


func land(k: float) -> void:
	_land = clampf(k, 0.0, 1.0)


func stagger(push_dir: Vector3, k: float) -> void:
	if _down or _rag != null or skel == null:
		return
	var local := global_basis.inverse() * push_dir
	var d := Vector2(local.x, local.z)
	if d.length() < 0.01:
		d = Vector2(0.0, 1.0)
	_stag_dir = d.normalized()
	_stag_k = clampf(k, 0.2, 1.0)
	_stag_t = 0.0


func is_staggering() -> bool:
	return _stag_t >= 0.0


func is_swimming() -> bool:
	return _swim_w > 0.5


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
	_stag_t = -1.0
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
	_rag = CharRagdoll.create(self, vel, push, hit_y, lift, ignore, kill)
	skel.top_level = true
	skel.global_transform = xf
	_rag.settled.connect(_on_rag_settled)
	if not downed.has(self):
		downed.append(self)
		while downed.size() > DOWNED_MAX:
			downed.pop_front()


func reset() -> void:
	_pass_target = 0.0
	_pass = 0.0
	_effort = 0.0
	_anchors.fill(Vector3.INF)
	_last_cycle = Vector2(-1, -1)
	_balance = Vector2.ZERO
	_walk = 0.0
	_run = 0.0
	_acc = Vector3.ZERO
	_turn = 0.0
	_terrain_pitch = 0.0
	_idle_sample_position = Vector3.INF
	if _rag and is_instance_valid(_rag):
		_rag.done = true
		_rag.queue_free()
	_rag = null
	dead = false
	_down = false
	if _shade:
		_shade.position = Vector3(0, 0.04, 0)
	_getup_t = -1.0
	_getup_after = -1.0
	_stag_t = -1.0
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


func _shade_follow() -> void:
	if _shade == null:
		return
	var h := skel.global_transform * skel.get_bone_global_pose(CharMesh.HIPS).origin
	_shade.global_position = Vector3(h.x, InteriorState.ground(h.x, h.z) + 0.04, h.z)


func _begin_getup() -> void:
	if _shade:
		_shade.position = Vector3(0, 0.04, 0)
	var hips_w := skel.global_transform * skel.get_bone_global_pose(CharMesh.HIPS)
	var chest_w := skel.global_transform * skel.get_bone_global_pose(CharMesh.CHEST)
	_getup_up = chest_w.basis.z.y < 0.0
	var fwd := -hips_w.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.2:
		fwd = -hips_w.basis.y if _getup_up else hips_w.basis.y
		fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	if rig_owner:
		rig_owner.global_position = InteriorState.ground_at(hips_w.origin)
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


static func in_view(p: Vector3) -> bool:
	return absf(p.x - _view_c.x) < _view_half.x + 4.0 and absf(p.z - _view_c.z) < _view_half.y + 4.0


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
	if cam is TopDownCamera and (cam as TopDownCamera).iso_blend() > 0.0:
		var tc := cam as TopDownCamera
		var fp := tc.focus_point()
		var r := tc.ground_rect(fp.y)
		_view_c = fp
		_view_half = Vector2(maxf(fp.x - r.position.x, r.end.x - fp.x), maxf(fp.z - r.position.y, r.end.y - fp.z)) + Vector2(6.0, 6.0)
		_view_high = tc.view_height() > 55.0 or tc.view_speed > FAST_VIEW
		return
	var cp := cam.global_position
	var h := maxf(cp.y - Terrain.height(cp.x, cp.z), 5.0)
	var t := tan(deg_to_rad(cam.fov) * 0.5) * h
	var sz := vp.get_visible_rect().size
	var asp := sz.x / maxf(sz.y, 1.0)
	_view_c = cp
	_view_half = Vector2(t * asp + 6.0, t + 6.0)
	_view_high = h > 55.0 or (cam is TopDownCamera and (cam as TopDownCamera).view_speed > FAST_VIEW)


func _process(delta: float) -> void:
	if contact_pause > 0.0:
		contact_pause -= delta
		return
	var t0 := Prof.t()
	_body_step(delta)
	if _umbrella != null:
		_umbrella.visible = not (_ride or _down or _rag != null or _aim)
		if _umbrella.visible:
			_update_umbrella()
	Prof.add(&"char_anim", t0)


func _body_step(delta: float) -> void:
	if skel == null:
		return
	if _rag:
		_rag.apply_pose(skel)
		_shade_follow()
		return
	if _down and _getup_t < 0.0:
		_shade_follow()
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
	if motion_frame != null and is_instance_valid(motion_frame):
		gp = _frame_point(gp)
	_motion(delta, gp)
	_greet_cd = maxf(0.0, _greet_cd - delta)
	var on_screen := absf(gp.x - _view_c.x) < _view_half.x and absf(gp.z - _view_c.z) < _view_half.y
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.22 + _rng.randf() * 0.12
		if on_screen:
			_sense_pass()
		if on_screen and auto_attention:
			_attend()
	if not on_screen and _getup_t < 0.0:
		_skip_acc = 0.0
		_pose_snap = true
		return
	var edge := maxf(absf(gp.x - _view_c.x) / _view_half.x, absf(gp.z - _view_c.z) / _view_half.y)
	var thin := _view_high or (_anim_last > 24 and edge > 0.6)
	_thin = thin
	if thin and _getup_t < 0.0 and (get_instance_id() + Engine.get_process_frames()) % 2 == 1:
		_skip_acc += delta
		return
	_anim_now += 1
	var dt := delta + _skip_acc
	_skip_acc = 0.0
	_animate(dt)


func _frame_point(gp: Vector3) -> Vector3:
	var xf := motion_frame.global_transform
	var local := xf.affine_inverse() * gp
	if not _frame_has:
		_frame_has = true
		_frame_local = local
		_frame_acc = gp
	_frame_acc += xf.basis * (local - _frame_local)
	_frame_local = local
	return _frame_acc


func _motion(delta: float, gp: Vector3) -> void:
	var yaw := global_rotation.y
	if not _has_prev:
		_prev = gp
		_yaw_prev = yaw
		_has_prev = true
		_mv_d = Vector3.ZERO
		_mv_t = 0.0
		return
	var dt := maxf(delta, 0.0001)
	var move := gp - _prev
	_prev = gp
	var run_len := Vector2(move.x, move.z).length()
	if run_len / dt > 0.3 and run_len / dt <= 25.0:
		_grade = lerpf(_grade, clampf(move.y / run_len, -1.2, 1.2), 1.0 - exp(-7.0 * dt))
	else:
		_grade = lerpf(_grade, 0.0, 1.0 - exp(-4.0 * dt))
	move.y = 0.0
	var old := _vel
	if move.length() / dt <= 25.0:
		var decay := exp(-dt / MOTION_TAU)
		_mv_d = _mv_d * decay + move
		_mv_t = _mv_t * decay + dt
		_vel = _mv_d / maxf(_mv_t, 0.0001)
	var acc := global_basis.inverse() * ((_vel - old) / dt)
	_acc = _acc.lerp(acc, 1.0 - exp(-8.0 * delta))
	var dy := angle_difference(_yaw_prev, yaw) / dt
	_yaw_prev = yaw
	_turn = lerpf(_turn, clampf(dy, -8.0, 8.0), 1.0 - exp(-8.0 * delta))


var _pass_target := 0.0
var _pass := 0.0
var _effort := 0.0
var _breath_phase := 0.0


func _sense_pass() -> void:
	_pass_target = 0.0
	var me := global_position
	var right := global_basis.x
	for other: CharBody in all:
		if other == self or other._down or other._ride or not other.is_visible_in_tree():
			continue
		var gap := other.global_position - me
		if absf(gap.y) > 0.85 or gap.length_squared() > 25.0:
			continue
		gap.y = 0.0
		var relative := other._vel - _vel
		var speed2 := relative.length_squared()
		if speed2 < 0.09:
			continue
		var ahead := clampf(-gap.dot(relative) / speed2, 0.0, 0.48)
		var closest := gap + relative * ahead
		var pressure := (1.0 - smoothstep(0.36, 1.12, closest.length())) * (1.0 - ahead)
		pressure *= smoothstep(0.3, 1.6, sqrt(speed2))
		if pressure > absf(_pass_target):
			var lateral := closest.dot(right)
			_pass_target = pressure * (1.0 if lateral >= 0.0 else -1.0)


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
	var casual := _time >= _next_glance and _vel.length_squared() < 4.0 and bag_reach == 0
	if not casual and best_s < 0.3:
		if _vel.length_squared() >= 4.0:
			_look_on = false
		return
	if casual and best_s < 0.45:
		for node in get_tree().get_nodes_in_group("vehicles"):
			var car := node as Vehicle
			if car == null or car.linear_velocity.length_squared() < 9.0:
				continue
			var dc := me.distance_to(car.global_position)
			if dc < 14.0:
				var sc4 := 0.62 - dc * 0.022
				if sc4 > best_s:
					best_s = sc4
					best_n = car
	if casual and all.size() > 1:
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
		_next_glance = _time + _rng.randf_range(4.0,9.0)
		if _rng.randf() < (0.15 + look.curiosity * 0.25) * busy:
			var a := _rng.randf_range(-0.65, 0.65)
			var f := -global_basis.z.rotated(Vector3.UP, a)
			_look_pt = me + f * 6.0 + Vector3.UP * _rng.randf_range(0.0, 2.5)
			_look_node = null
			_look_on = true
			_look_auto = true
			_look_t = _rng.randf_range(0.6, 1.8)
		else:
			_look_on = false
		return
	_next_glance = _time + _rng.randf_range(6.0,12.0)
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


func _gait_legs(direction: Vector3, step: float, weight: float, run: float, prate: float, dt: float) -> void:
	var xf := skel.global_transform
	var inv := xf.affine_inverse()
	var stance := lerpf(0.61, 0.35, run)
	var travel := 2.0 * step * stance
	var toe_off := lerpf(0.37, 0.55, run)
	var landing := lerpf(0.18, 0.07, run)
	var knee := lerpf(0.05, 0.235, run) * (1.0 + 0.07 * _spr)
	var ankles := _g_ankles
	var pitches := _g_pitches
	var lifts := _g_lifts
	var progress := _g_progress
	var swings := _g_swings
	swings[0] = 0.0
	swings[1] = 0.0
	lifts[0] = 0.0
	lifts[1] = 0.0
	for side in 2:
		var sign_x := -1.0 if side == 0 else 1.0
		var root := CharMesh.ULEG_L if side == 0 else CharMesh.ULEG_R
		var phase := fposmod(_phase / TAU + side * 0.5, 1.0)
		var along: float
		var lift := 0.0
		var pitch: float
		if phase < stance:
			var along_progress := phase / stance
			progress[side] = along_progress
			along = travel * (0.53 - along_progress)
			pitch = landing * (1.0 - smoothstep(0.0, 0.24, along_progress))
			pitch -= toe_off * smoothstep(0.60, 1.0, along_progress)
		else:
			var swing := (phase - stance) / (1.0 - stance)
			progress[side] = -1.0
			swings[side] = swing
			var overshoot := sin(TAU * swing) * (1.0 - stance) / (TAU * stance)
			along = travel * (smoothstep(0.0, 1.0, swing) - 0.47 - overshoot)
			var arc := sin(PI * pow(swing, lerpf(1.0, 0.73, run)))
			lift = knee * _s * arc * arc
			pitch = lerpf(-toe_off, landing, smoothstep(0.08, 0.78, swing))
		pitches[side] = pitch * weight * (weight if _landed else 1.0) * -direction.z
		lifts[side] = lift * weight
		var ankle := _jp[root + 2] + direction * (along * weight)
		ankle.x += sign_x * 0.018 * _s
		ankle.y += lifts[side]
		ankles[side] = ankle
	var heights := _g_heights
	heights[0] = 0.0
	heights[1] = 0.0
	var slow := 2.5 if _thin else 1.0
	var ground := weight > 0.02 and not _entry_active and _g != Gesture.SIT and _g != Gesture.ROLL and _g != Gesture.VAULT and _g != Gesture.CLIMB
	var flat := -xf.basis.z
	flat.y = 0.0
	flat = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
	var calm := 1.0 - clampf((absf(_acc.x) + absf(_acc.z)) * 0.3, 0.0, 1.0)
	var cycle := TAU / prate if prate > 0.5 else 1.0
	for side in 2:
		var root := CharMesh.ULEG_L if side == 0 else CharMesh.ULEG_R
		var sign_x := -1.0 if side == 0 else 1.0
		var forced := _pivot_t > 0.0 and side == _pivot_side and _fl_st[side] == 1
		var planted := progress[side] >= 0.0 and weight > 0.05
		var nominal := ankles[side]
		if planted or forced:
			if _fl_st[side] == 0:
				_fl_st[side] = 1
				_fl_pos[side] = xf * nominal
				_fl_w[side] = 0.0
				_fs_t[side] = 0.0
			var hold := (1.0 - smoothstep(0.78, 1.0, maxf(progress[side], 0.0))) * calm
			if forced or _landed:
				hold = 1.0
			_fl_w[side] = move_toward(_fl_w[side], hold, 12.0 * dt)
			var locked := inv * _fl_pos[side]
			ankles[side].x = lerpf(nominal.x, locked.x, _fl_w[side])
			ankles[side].z = lerpf(nominal.z, locked.z, _fl_w[side])
			if forced:
				ankles[side].y -= lifts[side]
				pitches[side] *= 0.3
		else:
			_fl_st[side] = 0
			_fl_w[side] = 0.0
		_fs_t[side] -= dt
		if ground and (_fs_t[side] <= 0.0 or not _fy_ready):
			var at: Vector3
			var lag := xf * skel.get_bone_global_pose(root + 2).origin - _ft_pos[side]
			lag.y = 0.0
			lag = lag.limit_length(0.3)
			if _fl_st[side] == 1:
				at = _fl_pos[side] + lag
				_fs_t[side] = 0.08 * slow
			else:
				var land := _jp[root + 2] + direction * (0.53 * travel * weight)
				land.x += sign_x * 0.018 * _s
				at = xf * land + _vel * ((1.0 - swings[side]) * (1.0 - stance) * cycle) + lag
				_fs_t[side] = 0.05 * slow
			var heel := WorldChunk.ground_height(at.x - flat.x * 0.09 * _s, at.z - flat.z * 0.09 * _s)
			var toe := WorldChunk.ground_height(at.x + flat.x * 0.13 * _s, at.z + flat.z * 0.13 * _s)
			var diff := toe - heel
			var edge := smoothstep(0.1 * _s, 0.18 * _s, absf(diff))
			_fy_tgt[side] = lerpf((toe + heel) * 0.5, maxf(toe, heel), edge)
			_fp_tgt[side] = clampf(atan2(diff, 0.22 * _s), -0.5, 0.5) * (1.0 - edge)
		elif not ground:
			_fy_tgt[side] = xf.origin.y
			_fp_tgt[side] = 0.0
		if not _fy_ready:
			_fy_abs[side] = _fy_tgt[side]
			_fp_cur[side] = _fp_tgt[side]
		var k := 1.0 - exp(-(22.0 if _fl_st[side] == 1 else 10.0) * dt)
		_fy_abs[side] = lerpf(_fy_abs[side], _fy_tgt[side], k)
		_fp_cur[side] = lerpf(_fp_cur[side], _fp_tgt[side], k)
		var rel := _fy_abs[side] - xf.origin.y
		rel *= (1.0 - smoothstep(0.22, 0.38, absf(rel))) * minf(weight * 3.0, 1.0)
		heights[side] = rel
	_fy_ready = ground
	var drop := clampf(-minf(heights[0], heights[1]), 0.0, 0.14) * minf(weight, 1.0)
	_hip_off.y -= drop
	if _pivot_t > 0.0:
		_hip_off.y -= 0.03 * _s * minf(_pivot_t * 6.0, 1.0)
	var pelvis := Transform3D(Basis(_tq[CharMesh.HIPS]), _rest[CharMesh.HIPS] + _hip_off)
	for side in 2:
		var sign_x := -1.0 if side == 0 else 1.0
		var root := CharMesh.ULEG_L if side == 0 else CharMesh.ULEG_R
		var pitch := pitches[side] + _fp_cur[side] * weight
		var toe_yaw := Quaternion(Vector3.UP, -sign_x * lerpf(0.09, 0.025, weight))
		var foot := toe_yaw * Quaternion(Vector3.RIGHT, pitch)
		var sole := (0.19 if pitches[side] < 0.0 else 0.08) * absf(sin(pitches[side])) * _s
		var ankle := ankles[side]
		ankle.y += heights[side] + sole
		var hip := pelvis * _rest[root]
		var reach := _rest[root + 1].length() + _rest[root + 2].length() - 0.005
		var offset := ankle - hip
		if offset.length_squared() > reach * reach:
			var horizontal := Vector2(offset.x, offset.z).limit_length(sqrt(maxf(reach * reach - offset.y * offset.y, 0.0)))
			ankle.x = hip.x + horizontal.x
			ankle.z = hip.z + horizontal.y
			if _fl_st[side] == 1:
				var held := xf * ankle
				_fl_pos[side].x = held.x
				_fl_pos[side].z = held.z
		_ft_pos[side] = xf * ankle
		var pole := Vector3.FORWARD.lerp(direction, weight * 0.45) + Vector3.RIGHT * sign_x * 0.17
		var pose := _limb_pose(root, ankle, pole, pelvis, foot)
		for i in 3:
			_tq[root + i] = pose[i]


func _plan_contacts(dt: float, travel: Vector3, weight: float, pivot: float) -> void:
	var xf := skel.global_transform
	var inv := xf.affine_inverse()
	var stance := lerpf(0.615, 0.346, _run)
	var half := _stride_length * stance * _walk
	var yaw := xf.basis.get_euler().y
	var idle := weight < 0.02
	var refresh := not idle or xf.origin.distance_squared_to(_idle_sample_position) > 0.0001 or absf(angle_difference(_idle_sample_yaw, yaw)) > 0.025
	if refresh:
		_idle_sample_position = xf.origin if idle else Vector3.INF
		_idle_sample_yaw = yaw
	var grounded := not _entry_active and _getup_t < 0.0 and _g not in [Gesture.SIT, Gesture.ROLL]
	grounded = grounded and WaterState.depth_at(xf.origin.x, xf.origin.z) <= WaterState.SWIM_OUT
	var slope := 0.0
	for i in 2:
		var side := float(i*2-1)
		var leg := CharMesh.ULEG_L if i == 0 else CharMesh.ULEG_R
		var cycle := fposmod(_phase / TAU + 0.5*i, 1.0)
		var u := clampf((cycle-stance)/(1.0-stance), 0.0, 1.0)
		var reach_half := half * (1.0 + look.asym * 0.45 * side)
		var support := cycle / stance
		var neutral := _jp[leg+2] + Vector3.RIGHT * side * _s * lerpf(0.018, 0.002, weight)
		var relaxed := clampf(-side * _ws * 3.0, 0.0, 1.0) * (1.0 - clampf(weight * 8.0, 0.0, 1.0))
		neutral += Vector3(side * 0.035, 0.0, -0.075) * relaxed * _s
		var point := neutral
		var pitch := 0.0
		var clearance := 0.0
		var strike := lerpf(0.155, 0.046, _run)
		var push := lerpf(0.34, 0.59, _run)
		if cycle < stance and not idle:
			var predicted := neutral + travel * reach_half * (1.0 - 2.0*support)
			var lock := _anchors[i]
			if cycle < _last_cycle[i] or not lock.is_finite() or not grounded:
				lock = xf * predicted
				_anchors[i] = lock
			var fixed := inv * lock
			fixed.y = predicted.y
			point = predicted + (fixed-predicted).limit_length(0.096*_s) * weight
			pitch = strike * (1.0-smoothstep(0.0,0.22,support)) - push*smoothstep(0.64,1.0,support)
		else:
			_anchors[i] = Vector3.INF
			var back := lerpf(1.24, 1.97, _run)
			var along := bezier_interpolate(-1.0, -back, 1.43, 1.0, u)
			point += travel * reach_half * along
			var peak := lerpf(0.47, 0.365, _run)
			var lift := smoothstep(0.0,peak,u) * (1.0-smoothstep(peak,1.0,u))
			clearance = lift * weight * _s * (lerpf(0.052,0.211,_run) + pivot*0.036)
			point.x += side * lift * weight * 0.024 * _s
			pitch = lerpf(-push, strike, smoothstep(0.16,0.85,u))
		_last_cycle[i] = cycle
		pitch *= -travel.z * _walk
		var foot := Quaternion(Vector3.UP, -side * lerpf(0.09,0.035,weight) - travel.x*0.22*_walk)
		_soles[i] = foot * Quaternion(Vector3.RIGHT, pitch)
		var center_off := foot * Vector3.BACK * CharMesh.SHOE_SOLE.w * _s
		var firm := idle or cycle < stance
		var moved := xf * (point + center_off) - _ground_at[i]
		if grounded and refresh and (idle or not firm or _pose_snap or _firm[i] == 0 or moved.x * moved.x + moved.z * moved.z > SOLE_DRIFT * SOLE_DRIFT):
			_sample_ground(i, xf, point + center_off, foot, firm)
			moved = Vector3.ZERO
		var goal := _normal_goals[i] if grounded and firm else Vector3.UP
		_normals[i] = goal if _pose_snap else _normals[i].lerp(goal, 1.0 - exp(-14.0 * dt)).normalized()
		var up := (inv.basis * _normals[i]).normalized()
		_soles[i] = Quaternion(Vector3.UP, up) * foot * Quaternion(Vector3.RIGHT, pitch)
		var tilt := _normal_goals[i]
		var surface := _idle_surfaces[i] - (tilt.x * moved.x + tilt.z * moved.z) / tilt.y
		var ground := clampf(surface-xf.origin.y,-0.27*_s,0.27*_s) if grounded else 0.0
		var ledge := smoothstep(0.1*_s, 0.17*_s, absf(ground)) * (1.0 - clampf(weight*4.0, 0.0, 1.0))
		ground *= 1.0 - ledge
		point.x -= side * 0.055 * _s * ledge
		slope += ground * clampf((point-neutral).dot(travel)/maxf(half,0.1),-1.0,1.0)
		var ankle_h := _jp[leg+2].y
		var seat := (ankle_h + up.x * center_off.x + up.z * center_off.z) / maxf(up.y, 0.7) - ankle_h
		point.y += ground + seat + clearance + absf(sin(pitch)) * (0.19 if pitch < 0.0 else 0.08) * _s
		_targets[i] = point
	var mean := (inv.basis * (_normals[0] + _normals[1])).normalized()
	var calm := 1.0 - clampf(weight * 2.0, 0.0, 1.0)
	_lean_goal = Vector2(mean.x, mean.z) * 0.28 * calm
	_terrain_pitch = lerpf(_terrain_pitch, clampf(slope,-0.2,0.3),1.0-exp(-7.0*dt))


func _sample_ground(i: int, xf: Transform3D, center: Vector3, foot: Quaternion, firm: bool) -> void:
	var ahead := foot * Vector3.FORWARD * 0.11 * _s
	var at := xf * center
	var floor_y := WorldChunk.ground_height(at.x, at.z)
	_ground_at[i] = at
	_firm[i] = int(firm)
	if not firm:
		var tip := xf * (center + ahead)
		var front := WorldChunk.ground_height(tip.x, tip.z)
		_idle_surfaces[i] = front if front > floor_y + 0.13 * _s else floor_y
		_normal_goals[i] = Vector3.UP
		return
	var side := foot * Vector3.RIGHT * 0.055 * _s
	var heights := PackedFloat32Array()
	for off: Vector3 in [ahead, -ahead, side, -side]:
		var p := xf * (center + off)
		heights.append(WorldChunk.ground_height(p.x, p.z))
	var rise := heights[0] - heights[1]
	var tilt := heights[2] - heights[3]
	var normal := Vector3.UP
	if absf(rise) > 0.13 * _s or absf(tilt) > 0.07 * _s:
		for h in heights:
			floor_y = maxf(floor_y, h)
	else:
		var local := foot * Vector3(-tilt / (0.11 * _s), 1.0, rise / (0.22 * _s)).normalized()
		var angle := Vector3.UP.angle_to(local)
		if angle > MAX_SOLE_TILT:
			local = Vector3.UP.slerp(local, MAX_SOLE_TILT / angle)
		normal = (xf.basis * local).normalized()
	_idle_surfaces[i] = floor_y
	_normal_goals[i] = normal


func _solve_contacts(dt: float) -> void:
	var pelvis := skel.get_bone_global_pose(CharMesh.HIPS)
	var lower := 0.0
	for i in 2:
		var leg := CharMesh.ULEG_L if i == 0 else CharMesh.ULEG_R
		var d := pelvis * _rest[leg] - _targets[i]
		var reach := _rest[leg+1].length() + _rest[leg+2].length() - 0.006
		lower = maxf(lower, d.y - sqrt(maxf(0.0, reach*reach-d.x*d.x-d.z*d.z)))
	var goal := minf(0.24 * _s, lower)
	_pelvis_drop = lerpf(_pelvis_drop, goal, 1.0 - exp(-18.0 * dt))
	skel.set_bone_pose_position(CharMesh.HIPS, pelvis.origin - Vector3.UP * _pelvis_drop)
	for i in 2:
		var leg := CharMesh.ULEG_L if i == 0 else CharMesh.ULEG_R
		var pole := _soles[i] * Vector3.FORWARD + Vector3.RIGHT * (i*2-1) * 0.095
		_ik(leg, _targets[i], pole, _soles[i], false)
	_lean = _lean.lerp(_lean_goal, 1.0 - exp(-6.0 * dt))
	if _lean.length_squared() > 0.000001:
		var bend := Quaternion(Vector3.BACK, _lean.x) * Quaternion(Vector3.RIGHT, -_lean.y)
		skel.set_bone_pose_rotation(CharMesh.SPINE, skel.get_bone_pose_rotation(CharMesh.SPINE) * bend)


func brush(side: float, hands_full: bool, strength: float) -> void:
	if _down or _rag != null:
		return
	_brush_t = 0.0
	_brush_side = side
	_brush_full = hands_full
	_brush_k = clampf(strength, 0.3, 1.0)


func _brush_pose(dt: float) -> void:
	_brush_t += dt
	if _brush_t >= BRUSH_TIME:
		_brush_t = -1.0
		return
	var w := sin(PI * _brush_t / BRUSH_TIME) * _brush_k
	var left := _brush_side < 0.0
	if _brush_full:
		_addq(CharMesh.SPINE, Vector3(-0.08 * w, _brush_side * 0.2 * w, 0.0))
		_addq(CharMesh.CHEST, Vector3(-0.06 * w, _brush_side * 0.38 * w, -_brush_side * 0.08 * w))
		_addq(CharMesh.CLAV_L if left else CharMesh.CLAV_R, Vector3(0.0, -_brush_side * 0.2 * w, 0.0))
	else:
		_addq(CharMesh.CHEST, Vector3(0.0, _brush_side * 0.16 * w, 0.0))
		_arm(left, [Vector3(0.9, 0.0, -0.35), Vector3(1.1, 0, 0)], w)


const WALK_KEYS := [
	Vector3(-0.49,0.31,0.12), Vector3(-0.42,0.25,0.05), Vector3(-0.14,0.28,-0.02), Vector3(0.12,0.39,-0.06),
	Vector3(0.23,0.49,-0.04), Vector3(0.17,0.44,0.03), Vector3(-0.11,0.37,0.09), Vector3(-0.36,0.34,0.14)]
const RUN_KEYS := [
	Vector3(-1.04,0.96,0.02), Vector3(-0.93,0.82,0.01), Vector3(-0.43,0.97,-0.06), Vector3(0.19,1.22,-0.12),
	Vector3(0.48,1.39,-0.09), Vector3(0.32,1.32,-0.04), Vector3(-0.28,1.19,0.04), Vector3(-0.85,1.11,0.08)]


func _sample_arm(keys: Array, cycle: float) -> Vector3:
	var t := fposmod(cycle, 1.0)*8.0
	var j := int(t)
	return keys[j].cubic_interpolate(keys[(j+1)%8], keys[(j+7)%8], keys[(j+2)%8], t-j)


func _balance_pose(dt: float, travel: Vector3, w: float, fear: float, br: float) -> void:
	var idle := 1.0-w
	_ws_timer -= dt
	if _ws_timer <= 0.0:
		_ws_t = -signf(_ws_t) * _rng.randf_range(0.56,1.0)
		_ws_timer = _rng.randf_range(9.0,19.0)/maxf(0.4,look.energy)
	_ws = lerpf(_ws,_ws_t*idle*0.32,1.0-exp(-1.25*dt))
	var desired := Vector2(-_acc.z*0.021, _turn*_vel.length()*0.023 - _acc.x*0.014).limit_length(0.245)
	_balance = _balance.lerp(desired,1.0-exp(-6.0*dt))
	var decay := exp(-12.0*dt)
	var impulse := _spv + 12.0*_sp
	_sp = (_sp+impulse*dt)*decay
	_spv = (_spv-12.0*impulse*dt)*decay
	var load := sin(_phase-0.18)*w
	var transfer := _ws*0.082 - load*lerpf(0.033,0.013,_run)
	var compression := 0.5 + 0.5*cos(2.0*_phase-lerpf(0.49,1.82,_run))
	var sink := w*(0.022+compression*look.bounce*lerpf(0.037,0.083,_run))
	sink += 0.013*absf(_ws) + 0.058*fear + 0.026*absf(_pass)
	_land = move_toward(_land, 0.0, dt * 2.6)
	sink += 0.15*sin(minf(_land, 1.0)*PI*0.5)*_land + 0.07*clampf(-_grade - 0.25, 0.0, 0.6)*w
	_hip_off = Vector3(transfer,-sink,0.017*_ws-0.021*_run)*_s
	var yaw := -cos(_phase-0.11)*w*lerpf(0.113,0.157,_run)*-travel.z
	var tilt := 0.098*_ws-0.049*load-sin(_phase)*w*look.belly*0.075
	var fatigue := _effort*idle
	var bend := 0.27*_run + 0.12*_spr + _balance.x + _sp.y + _terrain_pitch*0.8 + fear*0.23 + 0.3*_land + maxf(_grade, 0.0)*0.14*w
	bend += 0.09*fatigue + 0.31*maxf(look.age-0.57,0.0) - 0.09*look.posture - 0.08*_joy
	var bank := _balance.y - _sp.x + _pass*0.138
	var focus := _look_yaw_c*0.27 + clampf(_lead,-0.96,0.96)*0.32
	var inhale := br*(0.017+_effort*0.027+fear*0.013)
	_eul[CharMesh.HIPS] = Vector3(-0.17*bend,yaw,tilt)
	_eul[CharMesh.SPINE] = Vector3(-0.39*bend,focus*0.36-yaw*0.91,bank*0.55-tilt)
	_eul[CharMesh.CHEST] = Vector3(-0.44*bend+inhale,focus*0.64-yaw*1.21-_pass*0.38,bank*0.45-0.024*_ws)
	var eyes := _look_yaw*0.81 + clampf(_lead,-0.9,0.9)*0.52 - focus*0.43 + yaw*0.83 + _pass*0.26
	var chin := _look_pitch*0.83+bend*0.77-inhale-fear*0.19-_anger*0.08
	_eul[CharMesh.NECK] = Vector3(chin*0.42,eyes*0.37,-bank*0.31)
	_eul[CharMesh.HEAD] = Vector3(chin*0.58+idle*_nz(6,0.31)*0.009,eyes*0.63+idle*_nz(4,0.32)*0.016,-bank*0.34+0.026*_ws)
	_kick.fill(Vector3.ZERO)
	for i in 2:
		var side := float(i*2-1)
		var arm := CharMesh.UARM_L if i == 0 else CharMesh.UARM_R
		var u := _phase/TAU + i*0.5 + 0.014*sin(_nph[i])
		if travel.z > 0.0:
			u += 0.5
		var key := _sample_arm(WALK_KEYS,u).lerp(_sample_arm(RUN_KEYS,u),_run)
		var tuck := maxf(_pass*side,0.0)
		var spread := 0.105 + look.belly*0.14 + _anger*0.108 + absf(travel.x)*w*0.17
		var rest := -0.116 + side*0.047*_ws + idle*_nz(i+9,0.27)*0.014
		var swing := lerpf(rest,key.x*lerpf(0.44,0.56,_run),w*absf(travel.z)*look.arm_swing*(1.0+look.asym*1.8*side)*(1.0-0.4*fear))
		if i == 0 and wears_shoulder_bag:
			swing += 0.045*idle + maxf(-swing,0.0)*w*0.60
		var shrug := inhale*0.65+fear*0.13+0.064*tuck
		_eul[arm-1] = Vector3(0,side*(swing*0.14+0.085*fear),side*shrug)
		_eul[arm] = Vector3(swing-0.27*tuck+fear*0.16,side*(0.135+0.2*_run),side*(spread-0.061*tuck))
		_eul[arm+1] = Vector3(lerpf(0.245+side*_ws*0.043*(1.0-absf(_pass)),key.y,w)+0.59*tuck+0.52*fear,0,-side*0.056*_run)
		_eul[arm+2] = Vector3(lerpf(0.13,key.z,w)-0.25*swing,side*0.11,side*(0.09+0.12*w*sin(TAU*u)))
		var balance_arms := maxf(slide, clampf(-_grade - 0.3, 0.0, 0.5) * w)
		if balance_arms > 0.0:
			_eul[arm] += Vector3(0.35, 0, side * 0.95) * balance_arms
			_eul[arm+1].x += 0.35 * balance_arms
		_kick[arm] = Vector3(_acc.z,0,-_acc.x).limit_length(10.0)
		_kick[arm+2] = _kick[arm]*0.55


func _update_vis_yaw(dt: float) -> void:
	if rig_owner == null:
		return
	var target := rig_owner.global_rotation.y
	if not _vis_init:
		_vis_yaw = target
		_vis_init = true
		_vis_w = 0.0
	var fast := _aim or (_g in FAST and not _g_out)
	var err := angle_difference(_vis_yaw, target)
	if fast or _walk > 0.25 or _fear > 0.5 or _g != Gesture.NONE or _entry_active:
		var rate := 6.5 + _walk * 3.5 + _run * 6.0 + _fear * 6.0
		if _aim:
			rate = 26.0
		if _g in FAST and not _g_out:
			rate = 30.0
		_vis_yaw = lerp_angle(_vis_yaw, target, 1.0 - exp(-rate * dt))
		_stepturn = false
		_vis_w = 0.0
		_lock_t = 0.0
	else:
		_lock_t = _lock_t + dt if absf(err) > 0.3 else 0.0
		if not _stepturn and (absf(err) > STEP_TURN_AT or _lock_t > 1.2):
			_stepturn = true
		if _stepturn:
			var want := clampf(err * 7.0, -STEP_TURN_RATE, STEP_TURN_RATE)
			_vis_w = move_toward(_vis_w, want, 45.0 * dt)
			_vis_yaw = wrapf(_vis_yaw + _vis_w * dt, -PI, PI)
			if absf(angle_difference(_vis_yaw, target)) < 0.05:
				_stepturn = false
				_vis_w = 0.0
				_lock_t = 0.0
	_turn_w = move_toward(_turn_w, 1.0 if _stepturn else 0.0, dt * 6.0)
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


func _track_reversal(dt: float, spd: float) -> void:
	_pivot_t = maxf(_pivot_t - dt, 0.0)
	if spd <= 0.4:
		_hi_t = maxf(_hi_t - dt, 0.0)
		return
	var heading := Vector2(_vel.x, _vel.z) / spd
	if _hi_t > 0.0 and _dir_ref.dot(heading) < -0.5:
		_hi_t = 0.0
		_dir_ref = heading
		if _fl_st[0] + _fl_st[1] > 0:
			_pivot_side = 0 if _fl_st[0] == 1 and (_fl_st[1] == 0 or _fl_w[0] >= _fl_w[1]) else 1
			_pivot_t = 0.3
		return
	if spd > 1.8:
		_dir_ref = heading if _dir_ref == Vector2.ZERO else _dir_ref.lerp(heading, 1.0 - exp(-1.6 * dt)).normalized()
		_hi_t = 1.0
	else:
		_hi_t = maxf(_hi_t - dt, 0.0)


func _animate(dt: float) -> void:
	_time += dt
	if _pose_snap:
		_pelvis_drop = 0.0
		_fl_st = PackedInt32Array([0, 0])
		_fl_w = PackedFloat32Array([0.0, 0.0])
		_fs_t = PackedFloat32Array([0.0, 0.0])
		_fy_ready = false
		_pivot_t = 0.0
	var k := 1.0 - exp(-2.0 * dt)
	_fear = lerpf(_fear, _fear_t, 1.0 - exp(-3.5 * dt))
	_anger = lerpf(_anger, _anger_t, k)
	_joy = lerpf(_joy, _joy_t, k)
	_event_fear = move_toward(_event_fear, 0.0, 0.15 * dt)
	var fear := maxf(_fear, _event_fear)
	_update_vis_yaw(dt)
	var spd := Vector2(_vel.x, _vel.z).length()
	_spr = lerpf(_spr, smoothstep(SPRINT_FROM, SPRINT_TO, spd), 1.0 - exp(-5.0 * dt))
	_track_reversal(dt, spd)
	_update_look(dt,fear)
	var speed := _vel.length()
	var travel := global_basis.inverse() * _vel
	travel.y = 0.0
	travel = travel.normalized() if speed > 0.08 else Vector3.FORWARD
	_walk = lerpf(_walk,smoothstep(0.045,0.89,speed)*(1.0-slide),1.0-exp(-11.0*dt))
	_run = lerpf(_run,smoothstep(2.24,5.04,speed),1.0-exp(-8.0*dt))
	var pivot := smoothstep(0.15,0.88,absf(_lead))*(1.0-_walk)
	var w := maxf(_walk,pivot*0.72)
	var r := _run
	var aged := 1.0 - 0.22 * smoothstep(0.62, 0.85, look.age)
	var stride := aged * lerpf(0.46+minf(speed,2.1)*0.164, minf(1.49,0.68+0.113*speed),r)
	var hill := 1.0 / (1.0 + maxf(-_grade, 0.0) * 0.85 + maxf(_grade, 0.0) * 0.4)
	_stride_length = _gs*stride*stride_k*hill*look.stride*(1.0+_joy*0.072-fear*0.083)
	var cadence := maxf(speed/maxf(0.15,_stride_length),pivot*2.35)
	var previous := _phase
	_phase = fposmod(_phase + PI*cadence*dt,TAU)
	_foot = int(_phase/PI)
	if int(previous/PI) != _foot and w > 0.3 and not _entry_active and not _down and _rag == null:
		Footsteps.step(self,_foot*2-1,r)
	_effort = lerpf(_effort,r,1.0-exp(-dt*(0.97 if r > _effort else 0.27)))
	_breath_phase = fposmod(_breath_phase+TAU*dt*(0.221+0.33*_effort+fear*0.24),TAU)
	var br := sin(_breath_phase+_nph[2])
	if _carry_l or look.bag:
		var drive := Vector2(sin(_phase - 1.1) * 0.3 * _walk - _acc.z * 0.035, cos(_phase * 2.0 - 0.6) * 0.07 * _walk + _acc.x * 0.03 + _turn * 0.05)
		var step := minf(dt, 0.05)
		_prop_v += ((drive.limit_length(0.6) - _prop_p) * 46.0 - _prop_v * 4.2) * step
		_prop_p = (_prop_p + _prop_v * step).limit_length(0.7)
	var free := not _aim and not _entry_active and _g == Gesture.NONE and bag_reach <= 0.0
	var pressure := _pass_target if free else 0.0
	_pass = lerpf(_pass,pressure,1.0-exp(-dt*(14.0 if absf(pressure)>absf(_pass) else 5.2)))
	_plan_contacts(dt,travel,w,pivot)
	_balance_pose(dt,travel,w,fear,br)
	var a_l := _eul[CharMesh.UARM_L].x
	var a_r := _eul[CharMesh.UARM_R].x
	for i in CharMesh.COUNT:
		_tq[i] = Quaternion.from_euler(_eul[i])
	var pelvis := Transform3D(Basis(_tq[CharMesh.HIPS]),_rest[CharMesh.HIPS]+_hip_off)
	for i in 2:
		var leg := CharMesh.ULEG_L if i == 0 else CharMesh.ULEG_R
		var chain := _limb_pose(leg,_targets[i],Vector3.FORWARD,pelvis,_soles[i])
		for j in 3:
			_tq[leg+j] = chain[j]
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
		if look.carry == CharLook.Carry.TWO:
			_arm(false, P_BAG, 1.0 - _g_w_of(false), Vector3(a_r * 0.35, 0, 0))
		elif _umbrella != null and Atmosphere.rain > 0.1:
			_arm(true, P_BAG, 1.0, Vector3(0.21, 0, -0.22), Vector3(1.48, 0, 0))
	var held: Array[Quaternion] = []
	var busy_arms := 0
	if look.carry != CharLook.Carry.NONE and _g != Gesture.NONE and _g != Gesture.ROLL and _g != Gesture.VAULT and _g != Gesture.CLIMB:
		busy_arms = 2 if look.carry == CharLook.Carry.TWO else 1
		for i in busy_arms * 4:
			held.append(_tq[(CharMesh.CLAV_L if i < 4 else CharMesh.CLAV_R) + i % 4])
	var masked := _g != Gesture.NONE and spd > 0.5 and _g in UPPER_ONLY
	var kept_hip := _hip_off
	var kept: Array[Quaternion] = []
	if masked:
		for b: int in LEG_BONES:
			kept.append(_tq[b])
	_gestures(dt)
	for i in held.size():
		_tq[(CharMesh.CLAV_L if i < 4 else CharMesh.CLAV_R) + i % 4] = held[i]
	if masked:
		_hip_off = kept_hip
		for i in LEG_BONES.size():
			_tq[LEG_BONES[i]] = kept[i]
	_aim_w = move_toward(_aim_w, 1.0 if _aim else 0.0, dt * 7.0)
	var aim_left_ik := 0.0
	if _aim_w > 0.0:
		var aw := smoothstep(0.0, 1.0, _aim_w)
		var ak := 1.0 - _reload_w
		var goal := Vector2.ZERO
		if _aim_has:
			goal = CharActions.aim_angles(to_local(_aim_pt), _jp[CharMesh.UARM_R])
		var ka := 1.0 - exp(-16.0 * dt)
		_aim_pitch = lerpf(_aim_pitch, goal.x, ka)
		_aim_yaw = lerpf(_aim_yaw, goal.y, ka)
		var arm_w := aw * ak
		if _aim_two:
			_layer(CharMesh.UARM_R, Vector3(1.3 + _aim_pitch, 0.0, 0.12 - _aim_yaw * 0.6), arm_w)
			_layer(CharMesh.LARM_R, Vector3(0.45, 0, 0), arm_w)
			_layer(CharMesh.UARM_L, Vector3(1.35, -0.55, 0.0), arm_w)
			_layer(CharMesh.LARM_L, Vector3(0.5, 0, 0), arm_w)
			_layer(CharMesh.CLAV_L, Vector3(0, -0.12, 0), arm_w)
			_addq(CharMesh.CHEST, Vector3(_aim_pitch * 0.1, _aim_yaw * 0.4 - 0.18 * aw, 0))
			_addq(CharMesh.HEAD, Vector3(0.12 * aw, 0, 0))
			aim_left_ik = arm_w
		else:
			_layer(CharMesh.UARM_R, Vector3(1.5 + _aim_pitch, 0.0, 0.05 - _aim_yaw * 0.6), arm_w)
			_layer(CharMesh.LARM_R, Vector3(0.05, 0, 0), arm_w)
			_arm(true, [Vector3(0.75, -0.2, -0.12), Vector3(1.75, 0, 0)], arm_w * 0.8)
			_addq(CharMesh.CHEST, Vector3(_aim_pitch * 0.08, _aim_yaw * 0.4 + 0.1 * aw, 0))
		_layer(CharMesh.HAND_R, Vector3.ZERO, arm_w)
		_layer(CharMesh.CLAV_R, Vector3(0, 0.12, 0.02), arm_w)
	elif _aim_pitch != 0.0 or _aim_yaw != 0.0:
		_aim_pitch = 0.0
		_aim_yaw = 0.0
	_actions(dt)
	if _brush_t >= 0.0:
		_brush_pose(dt)
	if auto_idle and bag_reach == 0 and w < 0.1 and _g == Gesture.NONE and not _aim and fear < 0.3:
		_idle_t += dt
		if _idle_t > _idle_next:
			_idle_t = 0.0
			_idle_next = _rng.randf_range(25.0, 50.0) / maxf(look.energy, 0.3)
			_idle_fidget()
	else:
		_idle_t = 0.0
		if (w > 0.5 or bag_reach > 0) and _g in [Gesture.LOOK_AROUND, Gesture.CROSS_ARMS, Gesture.HANDS_HIPS, Gesture.STRETCH, Gesture.WATCH]:
			_g_out = true
	if _entry_active:
		_animate_entry_pose()
	var solve := not _entry_active and _getup_t < 0.0 and _stag_t < 0.0 and _crouch < 0.05 and _g != Gesture.ROLL and _g != Gesture.VAULT and _g != Gesture.CLIMB and _g != Gesture.SIT and not lying and WaterState.depth_at(global_position.x, global_position.z) <= WaterState.SWIM_OUT
	_write(dt)
	if aim_left_ik > 0.01:
		_aim_support_ik(aim_left_ik)
	if solve:
		_solve_contacts(dt)
	else:
		_pelvis_drop = 0.0
	if _g == Gesture.CROSS_ARMS and not _entry_active and not _aim:
		_cross_arms()
	if bag_reach > 0.0:
		var nod := Quaternion(Vector3.RIGHT, -0.38 * bag_reach)
		skel.set_bone_pose_rotation(CharMesh.NECK, skel.get_bone_pose_rotation(CharMesh.NECK) * nod)
		_ik(CharMesh.UARM_R, skel.get_bone_global_pose(CharMesh.CHEST) * bag_grip,
			Vector3(1, -0.5, 0.3), Quaternion.IDENTITY, true, bag_reach)
		_bend_wrist(CharMesh.HAND_R, Vector3(-1.15,0.18,-0.22),bag_reach)
		_ik(CharMesh.UARM_L, skel.get_bone_global_pose(CharMesh.CHEST) * bag_support,
			Vector3(-1, -0.6, 0.35), Quaternion.IDENTITY, true, bag_reach)
	if _entry_active:
		if not _entry_bike:
			_entry_posture()
			_set_entry_clearance()
			_entry_feet_ik()
			_entry_tuck_hands()
			_entry_cabin_hands()
		if _entry_reach > 0.0:
			_entry_hand_ik()
		if _entry_clip_normal != Vector3.ZERO:
			var mesh := skel.get_node("Mesh") as MeshInstance3D
			var local := mesh.global_basis.transposed() * _entry_clip_normal
			var offset := _entry_clip_normal.dot(mesh.global_position - _entry_clip_point)
			mesh.set_instance_shader_parameter("entry_plane", Vector4(local.x, local.y, local.z, offset))
	if _g == Gesture.CLIMB and ledge_u >= 0.0:
		_ledge_hands()
	if pose_hook.is_valid():
		pose_hook.call(dt)
	_soft_step(dt)


func _soft_step(dt: float) -> void:
	_blink_t -= dt
	if _blink_t < -0.13:
		_blink_t = _rng.randf_range(2.0, 6.0)
	var local := global_basis.inverse() * _vel
	var flow := Vector2(-local.x, -local.z) * 0.018 + Vector2(sin(_phase) * 0.025, cos(_phase * 2.0) * 0.012) * _walk
	var next := Vector4(snappedf(flow.x, 0.008), snappedf(flow.y, 0.008), 0.014 * _s if _blink_t < 0.0 or dead else 0.0, 0.0)
	if next != _soft:
		_soft = next
		_skin_mesh.set_instance_shader_parameter("soft_move", next)


func _ledge_hands() -> void:
	var u := ledge_u
	var w := smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.7, 0.86, u))
	if ledge_low:
		w = smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.55, 0.78, u))
	var inv := skel.global_transform.affine_inverse()
	var right := ledge_normal.cross(Vector3.UP)
	if w > 0.0:
		var sides := [-1.0] if ledge_low else [-1.0, 1.0]
		var grips: Array[Vector3] = []
		for sg: float in sides:
			grips.append(inv * (ledge_point + right * sg * 0.2 * _s + ledge_normal * 0.02 + Vector3.UP * 0.045))
		var reach := _rest[CharMesh.LARM_L].length() + _rest[CharMesh.HAND_L].length() - 0.008
		for pass_i in 4:
			for i in grips.size():
				var arm := CharMesh.UARM_L if sides[i] < 0.0 else CharMesh.UARM_R
				var d := grips[i] - skel.get_bone_global_pose(arm).origin
				var excess := d.length() - reach
				if excess > 0.0:
					skel.set_bone_pose_position(CharMesh.HIPS, skel.get_bone_pose_position(CharMesh.HIPS) + d.normalized() * excess * w)
		var elbows := smoothstep(0.28, 0.48, u) * (1.0 - smoothstep(0.58, 0.72, u))
		for i in grips.size():
			var sg: float = sides[i]
			var pole := Vector3(sg, -0.4, 0.5).lerp(Vector3(sg * 0.7, 0.9, 0.7), elbows)
			_ik(CharMesh.UARM_L if sg < 0.0 else CharMesh.UARM_R, grips[i], pole, Quaternion.IDENTITY, true, w)
	var legs := smoothstep(0.0, 0.06, u) * (1.0 - smoothstep(0.9, 1.0, u))
	if legs <= 0.0:
		return
	for sg: float in [-1.0, 1.0]:
		var at := inv * _ledge_foot(sg, u, right)
		_ik(CharMesh.ULEG_L if sg < 0.0 else CharMesh.ULEG_R, at, Vector3(sg * 0.3, 0.25, -1.0), Quaternion.IDENTITY, false, legs)


func _ledge_foot(sg: float, u: float, right: Vector3) -> Vector3:
	var ankle := Vector3.UP * 0.075 * _s
	var spread := right * sg * 0.11 * _s
	var start := ledge_from + spread + ankle
	var end := ledge_to + spread + ankle
	var plant := ledge_point + ledge_normal * 0.14 + spread + ankle
	var over := ledge_point - ledge_normal * 0.1 + spread + Vector3.UP * 0.24
	if ledge_low:
		if sg > 0.0:
			var first := _arc(start, over, plant, smoothstep(0.08, 0.48, u))
			return first.lerp(end, smoothstep(0.72, 0.95, u))
		return _arc(start, over, end, smoothstep(0.46, 0.9, u))
	var hang := Vector3(ledge_point.x, minf(global_position.y + 0.14, ledge_point.y - 0.2), ledge_point.z) - ledge_normal * 0.2 + spread
	hang.y = maxf(hang.y, start.y)
	if sg > 0.0:
		var lifted := start.lerp(hang, smoothstep(0.3, 0.5, u))
		if u > 0.5:
			lifted = _arc(hang, over, plant, smoothstep(0.5, 0.68, u))
		return lifted.lerp(end, smoothstep(0.86, 1.0, u))
	if u <= 0.7:
		return start.lerp(hang, smoothstep(0.32, 0.5, u))
	return _arc(hang, over, end, smoothstep(0.7, 0.9, u))


static func _arc(a: Vector3, via: Vector3, b: Vector3, t: float) -> Vector3:
	return a.lerp(via, t).lerp(via.lerp(b, t), t)


func _ledge_pose(u: float) -> void:
	var bend := smoothstep(0.0, 0.18, u) * 0.3 + smoothstep(0.3, 0.52, u) * 0.7
	bend *= 1.0 - smoothstep(0.68, 0.96, u)
	var dip := smoothstep(0.14, 0.28, u) * (1.0 - smoothstep(0.28, 0.42, u))
	var stand := smoothstep(0.66, 0.8, u) * (1.0 - smoothstep(0.8, 0.98, u))
	if ledge_low:
		bend = 0.55 * smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.4, 0.85, u))
		dip = 0.0
	_hip_off.y -= _s * (0.14 * dip + 0.09 * stand)
	_hip_off.x += _s * 0.05 * stand
	_addq(CharMesh.HIPS, Vector3(0, 0, -0.09 * stand))
	_layer(CharMesh.SPINE, Vector3(-0.55, 0, 0), bend)
	_layer(CharMesh.CHEST, Vector3(-0.3, 0, 0), bend)
	_layer(CharMesh.HEAD, Vector3(0.35, 0, 0), bend)


func _aim_support_ik(w: float) -> void:
	var hold := skel.get_bone_global_pose(CharMesh.HAND_R)
	var shoulder := skel.get_bone_global_pose(CharMesh.UARM_R).origin
	_ik(CharMesh.UARM_R, shoulder - hold.basis.y.normalized() * 0.3 * _s + Vector3(-0.08, -0.05, 0.0) * _s, Vector3(0.7, -1.0, 0.5),
		hold.basis.get_rotation_quaternion(), false, w)
	var gun := skel.get_bone_global_pose(CharMesh.HAND_R) * gun_in_hand()
	var palm := (gun.basis.orthonormalized() * hand_basis(Vector3(0.5, 0.06, -0.86), Vector3.UP)).get_rotation_quaternion()
	_ik(CharMesh.UARM_L, gun * Vector3(-0.045, -0.026, -0.15), Vector3(-0.8, -1.0, 0.3), palm, false, w)


static func gun_in_hand() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * CharLook.VIS), Vector3(-0.044, -0.09, -0.015) * CharLook.VIS)


static func hand_basis(fingers: Vector3, side: Vector3) -> Basis:
	var y := -fingers.normalized()
	var x := (side - y * side.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


func _actions(dt: float) -> void:
	_swim_chk -= dt
	if _swim_chk <= 0.0:
		_swim_chk = 0.2
		var gp := global_position
		_swim_on = WaterState.char_state(WaterState.depth_at(gp.x, gp.z), WaterState.SWIM if _swim_on else WaterState.DRY) == WaterState.SWIM
	if _crouch_t == 0.0 and _crouch == 0.0 and _stag_t < 0.0 and not _swim_on and _swim_w == 0.0:
		return
	_crouch = lerpf(_crouch, _crouch_t, 1.0 - exp(-9.0 * dt))
	if absf(_crouch - _crouch_t) < 0.005:
		_crouch = _crouch_t
	if _crouch > 0.0:
		var thigh := 0.85 * _crouch
		var shin := 1.45 * _crouch
		var leg := _rest[CharMesh.LLEG_L].length()
		_hip_off.y -= CharActions.crouch_drop(leg, thigh, shin) * 0.9
		for b: int in [CharMesh.ULEG_L, CharMesh.ULEG_R]:
			_addq(b, Vector3(thigh, 0, 0))
		for b: int in [CharMesh.LLEG_L, CharMesh.LLEG_R]:
			_addq(b, Vector3(-shin, 0, 0))
		for b: int in [CharMesh.FOOT_L, CharMesh.FOOT_R]:
			_addq(b, Vector3(shin - thigh, 0, 0))
		_addq(CharMesh.SPINE, Vector3(-0.22 * _crouch, 0, 0))
		_addq(CharMesh.CHEST, Vector3(-0.12 * _crouch, 0, 0))
		_addq(CharMesh.HEAD, Vector3(0.2 * _crouch, 0, 0))
	if _stag_t >= 0.0:
		_stag_t += dt
		if _stag_t >= CharActions.STAGGER_LEN:
			_stag_t = -1.0
		else:
			var env := CharActions.stagger_env(_stag_t / CharActions.STAGGER_LEN)
			var kk := _stag_k
			var d := _stag_dir
			var kn := env.x * kk
			_hip_off += Vector3(d.x * 0.2, -0.07, d.y * 0.2) * _s * kn
			_addq(CharMesh.HIPS, Vector3(0.15 * d.y * kn, 0, -0.12 * d.x * kn))
			_addq(CharMesh.SPINE, Vector3(0.25 * d.y * kn, 0, -0.2 * d.x * kn))
			_addq(CharMesh.CHEST, Vector3(0.3 * d.y * kn, 0, -0.2 * d.x * kn))
			_addq(CharMesh.HEAD, Vector3(0.3 * d.y * kn, 0, -0.15 * d.x * kn))
			_arms2([Vector3(0.45, 0, -0.85), Vector3(0.5, 0, 0)], minf(kn * 1.2, 1.0))
			var st_l := env.y * kk
			var st_r := env.z * kk
			_addq(CharMesh.ULEG_L, Vector3(-d.y * 0.7 * st_l, 0, d.x * 0.5 * st_l))
			_addq(CharMesh.LLEG_L, Vector3(-0.5 * st_l, 0, 0))
			_addq(CharMesh.ULEG_R, Vector3(-d.y * 0.7 * st_r, 0, d.x * 0.5 * st_r))
			_addq(CharMesh.LLEG_R, Vector3(-0.5 * st_r, 0, 0))
	_swim_w = move_toward(_swim_w, 1.0 if _swim_on else 0.0, dt * 4.0)
	if _swim_w > 0.0:
		var sw := smoothstep(0.0, 1.0, _swim_w)
		if _g == Gesture.CLIMB or _g == Gesture.VAULT:
			sw *= 1.0 - smoothstep(0.0, 1.0, _g_lin)
		_swim_c = fposmod(_swim_c + dt * 4.2, TAU)
		_layer(CharMesh.HIPS, Vector3(-1.2, 0, 0), sw)
		_layer(CharMesh.SPINE, Vector3(0.1, 0, 0), sw)
		_layer(CharMesh.CHEST, Vector3(0.25, 0, 0), sw)
		_layer(CharMesh.NECK, Vector3(0.55, 0, 0), sw)
		_layer(CharMesh.HEAD, Vector3(0.45, 0, 0), sw)
		_layer(CharMesh.CLAV_L, Vector3.ZERO, sw)
		_layer(CharMesh.CLAV_R, Vector3.ZERO, sw)
		_hip_off.y = lerpf(_hip_off.y, 0.0, sw)
		for side in 2:
			var sg := -1.0 if side == 0 else 1.0
			var ua := CharMesh.UARM_L if side == 0 else CharMesh.UARM_R
			var arm := CharActions.swim_arm(_swim_c, sg)
			_layer(ua, arm[0], sw)
			_layer(ua + 1, arm[1], sw)
			_layer(ua + 2, Vector3.ZERO, sw)
			var ul := CharMesh.ULEG_L if side == 0 else CharMesh.ULEG_R
			var leg_p := CharActions.swim_leg(_swim_c + float(side) * 0.15, sg)
			_layer(ul, leg_p[0], sw)
			_layer(ul + 1, leg_p[1], sw)
			_layer(ul + 2, leg_p[2], sw)


func _animate_entry_pose() -> void:
	var seat := _entry_mount
	var weight := smoothstep(0.0, 0.28, seat)
	var step := sin(seat * PI)
	var duck := weight * 0.32 if _entry_bike else _entry_duck
	var leg := CharMesh.ULEG_R if _entry_side < 0.0 else CharMesh.ULEG_L
	var other := CharMesh.ULEG_L if _entry_side < 0.0 else CharMesh.ULEG_R
	_hip_off.y -= (duck * 0.49 + _entry_pull * 0.09) * _s
	_layer(CharMesh.SPINE, Vector3(0.12 * _entry_pull, 0, 0), _entry_reach)
	_layer(CharMesh.CHEST, Vector3(0.15 * _entry_pull, 0, 0), _entry_reach)
	if _entry_bike:
		_layer(CharMesh.HIPS, Vector3(-0.12, 0, _entry_side * 0.09 * step), weight)
		_layer(CharMesh.SPINE, Vector3(-0.44, 0, 0), weight)
		_layer(leg, Vector3(0.72 + 0.56 * step, 0, -_entry_side * step * 0.89), weight)
		_layer(leg + 1, Vector3(-0.92 - 0.54 * step, 0, 0), weight)
		var follow := smoothstep(0.44, 0.97, seat)
		_layer(other, Vector3(0.76 * follow, 0, 0), weight)
		_layer(other + 1, Vector3(-1.05 * follow, 0, 0), weight)
	else:
		var passing := duck * (1.0 - smoothstep(0.5, 0.92, seat))
		_layer(CharMesh.HIPS, Vector3(-0.2, 0, _entry_side * 0.05), passing)
		_layer(CharMesh.SPINE, Vector3(-0.2, 0, 0), passing)
		_layer(CharMesh.CHEST, Vector3(-0.1, 0, 0), passing)
		_layer(CharMesh.NECK, Vector3(-0.42, 0, 0), passing)
		_layer(CharMesh.HEAD, Vector3(-0.2, 0, 0), passing)
		var tuck := smoothstep(0.16, 0.74, duck)
		_layer(CharMesh.UARM_L, Vector3(0.40, 0.0, -0.08), tuck)
		_layer(CharMesh.UARM_R, Vector3(0.44, 0.0, 0.08), tuck)
		_layer(CharMesh.LARM_L, Vector3(1.46, 0.0, 0.0), tuck)
		_layer(CharMesh.LARM_R, Vector3(1.55, 0.0, 0.0), tuck)


func _entry_posture() -> void:
	var w := _entry_reach * (1.0 - _entry_duck)
	if w <= 0.001:
		return
	var arm := CharMesh.UARM_L if _entry_side < 0.0 else CharMesh.UARM_R
	var clav := arm - 1
	var sign_x := -1.0 if arm == CharMesh.UARM_L else 1.0
	var grip := skel.to_local(_entry_grip)
	var length := (_rest[arm + 1].length() + _rest[arm + 2].length()) * 0.95
	_turn_bone(clav, Vector3(0, 0, -sign_x * 0.16), w * smoothstep(0.0, 0.5 * _s, skel.get_bone_global_pose(arm).origin.y - grip.y))
	var shoulder := skel.get_bone_global_pose(arm).origin
	var flat := Vector2(grip.x - shoulder.x, grip.z - shoulder.z).length()
	var drop := shoulder.y - grip.y - sqrt(maxf(length * length - flat * flat, 0.0))
	drop = clampf(drop, 0.0, 0.22 * _s) * w
	var hips := skel.get_bone_pose_position(CharMesh.HIPS)
	hips.y -= drop
	skel.set_bone_pose_position(CharMesh.HIPS, hips)
	var chest := skel.get_bone_global_pose(CharMesh.CHEST).origin
	shoulder = skel.get_bone_global_pose(arm).origin
	var short := clampf((shoulder.distance_to(grip) - length) / (0.45 * _s), 0.0, 1.0) * w
	if short <= 0.0:
		return
	var to := grip - chest
	var pitch := -0.2 * short
	var yaw := clampf(atan2(-to.x, -to.z) - atan2(-(shoulder.x - chest.x), -(shoulder.z - chest.z)), -0.35, 0.35) * 0.5 * short
	var roll := -sign_x * 0.16 * short
	_turn_bone(CharMesh.SPINE, Vector3(pitch, yaw, roll), 1.0)
	_turn_bone(CharMesh.CHEST, Vector3(pitch * 0.5, yaw, roll * 0.5), 1.0)


func _turn_bone(bone: int, angles: Vector3, weight: float) -> void:
	var current := skel.get_bone_pose_rotation(bone)
	skel.set_bone_pose_rotation(bone, current * Quaternion.IDENTITY.slerp(Quaternion.from_euler(angles), clampf(weight, 0.0, 1.0)))


func _entry_cabin_hands() -> void:
	var frame := smoothstep(0.12, 0.3, _entry_mount) * (1.0 - smoothstep(0.55, 0.75, _entry_mount))
	var wheel := smoothstep(0.68, 0.9, _entry_mount)
	if frame <= 0.0 and wheel <= 0.0:
		return
	var chest := skel.get_bone_global_pose(CharMesh.CHEST)
	var brace := CharMesh.UARM_R if _entry_side < 0.0 else CharMesh.UARM_L
	var side := -1.0 if brace == CharMesh.UARM_L else 1.0
	if wheel <= 0.0:
		_ik(brace, chest.origin + Vector3(side * 0.44, 0.24, -0.16) * _s, Vector3(side, -0.6, 0.4), Quaternion.IDENTITY, true, frame * _entry_duck)
		return
	for arm: int in [CharMesh.UARM_L, CharMesh.UARM_R]:
		var sx := -1.0 if arm == CharMesh.UARM_L else 1.0
		_ik(arm, chest * (Vector3(sx * 0.15, -0.02, -0.42) * _s), Vector3(sx, -1.0, 0.2), Quaternion.IDENTITY, true, wheel)


func _set_entry_clearance() -> void:
	# Leave room for the head mesh above its bone and for the shoulders below the door frame.
	var influence := maxf(smoothstep(0.55, 1.0, _entry_duck), smoothstep(0.0, 0.10, _entry_mount))
	if influence <= 0.0:
		return
	var high := -INF
	for bone: int in [CharMesh.HEAD, CharMesh.NECK, CharMesh.CLAV_L, CharMesh.CLAV_R, CharMesh.UARM_L, CharMesh.UARM_R]:
		var radius := 0.23 if bone == CharMesh.HEAD else 0.11
		var point := skel.get_bone_global_pose(bone).origin + Vector3.UP * radius * _s
		high = maxf(high, skel.to_global(point).y)
	var trim := maxf(high - _entry_roof, 0.0) * influence
	if trim > 0.0:
		var hips := skel.get_bone_pose_position(CharMesh.HIPS)
		hips.y = maxf(hips.y - trim, 0.23 * _s)
		skel.set_bone_pose_position(CharMesh.HIPS, hips)


func _entry_feet_ik() -> void:
	var weight := maxf(_entry_reach, smoothstep(0.0, 0.38, _entry_duck))
	if weight <= 0.0:
		return
	for leg: int in [CharMesh.ULEG_L, CharMesh.ULEG_R]:
		var lead := (leg == CharMesh.ULEG_R) == (_entry_side < 0.0)
		var transfer := smoothstep(0.0, 0.58, _entry_mount) if lead else smoothstep(0.42, 0.94, _entry_mount)
		var ankle := _jp[leg + 2]
		ankle.z += (0.10 - 0.44 * transfer) * _s
		ankle.y += sin(PI * transfer) * 0.16 * _s + transfer * _entry_step_height
		var side := -1.0 if leg == CharMesh.ULEG_L else 1.0
		var knee := Vector3(side * 0.22, 0.0, -1.0).lerp(
			Vector3(side * 0.86, -0.62, -0.32), smoothstep(0.16, 0.64, transfer))
		_ik(leg, ankle, knee, Quaternion.IDENTITY, false, weight)


func _entry_tuck_hands() -> void:
	var weight := smoothstep(0.12, 0.76, _entry_duck)
	if weight <= 0.0:
		return
	var chest := skel.get_bone_global_pose(CharMesh.CHEST).origin
	for arm: int in [CharMesh.UARM_L, CharMesh.UARM_R]:
		var side := -1.0 if arm == CharMesh.UARM_L else 1.0
		var hand := chest + Vector3(side * 0.23, -0.10, -0.06) * _s
		hand.y = maxf(hand.y, 0.16 * _s)
		_ik(arm, hand, Vector3(side, -0.25, 0.6), Quaternion.IDENTITY, true, weight)


func pose_dragged_from_seat(push: Vector3, sill: Vector3) -> void:
	var direction := push.normalized()
	global_rotation.y = atan2(-direction.x, -direction.z)
	global_position.y = maxf(global_position.y, sill.y - 0.42)
	skel.set_bone_pose_position(CharMesh.HIPS, _rest[CharMesh.HIPS] - Vector3.UP * 0.40 * _s)
	skel.set_bone_pose_rotation(CharMesh.SPINE, Quaternion(Vector3.RIGHT, -0.60))
	skel.set_bone_pose_rotation(CharMesh.CHEST, Quaternion(Vector3.RIGHT, -0.29))
	skel.set_bone_pose_rotation(CharMesh.ULEG_L, Quaternion(Vector3.RIGHT, 1.28))
	skel.set_bone_pose_rotation(CharMesh.ULEG_R, Quaternion(Vector3.RIGHT, 0.77))
	skel.set_bone_pose_rotation(CharMesh.LLEG_L, Quaternion(Vector3.RIGHT, -1.08))
	skel.set_bone_pose_rotation(CharMesh.LLEG_R, Quaternion(Vector3.RIGHT, -0.88))
	skel.set_bone_pose_rotation(CharMesh.UARM_L, Quaternion(Vector3.RIGHT, 0.7))
	skel.set_bone_pose_rotation(CharMesh.UARM_R, Quaternion(Vector3.RIGHT, 0.9))


func _entry_hand_ik() -> void:
	var grip := skel.to_local(_entry_grip)
	# Facing into the cabin, the handle lies toward the front of the vehicle.
	var lead := CharMesh.UARM_L if _entry_side < 0.0 else CharMesh.UARM_R
	var follow := CharMesh.UARM_R if _entry_side < 0.0 else CharMesh.UARM_L
	for arm: int in [lead, follow]:
		var sign_x := -1.0 if arm == CharMesh.UARM_L else 1.0
		var second := arm == follow
		var w := _entry_reach * (_entry_pull * 0.8 if second else 1.0)
		if w <= 0.001:
			continue
		var target := grip + Vector3(sign_x * 0.18, -0.07, 0.03) if second else grip
		_ik(arm, target, Vector3(sign_x * 0.75, -1.0, 0.25), Quaternion.IDENTITY, true, w)


func _bend_wrist(hand: int, angles: Vector3, weight: float) -> void:
	var current := skel.get_bone_pose_rotation(hand)
	skel.set_bone_pose_rotation(hand,current.slerp(Quaternion.from_euler(angles),weight))


func _cross_arms() -> void:
	var chest := skel.get_bone_global_pose(CharMesh.CHEST)
	for side: float in [-1.0,1.0]:
		var left := side < 0
		var arm := CharMesh.UARM_L if left else CharMesh.UARM_R
		var weight := smoothstep(0.0,0.82,_g_lin) if left else smoothstep(0.18,1.0,_g_lin)
		var wrist := Vector3(-side*0.085, -0.061 if left else 0.032, -0.226-look.belly*0.1)
		wrist.z -= 0.065*sin(weight*PI)
		var fingers := Vector3(-side,0.18 if left else 0.32,0.26).normalized()
		var palm := chest.basis.get_rotation_quaternion()*Quaternion(Vector3.DOWN,fingers)*Quaternion(Vector3.DOWN,side*0.95)
		_ik(arm,chest*(wrist*_s),chest.basis*Vector3(side,-0.88,-0.48),palm,false,weight)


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
	var hk := 1.0 - exp(-((2.2 if _look_auto else 4.5) + fear * 6.0) * dt)
	_look_yaw = lerpf(_look_yaw, ty, hk)
	_look_pitch = lerpf(_look_pitch, tp, hk)
	_look_yaw_c = lerpf(_look_yaw_c, ty, 1.0 - exp(-1.8 * dt))


func _g_w_of(left: bool) -> float:
	if _g == Gesture.NONE:
		return 0.0
	var one_r := _g in [Gesture.WAVE, Gesture.POINT, Gesture.FIST, Gesture.PHONE, Gesture.SCRATCH, Gesture.PUNCH, Gesture.THROW, Gesture.GRAB_CARRY, Gesture.PICKUP, Gesture.TALK, Gesture.PET]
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
	_reload_w = 0.0
	if _g == Gesture.NONE:
		_g_lin = 0.0
		return
	_g_t += dt
	if not _g_out and _g_t >= _g_len:
		_g_out = true
	var fast := _g in FAST
	var blend := 0.08 if fast else (0.22 if _g == Gesture.SIT else BLEND_IN)
	if _g == Gesture.CROSS_ARMS:
		blend = 0.82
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
			_layer(CharMesh.HAND_R, Vector3(-0.2,0.12,osc*0.85),wt)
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
			_layer(CharMesh.HAND_L,Vector3(-0.27,-0.65,0.18),wt*e)
			_layer(CharMesh.HAND_R,Vector3(-0.27,0.65,-0.18),wt*e)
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
			var a := sin(t * 1.12) * 0.62 * wt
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
			pass
			_layer(CharMesh.CLAV_L, Vector3(0, -0.08, 0), wt)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.08, 0), wt)
			_addq(CharMesh.HEAD, Vector3(0.04, 0, sin(t * 0.3) * 0.06) * wt)
		Gesture.HANDS_HIPS:
			_arms2(P_HIPS, wt)
			_addq(CharMesh.CHEST, Vector3(0.06, 0, 0) * wt)
			_layer(CharMesh.CLAV_L, Vector3(0, 0.08, -0.04), wt)
			_layer(CharMesh.CLAV_R, Vector3(0, -0.08, 0.04), wt)
		Gesture.GUARD, Gesture.KICK, Gesture.SHOVE:
			var ph := CharActions.melee_phase(u)
			var extension := sin(u * PI) * wt
			_arm(true, P_GUARD, wt)
			_arm(false, P_GUARD, wt)
			if _g == Gesture.KICK:
				var kw := ph.x * wt
				var ks := ph.y * wt
				_layer(CharMesh.ULEG_R, Vector3(lerpf(0.85, 1.55, ph.y), 0, 0), maxf(kw, ks))
				_layer(CharMesh.LLEG_R, Vector3(lerpf(-1.3, -0.15, ph.y), 0, 0), maxf(kw, ks))
				_arm(true, [Vector3(0.25, 0, -1.0), Vector3(0.5, 0, 0)], ks)
				_arm(false, [Vector3(0.9, 0, -0.55), Vector3(0.9, 0, 0)], ks)
				_addq(CharMesh.SPINE, Vector3(-0.28, 0, 0) * ks)
				_addq(CharMesh.CHEST, Vector3(0, -0.2 * ks + 0.12 * kw, 0))
				_hip_off.x -= 0.05 * _s * ks
				_hip_off.z -= 0.06 * _s * ks
			elif _g == Gesture.SHOVE:
				_arm(true, [Vector3(lerpf(1.1, 1.5, ph.y), 0, 0), Vector3(lerpf(1.2, 0.0, ph.y), 0, 0)], extension)
				_arm(false, [Vector3(lerpf(1.1, 1.5, ph.y), 0, 0), Vector3(lerpf(1.2, 0.0, ph.y), 0, 0)], extension)
				_hip_off.z -= 0.1 * _s * ph.y * wt
				_addq(CharMesh.ULEG_L, Vector3(0.3 * ph.y * wt, 0, 0))
				_addq(CharMesh.ULEG_R, Vector3(-0.2 * ph.y * wt, 0, 0))
				_addq(CharMesh.SPINE, Vector3(-0.12 * ph.y * wt, 0, 0))
		Gesture.PUNCH:
			var pp := CharActions.melee_phase(u)
			_arm(true, P_GUARD, wt)
			var gu: Vector3 = P_GUARD[0]
			var gl: Vector3 = P_GUARD[1]
			var cocked := gu.lerp(Vector3(0.7, -0.35, -0.3), pp.x)
			var cocked_l := gl.lerp(Vector3(2.4, 0, 0), pp.x)
			_arm(false, [cocked.lerp(Vector3(1.55, -0.1, -0.1), pp.y), cocked_l.lerp(Vector3(0.05, 0, 0), pp.y)], wt)
			_layer(CharMesh.CLAV_R, Vector3(0, 0.25 * pp.y - 0.12 * pp.x, 0.05), wt)
			_addq(CharMesh.CHEST, Vector3(-0.05, 0.4 * pp.y - 0.25 * pp.x, 0) * wt)
			_addq(CharMesh.SPINE, Vector3(0, 0.15 * pp.y - 0.1 * pp.x, 0) * wt)
			_addq(CharMesh.HIPS, Vector3(0, 0.22 * pp.y - 0.15 * pp.x, 0) * wt)
			_hip_off.z -= 0.1 * _s * pp.y * wt
			_hip_off.x -= 0.03 * _s * pp.y * wt
			_addq(CharMesh.ULEG_L, Vector3(0.3 * pp.y * wt, 0, 0))
			_addq(CharMesh.ULEG_R, Vector3(-0.22 * pp.y * wt, 0, 0))
		Gesture.SWING:
			var sp := CharActions.melee_phase(u)
			var e4 := smoothstep(0.2, 0.95, u)
			var back := 1.0 - 0.6 * sp.x
			_layer(CharMesh.UARM_R, Vector3(1.3, lerpf(1.3 * back + sp.x * 0.5, -1.2, e4), 0.2), wt)
			_layer(CharMesh.LARM_R, Vector3(0.3, 0, 0), wt)
			_layer(CharMesh.UARM_L, Vector3(1.2, lerpf(0.9 * back + sp.x * 0.4, -1.0, e4), -0.1), wt)
			_layer(CharMesh.LARM_L, Vector3(0.6, 0, 0), wt)
			_addq(CharMesh.CHEST, Vector3(0, lerpf(0.5 + sp.x * 0.25, -0.6, e4), 0) * wt)
			_addq(CharMesh.SPINE, Vector3(0, lerpf(0.2, -0.25, e4), 0) * wt)
			_addq(CharMesh.HIPS, Vector3(0, lerpf(0.2, -0.3, e4), 0) * wt)
			_hip_off.z -= 0.1 * _s * sp.y * wt
			_addq(CharMesh.ULEG_L, Vector3(0.28 * sp.y * wt, 0, 0))
			_addq(CharMesh.ULEG_R, Vector3(-0.2 * sp.y * wt, 0, 0))
			_hip_off.x += 0.04 * _s * (sp.x - sp.y) * wt
		Gesture.RELOAD:
			var rl := sin(u * PI)
			var belt := smoothstep(0.1, 0.35, u) * (1.0 - smoothstep(0.45, 0.65, u))
			_reload_w = wt
			_layer(CharMesh.UARM_R, Vector3(1.0, 0.0, 0.1), wt)
			_layer(CharMesh.LARM_R, Vector3(1.0, 0, 0), wt)
			_layer(CharMesh.HAND_R, Vector3.ZERO, wt)
			var hold := Vector3(1.0, -0.4, 0.0)
			var low := Vector3(0.15, -0.1, 0.0)
			_arm(true, [hold.lerp(low, belt), Vector3(lerpf(1.1, 0.5, belt), 0, 0)], wt)
			_addq(CharMesh.HEAD, Vector3(-0.3 * rl, 0, 0) * wt)
			_addq(CharMesh.SPINE, Vector3(-0.08 * rl, 0, 0) * wt)
		Gesture.THROW:
			var e5 := smoothstep(0.35, 1.0, u)
			_layer(CharMesh.UARM_R, Vector3(lerpf(3.0, 1.3, e5), 0, lerpf(0.4, 0.2, e5)), wt)
			_layer(CharMesh.LARM_R, Vector3(lerpf(1.2, 0.1, e5), 0, 0), wt)
			_addq(CharMesh.CHEST, Vector3(lerpf(0.1, -0.15, e5), lerpf(-0.4, 0.4, e5), 0) * wt)
		Gesture.BROOM_CARRY:
			_arms2(P_BROOM, wt, Vector3(sin(t * 1.9) * 0.05, 0, 0))
			_addq(CharMesh.CHEST, Vector3(0, sin(t * 1.9) * 0.06 * wt, 0))
			_addq(CharMesh.HEAD, Vector3(0.1, 0, 0) * wt)
		Gesture.SWEEP:
			var sw := sin(t * 3.3)
			_arms2(P_BROOM, wt, Vector3(0.18 - sw * 0.14, 0, 0))
			_addq(CharMesh.SPINE, Vector3(-0.22, sw * 0.18, 0) * wt)
			_addq(CharMesh.CHEST, Vector3(-0.16, sw * 0.4, 0) * wt)
			_addq(CharMesh.HEAD, Vector3(0.3, 0, 0) * wt)
		Gesture.GRAB_CARRY:
			_arm(false, P_GRAB, wt, Vector3(sin(t * 1.9) * 0.04, 0, 0))
			_arm(true, P_BAG, wt)
			_addq(CharMesh.HEAD, Vector3(0.18, 0, 0) * wt)
		Gesture.PICKUP:
			var c := fposmod(t, 3.6) / 3.6
			var e7 := smoothstep(0.2, 0.42, c) * (1.0 - smoothstep(0.62, 0.85, c))
			var grab := smoothstep(0.46, 0.5, c) * (1.0 - smoothstep(0.54, 0.58, c))
			_hip_off.y -= 0.22 * _s * e7 * wt
			_layer(CharMesh.ULEG_L, Vector3(0.6, 0, 0), e7 * wt)
			_layer(CharMesh.ULEG_R, Vector3(0.6, 0, 0), e7 * wt)
			_layer(CharMesh.LLEG_L, Vector3(-0.85, 0, 0), e7 * wt)
			_layer(CharMesh.LLEG_R, Vector3(-0.85, 0, 0), e7 * wt)
			_addq(CharMesh.SPINE, Vector3(-0.6, 0, 0) * e7 * wt)
			_addq(CharMesh.CHEST, Vector3(-0.35, 0, 0) * e7 * wt)
			_addq(CharMesh.HEAD, Vector3(0.45, 0, 0) * e7 * wt)
			_arm(false, P_GRAB, wt, Vector3(0.75 * e7 + grab * 0.1, 0, 0), Vector3(-0.2 * e7, 0, 0))
			_arm(true, P_BAG, wt)
		Gesture.PET:
			var ep := smoothstep(0.0, 0.2, u) * (1.0 - smoothstep(0.85, 1.0, u))
			var pat := sin(t * 9.0) * 0.14
			_hip_off.y -= 0.24 * _s * ep * wt
			_layer(CharMesh.ULEG_L, Vector3(0.65, 0, 0), ep * wt)
			_layer(CharMesh.ULEG_R, Vector3(0.65, 0, 0), ep * wt)
			_layer(CharMesh.LLEG_L, Vector3(-0.9, 0, 0), ep * wt)
			_layer(CharMesh.LLEG_R, Vector3(-0.9, 0, 0), ep * wt)
			_addq(CharMesh.SPINE, Vector3(-0.5, 0, 0) * ep * wt)
			_addq(CharMesh.CHEST, Vector3(-0.3, 0, 0) * ep * wt)
			_addq(CharMesh.HEAD, Vector3(0.4, 0, 0) * ep * wt)
			_layer(CharMesh.UARM_R, Vector3(1.0 + pat * 0.4, 0, 0.1), ep * wt)
			_layer(CharMesh.LARM_R, Vector3(0.45 + pat, 0, 0), ep * wt)
		Gesture.SIT:
			var br2 := sin(t * 0.9)
			_hip_off.y -= 0.43 * _s * wt
			_layer(CharMesh.ULEG_L, Vector3(1.5, 0, 0.05), wt)
			_layer(CharMesh.ULEG_R, Vector3(1.5, 0, -0.05), wt)
			_layer(CharMesh.LLEG_L, Vector3(-1.5, 0, 0), wt)
			_layer(CharMesh.LLEG_R, Vector3(-1.5, 0, 0), wt)
			_arms2(P_TEXTING, wt * 0.7)
			_addq(CharMesh.SPINE, Vector3(0.05 + br2 * 0.01, 0, 0) * wt)
			_addq(CharMesh.HEAD, Vector3(0.06, sin(t * 0.4) * 0.2, 0) * wt)
		Gesture.TALK:
			var tk := sin(t * 5.3) * 0.5 + sin(t * 8.1) * 0.5
			_arm(false, P_TEXTING, wt, Vector3(0.6 + tk * 0.3, tk * 0.25, 0), Vector3(0.7 + tk * 0.3, 0, 0))
			_layer(CharMesh.CLAV_R, Vector3(0, 0.1, 0.06), wt)
			_addq(CharMesh.HEAD, Vector3(-0.05 + tk * 0.05, sin(t * 1.3) * 0.12, 0) * wt)
			_addq(CharMesh.CHEST, Vector3(0, sin(t * 1.3) * 0.05, 0) * wt)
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
		Gesture.VAULT:
			var ev := sin(u * PI)
			var swing := smoothstep(0.25, 0.75, u)
			_hip_off.y -= 0.1 * _s * ev
			_addq(CharMesh.HIPS, Vector3(0, 0, 0.3 * ev * (1.0 - swing * 2.0)))
			_layer(CharMesh.SPINE, Vector3(-0.35, 0, 0), ev)
			_layer(CharMesh.CHEST, Vector3(-0.25, 0, 0), ev)
			_layer(CharMesh.ULEG_R, Vector3(lerpf(1.55, 0.2, swing), 0, 0.15), ev)
			_layer(CharMesh.LLEG_R, Vector3(lerpf(-0.5, -0.9, swing), 0, 0), ev)
			_layer(CharMesh.ULEG_L, Vector3(lerpf(0.4, 1.1, swing), 0, -0.1), ev)
			_layer(CharMesh.LLEG_L, Vector3(lerpf(-1.9, -1.2, swing), 0, 0), ev)
			_arm(false, [Vector3(1.0, 0.0, -0.1), Vector3(0.25, 0, 0)], ev)
			_arm(true, [Vector3(lerpf(0.4, 0.9, swing), 0.0, -0.45), Vector3(0.5, 0, 0)], ev)
		Gesture.CLIMB when ledge_u >= 0.0:
			_ledge_pose(ledge_u)
		Gesture.CLIMB:
			var reach := 1.0 - smoothstep(0.0, 0.6, u)
			var push := smoothstep(0.2, 0.7, u)
			var ec := smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.85, 1.0, u))
			_hip_off.y -= 0.12 * _s * ec * push
			_layer(CharMesh.SPINE, Vector3(-0.4 * push, 0, 0), ec)
			_layer(CharMesh.CHEST, Vector3(-0.3 * push, 0, 0), ec)
			_layer(CharMesh.ULEG_R, Vector3(lerpf(0.4, 1.7, push), 0, 0.1), ec)
			_layer(CharMesh.LLEG_R, Vector3(lerpf(-0.4, -1.6, push), 0, 0), ec)
			_layer(CharMesh.ULEG_L, Vector3(0.2, 0, -0.05), ec)
			_layer(CharMesh.LLEG_L, Vector3(-0.3, 0, 0), ec)
			var arm_up := Vector3(lerpf(1.3, 2.9, reach), 0.0, -0.2)
			_arm(true, [arm_up, Vector3(lerpf(1.2, 0.2, reach), 0, 0)], ec)
			_arm(false, [arm_up, Vector3(lerpf(1.2, 0.2, reach), 0, 0)], ec)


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
				var carried := (i == CharMesh.HAND_L and _carry_l) or (i == CharMesh.HAND_R and _carry_r)
				if carried and not _entry_active and not _aim:
					var parent_basis := skel.global_basis * skel.get_bone_global_pose(CharMesh.PARENT[i]).basis
					var down := parent_basis.orthonormalized().inverse() * Vector3.DOWN
					_tq[i] = Quaternion(_tq[i] * Vector3.DOWN, down) * _tq[i]
				_spring(i, dt, wmul * (0.62 if carried else 1.0), steady if right else 0.0, 0.3 if carried else -1.0)
			else:
				_q[i] = _q[i].slerp(_tq[i], 1.0 - exp(-float(RATE[i]) * _rate_mul * dt))
			var dangles := (i == CharMesh.HAND_L and (_carry_l or look.bag and look.carry == CharLook.Carry.NONE)) or (i == CharMesh.HAND_R and _carry_r)
			if dangles and not _entry_active and not _aim:
				skel.set_bone_pose_rotation(i, _q[i] * Quaternion.from_euler(Vector3(_prop_p.x, 0.0, _prop_p.y * (-1.0 if i == CharMesh.HAND_R else 1.0))))
			else:
				skel.set_bone_pose_rotation(i, _q[i])
		_hips_cur = hips if _pose_snap else _hips_cur.lerp(hips, 1.0 - exp(-44.0 * _rate_mul * dt))
		skel.set_bone_pose_position(CharMesh.HIPS, _hips_cur)
		_pose_snap = false
		return
	_getup_t += dt
	var kneel_hips := _rest[CharMesh.HIPS] + Vector3(0, -0.42, 0.05) * _s
	var stage_hips := CharActions.stage_hips(_getup_up, _rest, _s)
	var t1 := CharActions.GETUP_1
	var t2 := t1 + CharActions.GETUP_2
	var p1 := smoothstep(0.0, 1.0, clampf(_getup_t / t1, 0.0, 1.0))
	var p2 := smoothstep(0.0, 1.0, clampf((_getup_t - t1) / CharActions.GETUP_2, 0.0, 1.0))
	var p3 := smoothstep(0.0, 1.0, clampf((_getup_t - t2) / CharActions.GETUP_3, 0.0, 1.0))
	for i in CharMesh.COUNT:
		var sq := Quaternion.from_euler(CharActions.stage_pose(_getup_up, i))
		var kq := Quaternion.from_euler(_kneel(i))
		var q: Quaternion
		if _getup_t < t1:
			q = _snap[i].slerp(sq, p1)
		elif _getup_t < t2:
			var pb := p2
			var raw := clampf((_getup_t - t1) / CharActions.GETUP_2, 0.0, 1.0)
			if i == CharMesh.LLEG_L or i == CharMesh.LLEG_R or i == CharMesh.FOOT_L or i == CharMesh.FOOT_R:
				pb = smoothstep(0.0, 0.6, raw)
			elif i == CharMesh.ULEG_L or i == CharMesh.ULEG_R:
				pb = smoothstep(0.4, 1.0, raw)
			q = sq.slerp(kq, pb)
		else:
			q = kq.slerp(_tq[i], p3)
		if i == CharMesh.HIPS and _getup_up and _getup_t >= t1 and _getup_t < t2 + CharActions.GETUP_3:
			var side := 0.35 * CharActions.hump(_getup_t, t1, t2 + 0.2) * (1.0 if get_instance_id() % 2 == 0 else -1.0)
			q = Quaternion.from_euler(Vector3(0, 0, side)) * q
		if i == CharMesh.SPINE or i == CharMesh.CHEST:
			var lean := sin(clampf((_getup_t - t1 * 0.5) / (t2 + CharActions.GETUP_3 - t1 * 0.5), 0.0, 1.0) * PI)
			q = Quaternion.from_euler(Vector3(0.22 * lean, 0, 0)) * q
		_q[i] = q
		skel.set_bone_pose_rotation(i, q)
	var hp: Vector3
	if _getup_t < t1:
		hp = _snap_hips.lerp(stage_hips, p1)
	elif _getup_t < t2:
		hp = stage_hips.lerp(kneel_hips, p2)
	else:
		hp = kneel_hips.lerp(hips, p3)
	hp.x += 0.03 * _s * CharActions.hump(_getup_t, t1, t2 + CharActions.GETUP_3) * (1.0 if get_instance_id() % 2 == 0 else -1.0)
	skel.set_bone_pose_position(CharMesh.HIPS, hp)
	var arms_free := _getup_up and _getup_t >= t1
	var plant := p1 * (1.0 - p3)
	skel.set_bone_pose_position(CharMesh.HIPS, hp)
	if plant > 0.0:
		hp.y += (0.03 - _lowest_bone(arms_free)) * plant
		skel.set_bone_pose_position(CharMesh.HIPS, hp)
	var lowest := _lowest_bone(arms_free)
	if lowest < 0.02:
		hp.y += 0.02 - lowest
		skel.set_bone_pose_position(CharMesh.HIPS, hp)
	_hips_cur = hp
	_pose_snap = false
	if _getup_t >= t2 + CharActions.GETUP_3:
		_getup_t = -1.0
		for i in CharMesh.COUNT:
			_av[i] = Vector3.ZERO
		_down = false
		_has_prev = false
		got_up.emit()


func _lowest_bone(skip_limbs: bool) -> float:
	var lowest := INF
	for i in CharMesh.COUNT:
		if skip_limbs and _is_arm_bone(i):
			continue
		lowest = minf(lowest, skel.get_bone_global_pose(i).origin.y)
	return lowest


static func _is_arm_bone(i: int) -> bool:
	return (i >= CharMesh.CLAV_L and i <= CharMesh.HAND_L) or (i >= CharMesh.CLAV_R and i <= CharMesh.HAND_R)


func _spring(i: int, dt: float, wmul: float, zmin: float, zset := -1.0) -> void:
	var w := float(FREQ[i]) * wmul
	var z := clampf(maxf(float(ZETA[i]) if zset < 0.0 else zset, zmin), 0.05, 0.98)
	var goal := _tq[i]
	var gap := _q[i] * goal.inverse()
	if gap.w < 0.0:
		gap = -gap
	var e := Vector3(gap.x, gap.y, gap.z)
	var half := e.length()
	e *= 2.0 if half < 1e-7 else 2.0 * atan2(half, gap.w) / half
	var v := _av[i] + _kick[i] * dt
	var wd := w * sqrt(1.0 - z * z)
	var ex := exp(-z * w * dt)
	var c := cos(wd * dt)
	var sn := sin(wd * dt) / wd
	var e1 := (e * c + (v + e * (z * w)) * sn) * ex
	var v1 := (v * c - (e * (w * w) + v * (z * w)) * sn) * ex
	var turn := e1.length()
	if turn > 2.6:
		e1 *= 2.6 / turn
		turn = 2.6
		v1 = Vector3.ZERO
	_av[i] = v1.limit_length(40.0)
	_q[i] = goal if turn < 1e-7 else (Quaternion(e1 / turn, turn) * goal).normalized()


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
