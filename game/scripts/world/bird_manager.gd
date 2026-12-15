class_name BirdManager
extends Node3D

const MAX_BIRDS := 80
const MAX_FLOCKS := 12
const ACTIVE_RADIUS := 72.0
const DESPAWN_RADIUS := 90.0
const SPAWN_MIN := 14.0
const SPAWN_MAX := 66.0

class Bird:
	var pos := Vector3.ZERO
	var yaw := 0.0
	var mode := 0
	var timer := 0.0
	var phase := 0.0
	var target := Vector2.ZERO
	var goal := Vector2.ZERO
	var home := Vector2.ZERO
	var start := Vector3.ZERO
	var land := Vector3.ZERO
	var dur := 1.0
	var t := 0.0
	var alt := 5.0
	var delay := 0.0
	var bob := 0.0
	var hop := 0.0
	var feed := 0.0
	var crumb := Vector2.ZERO

class Flock:
	var crow := false
	var crumb_t := 0.0
	var center := Vector2.ZERO
	var gy := 0.0
	var birds: Array = []
	var flying := false
	var check := 0.0

var player: Node3D
var streamer: WorldStreamer
var pedestrians: PedestrianManager
var camera: Camera3D
var enabled := true

var _flocks: Array = []
var _rng := RandomNumberGenerator.new()
var _spawn_t := 0.0
var _warm := 4.0
var _mm: Array[MultiMesh] = []
var _space: PhysicsDirectSpaceState3D


func setup(p: Node3D, s: WorldStreamer, peds: PedestrianManager, cam: Camera3D) -> void:
	player = p
	streamer = s
	pedestrians = peds
	camera = cam
	_rng.randomize()
	_build_multimeshes()


func on_gunshot(pos: Vector3) -> void:
	for f: Flock in _flocks:
		if not f.flying and Vector2(pos.x, pos.z).distance_to(f.center) < 45.0:
			_scare(f, Vector2(pos.x, pos.z))


func pigeons_near(p: Vector2, radius: float) -> Vector2:
	var best := Vector2.INF
	var best_d := radius
	for f: Flock in _flocks:
		if f.crow or f.flying:
			continue
		var d := f.center.distance_to(p)
		if d < best_d:
			best_d = d
			best = f.center
	return best


func throw_crumbs(spot: Vector2, radius: float, seconds: float) -> int:
	var n := 0
	for f: Flock in _flocks:
		if f.crow or f.flying:
			continue
		var hit := false
		for b: Bird in f.birds:
			if b.mode == 3 or Vector2(b.pos.x, b.pos.z).distance_to(spot) > radius:
				continue
			b.feed = seconds + _rng.randf_range(0.0, 4.0)
			b.crumb = spot
			b.mode = 2
			b.goal = spot + Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.7, 0.7))
			b.timer = Vector2(b.pos.x, b.pos.z).distance_to(b.goal) / 2.4 + 1.5
			n += 1
			hit = true
		if hit:
			f.crumb_t = seconds
	return n


func bird_count() -> int:
	var n := 0
	for f: Flock in _flocks:
		n += f.birds.size()
	return n


func _build_multimeshes() -> void:
	var specs := [
		[_body_arrays(false), _wing_arrays(false)],
		[_body_arrays(true), _wing_arrays(true)],
	]
	for i in 2:
		for j in 2:
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, specs[i][j])
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.roughness = 1.0
			if j == 1:
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh.surface_set_material(0, mat)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = MAX_BIRDS * (2 if j == 1 else 1)
			mm.visible_instance_count = 0
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 200.0
			add_child(mi)
			_mm.append(mm)


func _add_box(acc: Dictionary, size: Vector3, off: Vector3, col: Color) -> void:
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


func _finish(acc: Dictionary) -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = acc["v"]
	arr[Mesh.ARRAY_NORMAL] = acc["n"]
	arr[Mesh.ARRAY_COLOR] = acc["c"]
	arr[Mesh.ARRAY_INDEX] = acc["i"]
	return arr


func _new_acc() -> Dictionary:
	return {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}


func _body_arrays(crow: bool) -> Array:
	var acc := _new_acc()
	if crow:
		var black := Color(0.04, 0.04, 0.05)
		_add_box(acc, Vector3(0.13, 0.12, 0.3), Vector3(0, 0.11, 0), black)
		_add_box(acc, Vector3(0.085, 0.085, 0.1), Vector3(0, 0.19, -0.17), Color(0.05, 0.05, 0.07))
		_add_box(acc, Vector3(0.03, 0.03, 0.07), Vector3(0, 0.185, -0.25), Color(0.12, 0.1, 0.1))
		_add_box(acc, Vector3(0.1, 0.02, 0.14), Vector3(0, 0.11, 0.2), black)
	else:
		_add_box(acc, Vector3(0.11, 0.1, 0.24), Vector3(0, 0.09, 0), Color(0.56, 0.58, 0.63))
		_add_box(acc, Vector3(0.085, 0.07, 0.08), Vector3(0, 0.14, -0.12), Color(0.3, 0.5, 0.45))
		_add_box(acc, Vector3(0.06, 0.06, 0.06), Vector3(0, 0.17, -0.17), Color(0.45, 0.36, 0.55))
		_add_box(acc, Vector3(0.02, 0.02, 0.04), Vector3(0, 0.165, -0.22), Color(0.75, 0.6, 0.45))
		_add_box(acc, Vector3(0.08, 0.02, 0.1), Vector3(0, 0.09, 0.17), Color(0.32, 0.33, 0.38))
	return _finish(acc)


func _wing_arrays(crow: bool) -> Array:
	var len := 0.3 if crow else 0.23
	var wid := 0.075 if crow else 0.06
	var col := Color(0.07, 0.07, 0.09) if crow else Color(0.36, 0.37, 0.42)
	var y := 0.14 if crow else 0.12
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0, y, -wid), Vector3(len, y, -wid * 0.4), Vector3(len, y, wid * 0.9), Vector3(0, y, wid)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_COLOR] = PackedColorArray([col, col, col, col])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	return arr


func _process(delta: float) -> void:
	if is_inside_tree():
		_space = get_world_3d().direct_space_state
	if not enabled or player == null or not is_instance_valid(player):
		_flush_render()
		return
	var day := Atmosphere.night < 0.4
	var pp := Vector2(player.global_position.x, player.global_position.z)
	_spawn_t -= delta
	if day and _spawn_t <= 0.0:
		_spawn_t = 0.12 if _warm > 0.0 else 0.8
		_try_spawn(pp)
	_warm = maxf(0.0, _warm - delta)
	var i := _flocks.size() - 1
	while i >= 0:
		var f: Flock = _flocks[i]
		_update_flock(f, delta, pp, day)
		if _should_remove(f, pp, day):
			_flocks.remove_at(i)
		i -= 1
	_flush_render()


func _should_remove(f: Flock, pp: Vector2, day: bool) -> bool:
	if f.flying:
		return false
	var d := f.center.distance_to(pp)
	if not day and Atmosphere.night > 0.7:
		return not _visible(Vector3(f.center.x, f.gy, f.center.y)) or d > 30.0
	if d > DESPAWN_RADIUS:
		return true
	if d > ACTIVE_RADIUS + 8.0 and not _visible(Vector3(f.center.x, f.gy, f.center.y)):
		return true
	return false


func _visible(p: Vector3) -> bool:
	return camera != null and is_instance_valid(camera) and camera.is_position_in_frustum(p)


func _cap() -> int:
	return MAX_BIRDS if Atmosphere.rain < 0.3 else MAX_BIRDS / 3


func _try_spawn(pp: Vector2) -> void:
	if _flocks.size() >= MAX_FLOCKS:
		return
	var crow := _rng.randf() < 0.45
	var size := _rng.randi_range(3, 10) if crow else _rng.randi_range(5, 14)
	if bird_count() + size > _cap():
		return
	for attempt in 6:
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(SPAWN_MIN if _warm > 0.0 else 28.0, SPAWN_MAX)
		var p := pp + Vector2(cos(ang), sin(ang)) * dist
		var spot := _find_spot(p, crow)
		if spot == Vector2.INF:
			continue
		var at := Vector3(spot.x, 0.0, spot.y)
		if _warm <= 0.0 and _visible(at):
			continue
		if _near_flock(spot, 16.0):
			continue
		_spawn_flock(spot, crow, size)
		return


func _near_flock(p: Vector2, r: float) -> bool:
	for f: Flock in _flocks:
		if f.center.distance_to(p) < r:
			return true
	return false


func _net() -> PedNetwork:
	if pedestrians != null and pedestrians.net_ok:
		return pedestrians.net
	return null


func _find_spot(p: Vector2, crow: bool) -> Vector2:
	if streamer == null or streamer.chunk_at(Vector3(p.x, 0.0, p.y)) == null:
		return Vector2.INF
	var net := _net()
	if not crow:
		if net == null:
			return Vector2.INF
		var hit := net.nearest(p, 14.0)
		if hit.is_empty():
			return Vector2.INF
		var q: Vector2 = hit[2]
		var jitter := Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2))
		if not GroundClear.free_at(q + jitter, 0.4):
			jitter = Vector2.ZERO
			if not GroundClear.free_at(q, 0.4):
				return Vector2.INF
		return q + jitter
	var surf: String = streamer.surface_at(Vector3(p.x, 0.0, p.y)).get("name", "")
	if surf != "field" and surf != "grass":
		return Vector2.INF
	if net != null and not net.nearest(p, 14.0).is_empty():
		return Vector2.INF
	for k in 4:
		var o := p + Vector2(_rng.randf_range(-5, 5), _rng.randf_range(-5, 5))
		var s2: String = streamer.surface_at(Vector3(o.x, 0.0, o.y)).get("name", "")
		if s2 != "field" and s2 != "grass":
			return Vector2.INF
	if not GroundClear.free_at(p, 0.6):
		return Vector2.INF
	return p


func _ground(p: Vector2) -> float:
	return WorldChunk.ground_height(p.x, p.y)


func _spawn_flock(c: Vector2, crow: bool, size: int) -> void:
	var f := Flock.new()
	f.crow = crow
	f.center = c
	f.gy = _ground(c)
	f.check = _rng.randf() * 0.2
	var rad := 3.2 if crow else 2.4
	for k in size:
		var b := Bird.new()
		b.home = Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * rad
		if not _spot_ok(c, c + b.home, f.gy):
			b.home *= 0.35
			if not _spot_ok(c, c + b.home, f.gy):
				continue
		b.pos = Vector3(c.x + b.home.x, f.gy, c.y + b.home.y)
		b.yaw = _rng.randf() * TAU
		b.timer = _rng.randf_range(0.2, 2.0)
		b.phase = _rng.randf() * TAU
		b.mode = 0
		b.target = b.home
		f.birds.append(b)
	if not f.birds.is_empty():
		_flocks.append(f)


func _spot_ok(from: Vector2, to: Vector2, y: float) -> bool:
	return GroundClear.free_at(to, 0.15) and GroundClear.line_free(_space, from, to, y + 0.15, 0.1)


func _update_flock(f: Flock, delta: float, pp: Vector2, day: bool) -> void:
	if f.flying:
		_update_flight(f, delta)
		return
	f.crumb_t = maxf(0.0, f.crumb_t - delta)
	f.check -= delta
	if f.check <= 0.0:
		f.check = 0.18
		var threat := _threat(f, pp)
		if threat != Vector2.INF:
			_scare(f, threat)
			return
		if not day and Atmosphere.night > 0.7 and f.center.distance_to(pp) < 30.0:
			_scare(f, pp)
			return
	for b: Bird in f.birds:
		_update_ground(f, b, delta)


func _threat(f: Flock, pp: Vector2) -> Vector2:
	var pr := 4.5 if not f.crow else 6.0
	var c := f.center
	if pp.distance_to(c) < pr + 1.5:
		var pv := 0.0
		if player is CharacterBody3D:
			pv = (player as CharacterBody3D).velocity.length()
		var calm := f.crumb_t > 0.0
		if pv > (3.5 if calm else 0.4) or pp.distance_to(c) < (1.2 if calm else 3.0):
			return pp
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as RigidBody3D
		if v == null:
			continue
		var vp := Vector2(v.global_position.x, v.global_position.z)
		if vp.distance_to(c) < pr + 3.0 and v.linear_velocity.length() > 1.5:
			return vp
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var p3 := n as Node3D
		if p3 == null:
			continue
		var q := Vector2(p3.global_position.x, p3.global_position.z)
		var d := q.distance_to(c)
		if d < pr + 1.0:
			var spd: float = float(n.get("speed")) if n.get("speed") != null else 1.3
			if spd > 2.2 or d < 2.2:
				return q
	return Vector2.INF


func _update_ground(f: Flock, b: Bird, delta: float) -> void:
	b.timer -= delta
	var base := f.center + b.home
	var gp := Vector2(b.pos.x, b.pos.z)
	b.hop = maxf(0.0, b.hop - delta * 4.0)
	var feeding := b.feed > 0.0
	b.feed = maxf(0.0, b.feed - delta)
	if b.mode == 0:
		if b.timer <= 0.0:
			var r := _rng.randf()
			if feeding:
				if r < 0.65:
					b.mode = 1
					b.timer = _rng.randf_range(0.6, 1.8)
				else:
					b.mode = 2
					b.goal = b.crumb + Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.7, 0.7))
					b.timer = _rng.randf_range(0.5, 1.2)
					if not _spot_ok(gp, b.goal, f.gy):
						b.mode = 0
						b.timer = 0.3
			elif r < 0.45:
				b.mode = 1
				b.timer = _rng.randf_range(0.5, 1.6)
			elif r < 0.85:
				b.mode = 2
				var spread := 2.6 if f.crow else 1.9
				b.goal = base + Vector2(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread))
				b.timer = _rng.randf_range(1.0, 3.0)
				if not _spot_ok(gp, b.goal, f.gy):
					b.mode = 0
					b.timer = _rng.randf_range(0.4, 1.2)
			else:
				b.mode = 0
				b.hop = 1.0
				b.timer = _rng.randf_range(0.6, 2.0)
	elif b.mode == 1:
		b.bob += delta * (9.0 if f.crow else 12.0)
		if b.timer <= 0.0:
			b.mode = 0
			b.timer = _rng.randf_range(0.3, 1.2)
	else:
		var to := b.goal - gp
		var dl := to.length()
		var sp := 0.55 if f.crow else 0.7
		if feeding:
			sp = 2.4
		if dl < 0.1 or b.timer <= 0.0:
			b.mode = 0
			b.timer = _rng.randf_range(0.3, 1.5)
		else:
			var want := atan2(-to.x, -to.y)
			b.yaw = lerp_angle(b.yaw, want, minf(1.0, delta * 8.0))
			var step := to / dl * minf(dl, sp * delta)
			var allowed := GroundClear.step(_space, gp, step, f.gy + 0.15, 0.1)
			b.pos.x += allowed.x
			b.pos.z += allowed.y
			if allowed.length_squared() < step.length_squared() * 0.04:
				b.mode = 0
				b.timer = _rng.randf_range(0.3, 1.0)
			b.bob += delta * (7.0 if f.crow else 10.0)
	b.pos.y = f.gy


func _scare(f: Flock, from: Vector2) -> void:
	f.flying = true
	var away := (f.center - from)
	away = away.normalized() if away.length() > 0.1 else Vector2.from_angle(_rng.randf() * TAU)
	var dir := away.rotated(_rng.randf_range(-1.1, 1.1))
	var dist := _rng.randf_range(20.0, 60.0)
	var land := _find_landing(f, f.center + dir * dist)
	var landing := land if land != Vector2.INF else f.center + dir * 25.0
	var ly := _ground(landing)
	for b: Bird in f.birds:
		b.mode = 3
		b.delay = _rng.randf_range(0.0, 0.35)
		b.t = 0.0
		b.start = b.pos
		var off := Vector2(_rng.randf_range(-2.4, 2.4), _rng.randf_range(-2.4, 2.4))
		var lp := landing + b.home * 0.8 + off * 0.3
		if not GroundClear.free_at(lp, 0.15):
			lp = landing
		b.land = Vector3(lp.x, ly, lp.y)
		var flat := Vector2(b.land.x - b.start.x, b.land.z - b.start.z)
		var spd := _rng.randf_range(6.0, 8.0) if not f.crow else _rng.randf_range(5.0, 6.6)
		b.dur = maxf(2.2, flat.length() / spd + 1.2)
		b.alt = _rng.randf_range(3.5, 8.0)
		b.yaw = atan2(-flat.x, -flat.y)
		b.phase = _rng.randf() * TAU
	f.center = landing
	f.gy = ly


func _find_landing(f: Flock, p: Vector2) -> Vector2:
	var net := _net()
	for k in 6:
		var q := p + Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-12, 12))
		if streamer == null or streamer.chunk_at(Vector3(q.x, 0.0, q.y)) == null:
			continue
		if not f.crow:
			if net == null:
				return Vector2.INF
			var hit := net.nearest(q, 10.0)
			if not hit.is_empty() and GroundClear.free_at(hit[2], 0.6):
				return hit[2]
		else:
			var s: String = streamer.surface_at(Vector3(q.x, 0.0, q.y)).get("name", "")
			if (s == "field" or s == "grass") and (net == null or net.nearest(q, 10.0).is_empty()) and GroundClear.free_at(q, 0.6):
				return q
	return Vector2.INF


func _update_flight(f: Flock, delta: float) -> void:
	var done := true
	for b: Bird in f.birds:
		if b.mode == 3:
			if b.delay > 0.0:
				b.delay -= delta
				done = false
				continue
			b.t += delta
			var u := clampf(b.t / b.dur, 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			var h := sin(u * PI)
			var ex := b.start.x + (b.land.x - b.start.x) * e
			var ez := b.start.z + (b.land.z - b.start.z) * e
			var circ := sin(u * TAU * 1.0) * 1.6 * h
			var fl := Vector2(b.land.x - b.start.x, b.land.z - b.start.z)
			var side := Vector2(-fl.y, fl.x).normalized() if fl.length() > 0.1 else Vector2.ZERO
			b.pos.x = ex + side.x * circ
			b.pos.z = ez + side.y * circ
			b.pos.y = lerpf(b.start.y, b.land.y, e) + h * b.alt
			b.phase += delta * (24.0 if not f.crow else 15.0)
			if u >= 1.0:
				b.mode = 0
				b.pos = b.land
				b.timer = _rng.randf_range(0.3, 1.5)
				b.hop = 1.0
			else:
				done = false
	if done:
		f.flying = false
		f.check = 1.2
		for b: Bird in f.birds:
			b.home = Vector2(b.pos.x - f.center.x, b.pos.z - f.center.y)
			b.pos.y = f.gy
			b.mode = 0


func _flush_render() -> void:
	if _mm.is_empty():
		return
	var bi := [0, 0]
	var wi := [0, 0]
	for f: Flock in _flocks:
		var k := 1 if f.crow else 0
		var sc := 1.6 if f.crow else 1.35
		for b: Bird in f.birds:
			if bi[k] >= MAX_BIRDS:
				break
			var flying := b.mode == 3
			if flying and b.delay > 0.0:
				flying = false
			var pitch := 0.0
			var y := b.pos.y
			var folded := 0.35
			var flap := 0.0
			if flying:
				flap = sin(b.phase) * 0.95
				folded = 1.0
				pitch = 0.15
			else:
				if b.mode == 1:
					pitch = 0.35 + 0.45 * maxf(0.0, sin(b.bob))
				elif b.mode == 2:
					y += absf(sin(b.bob * 0.5)) * 0.012
					pitch = sin(b.bob) * 0.1
				y += sin(b.hop * PI) * 0.18
			var basis := Basis(Vector3.UP, b.yaw) * Basis(Vector3.RIGHT, pitch) * Basis.from_scale(Vector3.ONE * sc)
			var org := Vector3(b.pos.x, y, b.pos.z)
			_mm[k * 2].set_instance_transform(bi[k], Transform3D(basis, org))
			bi[k] += 1
			var rot := Basis(Vector3.BACK, flap)
			var scl := Basis.from_scale(Vector3(folded, 1.0, folded))
			var rw := basis * rot * scl
			var lw := basis * Basis.from_scale(Vector3(-1, 1, 1)) * rot * scl
			var rs := basis * Vector3(0.04, 0.0, 0.0)
			var wk := k * 2 + 1
			_mm[wk].set_instance_transform(wi[k], Transform3D(rw, org + rs))
			_mm[wk].set_instance_transform(wi[k] + 1, Transform3D(lw, org - rs))
			wi[k] += 2
	for k in 2:
		_mm[k * 2].visible_instance_count = bi[k]
		_mm[k * 2 + 1].visible_instance_count = wi[k]
