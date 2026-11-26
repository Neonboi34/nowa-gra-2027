class_name Pedestrian
extends Node3D

enum State { WALK, DODGE, FLEE, DOWN }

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

var _sprite: Sprite3D
var _puddle: MeshInstance3D
var _phase := 0.0
var _away := Vector2.ZERO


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


func set_path(p: PackedVector2Array, d: float) -> void:
	path = p
	path_len = RoadNetwork.line_length(p)
	path_d = d


func knock(by: Vehicle, impact_v: Vector2) -> void:
	if state == State.DOWN:
		return
	state = State.DOWN
	remove_from_group("traffic_obstacles")
	var away := pos2() - Vector2(by.global_position.x, by.global_position.z)
	vel = impact_v * 1.05 + away.normalized() * 1.5
	down_time = 0.0
	var ang := randf_range(-1.2, 1.2)
	_sprite.rotation_degrees = Vector3(-90, rad_to_deg(ang), 0)
	_sprite.scale = Vector3(1.0, 1.55, 1.0)
	_sprite.position = Vector3(0, 0.3, 0)
	_sprite.modulate = Color(0.75, 0.75, 0.75)


func panic(from: Vector2, duration: float) -> void:
	if state == State.DOWN:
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
	global_position = Vector3(p.x, 0, p.y)
	if dir.length() > 0.1:
		rotation.y = atan2(-dir.x, -dir.y)


func _tick_escape(delta: float) -> void:
	timer -= delta
	var v := _away * (5.2 if state == State.FLEE else 4.2)
	global_position += Vector3(v.x, 0, v.y) * delta
	rotation.y = atan2(-_away.x, -_away.y)
	if timer <= 0.0:
		state = State.WALK
		manager.rejoin(self)


func dodge(away: Vector2, t: float) -> void:
	if state == State.DOWN or state == State.FLEE:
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
