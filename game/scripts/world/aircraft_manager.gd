class_name AircraftManager
extends Node3D

const MAX_ACTIVE := 2
const FIRST_DELAY := Vector2(35.0, 80.0)
const GAP := Vector2(90.0, 240.0)
const SPAWN_DIST := 650.0
const DESPAWN_DIST := 1150.0
const MAX_LIFE := 160.0
const FIELD_TRIES := 14
const HELI_AGL := Vector2(20.0, 32.0)
const RETRY_DELAY := 25.0

var focus: Node3D
var streamer: WorldStreamer
var camera: Camera3D
var active: Array[AmbientAircraft] = []
var spawned := 0
var silent := false

var _timer := 0.0
var _rng := RandomNumberGenerator.new()


func setup(f: Node3D, s: WorldStreamer, cam: Camera3D) -> void:
	focus = f
	streamer = s
	camera = cam
	_rng.randomize()
	_timer = _rng.randf_range(FIRST_DELAY.x, FIRST_DELAY.y)


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if focus == null or not is_instance_valid(focus):
		return
	var fp := Vector2(focus.global_position.x, focus.global_position.z)
	var keep: Array[AmbientAircraft] = []
	for a in active:
		if not is_instance_valid(a) or a.done:
			continue
		var d := Vector2(a.position.x, a.position.z).distance_to(fp)
		if a.age > MAX_LIFE or (a.age > 8.0 and d > DESPAWN_DIST):
			a.end()
			continue
		keep.append(a)
	active = keep
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = _rng.randf_range(GAP.x, GAP.y)
	if active.size() >= MAX_ACTIVE:
		return
	if spawn_random() == null:
		_timer = RETRY_DELAY


func spawn_random() -> AmbientAircraft:
	var roll := _rng.randf()
	var kind := AmbientAircraft.Kind.PLANE
	if roll > 0.7:
		kind = AmbientAircraft.Kind.HELI
	elif roll > 0.42:
		kind = AmbientAircraft.Kind.DUSTER
	if kind == AmbientAircraft.Kind.DUSTER and Atmosphere.night > 0.5:
		kind = AmbientAircraft.Kind.PLANE
	return spawn(kind)


func spawn(kind: AmbientAircraft.Kind) -> AmbientAircraft:
	if focus == null:
		return null
	var fp := Vector2(focus.global_position.x, focus.global_position.z)
	var start := Vector2.ZERO
	var head := 0.0
	var speed := 48.0
	var height := 160.0
	if kind == AmbientAircraft.Kind.DUSTER:
		var spot := _find_field(fp)
		if spot.x == INF:
			return null
		var dir := Vector2.from_angle(_rng.randf() * TAU)
		start = spot - dir * 520.0
		head = atan2(-dir.x, -dir.y)
		speed = 38.0
		height = _rng.randf_range(15.0, 22.0)
	else:
		var bearing := _rng.randf() * TAU
		start = fp + Vector2.from_angle(bearing) * SPAWN_DIST
		var spread := 25.0 if kind == AmbientAircraft.Kind.HELI else 140.0
		var aim := fp + Vector2(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread))
		var dir2 := (aim - start).normalized()
		head = atan2(-dir2.x, -dir2.y)
		if kind == AmbientAircraft.Kind.HELI:
			speed = _rng.randf_range(26.0, 36.0)
			height = _rng.randf_range(HELI_AGL.x, HELI_AGL.y)
		else:
			speed = _rng.randf_range(42.0, 56.0)
			height = _rng.randf_range(110.0, 260.0)
	var a := AmbientAircraft.new()
	a.name = "Ambient_%d" % spawned
	a.silent = silent
	add_child(a)
	a.start(kind, Vector3(start.x, Terrain.height(start.x, start.y) + height, start.y), head, speed, height, camera, focus)
	if kind == AmbientAircraft.Kind.HELI:
		a.orbit_r = _rng.randf_range(38.0, 62.0)
		a.orbit_dir = 1.0 if _rng.randf() < 0.5 else -1.0
		a.orbit_time = _rng.randf_range(35.0, 70.0)
	active.append(a)
	spawned += 1
	return a


func _find_field(fp: Vector2) -> Vector2:
	if streamer == null:
		return Vector2(INF, INF)
	for i in FIELD_TRIES:
		var p := fp + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(60.0, 420.0)
		var s := streamer.surface_at(Vector3(p.x, 0.0, p.y))
		if String(s.get("name", "")) == "field":
			return p
	return Vector2(INF, INF)
