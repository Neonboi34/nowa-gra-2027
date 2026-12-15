class_name Pedestrian
extends Node3D

enum State { WALK, DODGE, FLEE, DOWN, CALL, KNOCKED }
enum Mode { MOVE, WAIT, IDLE, WORK, SEEK, SIT, CHAT }
enum Work { NONE, SWEEP, LITTER }

const NO_SEAT := Vector3i(2147483647, 0, 0)
const VEST_SWEEP := Color(0.95, 0.42, 0.04)
const VEST_LITTER := Color(0.86, 0.9, 0.12)

const JACKETS := [
	Color(0.22, 0.26, 0.32), Color(0.45, 0.16, 0.14), Color(0.2, 0.34, 0.24), Color(0.52, 0.46, 0.36),
	Color(0.15, 0.15, 0.17), Color(0.6, 0.58, 0.55), Color(0.3, 0.22, 0.38), Color(0.62, 0.46, 0.16),
	Color(0.18, 0.3, 0.48), Color(0.55, 0.3, 0.32),
]

var manager: PedestrianManager
var state := State.WALK
var mode := Mode.MOVE
var path := PackedVector2Array()
var path_d := 0.0
var path_len := 0.0
var steps := PackedInt32Array()
var step_i := -1
var goal := -1
var node := -1
var step_end := -1
var cur_edge := -1
var cur_kind := 0
var speed := 1.3
var keep := 0.45
var stroller := false
var cap := INF
var nudge := Vector2.ZERO
var nudge_target := Vector2.ZERO
var wait_t := 0.0
var plan_pending := false
var timer := 0.0
var down_time := 0.0
var hp := 40.0
var called := false
var call_sev := 0.0
var lat := 0.0
var lat_target := 0.0

var body: CharBody
var _surface := WorldChunk.SurfaceCache.new()
var adopt_body: CharBody
var sight_hidden := false
var sight_acc := 0.0
var sight_n := 0
var _puddle: MeshInstance3D
var _away := Vector2.ZERO
var _phone: Label3D
var _threat := Vector2.ZERO
var _run_dir := Vector2.ZERO
var _run_spd := 0.0
var _loco := CharLoco.npc()
var _steer_t := 0.0
var _steer_side := 1.0
var _away_goal := Vector2.ZERO
var _speed_k := 1.0
var _rng := RandomNumberGenerator.new()
var _pos := Vector2.ZERO
var _dir := Vector2.UP
var _seg := 0
var _seg_d := 0.0
var _hurry := 1.0
var _check_t := 0.0
var _look_t := 0.0
var _look_side := -1.0
var _anchor := Vector2.ZERO
var _wstate := WaterState.DRY
var _water_k := 1.0
var _idle_phone := false
var _road_exit := Vector2.INF
var work := Work.NONE
var _work_prop: Node3D
var _work_bag: Node3D
var _work_in := 0.0
var _working := false
var _seat_key := NO_SEAT
var _seat_at := Vector2.ZERO
var _seat_yaw := 0.0
var _rising := false
var _sit_t := 0.0
var _soc_t := 0.0
var _chat_c := Vector2.ZERO


func _ready() -> void:
	add_to_group("traffic_obstacles")
	add_to_group("pedestrians")
	_rng.randomize()
	if adopt_body != null and is_instance_valid(adopt_body):
		body = adopt_body
	else:
		body = CharBody.new()
		var pooled: CharLook = null
		if work != Work.NONE:
			pooled = LookPool.take(LookPool.Mode.TINTED, vest_color(work))
			if pooled == null:
				work = Work.NONE
			else:
				pooled.arms = CharLook.Arms.FREE
		if pooled == null:
			pooled = LookPool.take(LookPool.Mode.RANDOM)
		body.setup(pooled if pooled else CharLook.random(_rng))
		add_child(body)
	body.settled.connect(_on_settled)
	body.got_up.connect(_on_got_up)
	_speed_k = (1.0 - maxf(body.look.age - 0.55, 0.0) * 0.9) * (0.92 + body.look.energy * 0.08) * body.look.pace
	if body.look.arms == CharLook.Arms.TEXTING:
		_speed_k *= 0.85
	keep = _rng.randf_range(0.3, 0.55)
	if work != Work.NONE:
		_equip()


static func vest_color(w: Work) -> Color:
	return VEST_SWEEP if w == Work.SWEEP else VEST_LITTER


func _carry_gesture() -> CharBody.Gesture:
	return CharBody.Gesture.BROOM_CARRY if work == Work.SWEEP else CharBody.Gesture.GRAB_CARRY


func _work_gesture() -> CharBody.Gesture:
	return CharBody.Gesture.SWEEP if work == Work.SWEEP else CharBody.Gesture.PICKUP


func _equip() -> void:
	if work == Work.SWEEP:
		_work_prop = WorkProps.broom()
	else:
		_work_prop = WorkProps.grabber()
		_work_bag = WorkProps.bag()
		body.hand_l().add_child(_work_bag)
	body.hand_r().add_child(_work_prop)
	body.hold(_carry_gesture())
	_work_in = _rng.randf_range(4.0, 12.0)


func _begin_work(duration: float) -> void:
	_working = true
	body.hold(_work_gesture())
	wait_t = duration


func _stop_work() -> void:
	_working = false
	_work_in = _rng.randf_range(7.0, 16.0)
	if work != Work.NONE:
		body.hold(_carry_gesture())


func _drop_tool() -> void:
	_working = false
	if work == Work.NONE:
		return
	work = Work.NONE
	body.stop_gesture()
	var yaw := _rng.randf() * TAU
	for item: Node3D in [_work_prop, _work_bag]:
		if item == null or not is_instance_valid(item):
			continue
		var at := Terrain.at2(pos2() + Vector2.from_angle(yaw) * 0.5) + Vector3.UP * 0.1
		item.get_parent().remove_child(item)
		_land.call_deferred(item, at, yaw)
	_work_prop = null
	_work_bag = null


func _land(item: Node3D, at: Vector3, yaw: float) -> void:
	if not is_instance_valid(manager):
		item.queue_free()
		return
	manager.add_child(item)
	item.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * CharLook.VIS), at)
	item.get_tree().create_timer(30.0).timeout.connect(item.queue_free)


func pos2() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func walk_speed() -> float:
	return speed * _speed_k


func heading() -> Vector2:
	return _dir


func moving() -> bool:
	return state == State.WALK and mode == Mode.MOVE


func path_mult() -> float:
	return 0.55 if stroller else 0.85


func path_point(d: float) -> Array:
	var acc := 0.0
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var ln := a.distance_to(b)
		if acc + ln >= d or i == path.size() - 2:
			var t := clampf((d - acc) / maxf(ln, 0.001), 0.0, 1.0)
			return [a.lerp(b, t), (b - a) / maxf(ln, 0.001)]
		acc += ln
	return [pos2(), Vector2.ZERO]


func start_lead(lead: PackedVector2Array, kind: int, end_node: int) -> void:
	_pos = pos2()
	lat = 0.0
	lat_target = 0.0
	nudge = Vector2.ZERO
	steps = PackedInt32Array()
	step_i = -1
	node = -1
	step_end = end_node
	cur_edge = -1
	cur_kind = kind
	_hurry = 1.0
	_end_idle()
	if lead.size() < 2:
		path = PackedVector2Array()
		path_len = 0.0
		mode = Mode.IDLE
		wait_t = 0.0
		_anchor = _pos
		node = end_node
		return
	_set_line(lead, RoadNetwork.line_length(lead))
	mode = Mode.MOVE


func set_route(st: PackedInt32Array, g: int) -> void:
	plan_pending = false
	steps = st
	step_i = -1
	goal = g
	if state == State.WALK and mode == Mode.IDLE and wait_t <= 0.0:
		_next_step()


func clear_route() -> void:
	path = PackedVector2Array()
	path_len = 0.0
	steps = PackedInt32Array()
	step_i = -1
	plan_pending = false
	node = -1
	step_end = -1
	mode = Mode.IDLE
	wait_t = 0.0
	_pos = pos2()
	_anchor = _pos


func _set_line(p: PackedVector2Array, ln: float) -> void:
	path = p
	path_len = ln
	path_d = 0.0
	_seg = 0
	_seg_d = 0.0
	if p.size() >= 2:
		_dir = (p[1] - p[0]).normalized()


func _advance(d: float) -> Vector2:
	var n := path.size()
	while _seg < n - 2:
		var ln := path[_seg].distance_to(path[_seg + 1])
		if _seg_d + ln >= d:
			break
		_seg_d += ln
		_seg += 1
	var a := path[_seg]
	var b := path[_seg + 1]
	var sl := a.distance_to(b)
	if sl > 0.001:
		_dir = (b - a) / sl
	return a.lerp(b, clampf((d - _seg_d) / maxf(sl, 0.001), 0.0, 1.0))


func _next_step() -> void:
	if step_end >= 0:
		node = step_end
	step_i += 1
	if step_i >= steps.size():
		_arrive()
		return
	var net := manager.net
	var st := steps[step_i]
	cur_edge = st >> 1
	cur_kind = net.e_kind[cur_edge]
	node = net.step_from(st)
	step_end = net.step_to(st)
	_set_line(net.step_points(st), net.e_len[cur_edge])
	_hurry = 1.0
	if cur_kind == PedNetwork.CROSSING:
		mode = Mode.WAIT
		wait_t = 0.0
		_check_t = _rng.randf_range(0.15, 0.6) + body.look.age * 0.4
		_look_t = 0.0
		_look_side = -1.0
	else:
		mode = Mode.MOVE


func _arrive() -> void:
	mode = Mode.IDLE
	_anchor = _pos
	steps = PackedInt32Array()
	step_i = -1
	if plan_pending:
		wait_t = 0.0
		return
	if goal >= 0 and node >= 0 and node != goal:
		wait_t = 0.0
		manager.request_plan(self, true)
		return
	goal = -1
	if _rng.randf() < 0.45:
		wait_t = 0.0
		manager.request_plan(self, false)
		return
	wait_t = _rng.randf_range(2.5, 8.0) * (1.8 if stroller else 1.0)
	if work != Work.NONE:
		_begin_work(_rng.randf_range(5.0, 11.0))
		return
	if not stroller and manager.try_bench(self):
		return
	var roll := _rng.randf()
	if roll < 0.3:
		body.play(CharBody.Gesture.LOOK_AROUND)
	elif roll < 0.5 and body.look.arms == CharLook.Arms.FREE:
		body.hold(CharBody.Gesture.PHONE)
		_idle_phone = true
	elif roll < 0.62:
		body.play(CharBody.Gesture.WATCH)


func go_sit(key: Vector3i, at: Vector2, yaw: float) -> void:
	_end_idle()
	_seat_key = key
	_seat_at = at
	_seat_yaw = yaw
	_rising = false
	_pos = pos2()
	path = PackedVector2Array()
	path_len = 0.0
	steps = PackedInt32Array()
	step_i = -1
	goal = -1
	mode = Mode.SEEK
	wait_t = 25.0


func start_chat(centre: Vector2, duration: float) -> void:
	_chat_c = centre
	_pos = pos2()
	_anchor = _pos
	mode = Mode.CHAT
	wait_t = duration
	_soc_t = _rng.randf_range(0.0, 2.0)
	var d := centre - _pos
	if d.length_squared() > 0.0025:
		rotation.y = atan2(-d.x, -d.y)


func _end_social() -> void:
	if mode == Mode.SIT:
		body.stop_gesture(CharBody.Gesture.SIT)
	elif mode == Mode.CHAT:
		body.stop_gesture(CharBody.Gesture.TALK)
		body.clear_look()
	elif mode != Mode.SEEK:
		return
	if _seat_key != NO_SEAT:
		manager.release_seat(_seat_key)
		_seat_key = NO_SEAT
	mode = Mode.IDLE
	wait_t = 0.0
	_anchor = pos2()


func _end_idle() -> void:
	_end_social()
	if _working:
		_stop_work()
	if _idle_phone:
		_idle_phone = false
		body.stop_gesture(CharBody.Gesture.PHONE)


func knock(by: Vehicle, impact_v: Vector2) -> void:
	if state == State.DOWN or state == State.KNOCKED:
		return
	var away := (pos2() - Vector2(by.global_position.x, by.global_position.z)).normalized()
	var spd := impact_v.length()
	var push := Vector3(impact_v.x, 0, impact_v.y) * 1.05 + Vector3(away.x, 0, away.y) * 1.5
	var lift := 1.2 + spd * 0.22
	if by.driver is Player:
		Wanted.crime_at(0.6, global_position)
	_threat = Vector2(by.global_position.x, by.global_position.z)
	hp -= spd * 3.5
	if spd < 7.0 and hp > 0.0:
		_close_phone()
		state = State.KNOCKED
		body.ragdoll(push * 0.85, 0.5, lift, false, _rng.randf_range(1.4, 3.0), by)
		CharEvents.emit(global_position, 20.0, CharEvents.Kind.SCREAM, 0.8)
		return
	_go_down(push, 0.5, lift, by)


func thrown(push: Vector3, dv: float, by: PhysicsBody3D) -> void:
	if body.get_parent() != self:
		body.reparent(self, true)
	_threat = pos2() - Vector2(push.x, push.z)
	hp -= dv * 3.5
	var lift := 1.0
	if dv > 11.0 or hp <= 0.0:
		_go_down(push, 0.8, lift, by)
	else:
		_close_phone()
		state = State.KNOCKED
		body.ragdoll(push, 0.8, lift, false, _rng.randf_range(1.6, 3.2), by)
		CharEvents.emit(global_position, 20.0, CharEvents.Kind.SCREAM, 0.8)
	body.transform = Transform3D.IDENTITY


func take_damage(amount: float, info: Dictionary) -> void:
	if state == State.DOWN:
		return
	hp -= amount
	var src: Variant = info.get("source")
	var by_player := src is Player
	var from: Vector3 = info.get("from", global_position)
	var kind := String(info.get("kind", ""))
	if hp <= 0.0:
		var push: Vector3 = info.get("push", Vector3.ZERO)
		var lift := 4.5 if kind == "explosion" else (0.6 if kind == "melee" else 0.2)
		_go_down(push * 1.2, 1.2 if kind == "bullet" else 1.0, lift)
		Sfx.play_at("splat", global_position, -6.0)
		if Combat.inst and by_player:
			Combat.inst.kills += 1
		if by_player:
			Wanted.crime_at(1.0, global_position)
		return
	if by_player:
		Wanted.crime_at(0.4, global_position)
	if state == State.KNOCKED:
		return
	if kind == "melee":
		var impulse: Vector3 = info.get("push", Vector3.ZERO)
		_threat = Vector2(from.x, from.z)
		if impulse.length() >= 6.0 or hp < 10.0:
			_close_phone()
			state = State.KNOCKED
			body.ragdoll(impulse, 0.9, 0.65, false, 1.1)
			return
		_close_phone()
		_run_dir = Vector2(impulse.x, impulse.z).normalized()
		_run_spd = impulse.length()
		_steer_t = 0.15
		_away_goal = _run_dir
	body.flinch(from, clampf(amount / 25.0, 0.3, 1.0))
	panic(Vector2(from.x, from.z), 7.0)


func start_call(sev: float) -> void:
	if state == State.DOWN or state == State.KNOCKED or called:
		return
	called = true
	call_sev = sev
	state = State.CALL
	timer = 4.0
	_phone = Label3D.new()
	_phone.text = "Calling the police..."
	_phone.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_phone.pixel_size = 0.01
	_phone.font_size = 38
	_phone.outline_size = 10
	_phone.modulate = Color(0.85, 0.9, 1.0)
	_phone.position = Vector3(0, 3.2, -1.0)
	_phone.no_depth_test = true
	Hud.tag_label(_phone)
	add_child(_phone)
	body.hold(CharBody.Gesture.PHONE)


func _close_phone() -> void:
	_drop_tool()
	_end_social()
	_idle_phone = false
	if _phone:
		_phone.queue_free()
		_phone = null
	body.stop_gesture(CharBody.Gesture.PHONE)


func _go_down(push: Vector3, hit_y := 1.0, lift := 0.0, ignore: PhysicsBody3D = null) -> void:
	state = State.DOWN
	_close_phone()
	remove_from_group("traffic_obstacles")
	down_time = 0.0
	if Pickups.inst and randf() < 0.35:
		Pickups.inst.drop_cash(global_position, randi_range(5, 40))
	body.ragdoll(push, hit_y, lift, true, 0.0, ignore)
	CharEvents.emit(global_position, 24.0, CharEvents.Kind.SCREAM, 1.0)


func _on_settled() -> void:
	global_position = Terrain.at(body.ground_pos())
	if state == State.DOWN and _puddle == null:
		down_time = 0.0
		_puddle = Combat.make_puddle()
		add_child(_puddle)


func _exit_tree() -> void:
	if _seat_key != NO_SEAT and is_instance_valid(manager):
		manager.release_seat(_seat_key)
		_seat_key = NO_SEAT


func _on_got_up() -> void:
	if state != State.KNOCKED:
		return
	state = State.WALK
	if body.look.nervous < 0.35 and _rng.randf() < 0.6:
		body.play(CharBody.Gesture.FIST)
		body.look_at_point(Vector3(_threat.x, global_position.y + 1.0, _threat.y), 1.6)
	panic(_threat, 6.0)


func panic(from: Vector2, duration: float) -> void:
	if state == State.DOWN or state == State.CALL or state == State.KNOCKED:
		return
	_end_idle()
	_drop_tool()
	if state != State.FLEE:
		body.look_at_point(Vector3(from.x, global_position.y + 1.2, from.y), 0.7)
		if _rng.randf() < 0.25 + body.look.nervous * 0.45:
			body.play(CharBody.Gesture.COVER_HEAD, _rng.randf_range(0.8, 1.8))
	state = State.FLEE
	timer = duration
	_away = (pos2() - from).normalized()
	if _away.length() < 0.1:
		_away = Vector2.from_angle(randf() * TAU)


func crossing() -> bool:
	return state == State.WALK and mode == Mode.MOVE and cur_edge >= 0 and cur_kind == PedNetwork.CROSSING


func recovering_road() -> bool:
	return _road_exit != Vector2.INF or manager.on_road(pos2())


func tick(delta: float) -> void:
	if state != State.DOWN and state != State.KNOCKED and not crossing() and _recover_road(delta):
		_snap_feet(delta)
		return
	match state:
		State.DOWN:
			_tick_down(delta)
			return
		State.KNOCKED:
			if body.is_ragdoll():
				global_position = Terrain.at(body.ground_pos())
			return
		State.FLEE:
			body.set_mood(1.0, 0.0, 0.0)
			_tick_escape(delta)
		State.DODGE:
			body.set_mood(0.55, 0.1, 0.0)
			_tick_escape(delta)
		State.CALL:
			body.set_mood(0.35, 0.2, 0.0)
			_tick_call(delta)
		_:
			body.set_mood(0.0, 0.0, body.look.friendly * 0.4 - 0.1)
			_tick_walk(delta)

	_snap_feet(delta)


func _snap_feet(delta: float) -> void:
	var p := global_position
	var was_swimming := _wstate == WaterState.SWIM
	_wstate = WaterState.char_state(WaterState.depth_at(p.x, p.z), _wstate)
	var snap := was_swimming != (_wstate == WaterState.SWIM)
	global_position.y = WaterState.foot_y(p, _wstate, _surface, 0.0 if snap else delta)


func separate_from(p: Vector2, min_d: float) -> void:
	if mode == Mode.SIT:
		return
	var cur := pos2()
	var rel := cur - p
	var d2 := rel.length_squared()
	if d2 >= min_d * min_d:
		return
	var dir := rel / sqrt(d2) if d2 > 0.0001 else Vector2(-_dir.y, _dir.x)
	var out := p + dir * min_d
	if manager.on_road(out) and not crossing():
		return
	if state == State.WALK:
		_pos = out
	global_position = Vector3(out.x, global_position.y, out.y)


func _recover_road(delta: float) -> bool:
	var current := pos2()
	if not manager.on_road(current):
		if _road_exit != Vector2.INF:
			_road_exit = Vector2.INF
			if state == State.WALK:
				manager.rejoin(self)
		return false
	if _road_exit == Vector2.INF or current.distance_squared_to(_road_exit) < 0.01:
		_road_exit = manager.road_exit(current)
	_pos = current.move_toward(_road_exit, 6.0 * delta)
	global_position = Vector3(_pos.x, global_position.y, _pos.y)
	_face((_pos - current).normalized(), delta)
	return true


func _tick_walk(delta: float) -> void:
	nudge = nudge.move_toward(nudge_target, 1.6 * delta)
	match mode:
		Mode.IDLE:
			_tick_idle(delta)
		Mode.WAIT:
			_tick_wait(delta)
		Mode.WORK:
			_tick_work(delta)
		Mode.SEEK:
			_tick_seek(delta)
		Mode.SIT:
			_tick_sit(delta)
		Mode.CHAT:
			_tick_chat(delta)
		_:
			_tick_move(delta)


func _tick_move(delta: float) -> void:
	if path.size() < 2:
		return
	var crossing_now := crossing()
	if work != Work.NONE and not crossing_now and path_len - path_d > 4.0:
		_work_in -= delta
		if _work_in <= 0.0:
			_anchor = _pos
			mode = Mode.WORK
			_begin_work(_rng.randf_range(4.0, 9.0))
			return
	var spd := walk_speed() * _hurry if crossing_now else minf(walk_speed(), cap)
	path_d = minf(path_d + spd * delta, path_len)
	if path_d >= path_len and _pos.distance_to(path[-1]) <= 0.2:
		_next_step()
		return
	var p := _advance(path_d)
	if crossing_now or path_d >= path_len:
		_move_to(p, 12.0, delta, true)
		return
	lat = move_toward(lat, lat_target, 1.6 * delta)
	var tgt := p + Vector2(-_dir.y, _dir.x) * (keep + lat) + nudge
	if manager.on_road(tgt):
		tgt = p
	_move_to(tgt, 7.0, delta, true)


func _tick_wait(delta: float) -> void:
	wait_t += delta
	var a := path[0]
	var cross := (path[path.size() - 1] - a).normalized()
	_move_to(a, 7.0, delta, false)
	_face(cross, delta)
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = _rng.randf_range(0.9, 1.6)
		var road := Vector2(-cross.y, cross.x) * _look_side
		_look_side = -_look_side
		body.look_at_point(Vector3(a.x + road.x * 9.0 + cross.x * 2.0, global_position.y + 1.0, a.y + road.y * 9.0 + cross.y * 2.0), 1.0)
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = 0.3
	var go := manager.crossing_go(self)
	if go > 0.0 and _pos.distance_to(a) <= 0.2:
		_hurry = go
		mode = Mode.MOVE
	elif wait_t > 45.0:
		mode = Mode.IDLE
		wait_t = 0.0
		_anchor = _pos
		step_end = node
		manager.request_plan(self, true, cur_edge)


func _tick_work(delta: float) -> void:
	_move_to(_anchor + nudge, 5.0, delta, false)
	wait_t -= delta
	if wait_t <= 0.0:
		wait_t = 0.0
		_stop_work()
		mode = Mode.MOVE


func _tick_seek(delta: float) -> void:
	wait_t -= delta
	if wait_t <= 0.0:
		_end_social()
		manager.rejoin(self)
		return
	var next := _pos.move_toward(_seat_at, walk_speed() * 0.8 * delta)
	if manager.on_road(next):
		_end_social()
		manager.rejoin(self)
		return
	var mv := next - _pos
	_pos = next
	global_position = Vector3(_pos.x, global_position.y, _pos.y)
	if mv.length_squared() > 0.000004:
		_face(mv.normalized(), delta)
	if _pos.distance_to(_seat_at) < 0.03:
		mode = Mode.SIT
		_sit_t = _rng.randf_range(15.0, 60.0)
		_soc_t = _rng.randf_range(1.0, 3.0)
		body.hold(CharBody.Gesture.SIT)


func _tick_sit(delta: float) -> void:
	var k := 1.0 - exp(-6.0 * delta)
	_pos = _pos.lerp(_seat_at, k)
	global_position = Vector3(_pos.x, global_position.y, _pos.y)
	rotation.y = lerp_angle(rotation.y, _seat_yaw, k)
	_sit_t -= delta
	if _rising:
		if _sit_t <= 0.0:
			_end_social()
			manager.rejoin(self)
		return
	if _sit_t <= 0.0:
		_rising = true
		_sit_t = 0.5
		body.stop_gesture(CharBody.Gesture.SIT)
		return
	_soc_t -= delta
	if _soc_t <= 0.0:
		_soc_t = _rng.randf_range(3.0, 8.0)
		var fwd := Vector2(-sin(_seat_yaw), -cos(_seat_yaw))
		var side := Vector2(cos(_seat_yaw), -sin(_seat_yaw))
		var at := _pos + fwd * _rng.randf_range(2.0, 8.0) + side * _rng.randf_range(-5.0, 5.0)
		var h := 0.6 if _rng.randf() < 0.3 else 1.4
		body.look_at_point(Vector3(at.x, global_position.y + h, at.y), _soc_t)


func _tick_chat(delta: float) -> void:
	_move_to(_anchor + nudge, 5.0, delta, false)
	wait_t -= delta
	if wait_t <= 0.0:
		_end_social()
		manager.rejoin(self)
		return
	var d := _chat_c - _pos
	if d.length_squared() > 0.0025:
		_face(d.normalized(), delta)
	_soc_t -= delta
	if _soc_t > 0.0:
		return
	_soc_t = _rng.randf_range(1.5, 4.0)
	var r := _rng.randf()
	if r < 0.5:
		body.play(CharBody.Gesture.TALK, _rng.randf_range(1.5, 3.5))
	elif r < 0.68:
		body.play(CharBody.Gesture.NOD)
	elif r < 0.8:
		body.play(CharBody.Gesture.SHRUG)
	elif r < 0.9:
		body.play(CharBody.Gesture.NOD, 1.8)
	body.look_at_point(Vector3(_chat_c.x, global_position.y + 1.5, _chat_c.y), 2.5)


func _tick_idle(delta: float) -> void:
	_move_to(_anchor + nudge, 5.0, delta, false)
	if wait_t <= 0.0:
		return
	wait_t -= delta
	if wait_t <= 0.0:
		wait_t = 0.0
		_end_idle()
		manager.request_plan(self, false)


func _move_to(tgt: Vector2, rate: float, delta: float, face_motion: bool) -> void:
	var prev := _pos
	var next := _pos.lerp(tgt, 1.0 - exp(-rate * delta))
	if not crossing() and manager.on_road(next):
		return
	_pos = next
	global_position = Vector3(_pos.x, global_position.y, _pos.y)
	if face_motion:
		var mv := _pos - prev
		if mv.length_squared() > 0.000004:
			_face(mv.normalized(), delta)


func _face(dir: Vector2, delta: float) -> void:
	_turn_to(atan2(-dir.x, -dir.y), delta)


func _turn_to(yaw: float, delta: float) -> void:
	_loco.heading = rotation.y
	_loco.turn_toward(yaw, body.velocity().length(), delta)
	rotation.y = _loco.heading


func _tick_escape(delta: float) -> void:
	timer -= delta
	if Terrain.has_water():
		_wstate = WaterState.char_state(Terrain.water_depth(global_position.x, global_position.z), _wstate)
		_water_k = WaterState.speed_k(_wstate, 5.2)
	else:
		_water_k = 1.0
	var top := (5.2 if state == State.FLEE else 4.2) * (1.0 - maxf(body.look.age - 0.6, 0.0) * 1.2)
	_run_spd = move_toward(_run_spd, top, 7.0 * delta)
	_steer_t -= delta
	if _steer_t <= 0.0 or _run_dir == Vector2.ZERO:
		_steer_t = 0.12
		var want := _free_dir(_away, 3.0)
		if _run_dir == Vector2.ZERO:
			_run_dir = want
		_away_goal = want
	_run_dir = _run_dir.rotated(clampf(_run_dir.angle_to(_away_goal), -7.0 * delta, 7.0 * delta)).normalized()
	var step := _run_dir * _run_spd * delta
	if _ray_hit(pos2(), pos2() + _run_dir * (step.length() + 0.45)):
		_run_spd *= 0.3
		_steer_t = 0.0
	else:
		var next := pos2() + step * _water_k
		if manager.on_road(next):
			_away = next.direction_to(manager.road_exit(next))
			_steer_t = 0.0
		else:
			global_position.x = next.x
			global_position.z = next.y
	_turn_to(atan2(-_run_dir.x, -_run_dir.y), delta)
	if timer <= 0.0:
		_run_dir = Vector2.ZERO
		_run_spd = 0.0
		state = State.WALK
		manager.rejoin(self)


func ray_hit(a: Vector2, b: Vector2) -> bool:
	return _ray_hit(a, b)


func _ray_hit(a: Vector2, b: Vector2) -> bool:
	var space := get_world_3d().direct_space_state
	var y := global_position.y + 0.9
	var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), 1 | 2)
	return not space.intersect_ray(q).is_empty()


func _dir_blocked(p: Vector2, d: Vector2, dist: float) -> bool:
	if _wstate != WaterState.SWIM and Terrain.has_water():
		var e := p + d * dist
		if Terrain.water_depth(e.x, e.y) > WaterState.SWIM_IN:
			return true
	return _ray_hit(p, p + d * dist)


func _free_dir(want: Vector2, dist: float) -> Vector2:
	var p := pos2()
	if want.length() < 0.1:
		want = Vector2.from_angle(_rng.randf() * TAU)
	want = want.normalized()
	if not _dir_blocked(p, want, dist):
		return want
	for a in [0.45, 0.9, 1.35, 1.8, 2.3, 2.8]:
		for sgn in [_steer_side, -_steer_side]:
			var d := want.rotated(a * sgn)
			if not _dir_blocked(p, d, dist):
				_steer_side = sgn
				return d
	return -want


func _tick_call(delta: float) -> void:
	timer -= delta
	if Combat.inst and Combat.inst.player:
		var pp := Combat.inst.player.global_position
		var d := Vector2(pp.x - global_position.x, pp.z - global_position.z)
		if d.length() > 0.1:
			_turn_to(atan2(-d.x, -d.y), delta)
		body.look_at_node(Combat.inst.player, 0.5)
	if timer <= 0.0:
		_close_phone()
		if Wanted.inst:
			Wanted.inst.report(call_sev, global_position)
		state = State.WALK
		manager.rejoin(self)


func dodge(away: Vector2, t: float) -> void:
	if state == State.DOWN or state == State.FLEE or state == State.CALL or state == State.KNOCKED:
		return
	if state != State.DODGE:
		body.flinch(global_position - Vector3(away.x, 0, away.y), 0.35)
	_end_idle()
	state = State.DODGE
	_away = away
	timer = t


func _tick_down(delta: float) -> void:
	down_time += delta
	if body.is_ragdoll():
		global_position = Terrain.at(body.ground_pos())
	if _puddle:
		_puddle.scale = Vector3.ONE * minf(0.2 + down_time * 0.3, 1.8)
