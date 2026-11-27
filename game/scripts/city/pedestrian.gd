class_name Pedestrian
extends Node3D

enum State { WALK, DODGE, FLEE, DOWN, CALL, KNOCKED }

const JACKETS := [
	Color(0.22, 0.26, 0.32), Color(0.45, 0.16, 0.14), Color(0.2, 0.34, 0.24), Color(0.52, 0.46, 0.36),
	Color(0.15, 0.15, 0.17), Color(0.6, 0.58, 0.55), Color(0.3, 0.22, 0.38), Color(0.62, 0.46, 0.16),
	Color(0.18, 0.3, 0.48), Color(0.55, 0.3, 0.32),
]

var manager: PedestrianManager
var state := State.WALK
var path := PackedVector2Array()
var path_d := 0.0
var path_len := 0.0
var edge := -1
var forward_dir := true
var side := 1.0
var speed := 1.3
var vel := Vector2.ZERO
var timer := 0.0
var down_time := 0.0
var hp := 40.0
var called := false
var call_sev := 0.0
var lat := 0.0
var lat_target := 0.0

var body: CharBody
var _puddle: MeshInstance3D
var _away := Vector2.ZERO
var _phone: Label3D
var _threat := Vector2.ZERO
var _run_dir := Vector2.ZERO
var _run_spd := 0.0
var _steer_t := 0.0
var _steer_side := 1.0
var _away_goal := Vector2.ZERO
var _speed_k := 1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("traffic_obstacles")
	add_to_group("pedestrians")
	_rng.randomize()
	body = CharBody.new()
	body.setup(CharLook.random(_rng))
	add_child(body)
	body.settled.connect(_on_settled)
	body.got_up.connect(_on_got_up)
	_speed_k = (1.0 - maxf(body.look.age - 0.55, 0.0) * 0.9) * (0.92 + body.look.energy * 0.08)
	if body.look.arms == CharLook.Arms.TEXTING:
		_speed_k *= 0.85


func pos2() -> Vector2:
	return Vector2(global_position.x, global_position.z)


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


func set_path(p: PackedVector2Array, d: float) -> void:
	lat = 0.0
	lat_target = 0.0
	path = p
	path_len = RoadNetwork.line_length(p)
	path_d = d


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
	if _phone:
		_phone.queue_free()
		_phone = null
	body.stop_gesture(CharBody.Gesture.PHONE)


func _go_down(push: Vector3, hit_y := 1.0, lift := 0.0, ignore: PhysicsBody3D = null) -> void:
	state = State.DOWN
	_close_phone()
	remove_from_group("traffic_obstacles")
	vel = Vector2.ZERO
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
	if state != State.FLEE:
		body.look_at_point(Vector3(from.x, global_position.y + 1.2, from.y), 0.7)
		if _rng.randf() < 0.25 + body.look.nervous * 0.45:
			body.play(CharBody.Gesture.COVER_HEAD, _rng.randf_range(0.8, 1.8))
	state = State.FLEE
	timer = duration
	_away = (pos2() - from).normalized()
	if _away.length() < 0.1:
		_away = Vector2.from_angle(randf() * TAU)


func tick(delta: float) -> void:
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


func _tick_walk(delta: float) -> void:
	if path.size() < 2:
		return
	path_d += speed * _speed_k * delta
	if path_d >= path_len:
		manager.next_leg(self)
		return
	var sub := RoadNetwork.sub_line(path, path_d, path_d + 0.6)
	var p := sub[0]
	var dir := (sub[sub.size() - 1] - p).normalized()
	lat = move_toward(lat, lat_target, 1.6 * delta)
	if lat != 0.0:
		p += Vector2(-dir.y, dir.x) * lat
	global_position = Terrain.at2(p)
	if dir.length() > 0.1:
		rotation.y = atan2(-dir.x, -dir.y)


func _tick_escape(delta: float) -> void:
	timer -= delta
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
		global_position += Vector3(step.x, 0, step.y)
	global_position.y = Terrain.height(global_position.x, global_position.z)
	rotation.y = atan2(-_run_dir.x, -_run_dir.y)
	if timer <= 0.0:
		_run_dir = Vector2.ZERO
		_run_spd = 0.0
		state = State.WALK
		manager.rejoin(self)


func _ray_hit(a: Vector2, b: Vector2) -> bool:
	var space := get_world_3d().direct_space_state
	var y := global_position.y + 0.9
	var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), 1 | 2)
	return not space.intersect_ray(q).is_empty()


func _free_dir(want: Vector2, dist: float) -> Vector2:
	var p := pos2()
	if want.length() < 0.1:
		want = Vector2.from_angle(_rng.randf() * TAU)
	want = want.normalized()
	if not _ray_hit(p, p + want * dist):
		return want
	for a in [0.45, 0.9, 1.35, 1.8, 2.3, 2.8]:
		for sgn in [_steer_side, -_steer_side]:
			var d := want.rotated(a * sgn)
			if not _ray_hit(p, p + d * dist):
				_steer_side = sgn
				return d
	return -want


func _tick_call(delta: float) -> void:
	timer -= delta
	if Combat.inst and Combat.inst.player:
		var pp := Combat.inst.player.global_position
		var d := Vector2(pp.x - global_position.x, pp.z - global_position.z)
		if d.length() > 0.1:
			rotation.y = atan2(-d.x, -d.y)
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
	state = State.DODGE
	_away = away
	timer = t


func _tick_down(delta: float) -> void:
	down_time += delta
	if body.is_ragdoll():
		global_position = Terrain.at(body.ground_pos())
	if _puddle:
		_puddle.scale = Vector3.ONE * minf(0.2 + down_time * 0.3, 1.8)
