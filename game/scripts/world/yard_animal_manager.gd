class_name YardAnimalManager
extends Node3D

enum State { LIE, SIT, STAND, SNIFF, WALK, ALERT, FLEE, PET }

const MAX_DOGS := 24
const MAX_CATS := 16
const MAX_WALKERS := 6
const MAX_WILD := 6
const SPAWN_RADIUS := 66.0
const DESPAWN_RADIUS := 84.0
const WILD_DESPAWN := 130.0
const SCAN_PERIOD := 1.0
const HIDDEN_STEP := 0.05
const DOG_SCALE := 1.3
const CAT_SCALE := 1.45
const WILD_SCALE := 1.35
const BARK_VOICES := 4
const BARK_VARIANTS := 3
const RATE := 22050
const DOG_KINDS := [AnimalMeshes.Kind.SHEPHERD, AnimalMeshes.Kind.LABRADOR, AnimalMeshes.Kind.TERRIER, AnimalMeshes.Kind.DACHSHUND, AnimalMeshes.Kind.SPITZ]
const DOG_COATS := [
	Color(0.5, 0.33, 0.2), Color(0.1, 0.09, 0.09), Color(0.75, 0.6, 0.38),
	Color(0.82, 0.8, 0.74), Color(0.3, 0.2, 0.12), Color(0.58, 0.58, 0.55),
	Color("ad6135"), Color("d3bd8f"), Color("4a505b"), Color("f0e9d8"),
]
const CAT_COATS := [
	Color(0.08, 0.08, 0.09), Color(0.85, 0.5, 0.2), Color(0.55, 0.55, 0.58),
	Color(0.88, 0.86, 0.8), Color(0.45, 0.33, 0.22),
]

class Animal:
	var kind := AnimalMeshes.Kind.SHEPHERD
	var cat := false
	var wild := false
	var key := Vector2i.ZERO
	var pos := Vector3.ZERO
	var yaw := 0.0
	var sc := 1.0
	var coat := Color.WHITE
	var home := Vector2.ZERO
	var radius := 4.0
	var chain := false
	var friendly := false
	var walker := false
	var state := State.STAND
	var timer := 0.0
	var goal := Vector2.ZERO
	var want := 1.0
	var speed := 0.0
	var phase := 0.0
	var wag := 0.0
	var lie := 0.0
	var sit := 0.0
	var head_yaw := 0.0
	var head_pitch := 0.0
	var perch := 0.0
	var drop_t := 0.0
	var check := 0.0
	var seen := 0.0
	var tgt := Vector2.ZERO
	var burst := 0
	var bark_t := 0.0
	var cool := 0.0
	var pitch := 1.0
	var pet := 0.0
	var visiting := false
	var ghost := 0.0
	var owed := 0.0
	var grounded := Vector2.INF
	var floor_y := 0.0

var player: Node3D
var streamer: WorldStreamer
var pedestrians: PedestrianManager
var camera: Camera3D
var enabled := true
var haunts: Array[Vector2] = []

var _rng := RandomNumberGenerator.new()
var _animals: Array = []
var _known: Dictionary = {}
var _gone: Dictionary = {}
var _bodies: Array[MultiMesh] = []
var _heads: Array[MultiMesh] = []
var _upper: MultiMesh
var _lower: MultiMesh
var _tails: Array[MultiMesh] = []
var _chain_mesh := ImmediateMesh.new()
var _scan_t := 0.0
var _walker_t := 2.0
var _wild_t := 3.0
var _peds: PackedVector2Array = PackedVector2Array()
var _cars: Array = []
var _ped_t := 0.0
var _barks: Array[AudioStreamWAV] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _bark_gap := 0.0
var _time := 0.0
var _still := 0.0
var _space: PhysicsDirectSpaceState3D


func setup(p: Node3D, s: WorldStreamer, peds: PedestrianManager, cam: Camera3D) -> void:
	player = p
	streamer = s
	pedestrians = peds
	camera = cam
	_rng.randomize()
	_build_multimeshes()
	var ci := MeshInstance3D.new()
	ci.mesh = _chain_mesh
	ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ci.extra_cull_margin = 200.0
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(0.32, 0.32, 0.34)
	ci.material_override = cm
	add_child(ci)
	for i in BARK_VARIANTS:
		_barks.append(_make_bark(i))
	for i in BARK_VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = Settings.AMBIENT_BUS
		v.max_distance = 75.0
		v.unit_size = 7.0
		add_child(v)
		_voices.append(v)


func animals() -> Array:
	return _animals


func dog_count() -> int:
	return _animals.filter(func(a: Animal) -> bool: return not a.cat and not a.wild).size()


func cat_count() -> int:
	return _animals.filter(func(a: Animal) -> bool: return a.cat).size()


func wild_count() -> int:
	return _animals.filter(func(a: Animal) -> bool: return a.wild).size()


func _hash(x: float, z: float, salt: float) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233 + salt * 37.719) * 43758.5453, 1.0)


func _akey(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 2.0), roundi(z * 2.0))


func _add_mm(mesh: ArrayMesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.extra_cull_margin = 200.0
	add_child(mi)
	return mm


func _build_multimeshes() -> void:
	var mat := SoftMesh.matte(0.95)
	var total := MAX_DOGS + MAX_CATS + MAX_WILD
	for kind: int in AnimalMeshes.SPEC:
		_bodies.append(_add_mm(AnimalMeshes.body(kind, mat), MAX_DOGS))
		_heads.append(_add_mm(AnimalMeshes.head(kind, mat), MAX_DOGS))
	_upper = _add_mm(AnimalMeshes.upper_leg(mat), total * 4)
	_lower = _add_mm(AnimalMeshes.lower_leg(mat), total * 4)
	_tails.append(_add_mm(AnimalMeshes.tail(false, mat), total))
	_tails.append(_add_mm(AnimalMeshes.tail(true, mat), total))


func _make_bark(variant: int) -> AudioStreamWAV:
	var base := 330.0 - 60.0 * variant
	var dur := 0.17 + 0.02 * variant
	var n := int(dur * RATE)
	var data := PackedFloat32Array()
	data.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var f := base * (1.0 + 0.5 * exp(-t * 9.0)) * (1.0 - 0.3 * t)
		phase += TAU * f / RATE
		var s := 0.0
		for h in range(1, 8):
			s += sin(phase * h + 0.4 * sin(phase * 0.5)) / (float(h) * 0.9) * (1.0 if h < 5 else 0.5)
		var noise := _rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.45)
		var env := minf(t / 0.03, 1.0) * exp(-t * 4.5)
		data[i] = (s * 0.32 + lp * 0.4) * env * 0.8
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav


func _play_bark(a: Animal) -> void:
	if _bark_gap > 0.0 or _barks.is_empty():
		return
	for v in _voices:
		if not v.playing:
			v.stream = _barks[_rng.randi() % _barks.size()]
			v.global_position = a.pos + Vector3(0, 0.6, 0)
			v.pitch_scale = clampf(a.pitch * _rng.randf_range(0.94, 1.06), 0.5, 2.0)
			v.volume_db = lerpf(-8.0, -2.0, clampf((1.3 - a.pitch) / 0.7, 0.0, 1.0))
			v.play()
			_bark_gap = 0.14
			return


func _visible(p: Vector3) -> bool:
	return camera != null and is_instance_valid(camera) and camera.is_position_in_frustum(p)


func _ground(p: Vector2) -> float:
	return WorldChunk.ground_height(p.x, p.y)


func _road_clear(p: Vector2) -> float:
	var rd := streamer.nearest_road(Vector3(p.x, 0.0, p.y), 14.0)
	if rd.is_empty():
		return 14.0
	return float(rd["dist"]) - float(rd["edge"]["w"]) * 0.5 - (2.6 if bool(rd["edge"].get("sidewalk", true)) else 0.6)


func _reachable(a: Animal, p: Vector2) -> bool:
	if not GroundClear.free_at(p, 0.3):
		return false
	if not a.wild and not a.walker and _road_clear(p) < 0.3:
		return false
	return GroundClear.line_free(_space, Vector2(a.pos.x, a.pos.z), p, a.pos.y - a.perch + 0.35, 0.25)


func _pick_goal(a: Animal, around: Vector2, rmin: float, rmax: float) -> bool:
	for i in 6:
		var p := around + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(rmin, rmax)
		if a.chain and p.distance_to(a.home) > a.radius:
			continue
		if _reachable(a, p):
			a.goal = p
			return true
	return false


func _go(a: Animal, state: State, speed: float, seconds: float) -> void:
	a.state = state
	a.want = speed
	a.timer = seconds


func _turn(a: Animal, to: Vector2, rate: float, delta: float) -> float:
	if to.length_squared() < 0.0004:
		return 0.0
	var diff := wrapf(atan2(-to.x, -to.y) - a.yaw, -PI, PI)
	a.yaw = wrapf(a.yaw + clampf(diff, -rate * delta, rate * delta), -PI, PI)
	return diff


func _drive(a: Animal, delta: float, turn_rate: float) -> bool:
	var ap := Vector2(a.pos.x, a.pos.z)
	var to := a.goal - ap
	var dist := to.length()
	if dist < 0.25:
		a.speed = 0.0
		return false
	var diff := _turn(a, to, turn_rate, delta)
	var aim := maxf(0.0, cos(diff))
	if dist < 1.0 and aim < 0.85:
		aim = 0.0
	a.speed = move_toward(a.speed, minf(a.want * aim * aim, dist * 3.0 + 0.4), delta * 9.0)
	if a.speed < 0.02:
		return true
	var fwd := Vector2(-sin(a.yaw), -cos(a.yaw))
	var step := minf(a.speed * delta, dist)
	var next := ap + fwd * step
	var blocked := Sight.inside_building(next + fwd * 0.2) or Sight.inside_building(next)
	if not blocked and a.ghost <= 0.0:
		blocked = not GroundClear.blocked_ray(_space, ap, next + fwd * (0.25 * a.sc), a.pos.y - a.perch + 0.35).is_empty()
		if not blocked and not a.wild and not a.walker and a.state != State.FLEE:
			var clear := _road_clear(next)
			blocked = clear < 0.2 and clear < _road_clear(ap)
	if blocked:
		a.speed = 0.0
		return false
	a.pos.x = next.x
	a.pos.z = next.y
	a.phase += step / (a.sc * float(AnimalMeshes.SPEC[a.kind]["hip"])) * 2.3
	return true


func _process(delta: float) -> void:
	if not enabled or player == null or not is_instance_valid(player) or streamer == null:
		_flush()
		return
	_time += delta
	if is_inside_tree():
		_space = get_world_3d().direct_space_state
	_bark_gap = maxf(0.0, _bark_gap - delta)
	var pp := Vector2(player.global_position.x, player.global_position.z)
	_still = _still + delta if _player_speed() < 0.3 else 0.0
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_PERIOD
		_scan(pp)
	_ped_t -= delta
	if _ped_t <= 0.0:
		_ped_t = 0.25
		_refresh_threats(pp)
	_walker_t -= delta
	if _walker_t <= 0.0:
		_walker_t = 2.0
		_try_walker(pp)
	_wild_t -= delta
	if _wild_t <= 0.0:
		_wild_t = 6.0
		_try_wild(pp)
	var i := _animals.size() - 1
	while i >= 0:
		var a: Animal = _animals[i]
		a.owed += delta
		var seen := _visible(a.pos)
		if not seen and a.owed < HIDDEN_STEP:
			i -= 1
			continue
		_update(a, a.owed, pp)
		a.owed = 0.0
		var at := Vector2(a.pos.x, a.pos.z)
		var limit := WILD_DESPAWN if a.wild else DESPAWN_RADIUS
		if at.distance_to(pp) > limit or (not seen and Sight.inside_building(at) and not _visible(a.pos)):
			_known.erase(a.key)
			_animals.remove_at(i)
		i -= 1
	_flush()


func _player_speed() -> float:
	if player is CharacterBody3D:
		return (player as CharacterBody3D).velocity.length()
	return 0.0


func _refresh_threats(pp: Vector2) -> void:
	_peds.clear()
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p3 := n as Node3D
		if p3 == null:
			continue
		var q := Vector2(p3.global_position.x, p3.global_position.z)
		if q.distance_squared_to(pp) < 90.0 * 90.0:
			_peds.append(q)
	_cars.clear()
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as RigidBody3D
		if v != null and v.linear_velocity.length_squared() > 4.0:
			_cars.append(Vector2(v.global_position.x, v.global_position.z))


func _car_near(p: Vector2, radius: float) -> Vector2:
	for q: Vector2 in _cars:
		if q.distance_squared_to(p) < radius * radius:
			return q
	return Vector2.INF


func _scan(pp: Vector2) -> void:
	var houses: Array = []
	var gates: Array = []
	var fences: Array = []
	for k: Vector2i in streamer.loaded_keys():
		var c := (Vector2(k) + Vector2(0.5, 0.5)) * streamer.chunk_size
		if c.distance_to(pp) > SPAWN_RADIUS + streamer.chunk_size * 0.75:
			continue
		for it: Array in streamer.yard_anim_chunk(k):
			if Vector2(it[0], it[1]).distance_to(pp) > SPAWN_RADIUS:
				continue
			match int(it[3]):
				43:
					houses.append(it)
				11:
					gates.append(it)
				12:
					fences.append(it)
	var dogs := dog_count()
	for it: Array in houses:
		if dogs >= MAX_DOGS:
			break
		var key := _akey(it[0], it[1])
		if _known.has(key) or _hash(it[0], it[1], 1.0) > 0.9:
			continue
		_spawn_dog(key, Vector2(it[0], it[1]), float(it[2]), true)
		dogs += 1
	for it: Array in gates:
		if dogs >= MAX_DOGS:
			break
		var key := _akey(it[0], it[1])
		if _known.has(key) or _hash(it[0], it[1], 2.0) > 0.2:
			continue
		var gp := Vector2(it[0], it[1])
		if houses.any(func(h: Array) -> bool: return Vector2(h[0], h[1]).distance_to(gp) < 25.0):
			continue
		var yaw := float(it[2])
		var nrm := Vector2(sin(yaw), cos(yaw))
		var inward := nrm if _road_clear(gp + nrm * 3.0) > _road_clear(gp - nrm * 3.0) else -nrm
		_spawn_dog(key, gp + inward * 2.6, yaw, false)
		dogs += 1
	var cats := cat_count()
	for it: Array in fences:
		if cats >= MAX_CATS - MAX_WALKERS:
			break
		var key := _akey(it[0], it[1])
		if _known.has(key) or _hash(it[0], it[1], 3.0) > 0.035:
			continue
		if _gone.has(key) and _time - float(_gone[key]) < 900.0:
			continue
		_spawn_fence_cat(key, Vector2(it[0], it[1]), float(it[2]))
		cats += 1


func _spawn_dog(key: Vector2i, hp: Vector2, yaw: float, house: bool) -> void:
	_known[key] = true
	var h1 := _hash(hp.x, hp.y, 5.0)
	var h2 := _hash(hp.x, hp.y, 6.0)
	var h3 := _hash(hp.x, hp.y, 7.0)
	var side := Vector2(cos(yaw), -sin(yaw)) * 1.5 * (1.0 if h2 < 0.5 else -1.0)
	var rest := hp
	if house and _road_clear(hp + side) > 0.5 and GroundClear.free_at(hp + side, 0.4):
		rest = hp + side
	if not GroundClear.free_at(rest, 0.2):
		return
	var a := Animal.new()
	a.key = key
	a.kind = DOG_KINDS[int(_hash(hp.x, hp.y, 8.0) * DOG_KINDS.size()) % DOG_KINDS.size()]
	a.home = rest
	a.sc = lerpf(0.82, 1.15, h1) * DOG_SCALE
	a.pitch = lerpf(1.45, 0.62, h1) * (1.2 if a.kind == AnimalMeshes.Kind.TERRIER or a.kind == AnimalMeshes.Kind.DACHSHUND else 1.0)
	a.coat = DOG_COATS[int(h2 * DOG_COATS.size()) % DOG_COATS.size()].lightened(h3 * 0.12)
	a.chain = house and h3 < 0.45
	a.friendly = _hash(hp.x, hp.y, 9.0) > 0.6
	a.radius = clampf(_road_clear(rest) - 0.8, 1.6, 2.8 if a.chain else 6.0)
	a.pos = Vector3(rest.x, _ground(rest), rest.y)
	a.yaw = h3 * TAU - PI
	a.state = State.LIE if h1 < 0.5 else State.STAND
	a.lie = 1.0 if a.state == State.LIE else 0.0
	a.timer = _rng.randf_range(3.0, 14.0)
	_animals.append(a)


func _spawn_fence_cat(key: Vector2i, fp: Vector2, yaw: float) -> void:
	var a := _new_cat(key, fp)
	a.perch = 1.75
	a.yaw = yaw + (0.0 if _hash(fp.x, fp.y, 9.0) < 0.5 else PI)
	a.pos = Vector3(fp.x, _ground(fp) + a.perch, fp.y)
	a.state = State.SIT
	a.sit = 1.0
	_known[key] = true
	_animals.append(a)


func _new_cat(key: Vector2i, p: Vector2) -> Animal:
	var a := Animal.new()
	a.cat = true
	a.key = key
	a.home = p
	var h1 := _hash(p.x, p.y, 11.0)
	var h2 := _hash(p.x, p.y, 12.0)
	a.kind = AnimalMeshes.Kind.CAT_FLUFFY if _hash(p.x, p.y, 14.0) < 0.3 else AnimalMeshes.Kind.CAT
	a.sc = lerpf(0.85, 1.1, h1) * CAT_SCALE
	a.coat = CAT_COATS[int(h2 * CAT_COATS.size()) % CAT_COATS.size()]
	a.friendly = _hash(p.x, p.y, 13.0) > 0.55
	a.radius = 9.0
	a.timer = _rng.randf_range(2.0, 6.0)
	a.yaw = h2 * TAU - PI
	return a


func _net() -> PedNetwork:
	if pedestrians != null and pedestrians.net_ok:
		return pedestrians.net
	return null


func _try_walker(pp: Vector2) -> void:
	var walkers := _animals.filter(func(a: Animal) -> bool: return a.walker).size()
	if walkers >= MAX_WALKERS or cat_count() >= MAX_CATS or Atmosphere.rain > 0.5:
		return
	var net := _net()
	for attempt in 6:
		var q := Vector2.INF
		if not haunts.is_empty() and attempt < 4:
			q = haunts[_rng.randi() % haunts.size()]
			var d := q.distance_to(pp)
			if d > 60.0 or d < 12.0:
				continue
		elif net != null:
			var p := pp + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(24.0, 60.0)
			var hit := net.nearest(p, 14.0)
			if not hit.is_empty():
				q = hit[2]
		if q == Vector2.INF or streamer.chunk_at(Vector3(q.x, 0.0, q.y)) == null or not GroundClear.free_at(q, 0.3):
			continue
		if _visible(Vector3(q.x, _ground(q), q.y)):
			continue
		var key := Vector2i(roundi(q.x * 2.0), roundi(q.y * 2.0) + 1000003)
		if _known.has(key):
			continue
		var a := _new_cat(key, q)
		a.walker = true
		a.pos = Vector3(q.x, _ground(q), q.y)
		_known[key] = true
		_animals.append(a)
		return


func _wild_hour() -> bool:
	return (Atmosphere.hour > 4.0 and Atmosphere.hour < 8.5) or (Atmosphere.hour > 18.5 and Atmosphere.hour < 21.5)


func _open_field(p: Vector2) -> bool:
	if streamer.chunk_at(Vector3(p.x, 0.0, p.y)) == null or not GroundClear.free_at(p, 1.0) or Sight.near_building(p, 25.0):
		return false
	if _net() != null and not _net().nearest(p, 20.0).is_empty():
		return false
	var surf := String(streamer.surface_at(Vector3(p.x, 0.0, p.y)).get("name", ""))
	return surf != "asphalt" and Terrain.water_depth(p.x, p.y) <= 0.0


func _try_wild(pp: Vector2) -> void:
	if not _wild_hour() or wild_count() >= MAX_WILD - 2:
		return
	for attempt in 8:
		var q := pp + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(38.0, 75.0)
		if not _open_field(q) or _visible(Vector3(q.x, _ground(q), q.y)):
			continue
		var deer := _rng.randf() < 0.55
		for i in (_rng.randi_range(1, 3) if deer else 1):
			var at := q + Vector2(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-3.0, 3.0)) * float(i)
			if wild_count() >= MAX_WILD or not GroundClear.free_at(at, 0.6):
				continue
			spawn_wild(at, deer)
		return


func spawn_wild(at: Vector2, deer: bool) -> void:
	var a := Animal.new()
	a.wild = true
	a.kind = AnimalMeshes.Kind.DEER if deer else AnimalMeshes.Kind.HARE
	a.key = Vector2i(roundi(at.x * 2.0), roundi(at.y * 2.0) + 2000003)
	a.sc = WILD_SCALE * _rng.randf_range(0.9, 1.1)
	a.coat = Color(0.55, 0.36, 0.2) if deer else Color(0.55, 0.45, 0.32)
	a.home = at
	a.pos = Vector3(at.x, _ground(at), at.y)
	a.yaw = _rng.randf() * TAU - PI
	a.state = State.SNIFF
	a.timer = _rng.randf_range(2.0, 6.0)
	_animals.append(a)


func visit(spot: Vector2) -> bool:
	var best: Animal = null
	var best_d := 45.0
	for a: Animal in _animals:
		if not a.cat or a.state == State.FLEE or a.perch > 0.2:
			continue
		var d := Vector2(a.pos.x, a.pos.z).distance_to(spot)
		if d < best_d and _reachable(a, spot):
			best = a
			best_d = d
	if best == null:
		return false
	best.goal = spot
	best.visiting = true
	_go(best, State.WALK, 1.6, 40.0)
	return true


func _pettable_dog(p: Vector2, radius: float) -> Animal:
	var best: Animal = null
	var best_d := radius
	for a: Animal in _animals:
		if a.cat or a.wild or a.speed > 0.6:
			continue
		var d := Vector2(a.pos.x, a.pos.z).distance_to(p)
		if d < best_d:
			best_d = d
			best = a
	return best


func dog_near(p: Vector2, radius := 1.6) -> Vector2:
	var a := _pettable_dog(p, radius)
	return Vector2.INF if a == null else Vector2(a.pos.x, a.pos.z)


func pet_dog(p: Vector2, seconds: float, radius := 1.6) -> Vector2:
	var a := _pettable_dog(p, radius)
	if a == null:
		return Vector2.INF
	a.pet = seconds
	_go(a, State.PET, 0.0, seconds)
	return Vector2(a.pos.x, a.pos.z)


func _update(a: Animal, delta: float, pp: Vector2) -> void:
	a.timer -= delta
	a.cool = maxf(0.0, a.cool - delta)
	a.ghost = maxf(0.0, a.ghost - delta)
	a.check -= delta
	var ap := Vector2(a.pos.x, a.pos.z)
	if a.check <= 0.0:
		a.check = 0.2
		a.grounded = Vector2.INF
		if a.wild:
			_sense_wild(a, ap, pp)
		elif a.cat:
			_sense_cat(a, ap, pp)
		else:
			_sense_dog(a, ap, pp)
	var moving := false
	match a.state:
		State.WALK, State.FLEE:
			moving = _drive(a, delta, 9.0 if a.state == State.FLEE else 4.5)
			if not moving or a.timer <= 0.0:
				_arrive(a)
		State.ALERT:
			if not a.cat and not a.wild and a.goal.distance_to(ap) > 0.35:
				moving = _drive(a, delta, 7.0)
			if not moving:
				a.speed = 0.0
				_turn(a, a.tgt - ap, 5.0, delta)
			if a.timer <= 0.0:
				_idle(a)
		State.PET:
			a.pet = maxf(0.0, a.pet - delta)
			a.speed = 0.0
			a.burst = 0
			_turn(a, pp - ap, 4.0, delta)
			if a.pet <= 0.0:
				_idle(a)
		_:
			a.speed = 0.0
			if a.timer <= 0.0:
				_idle(a)
	_bark(a, delta)
	_pose(a, delta, Vector2(a.pos.x, a.pos.z), pp)
	if a.drop_t > 0.0:
		a.drop_t = maxf(0.0, a.drop_t - delta * 2.6)
		a.perch = 1.75 * a.drop_t + sin(a.drop_t * PI) * 0.35
	ap = Vector2(a.pos.x, a.pos.z)
	if ap != a.grounded:
		a.grounded = ap
		a.floor_y = _ground(ap)
	a.pos.y = a.floor_y + a.perch


func _idle(a: Animal) -> void:
	var ap := Vector2(a.pos.x, a.pos.z)
	a.speed = 0.0
	if a.perch > 0.2:
		_go(a, State.SIT if _rng.randf() < 0.6 else State.LIE, 0.0, _rng.randf_range(6.0, 16.0))
		return
	var night := Atmosphere.night > 0.6
	var roll := _rng.randf()
	if a.wild:
		if roll < 0.2 and _pick_goal(a, ap, 2.0, 7.0):
			_go(a, State.WALK, 1.0 if a.kind == AnimalMeshes.Kind.DEER else 2.2, 10.0)
		else:
			_go(a, State.SNIFF if roll < 0.75 else State.STAND, 0.0, _rng.randf_range(2.0, 6.0))
		return
	if night and roll < 0.7:
		_go(a, State.LIE, 0.0, _rng.randf_range(12.0, 30.0))
	elif roll < 0.38:
		if _pick_goal(a, ap if a.walker else a.home, 1.0, a.radius):
			_go(a, State.WALK, 0.9 if a.cat else 1.3, 14.0)
		else:
			_go(a, State.SNIFF, 0.0, _rng.randf_range(1.5, 4.0))
	elif roll < 0.55:
		_go(a, State.SNIFF, 0.0, _rng.randf_range(1.5, 4.0))
	elif roll < 0.78:
		_go(a, State.SIT, 0.0, _rng.randf_range(4.0, 12.0))
	elif roll < 0.92:
		_go(a, State.LIE, 0.0, _rng.randf_range(8.0, 22.0))
	else:
		_go(a, State.STAND, 0.0, _rng.randf_range(2.0, 5.0))


func _arrive(a: Animal) -> void:
	if a.visiting:
		a.visiting = false
		a.speed = 0.0
		_go(a, State.SNIFF, 0.0, _rng.randf_range(8.0, 16.0))
		return
	_idle(a)


func _sense_dog(a: Animal, ap: Vector2, pp: Vector2) -> void:
	if a.state == State.PET:
		return
	var near := INF
	var who := Vector2.INF
	var d := ap.distance_to(pp)
	if d < (10.0 if Atmosphere.night > 0.5 else 8.0):
		near = d
		who = pp
	if not a.friendly:
		for q: Vector2 in _peds:
			var dq := ap.distance_to(q)
			if dq < 4.5 and dq < near:
				near = dq
				who = q
	if who == Vector2.INF:
		a.seen = maxf(0.0, a.seen - 0.6)
		return
	a.tgt = who
	a.seen = minf(a.seen + 0.2, 20.0)
	if a.seen > 14.0 or (a.friendly and a.state == State.SIT):
		return
	if a.state != State.ALERT:
		var off := who - a.home
		var lim := minf(a.radius, maxf(0.0, off.length() - 1.6))
		var want := a.home + off.normalized() * lim
		a.goal = want if _reachable(a, want) else ap
		_go(a, State.ALERT, 3.0 if a.chain else 3.8, 2.5)
		if not a.friendly and a.burst == 0 and a.cool <= 0.0:
			a.burst = _rng.randi_range(2, 5)
			a.bark_t = 0.25
	else:
		a.timer = maxf(a.timer, 1.0)
		if a.friendly and ap.distance_to(a.goal) < 0.4:
			_go(a, State.SIT, 0.0, 4.0)
		elif not a.friendly and a.burst == 0 and a.cool <= 0.0 and near < 6.0:
			a.burst = _rng.randi_range(2, 4)


func _flee(a: Animal, from: Vector2, speed: float, reach: float) -> void:
	var ap := Vector2(a.pos.x, a.pos.z)
	var away := ap - from
	var base := away.angle() if away.length() > 0.1 else _rng.randf() * TAU
	var best := Vector2.INF
	for turn: float in [0.0, 0.6, -0.6, 1.3, -1.3, 2.1, -2.1]:
		var dir := Vector2.from_angle(base + turn)
		for k: float in [1.0, 0.6, 0.35]:
			var p := ap + dir * reach * k
			if GroundClear.free_at(p, 0.3) and GroundClear.line_free(_space, ap, p, a.pos.y - a.perch + 0.35, 0.2):
				best = p
				break
		if best != Vector2.INF:
			break
	if best == Vector2.INF:
		return
	a.goal = best
	a.visiting = false
	_go(a, State.FLEE, speed, reach / speed + 1.5)
	a.yaw = atan2(-(best.x - ap.x), -(best.y - ap.y))
	if a.perch > 0.2 and a.drop_t <= 0.0:
		_gone[a.key] = _time
		a.ghost = 1.0
		a.drop_t = 1.0


func _sense_cat(a: Animal, ap: Vector2, pp: Vector2) -> void:
	if a.state == State.FLEE:
		return
	var d := ap.distance_to(pp)
	var pv := _player_speed()
	var car := _car_near(ap, 8.0)
	if car != Vector2.INF:
		_flee(a, car, 6.0, 14.0)
		return
	var calm := a.friendly and pv < 1.8
	if (d < 3.0 and pv > 0.5 and not calm) or (d < 7.0 and pv > 3.0):
		_flee(a, pp, 6.0, 14.0)
	elif a.friendly and a.perch < 0.2 and _still > 2.5 and d < 7.0 and d > 1.2 and player.visible and a.state != State.WALK:
		var goal := pp + Vector2.from_angle(_rng.randf() * TAU) * 0.8
		if _reachable(a, goal):
			a.goal = goal
			_go(a, State.WALK, 1.0, 8.0)


func _sense_wild(a: Animal, ap: Vector2, pp: Vector2) -> void:
	if a.state == State.FLEE:
		return
	var from := _car_near(ap, 35.0)
	var d := ap.distance_to(pp)
	if d < 18.0 or (d < 30.0 and _player_speed() > 3.0):
		from = pp
	if from != Vector2.INF:
		_flee(a, from, 9.0 if a.kind == AnimalMeshes.Kind.DEER else 8.0, 45.0)
	elif d < 34.0 and a.state != State.ALERT:
		a.tgt = pp
		_go(a, State.ALERT, 0.0, 3.0)


func _bark(a: Animal, delta: float) -> void:
	if a.burst <= 0:
		return
	a.bark_t -= delta
	if a.bark_t <= 0.0:
		a.burst -= 1
		a.bark_t = _rng.randf_range(0.32, 0.65)
		_play_bark(a)
		if a.burst == 0:
			a.cool = _rng.randf_range(3.0, 7.0)


func _pose(a: Animal, delta: float, ap: Vector2, pp: Vector2) -> void:
	a.lie = move_toward(a.lie, 1.0 if a.state == State.LIE else 0.0, delta * 1.8)
	a.sit = move_toward(a.sit, 1.0 if a.state == State.SIT or a.state == State.PET else 0.0, delta * 2.4)
	var hp := 0.0
	var hy := 0.0
	if a.state == State.SNIFF:
		hp = -1.15 + sin(_time * 5.0 + a.phase) * 0.1
	elif a.state == State.LIE:
		hp = -0.15
	elif a.state == State.ALERT:
		hp = 0.15
	if a.burst > 0 and a.bark_t < 0.14:
		hp += 0.3
	var to := pp - ap
	if a.state != State.SNIFF and to.length() < (34.0 if a.wild else 7.0):
		var rel := wrapf(atan2(-to.x, -to.y) - a.yaw, -PI, PI)
		if absf(rel) < 1.9:
			hy = clampf(rel, -1.1, 1.1)
	a.head_pitch = lerpf(a.head_pitch, hp, minf(1.0, delta * 6.0))
	a.head_yaw = lerpf(a.head_yaw, hy, minf(1.0, delta * 4.0))
	var happy := a.state == State.PET or (a.state == State.ALERT and a.friendly) or a.burst > 0
	a.wag += delta * (16.0 if happy else (1.6 if a.cat else 3.0))


func _flush() -> void:
	if _bodies.is_empty():
		return
	var per_kind := PackedInt32Array()
	per_kind.resize(_bodies.size())
	var legs := 0
	var tails := [0, 0]
	var chains: Array = []
	var middle := player.global_position if player != null and is_instance_valid(player) else Vector3.INF
	for a: Animal in _animals:
		var k := int(a.kind)
		var idx := per_kind[k]
		if idx >= MAX_DOGS:
			continue
		if camera != null and middle.is_finite() and not _visible(a.pos.move_toward(Vector3(middle.x, a.pos.y, middle.z), 3.0)):
			continue
		per_kind[k] += 1
		var spec: Dictionary = AnimalMeshes.SPEC[k]
		var s := a.sc
		var l: float = spec["len"]
		var w: float = spec["wide"]
		var hip: float = spec["hip"]
		var yb := Basis(Vector3.UP, a.yaw)
		var pivot := Vector3(0.0, hip, l * 0.3)
		var rock := a.sit * (0.72 if a.cat else 0.55)
		var bob := absf(sin(a.phase)) * 0.025 * clampf(a.speed, 0.0, 1.5)
		var bound := 0.0
		if a.kind == AnimalMeshes.Kind.HARE and a.speed > 0.5:
			bound = absf(sin(a.phase * 0.5)) * 0.3
			rock = sin(a.phase * 0.5 + 0.8) * 0.3
		var drop := maxf(0.0, hip - w * 0.85) * a.lie
		var sit_drop := maxf(0.0, hip - w * 1.05) * a.sit * (1.0 - a.lie)
		var tilt := Basis(Vector3.RIGHT, rock)
		var root := Transform3D(yb.scaled_local(Vector3.ONE * s), a.pos + Vector3(0.0, (bob + bound - drop - sit_drop) * s, 0.0))
		var body_xf := root * Transform3D(tilt, pivot - tilt * pivot)
		_bodies[k].set_instance_transform(idx, body_xf)
		_bodies[k].set_instance_color(idx, a.coat)
		var neck: Vector3 = spec["neck"]
		var head_basis := yb * Basis(Vector3.UP, a.head_yaw) * Basis(Vector3.RIGHT, a.head_pitch)
		_heads[k].set_instance_transform(idx, Transform3D(head_basis.scaled_local(Vector3.ONE * s), body_xf * neck))
		_heads[k].set_instance_color(idx, a.coat)
		var up_len: float = spec["upper"]
		var low_len: float = spec["lower"]
		var thick: float = spec["leg"]
		for li in 4:
			var front := li < 2
			var side := -1.0 if li % 2 == 0 else 1.0
			var at := body_xf * Vector3(side * w * 0.6, hip + w * 0.05, l * (-0.3 if front else 0.3))
			var step_phase := a.phase + (0.0 if (li == 0 or li == 3) else PI)
			var amp := clampf(a.speed * 0.45, 0.0, 0.75)
			var ua := (-0.06 if front else 0.38) + sin(step_phase) * amp
			var la := (0.04 if front else -0.42) + sin(step_phase) * amp * 0.6 - maxf(0.0, cos(step_phase)) * amp * (0.9 if front else -0.4)
			var fold := a.lie if front else maxf(a.lie, a.sit)
			ua = lerpf(ua, 1.45, fold)
			la = lerpf(la, 1.5 if front else -1.35, fold)
			var k_len := 1.0
			if fold < 1.0:
				var reach := (up_len * cos(ua) + low_len * cos(la)) * s
				var need := at.y - (a.pos.y + bound * s) - thick * s * 0.25
				k_len = lerpf(clampf(need / maxf(reach, 0.05), 0.7, 1.3), 1.0, fold)
			var ub := yb * Basis(Vector3.RIGHT, ua)
			var knee := at + ub * Vector3(0.0, -up_len * k_len * s, 0.0)
			var lb := yb * Basis(Vector3.RIGHT, la)
			_upper.set_instance_transform(legs, Transform3D(ub.scaled_local(Vector3(thick * s, up_len * k_len * s, thick * s)), at))
			_upper.set_instance_color(legs, a.coat)
			_lower.set_instance_transform(legs, Transform3D(lb.scaled_local(Vector3(thick * s, low_len * k_len * s, thick * s)), knee))
			_lower.set_instance_color(legs, a.coat)
			legs += 1
		var t := 1 if a.kind == AnimalMeshes.Kind.SPITZ or a.kind == AnimalMeshes.Kind.CAT_FLUFFY or a.kind == AnimalMeshes.Kind.HARE else 0
		var up: float = spec["tail_up"]
		var wag := sin(a.wag) * (0.25 if a.cat else 0.45)
		up = lerpf(up, -0.15, maxf(a.lie, a.sit))
		if a.state == State.FLEE:
			up = 0.1
		var curl := 1.7 * maxf(a.lie, a.sit) if a.cat else 0.0
		var tb := yb * Basis(Vector3.UP, wag + curl) * Basis(Vector3.RIGHT, -up)
		var tl: float = spec["tail_len"]
		var tail_at: Vector3 = spec["tail"]
		_tails[t].set_instance_transform(tails[t], Transform3D(tb.scaled_local(Vector3.ONE * tl * s), body_xf * tail_at))
		_tails[t].set_instance_color(tails[t], a.coat)
		tails[t] += 1
		if a.chain:
			chains.append([Vector3(a.home.x, _ground(a.home) + 0.5, a.home.y), body_xf * neck])
	for k in _bodies.size():
		_bodies[k].visible_instance_count = per_kind[k]
		_heads[k].visible_instance_count = per_kind[k]
	_upper.visible_instance_count = legs
	_lower.visible_instance_count = legs
	_tails[0].visible_instance_count = tails[0]
	_tails[1].visible_instance_count = tails[1]
	_chain_mesh.clear_surfaces()
	if not chains.is_empty():
		_chain_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for c: Array in chains:
			var p0: Vector3 = c[0]
			var p1: Vector3 = c[1]
			var mid := (p0 + p1) * 0.5 + Vector3(0, -0.15, 0)
			_chain_mesh.surface_add_vertex(p0)
			_chain_mesh.surface_add_vertex(mid)
			_chain_mesh.surface_add_vertex(mid)
			_chain_mesh.surface_add_vertex(p1)
		_chain_mesh.surface_end()
