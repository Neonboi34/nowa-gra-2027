class_name StreetLife
extends Node3D

const CELL := 48.0
const BUILD_RADIUS := 78.0
const BUILD_RADIUS_FAR := 140.0
const FREE_MARGIN := 27.0
const URGENT_RADIUS := 40.0
const BUILD_BUDGET_US := 1500
const URGENT_BUDGET_US := 3500
const LOOK_AHEAD := 30.0
const RANGE := 320.0
const MAX_LIGHTS := 4
const MAX_EMITTERS := 8
const TOWN_KINDS := ["kamienica", "shop", "blok", "hall", "house"]
const KIOSK_BOARD := Color(0.5, 0.14, 0.1)
const CLOTHS := [Color(0.92, 0.92, 0.9), Color(0.75, 0.2, 0.18), Color(0.22, 0.4, 0.68), Color(0.93, 0.75, 0.2), Color(0.3, 0.55, 0.36), Color(0.82, 0.55, 0.6), Color(0.3, 0.3, 0.34)]
const CLOTH_IDS := [&"cloth_shirt", &"cloth_sheet", &"cloth_socks", &"cloth_trousers"]
const PAINTS := [Color(0.9, 0.3, 0.5), Color(0.2, 0.7, 0.75), Color(0.95, 0.7, 0.15), Color(0.45, 0.75, 0.3), Color(0.6, 0.4, 0.85), Color(0.92, 0.4, 0.2)]
const WARM := Color(1.0, 0.72, 0.36)
const GROUPS := {"all": Vector2(0.0, 24.0), "day": Vector2(8.0, 18.6), "eve": Vector2(16.0, 23.5), "chalk": Vector2(7.0, 21.0)}

class Cell:
	var root: Node3D
	var groups: Dictionary = {}
	var batches: Dictionary = {}
	var taken: Array[Vector3] = []
	var lamps: Array[Vector3] = []
	var emitters: Array = []
	var actors: Array = []
	var toys: Array = []
	var lines: Array = []
	var haunts: Array[Vector2] = []
	var body: StaticBody3D
	var racked := false

var player: Node3D
var streamer: WorldStreamer
var pedestrians: PedestrianManager
var camera: Camera3D
var animals: YardAnimalManager
var cells: Dictionary = {}
var enabled := true
var play: StreetPlay

class Job:
	var cell: Cell
	var rect: Rect2
	var rng := RandomNumberGenerator.new()
	var edges: Array = []
	var recs: Array = []
	var stage := 0

var _job: Job
var _urgent := false
var _tick := 0.0
var _fx_t := 0.0
var _lights: Array[OmniLight3D] = []
var _emitters: Array[CPUParticles3D] = []
var _glow: ShaderMaterial
var _glow_meshes: Dictionary = {}
var _dusk := 0.0
var _count := 0


func setup(p: Node3D, s: WorldStreamer, peds: PedestrianManager, cam: Camera3D, yard: YardAnimalManager) -> void:
	player = p
	streamer = s
	pedestrians = peds
	camera = cam
	animals = yard
	_glow = ShaderMaterial.new()
	_glow.shader = preload("res://shaders/life_glow.gdshader")
	play = StreetPlay.new()
	play.name = "Play"
	add_child(play)
	play.setup(self)
	for i in MAX_LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = WARM
		l.omni_range = 7.0
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)
	for i in MAX_EMITTERS:
		_emitters.append(_make_emitter())


func _make_emitter() -> CPUParticles3D:
	var e := CPUParticles3D.new()
	var q := SphereMesh.new()
	q.radius = 0.22
	q.height = 0.44
	q.radial_segments = 6
	q.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	q.material = m
	e.mesh = q
	e.amount = 10
	e.lifetime = 3.6
	e.direction = Vector3.UP
	e.spread = 14.0
	e.gravity = Vector3(0.25, 0.25, 0.0)
	e.initial_velocity_min = 0.5
	e.initial_velocity_max = 0.9
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.9))
	e.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.3))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	e.color_ramp = fade
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.emitting = false
	e.visible = false
	add_child(e)
	return e


static func dusk_at(hour: float) -> float:
	if hour >= 12.0:
		return clampf((hour - 17.8) / 2.4, 0.0, 1.0)
	return clampf((6.8 - hour) / 1.0, 0.0, 1.0)


static func group_open(group: String, hour: float, rain: float) -> bool:
	var w: Vector2 = GROUPS[group]
	if group != "all" and rain > 0.4:
		return false
	return hour >= w.x and hour < w.y


func actor_count() -> int:
	return play.actors.size()


func toy_count() -> int:
	var n := 0
	for c: Cell in cells.values():
		n += c.toys.size()
	return n


func _process(delta: float) -> void:
	if not enabled or player == null or not is_instance_valid(player) or streamer == null:
		return
	var t0 := Prof.t()
	var at := Vector2(player.global_position.x, player.global_position.z)
	_stream(at)
	_fx_t -= delta
	if _fx_t <= 0.0:
		_fx_t = 0.5
		_apply_time(at)
	Prof.add(&"street_life", t0)


func _build_some() -> void:
	var end := Time.get_ticks_usec() + (URGENT_BUDGET_US if _urgent else BUILD_BUDGET_US)
	while _job != null and Time.get_ticks_usec() < end:
		_advance()


func _stream(at: Vector2) -> void:
	if _job != null:
		_build_some()
		return
	var ahead := at
	var who := player as Player
	if who != null and is_instance_valid(who.vehicle):
		var v := who.vehicle.linear_velocity
		ahead += Vector2(v.x, v.z).limit_length(LOOK_AHEAD)
	var reach := build_reach()
	var lo := Vector2i(floori((at.x - reach) / CELL), floori((at.y - reach) / CELL))
	var hi := Vector2i(floori((at.x + reach) / CELL), floori((at.y + reach) / CELL))
	var best := Vector2i.MAX
	var best_d := INF
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var k := Vector2i(x, z)
			var mid := (Vector2(k) + Vector2(0.5, 0.5)) * CELL
			var d := mid.distance_squared_to(ahead)
			if d < best_d and not cells.has(k) and mid.distance_to(at) < reach and _ready_cell(k):
				best = k
				best_d = d
				_urgent = mid.distance_to(at) < URGENT_RADIUS
	if best != Vector2i.MAX:
		_begin(best)
		_build_some()
		return
	for k: Vector2i in cells:
		if ((Vector2(k) + Vector2(0.5, 0.5)) * CELL).distance_to(at) > reach + FREE_MARGIN:
			play.drop_cell(cells[k])
			(cells[k] as Cell).root.queue_free()
			cells.erase(k)
			_haunts()
			return


func build_reach() -> float:
	if camera == null:
		return BUILD_RADIUS
	return clampf(TopDownCamera.view_height_of(camera) * 1.25, BUILD_RADIUS, BUILD_RADIUS_FAR)


func _ready_cell(k: Vector2i) -> bool:
	var a := Vector2(k) * CELL
	for off: Vector2 in [Vector2(1, 1), Vector2(CELL - 1, 1), Vector2(1, CELL - 1), Vector2(CELL - 1, CELL - 1)]:
		var p := a + off
		if streamer.chunk_at(Vector3(p.x, 0.0, p.y)) == null:
			return false
	return true


func _haunts() -> void:
	if animals == null:
		return
	animals.haunts.clear()
	for c: Cell in cells.values():
		animals.haunts.append_array(c.haunts)


func _apply_time(at: Vector2) -> void:
	var hour := Atmosphere.hour
	_dusk = dusk_at(hour)
	_glow.set_shader_parameter("dusk", _dusk)
	for c: Cell in cells.values():
		for g: String in c.groups:
			(c.groups[g] as Node3D).visible = group_open(g, hour, Atmosphere.rain)
	var lamps: Array[Vector3] = []
	var emitters: Array = []
	for c: Cell in cells.values():
		lamps.append_array(c.lamps)
		emitters.append_array(c.emitters)
	var here := Vector3(at.x, player.global_position.y, at.y)
	lamps.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(here) < b.distance_squared_to(here))
	for i in MAX_LIGHTS:
		var on := _dusk > 0.35 and i < lamps.size()
		_lights[i].visible = on
		if on:
			_lights[i].global_position = lamps[i]
			_lights[i].light_energy = 1.6 * _dusk
	emitters.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).distance_squared_to(here) < (b[0] as Vector3).distance_squared_to(here))
	var wanted: Array = []
	for i in mini(MAX_EMITTERS, emitters.size()):
		if (emitters[i][0] as Vector3).distance_to(here) < 70.0:
			wanted.append(emitters[i])
	for i in MAX_EMITTERS:
		var e := _emitters[i]
		if i >= wanted.size():
			e.emitting = false
			e.visible = false
			continue
		if not e.visible or e.global_position.distance_squared_to(wanted[i][0]) > 0.01:
			e.global_position = wanted[i][0]
			e.color = wanted[i][1]
			e.visible = true
			e.emitting = true


func _put(c: Cell, group: String, id: StringName, xf: Transform3D, color := Color.WHITE, custom := Color(0, 0, 0, 0)) -> void:
	var key := group + "|" + String(id)
	if not c.batches.has(key):
		c.batches[key] = [group, id, []]
	(c.batches[key][2] as Array).append([xf, color, custom])


func _group(c: Cell, name_of: String) -> Node3D:
	if not c.groups.has(name_of):
		var n := Node3D.new()
		c.root.add_child(n)
		c.groups[name_of] = n
	return c.groups[name_of]


func _flush(c: Cell, limit := 1 << 30) -> bool:
	for key: String in c.batches.keys():
		if limit <= 0:
			return false
		limit -= 1
		var b: Array = c.batches[key]
		var id: StringName = b[1]
		var list: Array = b[2]
		var glow := id == &"bulb" or id == &"pane" or id == &"flame"
		var mesh := LifeMeshes.get_mesh(id)
		if glow:
			if not _glow_meshes.has(id):
				_glow_meshes[id] = mesh.duplicate()
				(_glow_meshes[id] as Mesh).surface_set_material(0, _glow)
			mesh = _glow_meshes[id]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = glow
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])
			if glow:
				mm.set_instance_custom_data(i, list[i][2])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = RANGE
		if glow or id == &"puddle" or id == &"tag" or id == &"hopscotch" or id == &"coin":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_group(c, b[0]).add_child(mi)
		c.batches.erase(key)
	return true


const SOLIDS := {
	&"crate": Vector3(0.65, 0.44, 0.49), &"bike": Vector3(1.6, 0.95, 0.3), &"beater": Vector3(1.7, 1.7, 0.14),
	&"mailbox": Vector3(0.42, 1.25, 0.3), &"feeder": Vector3(0.12, 1.4, 0.12),
}


func solid(c: Cell, at: Vector3, size: Vector3, yaw: float) -> CollisionShape3D:
	if c.body == null:
		c.body = StaticBody3D.new()
		c.body.collision_layer = 1
		c.body.collision_mask = 0
		c.root.add_child(c.body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0.0, size.y * 0.5, 0.0))
	c.body.add_child(cs)
	return cs


func _net() -> PedNetwork:
	return pedestrians.net if pedestrians != null and pedestrians.net_ok else null


func free_spot(c: Cell, p: Vector2, r: float, walk_gap := 0.9) -> bool:
	if not Sight.clear_at(p, r) or (pedestrians != null and pedestrians.on_road(p)):
		return false
	if walk_gap > 0.0 and _net() != null and not _net().nearest(p, walk_gap).is_empty():
		return false
	for t: Vector3 in c.taken:
		if Vector2(t.x, t.y).distance_to(p) < t.z + r:
			return false
	c.taken.append(Vector3(p.x, p.y, r))
	return true


static func ground(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, WorldChunk.ground_height(p.x, p.y) + lift, p.y)


static func facing(n: Vector2) -> Basis:
	var z := Vector3(n.x, 0.0, n.y)
	return Basis(Vector3.UP.cross(z), Vector3.UP, z)


static func yaw_to(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


func _begin(k: Vector2i) -> void:
	var c := Cell.new()
	c.root = Node3D.new()
	c.root.visible = false
	add_child(c.root)
	cells[k] = c
	_job = Job.new()
	_job.cell = c
	_job.rect = Rect2(Vector2(k) * CELL, Vector2(CELL, CELL))
	_job.rng.seed = hash(k) + 917
	_job.recs = streamer.buildings_near(_job.rect.get_center(), CELL * 0.75)
	var rect := _job.rect
	for rec: Dictionary in _job.recs:
		if not (rec["k"] in TOWN_KINDS):
			continue
		var ring: PackedVector2Array = rec["ring"]
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var mid := (a + b) * 0.5
			if rect.has_point(mid) and a.distance_to(b) >= 3.0:
				_job.edges.append([rec, a, b, i])
		var centre := (rec["box"] as Rect2).get_center()
		if rect.has_point(centre) and rec["k"] in ["kamienica", "house"] and _job.rng.randf() < 0.45 and Sight.inside_building(centre):
			c.emitters.append([ground(centre, float(rec["h"]) + 3.2), Color(0.55, 0.56, 0.6)])


func _advance() -> void:
	var c := _job.cell
	var rect := _job.rect
	match _job.stage:
		0:
			if _job.edges.is_empty():
				_job.stage = 1
				return
			var e: Array = _job.edges.pop_front()
			_edge(c, e[0], e[1], e[2], e[3])
		1:
			if _job.recs.is_empty() and (_net() == null or _net().nearest(rect.get_center(), 34.0).is_empty()):
				_country(c, rect, _job.rng)
			else:
				_square(c, rect, _job.rng)
			_job.stage = 2
		2:
			if _flush(c, 2):
				_job.stage = 3
		3:
			play.fill_cell(c, rect, _job.rng)
			c.root.visible = true
			_job = null
			_haunts()
			_fx_t = 0.0


func _entrance(rec: Dictionary) -> int:
	if not rec.has("main"):
		var ring: PackedVector2Array = rec["ring"]
		var fronts := RoadDetail.street_walls(ring) if rec["k"] in ["kamienica", "shop"] else PackedInt32Array()
		var pick := 0
		if not fronts.is_empty():
			pick = fronts[0]
		else:
			for i in ring.size():
				if ring[i].distance_squared_to(ring[(i + 1) % ring.size()]) > ring[pick].distance_squared_to(ring[(pick + 1) % ring.size()]):
					pick = i
		rec["main"] = pick
	return rec["main"]


func _edge(c: Cell, rec: Dictionary, a: Vector2, b: Vector2, wall: int) -> void:
	var ln := a.distance_to(b)
	var dir := (b - a) / ln
	var mid := (a + b) * 0.5
	var n := Vector2(dir.y, -dir.x)
	if Sight.inside_building(mid + n * 0.6):
		n = -n
	if Sight.inside_building(mid + n * 0.6):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(mid.x * 10.0), roundi(mid.y * 10.0)))
	var gap := 0.0
	for i in 15:
		var d := 1.0 + i * 0.5
		if Sight.inside_building(mid + n * d):
			gap = d
			break
	if gap > 0.0 and gap < 2.0:
		return
	var door: Vector2 = rec["door"]
	if door != Vector2.INF and Geometry2D.get_closest_point_to_segment(door, a, b).distance_to(door) < 0.6:
		c.taken.append(Vector3(door.x, door.y, 1.3))
	elif door == Vector2.INF and wall == _entrance(rec):
		for d: float in [0.3, 1.5, 2.6]:
			c.taken.append(Vector3(mid.x + n.x * d, mid.y + n.y * d, 1.1))
	var e := {"a": a, "dir": dir, "n": n, "len": ln, "h": float(rec["h"]), "k": String(rec["k"])}
	if gap > 0.0:
		_alley(c, e, gap, rng)
		return
	var walk := _net() != null and not _net().nearest(mid + n * 3.0, 5.0).is_empty()
	var road := streamer.nearest_road(Vector3(mid.x + n.x * 6.0, 0.0, mid.y + n.y * 6.0), 8.0)
	if e["k"] == "house":
		_homely(c, e, rng)
	elif walk or not road.is_empty():
		_front(c, e, rng)
	else:
		_back(c, e, rng)


func _at(e: Dictionary, t: float, out: float) -> Vector2:
	return (e["a"] as Vector2) + (e["dir"] as Vector2) * t + (e["n"] as Vector2) * out


func _wall(e: Dictionary, t: float, y: float, out := 0.0) -> Transform3D:
	return Transform3D(facing(e["n"]), ground(_at(e, t, out), y))


func _wall_lamp(c: Cell, e: Dictionary, t: float, rng: RandomNumberGenerator) -> void:
	var xf := _wall(e, t, 2.7, 0.3)
	_put(c, "all", &"lamp_arm", xf)
	_put(c, "all", &"bulb", xf, WARM, Color(rng.randf_range(0.05, 0.9), 0, 0))
	c.lamps.append(ground(_at(e, t, 1.0), 2.5))


func _grandma(c: Cell, e: Dictionary, t: float) -> void:
	var xf := _wall(e, t, 1.75, 0.32)
	_put(c, "day", &"pane", xf, WARM, Color(2.0, 0, 0))
	_put(c, "day", &"window_frame", xf)
	_put(c, "day", &"grandma", Transform3D(xf.basis, xf.origin + Vector3(e["n"].x * 0.1, -0.45, e["n"].y * 0.1)))


func _prop(c: Cell, e: Dictionary, t: float, out: float, r: float, id: StringName, color := Color.WHITE, turn := 0.0, lift := 0.0) -> bool:
	var p := _at(e, t, out)
	if not free_spot(c, p, r):
		return false
	_put(c, "all", id, Transform3D(facing(e["n"]) * Basis(Vector3.UP, turn), ground(p, lift)), color)
	if SOLIDS.has(id):
		solid(c, ground(p, lift), SOLIDS[id], atan2(e["n"].x, e["n"].y) + turn)
	return true


func _alley(c: Cell, e: Dictionary, gap: float, rng: RandomNumberGenerator) -> void:
	var ln: float = e["len"]
	var n: Vector2 = e["n"]
	var first := n.x + n.y * 0.37 > 0.0
	var top: float = minf(float(e["h"]) - 0.8, 6.5)
	if first and top > 2.8:
		var t := rng.randf_range(1.5, 3.0)
		while t < ln - 1.0:
			var y := rng.randf_range(2.8, clampf(top, 3.0, 4.6))
			var from := _at(e, t, 0.05)
			var to := _at(e, t, gap - 0.05)
			if Sight.inside_building(_at(e, t, gap + 0.3)):
				var mid := ground((from + to) * 0.5, y)
				var across := Vector3(n.x, 0.0, n.y)
				var side := across.cross(Vector3.UP)
				_put(c, "all", &"rope", Transform3D(Basis(across * from.distance_to(to), Vector3.UP, side), mid))
				var d := 0.6
				while d < gap - 0.6:
					var at := from + n * d
					_put(c, "all", CLOTH_IDS[rng.randi() % CLOTH_IDS.size()], Transform3D(Basis(across, Vector3.UP, side), ground(at, y - 1.9)), CLOTHS[rng.randi() % CLOTHS.size()])
					d += rng.randf_range(0.9, 1.4)
			t += rng.randf_range(2.4, 4.0)
	for t: float in [0.45, ln - 0.45]:
		if rng.randf() < 0.7:
			var h := float(e["h"]) - 0.5
			var xf := _wall(e, t, 0.0, 0.02)
			_put(c, "all", &"drainpipe", Transform3D(xf.basis.scaled_local(Vector3(1, h, 1)), xf.origin))
	if ln > 6.0 and rng.randf() < 0.75:
		_wall_lamp(c, e, rng.randf_range(1.5, ln - 1.5), rng)
	if rng.randf() < 0.65:
		_put(c, "all", &"tag", Transform3D(facing(n), ground(_at(e, rng.randf_range(1.2, maxf(1.3, ln - 1.2)), 0.07), rng.randf_range(1.0, 1.7))), PAINTS[rng.randi() % PAINTS.size()])
	var stack := rng.randf_range(1.0, maxf(1.1, ln - 2.0))
	for i in rng.randi_range(1, 3):
		_prop(c, e, stack + i * 0.75, 0.42, 0.34, &"crate", Color.WHITE, rng.randf_range(-0.2, 0.2))
	if rng.randf() < 0.45:
		_prop(c, e, rng.randf_range(1.0, maxf(1.1, ln - 1.0)), 0.36, 0.6, &"bike", PAINTS[rng.randi() % PAINTS.size()], rng.randf_range(-0.05, 0.05))
	if rng.randf() < 0.7:
		var p := _at(e, rng.randf_range(1.0, maxf(1.1, ln - 1.0)), gap * 0.5)
		c.toys.append({"kind": "puddle", "pos": p, "radius": 0.9})
		_put(c, "all", &"puddle", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3.ONE * rng.randf_range(0.8, 1.4)), ground(p, 0.035)))
	for i in rng.randi_range(0, 2):
		_prop(c, e, rng.randf_range(0.8, maxf(0.9, ln - 0.8)), 0.3, 0.24, &"pot")
	c.haunts.append(_at(e, rng.randf_range(1.0, maxf(1.1, ln - 1.0)), minf(1.0, gap * 0.5)))
	if first and rng.randf() < 0.3:
		c.emitters.append([ground(_at(e, ln * 0.5, 0.4), 0.1), Color(0.85, 0.87, 0.9)])
		_put(c, "all", &"vent", Transform3D(facing(n), ground(_at(e, ln * 0.5, 0.4), 0.02)))


func _front(c: Cell, e: Dictionary, rng: RandomNumberGenerator) -> void:
	var ln: float = e["len"]
	if ln < 5.0:
		return
	var n: Vector2 = e["n"]
	var dir: Vector2 = e["dir"]
	var shop: bool = e["k"] == "shop" or rng.randf() < 0.6
	var t := rng.randf_range(1.5, 3.0)
	while t < ln - 1.4:
		var roll := rng.randf()
		if shop and roll < 0.3:
			var sp := _at(e, t, 1.25)
			if free_spot(c, sp, 1.0, 0.6):
				play.add_stand(c, Transform3D(facing(n), ground(sp)), &"fruit" if rng.randf() < 0.55 else &"flowers")
				c.actors.append({"kind": "keeper", "pos": ground(_at(e, t - 1.35, 0.9)), "yaw": yaw_to(n), "group": "day"})
		elif shop and roll < 0.55:
			if free_spot(c, _at(e, t, 1.45), 1.15, 0.6):
				_cafe(c, e, t, 1.45)
		elif roll < 0.63:
			if _prop(c, e, t, 0.75, 0.6, &"bike", PAINTS[rng.randi() % PAINTS.size()]):
				c.toys.append({"kind": "bell", "pos": _at(e, t, 0.75), "radius": 1.3})
		elif roll < 0.69:
			if _prop(c, e, t, 1.3, 0.3, &"mailbox"):
				c.toys.append({"kind": "mailbox", "pos": _at(e, t, 1.3), "radius": 0.95})
		elif roll < 0.75:
			if free_spot(c, _at(e, t, 1.3), 1.0, 0.5):
				_put(c, "all", &"case", _wall(e, t + 0.3, 0.02, 1.9))
				c.actors.append({"kind": "busker", "pos": ground(_at(e, t, 1.1)), "yaw": yaw_to(n), "group": "day"})
		elif roll < 0.82:
			if free_spot(c, _at(e, t, 1.3), 1.1, 0.5):
				_put(c, "all", &"chessboard", _wall(e, t, 0.0, 1.3))
				for s: float in [-1.0, 1.0]:
					_put(c, "all", &"crate", _wall(e, t + s * 0.75, 0.0, 1.3))
					solid(c, ground(_at(e, t + s * 0.75, 1.3)), SOLIDS[&"crate"], atan2(n.x, n.y))
					c.actors.append({"kind": "chess", "pos": ground(_at(e, t + s * 0.75, 1.3)), "yaw": yaw_to(-dir * s), "group": "day"})
		elif roll < 0.88:
			_grandma(c, e, t)
		else:
			_prop(c, e, t, 0.65, 0.3, &"pot")
			_prop(c, e, t + 0.6, 0.65, 0.24, &"pot")
		t += rng.randf_range(3.2, 4.8)
	if rng.randf() < 0.6 and float(e["h"]) > 4.0:
		_wall_lamp(c, e, rng.randf_range(1.0, ln - 1.0), rng)
	if ln > 9.0 and rng.randf() < 0.18:
		var start := rng.randf_range(1.0, ln - 7.0)
		var from := _at(e, start, 2.3)
		var to := _at(e, start + 5.0, 2.3)
		if free_spot(c, from, 0.5, 0.2) and free_spot(c, to, 0.5, 0.2):
			c.actors.append({"kind": "courier", "pos": ground(from), "to": ground(to), "yaw": yaw_to(dir), "group": "day"})


func _cafe(c: Cell, e: Dictionary, t: float, out: float) -> void:
	var dir: Vector2 = e["dir"]
	_put(c, "all", &"cafe_table", _wall(e, t, 0.0, out))
	for s: float in [-1.0, 1.0]:
		var p := _at(e, t + s * 0.82, out)
		_put(c, "all", &"cafe_chair", Transform3D(Basis(Vector3.UP, yaw_to(-dir * s)), ground(p)))
		c.actors.append({"kind": "guest", "pos": ground(p), "yaw": yaw_to(-dir * s), "group": "eve"})
	_put(c, "eve", &"bulb", _wall(e, t, 1.0, out - 0.36), WARM, Color(0.2, 0, 0))


func _homely(c: Cell, e: Dictionary, rng: RandomNumberGenerator) -> void:
	var ln: float = e["len"]
	var t := rng.randf_range(1.0, maxf(1.1, ln - 1.0))
	if rng.randf() < 0.5:
		_put(c, "all", &"flower_box", _wall(e, t, 0.95, 0.2))
	for i in rng.randi_range(0, 2):
		_prop(c, e, rng.randf_range(0.6, maxf(0.7, ln - 0.6)), 0.34, 0.26, &"pot")
	if rng.randf() < 0.18:
		_prop(c, e, t, 0.42, 0.6, &"bike", PAINTS[rng.randi() % PAINTS.size()])
	if rng.randf() < 0.14:
		_prop(c, e, rng.randf_range(0.8, maxf(0.9, ln - 0.8)), 2.2, 0.35, &"feeder")


func _back(c: Cell, e: Dictionary, rng: RandomNumberGenerator) -> void:
	var ln: float = e["len"]
	if ln < 4.0:
		return
	var t := 1.6
	while t < ln - 1.4:
		var roll := rng.randf()
		if roll < 0.02:
			if _prop(c, e, t, 0.55, 1.05, &"sofa", [Color.WHITE, Color(0.6, 0.8, 1.0), Color(0.8, 1.0, 0.7)][rng.randi() % 3], rng.randf_range(-0.1, 0.1)):
				solid(c, ground(_at(e, t, 0.55)), Vector3(2.1, 0.8, 0.85), atan2(e["n"].x, e["n"].y))
				c.haunts.append(_at(e, t, 1.3))
		elif roll < 0.07:
			if not c.racked and e["k"] in ["blok", "kamienica"]:
				c.racked = _prop(c, e, t, 1.8, 1.0, &"beater")
		elif roll < 0.15:
			if _prop(c, e, t, 1.3, 0.6, &"spool"):
				solid(c, ground(_at(e, t, 1.3)), Vector3(0.9, 0.62, 0.9), 0.0)
				_put(c, "all", &"pot", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.7), ground(_at(e, t, 1.3), 0.63)))
		elif roll < 0.25:
			if free_spot(c, _at(e, t, 0.6), 1.25, 0.6):
				_put(c, "all", &"garage_door", _wall(e, t, 0.0, 0.3), [Color(0.4, 0.55, 0.45), Color(0.6, 0.3, 0.25), Color(0.35, 0.45, 0.6), Color(0.62, 0.62, 0.6)][rng.randi() % 4])
		elif roll < 0.33:
			_put(c, "all", &"tag", _wall(e, t, rng.randf_range(1.0, 1.7), 0.3), PAINTS[rng.randi() % PAINTS.size()])
		elif roll < 0.41:
			_wall_lamp(c, e, t, rng)
		elif roll < 0.45:
			_prop(c, e, t, 2.6, 0.35, &"feeder")
		elif roll < 0.5:
			if free_spot(c, _at(e, t, 2.0), 0.9):
				_put(c, "chalk", &"hopscotch", Transform3D(facing(e["dir"]), ground(_at(e, t - 1.4, 2.0), 0.035)))
		elif roll < 0.6:
			_prop(c, e, t, 0.45, 0.34, &"crate", Color.WHITE, rng.randf_range(-0.4, 0.4))
			_prop(c, e, t + 0.7, 0.34, 0.26, &"pot")
		elif roll < 0.7:
			_prop(c, e, t, 0.75, 0.6, &"bike", PAINTS[rng.randi() % PAINTS.size()])
		t += rng.randf_range(2.4, 3.8)
	if rng.randf() < 0.08:
		var from := rng.randf_range(0.5, maxf(0.6, ln - 5.0))
		var a := _at(e, from, 3.6)
		var b := _at(e, from + 3.6, 3.6)
		if from + 3.6 < ln and free_spot(c, a, 0.3) and free_spot(c, b, 0.3) and PavedMask.open(streamer, (a + b) * 0.5, 2.2) and free_spot(c, (a + b) * 0.5, 1.2):
			play.add_line(c, a, b, rng)


func _lawn_spot(c: Cell, p: Vector2, r: float, walk_gap := 1.6) -> bool:
	return _field_ok(p) and PavedMask.open(streamer, p, r) and free_spot(c, p, r, walk_gap)


func _yard(c: Cell, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var near := streamer.buildings_near(rect.get_center(), CELL * 0.8)
	var dense := near.any(func(r: Dictionary) -> bool: return r["k"] in ["kamienica", "shop", "blok"])
	var flats := near.any(func(r: Dictionary) -> bool: return r["k"] in ["kamienica", "blok"])
	var wanted: Array[StringName] = []
	if rng.randf() < 0.16:
		wanted.append(&"line")
	if rng.randf() < 0.1 and flats and not c.racked:
		c.racked = true
		wanted.append(&"beater")
	if rng.randf() < 0.3:
		wanted.append(&"feeder")
	if not dense and rng.randf() < 0.18:
		wanted.append(&"beehive")
	for id in wanted:
		for attempt in 14:
			var p := rect.position + Vector2(rng.randf() * CELL, rng.randf() * CELL)
			if not Sight.near_building(p, 14.0) or not streamer.nearest_road(Vector3(p.x, 0.0, p.y), 11.0).is_empty():
				continue
			if not _lawn_spot(c, p, 2.4):
				continue
			var yaw := _wall_yaw(p)
			var along := Vector2(cos(yaw), -sin(yaw))
			var basis := Basis(Vector3.UP, yaw)
			match id:
				&"line":
					play.add_line(c, p - along * 1.9, p + along * 1.9, rng)
					c.haunts.append(p)
				&"beehive":
					_hives(c, p, yaw, 2)
				_:
					_put(c, "all", id, Transform3D(basis, ground(p)))
			break


func _wall_yaw(p: Vector2) -> float:
	var best := 0.0
	var best_d := INF
	for rec: Dictionary in streamer.buildings_near(p, 24.0):
		var ring: PackedVector2Array = rec["ring"]
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
			if d < best_d and a.distance_to(b) > 2.0:
				best_d = d
				best = atan2(-(b - a).y, (b - a).x)
	return best


func _hives(c: Cell, at: Vector2, yaw: float, count: int) -> void:
	for i in count:
		var p := at + Vector2(cos(yaw), -sin(yaw)) * ((i - (count - 1) * 0.5) * 1.1)
		_put(c, "all", &"beehive", Transform3D(Basis(Vector3.UP, yaw), ground(p)), [Color.WHITE, Color(0.6, 0.75, 1.0), Color(1.0, 0.85, 0.4), Color(0.65, 0.9, 0.6)][i % 4])
		solid(c, ground(p), Vector3(0.7, 1.2, 0.65), yaw)


func _square(c: Cell, rect: Rect2, rng: RandomNumberGenerator) -> void:
	_yard(c, rect, rng)
	var net := _net()
	if net == null or rng.randf() > 0.22:
		return
	for attempt in 8:
		var probe := rect.position + Vector2(rng.randf() * CELL, rng.randf() * CELL)
		var hit := net.nearest(probe, 10.0)
		if hit.is_empty():
			continue
		var walk: Vector2 = hit[2]
		var out := probe - walk
		if out.length() < 0.5:
			continue
		out = out.normalized()
		var at := walk + out * 2.6
		if not free_spot(c, at, 1.5, 1.6):
			continue
		var basis := facing(-out)
		_put(c, "all", &"kiosk", Transform3D(basis, ground(at)))
		solid(c, ground(at), Vector3(2.3, 2.5, 1.7), atan2(-out.x, -out.y))
		var mi := MeshInstance3D.new()
		mi.mesh = LifeMeshes.sign_mesh("PRESS LOTTO", KIOSK_BOARD)
		mi.visibility_range_end = RANGE
		mi.transform = Transform3D(basis, ground(at - out * 1.1, 2.46))
		c.root.add_child(mi)
		c.lamps.append(ground(at - out * 1.4, 2.2))
		_put(c, "all", &"bulb", Transform3D(basis, ground(at - out * 0.62, 2.2)), WARM, Color(0.3, 0, 0))
		return


func _country(c: Cell, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var road := streamer.nearest_road(Vector3(rect.get_center().x, 0.0, rect.get_center().y), CELL * 0.6)
	if not road.is_empty():
		_roadside(c, rect, road, rng)
	var fields: Array[Vector2] = []
	var rims: Array[Vector2] = []
	var yards: Array[Vector2] = []
	for i in 24:
		var at := rect.position + Vector2(rng.randf_range(3.0, CELL - 3.0), rng.randf_range(3.0, CELL - 3.0))
		if _surface(at) == "field":
			if _field_edge(at) == 0:
				fields.append(at)
			continue
		if not PavedMask.open(streamer, at, 2.4) or not _field_ok(at):
			continue
		if Sight.near_building(at, 26.0):
			yards.append(at)
		elif _field_edge(at) > 0 and streamer.nearest_road(Vector3(at.x, 0.0, at.y), 25.0).is_empty():
			rims.append(at)
	if not fields.is_empty() and rng.randf() < 0.45 and free_spot(c, fields[0], 1.5):
		_put(c, "all", &"scarecrow", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), ground(fields[0])))
	if not rims.is_empty() and rng.randf() < 0.35 and free_spot(c, rims[0], 2.2):
		var yaw := rng.randf() * TAU
		_put(c, "all", &"hunting_stand", Transform3D(Basis(Vector3.UP, yaw), ground(rims[0])))
		solid(c, ground(rims[0]), Vector3(1.8, 2.7, 1.8), yaw)
	if not yards.is_empty() and rng.randf() < 0.4 and free_spot(c, yards[0], 2.2):
		var at := yards[0]
		var yaw := _wall_yaw(at)
		var roll := rng.randf()
		if roll < 0.45:
			_put(c, "all", &"logs", Transform3D(Basis(Vector3.UP, yaw), ground(at)))
			solid(c, ground(at), Vector3(2.1, 1.0, 1.2), yaw)
		elif roll < 0.8:
			_hives(c, at, yaw, rng.randi_range(3, 4))
		else:
			_put(c, "all", &"stork_pole", Transform3D(Basis(Vector3.UP, yaw), ground(at)))
			solid(c, ground(at), Vector3(0.35, 6.5, 0.35), yaw)


func _roadside(c: Cell, rect: Rect2, road: Dictionary, rng: RandomNumberGenerator) -> void:
	var edge: Dictionary = road["edge"]
	var width := float(edge["w"])
	if rng.randf() < 0.35:
		var dir: Vector2 = road["dir"]
		var out := Vector2(-dir.y, dir.x) * (1.0 if rng.randf() < 0.5 else -1.0)
		var p: Vector2 = (road["point"] as Vector2) + out * (width * 0.5 - 0.7) + dir * rng.randf_range(-12.0, 12.0)
		c.toys.append({"kind": "puddle", "pos": p, "radius": 0.9})
		_put(c, "all", &"puddle", Transform3D(facing(out).scaled_local(Vector3(1.4, 1.0, 0.9)), ground(p, 0.09)))
	for id: StringName in [&"shelter", &"shrine"]:
		var spot := _landmark(int(road["index"]), edge, id)
		if spot.is_empty() or not rect.has_point(spot[0]):
			continue
		var side: Vector2 = spot[1]
		var at := (spot[0] as Vector2) + side * (width * 0.5 + 2.6)
		if not PavedMask.open(streamer, at, 1.7) or not _field_ok(at) or not free_spot(c, at, 1.8):
			continue
		var basis := facing(-side)
		_put(c, "all", id, Transform3D(basis, ground(at)))
		var yaw := atan2(-side.x, -side.y)
		if id == &"shrine":
			solid(c, ground(at), Vector3(1.0, 2.2, 1.0), yaw)
			_put(c, "eve", &"flame", Transform3D(basis, ground(at)), Color(1.0, 0.55, 0.15), Color(0.1, 1.0, rng.randf()))
			c.lamps.append(ground(at - side * 0.9, 0.9))
		else:
			var across := Vector2(side.y, -side.x)
			solid(c, ground(at + side * 0.56), Vector3(3.2, 2.5, 0.2), yaw)
			for s: float in [-1.0, 1.0]:
				solid(c, ground(at + across * (s * 1.52)), Vector3(0.14, 2.5, 1.3), yaw)
			solid(c, ground(at + side * 0.32), Vector3(2.4, 0.6, 0.36), yaw)
			solid(c, ground(at, 2.43), Vector3(3.4, 0.14, 1.6), yaw)


static func _landmark(index: int, edge: Dictionary, id: StringName) -> Array:
	var pts: Array = edge["pts"]
	var total := 0.0
	for i in pts.size() - 1:
		total += Vector2(pts[i][0], pts[i][1]).distance_to(Vector2(pts[i + 1][0], pts[i + 1][1]))
	if bool(edge.get("sidewalk", true)) or total < (240.0 if id == &"shelter" else 160.0):
		return []
	var h := absi(hash([index, id]))
	var left := total * ((0.42 if id == &"shelter" else 0.72) + 0.1 * float(h % 100) / 100.0)
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		var ln := a.distance_to(b)
		if left <= ln:
			var dir := (b - a) / maxf(ln, 0.001)
			return [a + dir * left, Vector2(-dir.y, dir.x) * (1.0 if (h / 100) % 2 == 0 else -1.0)]
		left -= ln
	return []


func _surface(p: Vector2) -> String:
	var chunk := streamer.chunk_at(Vector3(p.x, 0.0, p.y))
	if chunk == null:
		return ""
	var tone := chunk.surface_at_local(p.x - chunk.position.x, p.y - chunk.position.z)
	return "field" if tone.r > 0.5 and tone.g <= 0.5 and tone.b <= 0.5 else ""


func _field_edge(p: Vector2) -> int:
	var here := _surface(p) == "field"
	var changed := 0
	var reach := 3.0 if here else 14.0
	for k in 4:
		if (_surface(p + Vector2.from_angle(k * PI * 0.5) * reach) == "field") != here:
			changed += 1
	return changed


func _field_ok(p: Vector2) -> bool:
	if Terrain.water_depth(p.x, p.y) > 0.0:
		return false
	var surface := String(streamer.surface_at(Vector3(p.x, 0.0, p.y)).get("name", ""))
	return surface != "asphalt" and surface != "forest"
