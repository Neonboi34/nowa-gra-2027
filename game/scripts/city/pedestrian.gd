class_name Pedestrian
extends Node3D

enum State { WALK, DODGE, FLEE, DOWN, CALL }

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

var _sprite: Sprite3D
var _puddle: MeshInstance3D
var _phase := 0.0
var _away := Vector2.ZERO
var _phone: Label3D


func _ready() -> void:
	add_to_group("traffic_obstacles")
	add_to_group("pedestrians")
	_sprite = Sprite3D.new()
	_sprite.texture = ProcTex.person(JACKETS[randi() % JACKETS.size()])
	_sprite.pixel_size = 0.026
	_sprite.rotation_degrees = Vector3(-90, 0, 0)
	_sprite.position = Vector3(0, 1.7, 0)
	_sprite.shaded = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	add_child(_sprite)
	_phase = randf() * TAU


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
	if state == State.DOWN:
		return
	var away := pos2() - Vector2(by.global_position.x, by.global_position.z)
	_go_down(impact_v * 1.05 + away.normalized() * 1.5)
	if by.driver is Player:
		Wanted.crime_at(0.6, global_position)


func take_damage(amount: float, info: Dictionary) -> void:
	if state == State.DOWN:
		return
	hp -= amount
	var src: Variant = info.get("source")
	var by_player := src is Player
	var from: Vector3 = info.get("from", global_position)
	if hp <= 0.0:
		var push: Vector3 = info.get("push", Vector3.ZERO)
		_go_down(Vector2(push.x, push.z) * 1.2)
		Sfx.play_at("splat", global_position, -6.0)
		if Combat.inst and by_player:
			Combat.inst.kills += 1
		if by_player:
			Wanted.crime_at(1.0, global_position)
		return
	if by_player:
		Wanted.crime_at(0.4, global_position)
	panic(Vector2(from.x, from.z), 7.0)


func start_call(sev: float) -> void:
	if state == State.DOWN or called:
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
	_phone.position = Vector3(0, 2.4, -1.0)
	_phone.no_depth_test = true
	Hud.tag_label(_phone)
	add_child(_phone)


func _go_down(v: Vector2) -> void:
	state = State.DOWN
	if _phone:
		_phone.queue_free()
		_phone = null
	remove_from_group("traffic_obstacles")
	vel = v
	down_time = 0.0
	if Pickups.inst and randf() < 0.35:
		Pickups.inst.drop_cash(global_position, randi_range(5, 40))
	var ang := randf_range(-1.2, 1.2)
	_sprite.rotation_degrees = Vector3(-90, rad_to_deg(ang), 0)
	_sprite.scale = Vector3(1.0, 1.55, 1.0)
	_sprite.position = Vector3(0, 0.3, 0)
	_sprite.modulate = Color(0.75, 0.75, 0.75)


func panic(from: Vector2, duration: float) -> void:
	if state == State.DOWN or state == State.CALL:
		return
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
		State.FLEE, State.DODGE:
			_tick_escape(delta)
		State.CALL:
			_tick_call(delta)
		_:
			_tick_walk(delta)
	_phase += delta * (speed * 5.5 if state == State.WALK else 11.0)
	_sprite.rotation_degrees = Vector3(-90, sin(_phase) * 7.0, 0)


func _tick_walk(delta: float) -> void:
	if path.size() < 2:
		return
	path_d += speed * delta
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
	var v := _away * (5.2 if state == State.FLEE else 4.2)
	global_position += Vector3(v.x, 0, v.y) * delta
	global_position.y = Terrain.height(global_position.x, global_position.z)
	rotation.y = atan2(-_away.x, -_away.y)
	if timer <= 0.0:
		state = State.WALK
		manager.rejoin(self)


func _tick_call(delta: float) -> void:
	timer -= delta
	if Combat.inst and Combat.inst.player:
		var pp := Combat.inst.player.global_position
		var d := Vector2(pp.x - global_position.x, pp.z - global_position.z)
		if d.length() > 0.1:
			rotation.y = atan2(-d.x, -d.y)
	if timer <= 0.0:
		if _phone:
			_phone.queue_free()
			_phone = null
		if Wanted.inst:
			Wanted.inst.report(call_sev, global_position)
		state = State.WALK
		manager.rejoin(self)


func dodge(away: Vector2, t: float) -> void:
	if state == State.DOWN or state == State.FLEE or state == State.CALL:
		return
	state = State.DODGE
	_away = away
	timer = t


func _tick_down(delta: float) -> void:
	down_time += delta
	var spd := vel.length()
	if spd > 0.0:
		var dec := minf(spd, 7.5 * delta)
		vel -= vel / spd * dec
		global_position += Vector3(vel.x, 0, vel.y) * delta
		global_position.y = Terrain.height(global_position.x, global_position.z)
	if down_time > 0.6 and _puddle == null:
		_puddle = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.orientation = PlaneMesh.FACE_Y
		_puddle.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.28, 0.03, 0.03, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = ProcTex.puff()
		m.roughness = 0.25
		_puddle.material_override = m
		_puddle.position = Vector3(0, 0.22, 0)
		_puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_puddle.scale = Vector3.ONE * 0.2
		add_child(_puddle)
	if _puddle:
		_puddle.scale = Vector3.ONE * minf(0.2 + (down_time - 0.6) * 0.35, 1.8)
