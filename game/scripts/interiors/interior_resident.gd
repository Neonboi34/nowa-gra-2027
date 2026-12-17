class_name InteriorResident
extends Pedestrian

enum Role { RESIDENT, KEEPER, CUSTOMER }
enum RMode { IDLE, WANDER, SIT, FLEE, COWER, HANDS_UP, LEAVE }

const SIGHT := 10.0
const THREAT_RANGE := 9.0
const LOOK_RANGE := 6.5
const SCAN_PERIOD := 0.15
const FLEE_MULT := 1.9
const STUCK_LIMIT := 1.2
const ALARM_KINDS := [CharEvents.Kind.GUNSHOT, CharEvents.Kind.EXPLOSION, CharEvents.Kind.FIGHT, CharEvents.Kind.HIT, CharEvents.Kind.SCREAM]

var r_layout: InteriorLayout
var r_scene: InteriorScene
var r_player: Player
var r_role := Role.RESIDENT
var r_mode := RMode.IDLE
var r_room := 0
var r_l := Vector2.ZERO
var r_yaw := 0.0
var r_seat := false
var r_seat_type := ""
var r_lift := 0.0
var r_lie := false
var r_out := false
var r_seat_lift := 0.0
var r_seat_pos := Vector2.ZERO
var r_route: Array[Vector2] = []
var r_target := Vector2.INF
var r_t := 0.0
var r_scan := 0.0
var r_serial := 0
var r_hold := 0.0
var r_stuck := 0.0
var r_say_t := 0.0
var r_say_cd := 0.0
var r_label: Label3D
var r_seen_player := false
var r_remember := false


func begin(info: Dictionary, l: InteriorLayout, sc: InteriorScene, pl: Player) -> void:
	r_layout = l
	r_scene = sc
	r_player = pl
	r_role = Role.KEEPER if info["role"] == "keeper" else (Role.CUSTOMER if info["role"] == "customer" else Role.RESIDENT)
	r_room = info["room"]
	r_l = info["pos"]
	r_yaw = info["yaw"]
	r_seat = info["seat"]
	r_seat_type = String(info.get("seat_type", ""))
	r_seat_pos = r_l
	reseed(int(info["seed"]))
	speed = _rng.randf_range(1.0, 1.35)
	position = Vector3(r_l.x, 0.0, r_l.y)
	rotation.y = r_yaw
	r_serial = CharEvents.serial
	r_remember = InteriorState.alarmed.has(l.hs)
	r_t = _rng.randf_range(2.0, 9.0)
	r_out = bool(info.get("out", false))
	r_lift = float(info.get("lift", 0.0))
	r_lie = bool(info.get("lie", false))
	if r_lie:
		r_mode = RMode.SIT
		r_t = 1.0e9
		_lie_pose(true)
	elif r_seat:
		r_mode = RMode.SIT
		body.hold(CharBody.Gesture.SIT)
		body.position.y = r_lift
		r_t = _rng.randf_range(30.0, 110.0)
	elif r_remember and r_role != Role.KEEPER:
		_start_cower(40.0)
	else:
		r_mode = RMode.IDLE


func begin_arrival() -> void:
	_pick_wander()
	if r_mode != RMode.WANDER:
		r_mode = RMode.IDLE


func local2() -> Vector2:
	return r_l


func is_alive() -> bool:
	return state != State.DOWN


func _say(text: String, time := 3.0) -> void:
	if r_say_cd > 0.0:
		return
	r_say_cd = 12.0
	if r_label == null:
		r_label = Label3D.new()
		r_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		r_label.pixel_size = 0.01
		r_label.font_size = 36
		r_label.outline_size = 10
		r_label.modulate = Color(1.0, 0.95, 0.8)
		r_label.position = Vector3(0, 3.3, 0)
		r_label.no_depth_test = true
		Hud.tag_label(r_label)
		add_child(r_label)
	r_label.text = text
	r_label.visible = true
	r_say_t = time


func _physics_process(delta: float) -> void:
	if r_layout == null or r_scene == null or not is_instance_valid(r_player):
		return
	r_say_cd = maxf(r_say_cd - delta, 0.0)
	if r_say_t > 0.0:
		r_say_t -= delta
		if r_say_t <= 0.0 and r_label != null:
			r_label.visible = false
	if state == State.DOWN or state == State.KNOCKED:
		if body.is_ragdoll():
			global_position = InteriorState.ground_at(body.ground_pos())
			r_l = Vector2(position.x, position.z)
		_vis()
		return
	r_scan -= delta
	if r_scan <= 0.0:
		r_scan = SCAN_PERIOD
		_scan_threat()
	match r_mode:
		RMode.IDLE:
			_tick_idle(delta)
		RMode.WANDER:
			_tick_wander(delta)
		RMode.SIT:
			_tick_sit(delta)
		RMode.FLEE:
			_tick_flee(delta)
		RMode.COWER:
			_tick_cower(delta)
		RMode.HANDS_UP:
			_tick_hands(delta)
		RMode.LEAVE:
			_tick_leave(delta)
	position = Vector3(r_l.x, 0.0, r_l.y)
	_vis()


func _vis() -> void:
	var rm := r_layout.room_of(r_l)
	if rm >= 0:
		r_room = rm
	var show: bool = float(r_scene.rooms[r_room]["alpha"]) > 0.35 and (r_scene.rooms[r_room]["node"] as Node3D).visible
	if visible != show:
		visible = show


func _player_local() -> Vector2:
	return r_scene.to_local_xz(r_player.global_position)


func _player_here() -> bool:
	if absf(r_player.global_position.y - r_scene.global_position.y) > 2.5:
		return false
	var pl := _player_local()
	return r_layout.room_of(pl) == r_room and pl.distance_to(r_l) < SIGHT


func _step_toward(p: Vector2, spd: float, delta: float) -> bool:
	var to := p - r_l
	var dist := to.length()
	if dist < 0.06:
		return true
	var dir := to / dist
	var step := minf(spd * delta, dist)
	var tries: Array[Vector2] = [dir, Vector2(dir.x, 0.0).normalized() if absf(dir.x) > 0.2 else Vector2.ZERO, Vector2(0.0, dir.y).normalized() if absf(dir.y) > 0.2 else Vector2.ZERO]
	var moved := false
	for t in tries:
		if t == Vector2.ZERO:
			continue
		var n := r_l + t * step
		if r_layout.walkable(n, 0.25) or (r_seat and r_mode == RMode.WANDER and n.distance_to(p) < 1.4):
			_face_dir(t, delta)
			r_l = n
			moved = true
			break
	r_stuck = 0.0 if moved else r_stuck + delta
	return false


func _face_dir(dir: Vector2, delta: float) -> void:
	_turn_to(atan2(-dir.x, -dir.y), delta)


func _face_player(delta: float) -> void:
	var pl := _player_local()
	var d := pl - r_l
	if d.length() > 0.3:
		_face_dir(d.normalized(), delta)


func _threat_level() -> int:
	var cur: int = r_player.inventory.current
	if cur == WeaponDefs.FISTS:
		return 0
	if r_player.aiming and WeaponDefs.is_gun(cur):
		return 2
	return 1


func _routine() -> void:
	if r_mode != RMode.IDLE or r_layout.floor_i != 0 or r_layout.entrance.is_empty():
		return
	var h := Atmosphere.hour
	var go := false
	if r_role != Role.RESIDENT:
		go = InteriorPopulation.closed(r_layout, h)
	else:
		go = r_out and h >= InteriorPopulation.LEAVE_FROM and h < InteriorPopulation.AWAY_FROM
	if go:
		_begin_leave()


func _begin_leave() -> void:
	var er: int = r_layout.entrance["room"]
	var route := _route_rooms(r_room, er)
	if route.is_empty() and r_room != er:
		return
	_release_seat()
	route.append((r_layout.entrance["pos"] as Vector2) + Vector2(0, 0.9))
	r_route = route
	r_mode = RMode.LEAVE
	r_stuck = 0.0


func _tick_leave(delta: float) -> void:
	if r_route.is_empty():
		InteriorState.stats["res_out"] += 1
		queue_free()
		return
	if r_stuck > STUCK_LIMIT:
		r_l = r_route[0]
		r_stuck = 0.0
	if _step_toward(r_route[0], walk_speed(), delta):
		r_route.remove_at(0)


func _scan_threat() -> void:
	_routine()
	var alarm := false
	for e: Array in CharEvents.events:
		if int(e[5]) <= r_serial:
			continue
		r_serial = maxi(r_serial, int(e[5]))
		if int(e[2]) in ALARM_KINDS and absf((e[0] as Vector3).y - InteriorState.floor_y) < 30.0:
			alarm = true
	var here := _player_here()
	var level := _threat_level() if here else 0
	if here and not r_seen_player:
		r_seen_player = true
		if r_remember:
			_say("You again? Please, just leave...")
	if alarm:
		InteriorState.alarmed[r_layout.hs] = true
		_react(here)
		return
	if here and level >= 2 and r_player.global_position.distance_to(global_position) < THREAT_RANGE:
		_react(here)
	elif here and level == 1 and r_role == Role.KEEPER:
		_say("Easy there, friend.")
	if here and r_mode in [RMode.COWER, RMode.HANDS_UP] and level >= 1:
		r_hold = 6.0
	if here and r_mode != RMode.FLEE and r_mode != RMode.COWER and r_mode != RMode.HANDS_UP and r_player.global_position.distance_to(global_position) < LOOK_RANGE:
		body.look_at_point(r_player.global_position + Vector3(0, 1.8, 0), 0.6)


func _react(here: bool) -> void:
	if r_mode in [RMode.FLEE, RMode.COWER, RMode.HANDS_UP]:
		r_hold = maxf(r_hold, 8.0)
		return
	_release_seat()
	if r_role == Role.KEEPER and here and _threat_level() >= 1:
		_start_hands(10.0)
		_say("Take what you want! Just don't shoot!")
		return
	var other := _far_room()
	if other < 0:
		_start_cower(18.0)
		return
	_begin_flee(other)


func _far_room() -> int:
	var pr := r_layout.room_of(_player_local())
	var best := -1
	var best_len := 0
	for i in r_layout.rooms.size():
		if i == r_room or i == pr:
			continue
		var p := r_layout.room_path(r_room, i)
		if p.size() > best_len:
			best_len = p.size()
			best = i
	return best


func _lie_pose(on: bool) -> void:
	body.lying = on
	body.rotation.x = PI * 0.5 if on else 0.0
	body.position.y = InteriorLayout.LIE_LIFT if on else 0.0


func _release_seat() -> void:
	if r_mode == RMode.SIT:
		if r_lie:
			_lie_pose(false)
			var fr := Vector2(-sin(r_yaw), -cos(r_yaw))
			r_l += fr * 1.4
			r_lie = false
		else:
			body.stop_gesture(CharBody.Gesture.SIT)
			body.position.y = 0.0
		r_seat = false


func _begin_flee(target_room: int) -> void:
	r_route = _route_rooms(r_room, target_room)
	var rng := _rng
	var fp := r_layout.free_point(target_room, rng)
	if fp != Vector2.INF:
		r_route.append(fp)
	if r_route.is_empty():
		_start_cower(18.0)
		return
	r_mode = RMode.FLEE
	r_stuck = 0.0
	r_target = r_route[-1]
	_end_gestures()
	body.set_mood(1.0, 0.0, 0.0)
	CharEvents.emit(global_position, 12.0, CharEvents.Kind.SCREAM, 0.4)


func _route_rooms(from: int, to: int) -> Array[Vector2]:
	var path := r_layout.room_path(from, to)
	var out: Array[Vector2] = []
	for k in range(1, path.size()):
		var a: int = path[k - 1]
		var b: int = path[k]
		var d := r_layout.door_between(a, b)
		if d.is_empty():
			continue
		var dp: Vector2 = d["pos"]
		var ca := (r_layout.rooms[a]["rect"] as Rect2).get_center()
		var s := 1.0
		var along := Vector2.ZERO
		if int(d["axis"]) == 0:
			s = signf(ca.x - dp.x)
			along = Vector2(s, 0.0)
		else:
			s = signf(ca.y - dp.y)
			along = Vector2(0.0, s)
		out.append(dp + along * 1.4)
		out.append(dp)
		out.append(dp - along * 1.4)
	return out


func _end_gestures() -> void:
	body.stop_gesture(CharBody.Gesture.HANDS_UP)
	body.stop_gesture(CharBody.Gesture.COVER_HEAD)
	body.set_crouch(0.0)


func _start_cower(time: float) -> void:
	_end_gestures()
	r_mode = RMode.COWER
	r_hold = time
	body.set_crouch(1.0)
	body.hold(CharBody.Gesture.COVER_HEAD)
	body.set_mood(1.0, 0.0, 0.0)


func _start_hands(time: float) -> void:
	_end_gestures()
	r_mode = RMode.HANDS_UP
	r_hold = time
	body.hold(CharBody.Gesture.HANDS_UP)
	body.set_mood(0.9, 0.0, 0.0)


func _tick_idle(delta: float) -> void:
	body.set_mood(0.0, 0.0, 0.1)
	var pl := _player_local()
	var near := _player_here() and pl.distance_to(r_l) < LOOK_RANGE
	if near:
		_face_player(delta)
	elif r_role == Role.KEEPER or r_seat:
		_turn_to(r_yaw, delta)
	r_t -= delta
	if r_t > 0.0:
		return
	r_t = _rng.randf_range(4.0, 12.0)
	if r_role == Role.KEEPER:
		return
	var roll := _rng.randf()
	if roll < 0.55:
		_pick_wander()
	elif roll < 0.75:
		var seat := _free_seat()
		if not seat.is_empty():
			r_target = seat["pos"]
			r_yaw = seat["yaw"]
			r_seat_type = seat["type"]
			r_seat_lift = seat["lift"]
			r_mode = RMode.WANDER
			r_seat = true
	elif roll < 0.9:
		body.play(CharBody.Gesture.LOOK_AROUND)


func _free_seat() -> Dictionary:
	var best := {}
	var best_d := 9.0
	for s in r_layout.seats():
		if s["room"] != r_room:
			continue
		var p: Vector2 = s["pos"]
		if p.distance_to(r_l) > best_d or _seat_taken(p):
			continue
		if not r_layout.segment_free(r_room, r_l, p + r_layout.front_of(r_layout.furniture[s["furn"]]) * 1.0, 0.3):
			continue
		best = s
		best_d = p.distance_to(r_l)
	return best


func _seat_taken(p: Vector2) -> bool:
	for n in r_scene.get_children():
		var o := n as InteriorResident
		if o != null and o != self and o.r_seat and o.r_seat_pos.distance_to(p) < 1.0:
			return true
	var pl := _player_local()
	return pl.distance_to(p) < 1.0 and r_player.interact != null and r_player.interact.holding()


func _pick_wander() -> void:
	for i in 6:
		var p := r_layout.free_point(r_room, _rng)
		if p == Vector2.INF or p.distance_to(r_l) < 1.5 or p.distance_to(r_l) > 10.0:
			continue
		if not r_layout.segment_free(r_room, r_l, p, 0.3):
			continue
		r_target = p
		r_mode = RMode.WANDER
		r_seat = false
		r_stuck = 0.0
		return


func _tick_wander(delta: float) -> void:
	if r_target == Vector2.INF:
		r_mode = RMode.IDLE
		return
	var arrived := _step_toward(r_target, walk_speed(), delta)
	if arrived or r_stuck > STUCK_LIMIT:
		var want_seat := r_seat and arrived
		r_target = Vector2.INF
		r_stuck = 0.0
		if want_seat:
			r_seat_pos = r_l
			r_lift = float(r_seat_lift)
			body.position.y = r_lift
			r_mode = RMode.SIT
			r_t = _rng.randf_range(25.0, 90.0)
			body.hold(CharBody.Gesture.SIT)
		else:
			r_seat = false
			r_mode = RMode.IDLE
			r_t = _rng.randf_range(3.0, 9.0)


func _tick_sit(delta: float) -> void:
	_turn_to(r_yaw, delta)
	r_t -= delta
	if r_t > 0.0:
		return
	var fr := Vector2(-sin(r_yaw), -cos(r_yaw))
	var out := r_l + fr * 1.1
	if not r_layout.walkable(out, 0.2):
		var fp := r_layout.free_point(r_room, _rng, r_l, 0.0)
		out = fp if fp != Vector2.INF else r_l
	body.stop_gesture(CharBody.Gesture.SIT)
	body.position.y = 0.0
	r_l = out
	r_seat = false
	r_mode = RMode.IDLE
	r_t = _rng.randf_range(4.0, 14.0)


func _tick_flee(delta: float) -> void:
	if r_route.is_empty():
		_start_cower(14.0)
		return
	if r_stuck > STUCK_LIMIT:
		r_l = r_route[0]
		r_stuck = 0.0
	var wp := r_route[0]
	var arrived := _step_toward(wp, walk_speed() * FLEE_MULT, delta)
	if arrived:
		r_route.remove_at(0)
		if r_route.is_empty():
			_start_cower(16.0)


func _tick_cower(delta: float) -> void:
	r_hold -= delta
	if r_hold > 0.0:
		return
	_end_gestures()
	body.set_mood(0.2, 0.0, 0.0)
	r_mode = RMode.IDLE
	r_t = _rng.randf_range(3.0, 8.0)


func _tick_hands(delta: float) -> void:
	_face_player(delta)
	r_hold -= delta
	if r_hold > 0.0:
		return
	_end_gestures()
	r_mode = RMode.IDLE
	r_t = 3.0


func take_damage(amount: float, info: Dictionary) -> void:
	if state == State.DOWN:
		return
	hp -= amount
	var src: Variant = info.get("source")
	var by_player := src is Player
	var from: Vector3 = info.get("from", global_position)
	var kind := String(info.get("kind", ""))
	if by_player:
		InteriorState.alarmed[r_layout.hs] = true
	if hp <= 0.0:
		_end_gestures()
		_lie_pose(false)
		body.position.y = 0.0
		state = State.DOWN
		remove_from_group("traffic_obstacles")
		var push: Vector3 = info.get("push", Vector3.ZERO)
		var lift := 4.5 if kind == "explosion" else (0.6 if kind == "melee" else 0.2)
		body.ragdoll(push * 1.2, 1.2 if kind == "bullet" else 1.0, lift, true, 0.0)
		CharEvents.emit(global_position, 24.0, CharEvents.Kind.SCREAM, 1.0)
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
		if impulse.length() >= 6.0 or hp < 10.0:
			_end_gestures()
			_release_seat()
			state = State.KNOCKED
			body.ragdoll(impulse, 0.9, 0.65, false, 1.1)
			return
	var hit_k := clampf(amount / 25.0, 0.3, 1.0)
	if hit_k >= 0.5 and hit_k < 1.0:
		var away := global_position - from
		away.y = 0.0
		body.stagger(away.normalized() if away.length() > 0.01 else -global_basis.z, hit_k)
	else:
		body.flinch(from, hit_k)
	_react(true)


func _on_settled() -> void:
	global_position = InteriorState.ground_at(body.ground_pos())
	r_l = Vector2(position.x, position.z)
	if state == State.DOWN and _puddle == null:
		_puddle = Combat.make_puddle()
		add_child(_puddle)


func _on_got_up() -> void:
	if state != State.KNOCKED:
		return
	state = State.WALK
	r_l = Vector2(position.x, position.z)
	r_seat = false
	r_mode = RMode.IDLE
	_start_cower(10.0)
