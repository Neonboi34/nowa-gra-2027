class_name YardAnimalManager
extends Node3D

const MAX_DOGS := 24
const MAX_CATS := 16
const MAX_WALKERS := 4
const SPAWN_RADIUS := 66.0
const DESPAWN_RADIUS := 84.0
const SCAN_PERIOD := 1.0
const DOG_SCALE := 1.3
const CAT_SCALE := 1.55
const BARK_VOICES := 4
const BARK_VARIANTS := 3
const RATE := 22050
const DOG_COATS := [
	Color(0.5, 0.33, 0.2), Color(0.1, 0.09, 0.09), Color(0.75, 0.6, 0.38),
	Color(0.82, 0.8, 0.74), Color(0.3, 0.2, 0.12), Color(0.58, 0.58, 0.55),
	Color("ad6135"), Color("d3bd8f"), Color("4a505b"), Color("f0e9d8"),
]
const DOG_SHAPES := [Vector3.ONE, Vector3(0.86, 0.65, 1.23), Vector3(1.29, 0.91, 0.96), Vector3(0.79, 1.17, 1.1)]
const CAT_COATS := [
	Color(0.08, 0.08, 0.09), Color(0.85, 0.5, 0.2), Color(0.55, 0.55, 0.58),
	Color(0.88, 0.86, 0.8), Color(0.45, 0.33, 0.22),
]
const DOG_LEGS := [Vector3(-0.09, 0.3, -0.2), Vector3(0.09, 0.3, -0.2), Vector3(-0.09, 0.3, 0.22), Vector3(0.09, 0.3, 0.22)]
const CAT_LEGS := [Vector3(-0.045, 0.16, -0.12), Vector3(0.045, 0.16, -0.12), Vector3(-0.045, 0.16, 0.12), Vector3(0.045, 0.16, 0.12)]
const DOG_TAIL := Vector3(0.0, 0.5, 0.31)
const CAT_TAIL := Vector3(0.0, 0.24, 0.18)

class Animal:
	var cat := false
	var key := Vector2i.ZERO
	var pos := Vector3.ZERO
	var yaw := 0.0
	var sc := 1.0
	var shape := Vector3.ONE
	var marking := -1
	var patch := Color.WHITE
	var coat := Color.WHITE
	var home := Vector2.ZERO
	var rest := Vector2.ZERO
	var radius := 4.0
	var chain := false
	var lie := 1.0
	var gait := 0.0
	var phase := 0.0
	var wag := 0.0
	var alert := 0.0
	var tgt := Vector2.ZERO
	var seen := false
	var check := 0.0
	var burst := 0
	var bark_t := 0.0
	var cool := 0.0
	var night_t := 10.0
	var pitch := 1.0
	var perch := 0.0
	var mode := 0
	var goal := Vector2.ZERO
	var timer := 0.0
	var flee_t := 0.0
	var walker := false
	var look_t := 0.0
	var pet := 0.0
	var safe_t := 0.0
	var stuck := 0.0
	var ghost := 0.0

var player: Node3D
var streamer: WorldStreamer
var pedestrians: PedestrianManager
var camera: Camera3D
var enabled := true

var _rng := RandomNumberGenerator.new()
var _animals: Array = []
var _known: Dictionary = {}
var _gone: Dictionary = {}
var _marked := PackedInt32Array([0, 0, 0, 0])
var _mm: Array[MultiMesh] = []
var _chain_mesh := ImmediateMesh.new()
var _scan_t := 0.0
var _walker_t := 2.0
var _peds: PackedVector2Array = PackedVector2Array()
var _ped_t := 0.0
var _barks: Array[AudioStreamWAV] = []
var _voices: Array[AudioStreamPlayer3D] = []
var _bark_gap := 0.0
var _time := 0.0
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


func dog_count() -> int:
	var n := 0
	for a: Animal in _animals:
		if not a.cat:
			n += 1
	return n


func cat_count() -> int:
	return _animals.size() - dog_count()


func _hash(x: float, z: float, salt: float) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233 + salt * 37.719) * 43758.5453, 1.0)


func _akey(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 2.0), roundi(z * 2.0))


func _box_into(acc: Dictionary, size: Vector3, off: Vector3, col: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var a := box.get_mesh_arrays()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var base: int = (acc["v"] as PackedVector3Array).size()
	for k in verts.size():
		acc["v"].append(verts[k] + off)
		acc["n"].append(norms[k])
		acc["c"].append(col)
	for k in idx:
		acc["i"].append(k + base)


func _mesh_from(acc: Dictionary) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = acc["v"]
	arr[Mesh.ARRAY_NORMAL] = acc["n"]
	arr[Mesh.ARRAY_COLOR] = acc["c"]
	arr[Mesh.ARRAY_INDEX] = acc["i"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	return mesh


func _acc() -> Dictionary:
	return {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}


func _add_mm(mesh: ArrayMesh, count: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)
	_mm.append(mm)


func _build_multimeshes() -> void:
	var white := Color.WHITE
	var dark := Color(0.55, 0.55, 0.55)
	var pink := Color(0.95, 0.8, 0.8)
	var body := _acc()
	_box_into(body, Vector3(0.26, 0.26, 0.62), Vector3(0, 0.42, 0), white)
	_box_into(body, Vector3(0.2, 0.2, 0.22), Vector3(0, 0.58, -0.4), white)
	_box_into(body, Vector3(0.1, 0.09, 0.14), Vector3(0, 0.54, -0.55), dark)
	_box_into(body, Vector3(0.05, 0.1, 0.06), Vector3(-0.08, 0.7, -0.36), dark)
	_box_into(body, Vector3(0.05, 0.1, 0.06), Vector3(0.08, 0.7, -0.36), dark)
	var leg := _acc()
	_box_into(leg, Vector3(0.07, 0.3, 0.07), Vector3(0, -0.15, 0), white)
	var tail := _acc()
	_box_into(tail, Vector3(0.045, 0.045, 0.3), Vector3(0, 0, 0.15), white)
	_add_mm(_mesh_from(body), MAX_DOGS)
	_add_mm(_mesh_from(leg), MAX_DOGS * 4)
	_add_mm(_mesh_from(tail), MAX_DOGS)
	var cb := _acc()
	_box_into(cb, Vector3(0.13, 0.13, 0.34), Vector3(0, 0.22, 0), white)
	_box_into(cb, Vector3(0.12, 0.11, 0.1), Vector3(0, 0.3, -0.21), white)
	_box_into(cb, Vector3(0.04, 0.05, 0.03), Vector3(-0.04, 0.37, -0.2), dark)
	_box_into(cb, Vector3(0.04, 0.05, 0.03), Vector3(0.04, 0.37, -0.2), dark)
	_box_into(cb, Vector3(0.04, 0.03, 0.02), Vector3(0, 0.29, -0.26), pink)
	var cl := _acc()
	_box_into(cl, Vector3(0.045, 0.16, 0.045), Vector3(0, -0.08, 0), white)
	var ct := _acc()
	_box_into(ct, Vector3(0.035, 0.035, 0.3), Vector3(0, 0, 0.15), white)
	_add_mm(_mesh_from(cb), MAX_CATS)
	_add_mm(_mesh_from(cl), MAX_CATS * 4)
	_add_mm(_mesh_from(ct), MAX_CATS)


	var spots := _acc()
	for i in 3:
		_box_into(spots, Vector3(0.108, 0.053, 0.103), Vector3(0.061 * cos(PI * i), 0.53, (i - 1) * 0.19), white)
	_add_mm(_mesh_from(spots), MAX_DOGS)
	var saddle := _acc()
	_box_into(saddle, Vector3(0.268, 0.174, 0.36), Vector3(0, 0.47, 0.06), white)
	_add_mm(_mesh_from(saddle), MAX_DOGS)
	var stripes := _acc()
	for i in 4:
		_box_into(stripes, Vector3(0.134, 0.093, 0.029), Vector3(0, 0.243, -0.116 + i * 0.078), white)
	_add_mm(_mesh_from(stripes), MAX_CATS)
	var calico := _acc()
	_box_into(calico, Vector3(0.091, 0.1, 0.138), Vector3(0.023, 0.24, 0.083), Color("302929"))
	_box_into(calico, Vector3(0.09, 0.105, 0.132), Vector3(-0.024, 0.24, -0.07), Color("c87438"))
	_add_mm(_mesh_from(calico), MAX_CATS)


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


func _process(delta: float) -> void:
	if not enabled or player == null or not is_instance_valid(player) or streamer == null:
		_flush()
		return
	_time += delta
	if is_inside_tree():
		_space = get_world_3d().direct_space_state
	_bark_gap = maxf(0.0, _bark_gap - delta)
	var pp := Vector2(player.global_position.x, player.global_position.z)
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_PERIOD
		_scan(pp)
	_ped_t -= delta
	if _ped_t <= 0.0:
		_ped_t = 0.25
		_refresh_peds(pp)
	_walker_t -= delta
	if _walker_t <= 0.0:
		_walker_t = 3.0
		_try_walker(pp)
	var i := _animals.size() - 1
	while i >= 0:
		var a: Animal = _animals[i]
		if a.cat:
			_update_cat(a, delta, pp)
		else:
			_update_dog(a, delta, pp)
		if Vector2(a.pos.x, a.pos.z).distance_to(pp) > DESPAWN_RADIUS or (a.cat and a.mode == 2 and a.flee_t <= 0.0):
			_known.erase(a.key)
			_animals.remove_at(i)
		i -= 1
	_flush()


func _refresh_peds(pp: Vector2) -> void:
	_peds.clear()
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p3 := n as Node3D
		if p3 == null:
			continue
		var q := Vector2(p3.global_position.x, p3.global_position.z)
		if q.distance_squared_to(pp) < 90.0 * 90.0:
			_peds.append(q)


func _scan(pp: Vector2) -> void:
	var houses: Array = []
	var gates: Array = []
	var fences: Array = []
	var reach := SPAWN_RADIUS
	for k: Vector2i in streamer.loaded_keys():
		var cx := (float(k.x) + 0.5) * streamer.chunk_size
		var cz := (float(k.y) + 0.5) * streamer.chunk_size
		if Vector2(cx, cz).distance_to(pp) > reach + streamer.chunk_size * 0.75:
			continue
		for it: Array in streamer.yard_anim_chunk(k):
			var p := Vector2(it[0], it[1])
			if p.distance_to(pp) > reach:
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
		var near_house := false
		for h: Array in houses:
			if Vector2(h[0], h[1]).distance_to(Vector2(it[0], it[1])) < 25.0:
				near_house = true
				break
		if near_house:
			continue
		var gp := Vector2(it[0], it[1])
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
	var a := Animal.new()
	a.key = key
	_known[key] = true
	if Sight.inside_building(hp):
		return
	a.home = hp
	var h1 := _hash(hp.x, hp.y, 5.0)
	var h2 := _hash(hp.x, hp.y, 6.0)
	var h3 := _hash(hp.x, hp.y, 7.0)
	a.sc = lerpf(0.55, 1.32, h1) * DOG_SCALE
	a.shape = DOG_SHAPES[int(_hash(hp.x, hp.y, 8.0) * DOG_SHAPES.size())]
	a.marking = int(_hash(hp.x, hp.y, 9.0) * 3.0) - 1
	a.pitch = lerpf(1.45, 0.62, h1)
	a.coat = DOG_COATS[int(h2 * DOG_COATS.size()) % DOG_COATS.size()].lightened(h3 * 0.12)
	a.patch = Color("352d2a") if a.coat.get_luminance() > 0.48 else Color("dfcda8")
	a.chain = house and h3 < 0.45
	var clear := _road_clear(hp)
	a.radius = clampf(clear - 0.8, 1.6, 2.8 if a.chain else 6.0)
	var side := Vector2(cos(yaw), -sin(yaw)) * (0.9 + a.sc * 0.4) * (1.0 if h2 < 0.5 else -1.0)
	if not house:
		side = Vector2.ZERO
	a.rest = hp + side if _road_clear(hp + side) > 0.5 and GroundClear.free_at(hp + side, 0.4) else hp
	if not GroundClear.free_at(a.rest, 0.2):
		return
	a.pos = Vector3(a.rest.x, _ground(a.rest), a.rest.y)
	a.yaw = h3 * TAU
	a.phase = h1 * TAU
	a.check = _rng.randf() * 0.3
	a.night_t = _rng.randf_range(4.0, 30.0)
	_animals.append(a)


func _spawn_fence_cat(key: Vector2i, fp: Vector2, yaw: float) -> void:
	var a := _new_cat(key, fp)
	a.perch = 1.18
	a.yaw = yaw + (0.0 if _hash(fp.x, fp.y, 9.0) < 0.5 else PI)
	a.pos = Vector3(fp.x, _ground(fp) + a.perch, fp.y)
	_known[key] = true
	_animals.append(a)


func _new_cat(key: Vector2i, p: Vector2) -> Animal:
	var a := Animal.new()
	a.cat = true
	a.key = key
	a.home = p
	var h1 := _hash(p.x, p.y, 11.0)
	var h2 := _hash(p.x, p.y, 12.0)
	a.sc = lerpf(0.85, 1.1, h1) * CAT_SCALE
	var kind := int(h2 * CAT_COATS.size())
	a.coat = CAT_COATS[kind]
	if kind == 2 or kind == 4:
		a.marking = 2
		a.patch = a.coat.darkened(0.54)
	elif kind == 3:
		a.marking = 3
	a.phase = h1 * TAU
	a.timer = _rng.randf_range(2.0, 6.0)
	a.yaw = h2 * TAU
	return a


func _net() -> PedNetwork:
	if pedestrians != null and pedestrians.net_ok:
		return pedestrians.net
	return null


func _try_walker(pp: Vector2) -> void:
	var walkers := 0
	for a: Animal in _animals:
		if a.walker:
			walkers += 1
	if walkers >= MAX_WALKERS or _animals.size() >= MAX_CATS or Atmosphere.rain > 0.5:
		return
	var net := _net()
	if net == null:
		return
	for attempt in 5:
		var p := pp + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(24.0, 60.0)
		if streamer.chunk_at(Vector3(p.x, 0.0, p.y)) == null:
			continue
		var hit := net.nearest(p, 14.0)
		if hit.is_empty():
			continue
		var q: Vector2 = hit[2]
		if _visible(Vector3(q.x, _ground(q), q.y)):
			continue
		var key := Vector2i(roundi(q.x * 2.0), roundi(q.y * 2.0) + 1000003)
		var a := _new_cat(key, q)
		a.walker = true
		a.pos = Vector3(q.x, _ground(q), q.y)
		_known[key] = true
		_animals.append(a)
		return


func _nearest_threat(a: Animal, pp: Vector2, radius: float) -> Vector2:
	var ap := Vector2(a.pos.x, a.pos.z)
	var best := Vector2.INF
	var bd := radius
	var d := ap.distance_to(pp)
	if d < bd:
		bd = d
		best = pp
	for q in _peds:
		var dq := ap.distance_to(q)
		if dq < bd:
			bd = dq
			best = q
	return best


func _pettable_dog(p: Vector2, radius: float) -> Animal:
	var best: Animal = null
	var best_d := radius
	for a: Animal in _animals:
		if a.cat or a.walker or a.gait > 0.6:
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
	return Vector2(a.pos.x, a.pos.z)


func _walk(a: Animal, move: Vector2, radius: float) -> bool:
	var ap := Vector2(a.pos.x, a.pos.z)
	var allowed := move
	if a.ghost <= 0.0 and a.perch < 0.3:
		allowed = GroundClear.step(_space, ap, move, a.pos.y - a.perch + 0.3, radius)
	a.pos.x += allowed.x
	a.pos.z += allowed.y
	return allowed.length_squared() >= move.length_squared() * GroundClear.STUCK_FRACTION * GroundClear.STUCK_FRACTION


func _keep_out(a: Animal, delta: float) -> void:
	a.ghost = maxf(0.0, a.ghost - delta)
	a.safe_t -= delta
	if a.safe_t > 0.0 or a.perch > 0.3:
		return
	a.safe_t = 0.6
	var ap := Vector2(a.pos.x, a.pos.z)
	if Sight.inside_building(ap):
		var q := GroundClear.settle(ap, 0.4)
		a.pos.x = q.x
		a.pos.z = q.y


func _update_pet(a: Animal, delta: float, pp: Vector2) -> void:
	a.pet = maxf(0.0, a.pet - delta)
	a.alert = 0.0
	a.burst = 0
	a.cool = 2.0
	a.seen = false
	a.check = 0.3
	a.lie = move_toward(a.lie, 0.45, delta * 3.0)
	a.gait = move_toward(a.gait, 0.0, delta * 8.0)
	var fl := pp - Vector2(a.pos.x, a.pos.z)
	if fl.length() > 0.2:
		a.yaw = lerp_angle(a.yaw, atan2(-fl.x, -fl.y), minf(1.0, delta * 6.0))
	a.wag += delta * 26.0
	a.pos.y = _ground(Vector2(a.pos.x, a.pos.z))


func _update_dog(a: Animal, delta: float, pp: Vector2) -> void:
	if a.pet > 0.0:
		_update_pet(a, delta, pp)
		return
	_keep_out(a, delta)
	var night := Atmosphere.night > 0.5
	a.check -= delta
	a.cool = maxf(0.0, a.cool - delta)
	if a.check <= 0.0:
		a.check = 0.2
		var t := _nearest_threat(a, pp, 14.0 if night else 12.0)
		a.seen = t != Vector2.INF
		if a.seen:
			a.tgt = t
			a.alert = 4.0
			if a.burst == 0 and a.cool <= 0.0:
				a.burst = _rng.randi_range(3, 7)
	a.alert = maxf(0.0, a.alert - delta)
	var ap := Vector2(a.pos.x, a.pos.z)
	var want := a.rest
	var speed := 1.5
	if a.alert > 0.0:
		var off := a.tgt - a.home
		var lim := a.radius
		if off.length() > lim:
			off = off.normalized() * lim
		want = a.home + off
		speed = 3.4 if a.chain else 5.2
		a.lie = move_toward(a.lie, 0.0, delta * 5.0)
	elif night and a.night_t <= 0.0:
		a.night_t = _rng.randf_range(10.0, 35.0)
		a.burst = _rng.randi_range(2, 5)
		a.lie = 0.0
	else:
		a.night_t -= delta
	var to := want - ap
	var dl := to.length()
	var moving := dl > 0.35
	if moving:
		if a.lie < 0.3 or a.alert > 0.0:
			var step := to / dl * minf(dl, speed * delta)
			if _walk(a, step, a.sc * 0.3):
				a.stuck = maxf(0.0, a.stuck - delta)
			else:
				a.stuck += delta
				if a.stuck > 0.7:
					a.stuck = 0.0
					a.alert = 0.0
					a.rest = Vector2(a.pos.x, a.pos.z)
			a.yaw = lerp_angle(a.yaw, atan2(-to.x, -to.y), minf(1.0, delta * 9.0))
			a.gait = move_toward(a.gait, minf(1.0, speed / 3.5), delta * 6.0)
			a.phase += delta * (9.0 + speed * 1.5)
		else:
			a.lie = move_toward(a.lie, 0.0, delta * 2.0)
	else:
		a.gait = move_toward(a.gait, 0.0, delta * 8.0)
		if a.alert > 0.0:
			var fl := a.tgt - ap
			if fl.length() > 0.2:
				a.yaw = lerp_angle(a.yaw, atan2(-fl.x, -fl.y), minf(1.0, delta * 8.0))
		elif a.burst == 0 and not night:
			a.lie = move_toward(a.lie, 1.0, delta * 0.4)
		elif a.burst == 0:
			a.lie = move_toward(a.lie, 0.8, delta * 0.3)
	if a.burst > 0:
		a.bark_t -= delta
		if a.bark_t <= 0.0:
			a.burst -= 1
			a.bark_t = _rng.randf_range(0.32, 0.65)
			_play_bark(a)
			if a.burst == 0:
				a.cool = _rng.randf_range(1.5, 3.5)
	a.wag += delta * (16.0 if (a.alert > 0.0 or a.burst > 0) else 4.0)
	a.pos.y = _ground(Vector2(a.pos.x, a.pos.z))


func _update_cat(a: Animal, delta: float, pp: Vector2) -> void:
	_keep_out(a, delta)
	var ap := Vector2(a.pos.x, a.pos.z)
	a.wag += delta * 2.0
	a.check -= delta
	if a.mode != 2 and a.check <= 0.0:
		a.check = 0.15
		var d := ap.distance_to(pp)
		var pv := 0.0
		if player is CharacterBody3D:
			pv = (player as CharacterBody3D).velocity.length()
		var from := Vector2.INF
		if d < 3.0 or (d < 7.0 and pv > 3.0):
			from = pp
		if from == Vector2.INF:
			for n in get_tree().get_nodes_in_group("vehicles"):
				var v := n as RigidBody3D
				if v != null:
					var vp := Vector2(v.global_position.x, v.global_position.z)
					if vp.distance_to(ap) < 8.0 and v.linear_velocity.length() > 2.0:
						from = vp
						break
		if from != Vector2.INF:
			a.mode = 2
			a.flee_t = 5.0
			var away := (ap - from)
			away = away.normalized() if away.length() > 0.1 else Vector2.from_angle(_rng.randf() * TAU)
			a.goal = ap + away.rotated(_rng.randf_range(-0.5, 0.5)) * 30.0
			a.lie = 0.0
			if a.perch > 0.0:
				_gone[a.key] = _time
				a.ghost = 1.2
	if a.mode == 2:
		a.flee_t -= delta
		var to := a.goal - ap
		var dl := to.length()
		var sp := 5.0
		if dl > 0.2:
			var step := to / dl * minf(dl, sp * delta)
			if not _walk(a, step, a.sc * 0.18):
				a.flee_t = minf(a.flee_t, 0.0)
			a.yaw = lerp_angle(a.yaw, atan2(-to.x, -to.y), minf(1.0, delta * 12.0))
		a.perch = move_toward(a.perch, 0.0, delta * 3.5)
		a.gait = 1.0
		a.phase += delta * 16.0
		a.pos.y = _ground(Vector2(a.pos.x, a.pos.z)) + a.perch
		if dl < 0.3:
			a.flee_t = 0.0
		return
	a.timer -= delta
	if a.walker and a.mode == 1:
		var to1 := a.goal - ap
		var dl1 := to1.length()
		if dl1 < 0.2 or a.timer <= 0.0:
			a.mode = 0
			a.timer = _rng.randf_range(3.0, 9.0)
			a.gait = 0.0
		else:
			var step1 := to1 / dl1 * minf(dl1, 1.1 * delta)
			if not _walk(a, step1, a.sc * 0.18):
				a.timer = 0.0
			a.yaw = lerp_angle(a.yaw, atan2(-to1.x, -to1.y), minf(1.0, delta * 6.0))
			a.gait = 1.0
			a.phase += delta * 7.0
			a.lie = 0.0
	else:
		a.gait = move_toward(a.gait, 0.0, delta * 6.0)
		a.lie = move_toward(a.lie, 1.0, delta * 1.5)
		if a.timer <= 0.0:
			a.timer = _rng.randf_range(3.0, 8.0)
			if a.walker and _rng.randf() < 0.7:
				var net := _net()
				var hit := net.nearest(ap + Vector2.from_angle(_rng.randf() * TAU) * 6.0, 8.0) if net != null else []
				if not hit.is_empty() and GroundClear.free_at(hit[2], 0.3) and GroundClear.line_free(_space, ap, hit[2], a.pos.y + 0.2, 0.2):
					a.goal = hit[2]
					a.mode = 1
					a.timer = 10.0
			else:
				a.yaw += _rng.randf_range(-0.9, 0.9)
	a.pos.y = _ground(Vector2(a.pos.x, a.pos.z)) + a.perch


func _flush() -> void:
	if _mm.is_empty():
		return
	_marked.fill(0)
	var counts := [0, 0]
	var chains: Array = []
	for a: Animal in _animals:
		var k := 1 if a.cat else 0
		if counts[k] >= (MAX_CATS if a.cat else MAX_DOGS):
			continue
		var idx: int = counts[k]
		counts[k] += 1
		var yb := Basis(Vector3.UP, a.yaw)
		var s := a.sc
		var lie := a.lie
		var size := a.shape * s
		var drop := (0.17 if not a.cat else 0.11) * lie * size.y
		var body_org := Vector3(a.pos.x, a.pos.y - drop, a.pos.z)
		var sb := yb * Basis.from_scale(size)
		if a.marking >= 0:
			var mm := _mm[6 + a.marking]
			var slot := _marked[a.marking]
			mm.set_instance_transform(slot, Transform3D(sb, body_org))
			mm.set_instance_color(slot, a.patch)
			_marked[a.marking] += 1
		var m0 := k * 3
		_mm[m0].set_instance_transform(idx, Transform3D(sb, body_org))
		_mm[m0].set_instance_color(idx, a.coat)
		var legs: Array = DOG_LEGS if not a.cat else CAT_LEGS
		var leg_s := lerpf(1.0, 0.3, lie)
		for li in 4:
			var lp: Vector3 = legs[li]
			var sw := sin(a.phase + (0.0 if (li == 0 or li == 3) else PI)) * 0.75 * a.gait
			var lb := yb * Basis(Vector3.RIGHT, sw) * Basis.from_scale(Vector3(size.x, size.y * leg_s, size.x))
			var lxz := yb * Vector3(lp.x * size.x, 0.0, lp.z * size.z)
			var lorg := Vector3(a.pos.x + lxz.x, a.pos.y + lp.y * size.y * leg_s, a.pos.z + lxz.z)
			_mm[m0 + 1].set_instance_transform(idx * 4 + li, Transform3D(lb, lorg))
			_mm[m0 + 1].set_instance_color(idx * 4 + li, a.coat)
		var tp: Vector3 = DOG_TAIL if not a.cat else CAT_TAIL
		var wag_amp := 0.5 if not a.cat else 0.25
		var wag_ang := sin(a.wag) * wag_amp * (1.0 if not a.cat else 0.6)
		var raise := -0.9 + 0.7 * lie
		if a.cat:
			raise = -0.5 - 0.5 * (1.0 - lie)
		var tb := yb * Basis(Vector3.UP, wag_ang) * Basis(Vector3.RIGHT, raise) * Basis.from_scale(Vector3.ONE * s)
		var torg := body_org + yb * (tp * size)
		_mm[m0 + 2].set_instance_transform(idx, Transform3D(tb, torg))
		_mm[m0 + 2].set_instance_color(idx, a.coat)
		if a.chain and not a.cat:
			chains.append([Vector3(a.home.x, _ground(a.home) + 0.5, a.home.y), body_org + yb * Vector3(0, 0.5 * size.y, -0.3 * size.z)])
	for i in 4:
		_mm[6 + i].visible_instance_count = _marked[i]
	_mm[0].visible_instance_count = counts[0]
	_mm[1].visible_instance_count = counts[0] * 4
	_mm[2].visible_instance_count = counts[0]
	_mm[3].visible_instance_count = counts[1]
	_mm[4].visible_instance_count = counts[1] * 4
	_mm[5].visible_instance_count = counts[1]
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
