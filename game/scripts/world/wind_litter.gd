class_name WindLitter
extends Node3D

const MAX_ITEMS := 60
const ACTIVE_RADIUS := 35.0
const SPAWN_MIN := 22.0
const SPAWN_MAX := 33.0
const VIEW_MARGIN := 8.0
const KICK_RADIUS := 3.6
const MAX_HEIGHT := 1.6
const WET_DEPTH := 0.05
const RATE := 22050

class Item:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var kind := 0
	var size := 0.15
	var axis := Vector3.UP
	var angle := 0.0
	var spin := 0.0
	var rest := 0.0
	var life := 0.0
	var fade := 1.0
	var grounded := false

var player: Node3D
var streamer: WorldStreamer
var camera: Camera3D
var pedestrians: PedestrianManager
var enabled := true

var _items: Array[Item] = []
var _rng := RandomNumberGenerator.new()
var _mm: MultiMesh
var _spawn_t := 0.0
var _last_gust := 0.0
var _kick_t := 0.0
var _whoosh: AudioStreamPlayer
var _whoosh_stream: AudioStreamWAV


func setup(p: Node3D, s: WorldStreamer, peds: PedestrianManager) -> void:
	player = p
	streamer = s
	pedestrians = peds
	_rng.randomize()
	_build_mesh()
	_build_audio()


func item_count() -> int:
	return _items.size()


func spill(at: Vector3, count: int) -> void:
	for k in count:
		if _items.size() >= MAX_ITEMS:
			_items.remove_at(0)
		var it := Item.new()
		it.kind = 1 if _rng.randf() < 0.75 else 2
		it.size = _rng.randf_range(0.18, 0.3)
		it.pos = at + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.3, 0.8), _rng.randf_range(-0.3, 0.3))
		it.vel = Vector3(_rng.randf_range(-2.0, 2.0), _rng.randf_range(0.5, 2.5), _rng.randf_range(-2.0, 2.0))
		it.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.3, 1.0), _rng.randf_range(-1, 1)).normalized()
		it.spin = _rng.randf_range(-8.0, 8.0)
		it.life = -40.0
		_items.append(it)


func gust_strength() -> float:
	var base := clampf((WindField.speed() - 2.0) / 8.0, 0.0, 1.0)
	return base * (0.4 + 0.6 * WindField.gust()) * clampf(_rain_factor(), 0.0, 1.0)


func _build_mesh() -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = mesh
	_mm.instance_count = MAX_ITEMS
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 60.0
	add_child(mi)


func _build_audio() -> void:
	var n := int(RATE * 3.2)
	var data := PackedFloat32Array()
	data.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for i in n:
		var u := float(i) / float(n)
		var env := pow(sin(u * PI), 1.6)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.07
		lp2 += (lp - lp2) * 0.25
		data[i] = lp2 * env * 1.6
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	_whoosh_stream = AudioStreamWAV.new()
	_whoosh_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_whoosh_stream.mix_rate = RATE
	_whoosh_stream.data = bytes
	_whoosh = AudioStreamPlayer.new()
	_whoosh.bus = Settings.AMBIENT_BUS
	_whoosh.stream = _whoosh_stream
	add_child(_whoosh)


func _process(delta: float) -> void:
	if not enabled or player == null or not is_instance_valid(player):
		_mm.visible_instance_count = 0
		return
	var pp := Vector2(player.global_position.x, player.global_position.z)
	_update_gust(delta, pp)
	var i := _items.size() - 1
	while i >= 0:
		var it := _items[i]
		_step(it, delta, WindField.surface_wind(it.pos.x, it.pos.z))
		if _gone(it, pp):
			_items.remove_at(i)
		i -= 1
	_kick_t -= delta
	if _kick_t <= 0.0:
		_kick_t = 0.2
		_kick_from_vehicles()
	_flush()


func _rain_factor() -> float:
	if Atmosphere.rain > 0.5:
		return 0.04
	return 1.0 - Atmosphere.rain * 1.2


func _update_gust(delta: float, pp: Vector2) -> void:
	var gs := gust_strength()
	var front := WindField.gust()
	if front > 0.7 and _last_gust <= 0.7 and WindField.speed() > 4.0 and _whoosh != null and not _whoosh.playing:
		var k := clampf(WindField.speed() / 18.0, 0.05, 1.0)
		_whoosh.volume_db = linear_to_db(clampf(k * 0.45, 0.02, 0.5))
		_whoosh.pitch_scale = _rng.randf_range(0.85, 1.15) * 0.6 + 0.4
		_whoosh.play()
	_last_gust = front
	_spawn_t -= delta
	if _spawn_t > 0.0:
		return
	if gs < 0.1:
		_spawn_t = 0.5
		return
	_spawn_t = lerpf(1.2, 0.2, gs)
	var burst := _rng.randi_range(1, 3)
	for k in burst:
		_try_spawn(pp)


func _near_street(p: Vector2) -> bool:
	if pedestrians == null or not pedestrians.net_ok:
		return false
	return not pedestrians.net.nearest(p, 12.0).is_empty()


func _try_spawn(pp: Vector2) -> void:
	if _items.size() >= MAX_ITEMS or gust_strength() < 0.1:
		return
	if _rng.randf() > _rain_factor():
		return
	var wd := WindField.dir()
	var side := Vector2(-wd.y, wd.x)
	var p := pp - wd * _rng.randf_range(SPAWN_MIN, SPAWN_MAX) + side * _rng.randf_range(-24.0, 24.0)
	if streamer == null or streamer.chunk_at(Vector3(p.x, 0.0, p.y)) == null:
		return
	if Terrain.water_depth(p.x, p.y) > WET_DEPTH:
		return
	if camera is TopDownCamera and (camera as TopDownCamera).ground_rect(player.global_position.y).grow(VIEW_MARGIN).has_point(p):
		return
	var street := _near_street(p)
	var season := GameDate.season_index()
	var leaf_w := 0.2
	match season:
		GameDate.AUTUMN:
			leaf_w = 0.85
		GameDate.SPRING:
			leaf_w = 0.3
		GameDate.WINTER:
			leaf_w = 0.12
	if street:
		leaf_w *= 0.6
	var it := Item.new()
	if _rng.randf() < leaf_w:
		it.kind = 0
		it.size = _rng.randf_range(0.12, 0.2)
	elif street and _rng.randf() < 0.3:
		it.kind = 2
		it.size = 0.35
	elif street:
		it.kind = 1
		it.size = _rng.randf_range(0.2, 0.3)
	else:
		return
	it.pos = Vector3(p.x, WorldChunk.ground_height(p.x, p.y) + _rng.randf_range(0.05, 0.5), p.y)
	it.vel = Vector3(wd.x, 0.0, wd.y) * _rng.randf_range(1.0, 3.0)
	it.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.3, 1.0), _rng.randf_range(-1, 1)).normalized()
	it.angle = _rng.randf() * TAU
	it.spin = _rng.randf_range(-6.0, 6.0)
	it.life = 0.0
	_items.append(it)
	it.rest = 0.0


func _step(it: Item, delta: float, wind: Vector2) -> void:
	it.life += delta
	var g := WorldChunk.ground_height(it.pos.x, it.pos.z)
	var lift := it.kind == 0 or it.kind == 2
	var grav := 3.5 if lift else 6.0
	var wv := Vector3(wind.x, 0.0, wind.y)
	var horiz := Vector3(it.vel.x, 0.0, it.vel.z)
	var strong := wind.length() > 2.0
	if strong:
		it.vel += (wv - horiz) * minf(1.0, delta * (1.6 if it.grounded else 1.0))
		if it.grounded and _rng.randf() < delta * (1.2 if lift else 0.7):
			it.vel.y = _rng.randf_range(0.8, 2.2)
			it.grounded = false
			it.spin = _rng.randf_range(-9.0, 9.0)
	if not it.grounded:
		it.vel.y -= grav * delta
		it.vel.y = maxf(it.vel.y, -1.4 if lift else -3.0)
		var drag := 0.7 * delta
		it.vel.x -= it.vel.x * drag
		it.vel.z -= it.vel.z * drag
		it.angle += it.spin * delta
	else:
		var fr := minf(1.0, delta * (1.8 if strong else 4.5))
		it.vel.x -= it.vel.x * fr
		it.vel.z -= it.vel.z * fr
		it.spin *= maxf(0.0, 1.0 - delta * 4.0)
		it.angle += it.spin * delta
	it.pos += it.vel * delta
	if it.pos.y > g + MAX_HEIGHT:
		it.pos.y = g + MAX_HEIGHT
		it.vel.y = minf(it.vel.y, 0.0)
	if it.pos.y <= g + 0.015:
		it.pos.y = g + 0.015
		if it.vel.y < -0.6:
			it.vel.y = -it.vel.y * 0.3
			it.grounded = false
		else:
			it.vel.y = 0.0
			it.grounded = true
	var sp := Vector2(it.vel.x, it.vel.z).length()
	if it.grounded and sp < 0.08 and not strong:
		it.rest += delta
		if it.rest > 8.0 and it.life > 0.0:
			it.fade = maxf(0.0, it.fade - delta / 1.5)
	else:
		it.rest = 0.0
		it.fade = minf(1.0, it.fade + delta * 2.0)


func _gone(it: Item, pp: Vector2) -> bool:
	if it.fade <= 0.0 or Terrain.water_depth(it.pos.x, it.pos.z) > WET_DEPTH:
		return true
	return Vector2(it.pos.x - pp.x, it.pos.z - pp.y).length() > ACTIVE_RADIUS + 10.0


func _kick_from_vehicles() -> void:
	if _items.is_empty():
		return
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as RigidBody3D
		if v == null:
			continue
		var vv := v.linear_velocity
		var spd := Vector2(vv.x, vv.z).length()
		if spd < 4.0:
			continue
		var vp := v.global_position
		for it in _items:
			if not it.grounded:
				continue
			var dx := it.pos.x - vp.x
			var dz := it.pos.z - vp.z
			if dx * dx + dz * dz > KICK_RADIUS * KICK_RADIUS:
				continue
			var away := Vector3(dx, 0.0, dz).normalized()
			it.vel = Vector3(vv.x, 0.0, vv.z) * 0.35 + away * 1.5
			it.vel.y = _rng.randf_range(0.8, 2.0)
			it.spin = _rng.randf_range(-10.0, 10.0)
			it.grounded = false
			it.rest = 0.0
			it.fade = 1.0


func _item_color(it: Item) -> Color:
	if it.kind == 1:
		return Color(0.86, 0.85, 0.8)
	if it.kind == 2:
		return Color(0.82, 0.84, 0.88, 1.0)
	var h := fmod(float(absi(int(it.size * 100000.0))), 7.0)
	var cols := [
		Color(0.72, 0.36, 0.1), Color(0.8, 0.55, 0.12), Color(0.5, 0.25, 0.08),
		Color(0.62, 0.2, 0.08), Color(0.7, 0.62, 0.2), Color(0.42, 0.3, 0.12), Color(0.45, 0.5, 0.15)]
	var c: Color = cols[int(h)]
	if GameDate.season_index() == GameDate.SUMMER:
		c = c.lerp(Color(0.35, 0.45, 0.15), 0.6)
	return c


func _flush() -> void:
	var n := mini(_items.size(), MAX_ITEMS)
	for k in n:
		var it := _items[k]
		var s := it.size * it.fade
		var sx := s
		var sz := s * (0.7 if it.kind == 0 else 1.0)
		var b := Basis(it.axis, it.angle)
		if it.grounded:
			b = Basis(Vector3.UP, it.angle)
		b = b * Basis.from_scale(Vector3(sx, 1.0, sz))
		_mm.set_instance_transform(k, Transform3D(b, it.pos))
		_mm.set_instance_color(k, _item_color(it))
	_mm.visible_instance_count = n
