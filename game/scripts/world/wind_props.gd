class_name WindProps
extends Node3D

const MAX_PROPS := 8
const PROP_LAYER := 1 << 19
const PLATE_LAYER := 1 << 20
const SPAWN_MIN := 14.0
const SPAWN_MAX := 40.0
const DESPAWN := 75.0
const MIN_LEVEL := 2
const WET_DEPTH := 0.05
const VIEW_MARGIN := 10.0
const HOME_RADIUS := 28.0
const ROAD_REACH := 25.0
const TRIES := 6

class Loose:
	var body: RigidBody3D
	var plate: StaticBody3D

var player: Node3D
var streamer: WorldStreamer
var camera: Camera3D

var _props: Array[Loose] = []
var _rng := RandomNumberGenerator.new()
var _spawn_t := 2.0
var _mats := {}
var _plate_shape: BoxShape3D


func setup(p: Node3D, s: WorldStreamer) -> void:
	player = p
	streamer = s
	_rng.randomize()
	_plate_shape = BoxShape3D.new()
	_plate_shape.size = Vector3(5.0, 0.4, 5.0)


func prop_count() -> int:
	return _props.size()


func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	_mats[key] = m
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c)
	mi.position = pos
	parent.add_child(mi)


func _make(kind: int) -> Loose:
	var l := Loose.new()
	var b := RigidBody3D.new()
	b.collision_layer = PROP_LAYER
	b.collision_mask = PLATE_LAYER | PROP_LAYER | 1
	b.continuous_cd = false
	b.linear_damp = 0.05
	b.angular_damp = 0.6
	var shape := BoxShape3D.new()
	var area := 0.3
	var cp := Vector3.ZERO
	match kind:
		0:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.03
			cm.bottom_radius = 0.16
			cm.height = 0.7
			cm.radial_segments = 8
			mi.mesh = cm
			mi.material_override = _mat(Color(0.95, 0.4, 0.08))
			mi.position = Vector3(0, 0.35, 0)
			b.add_child(mi)
			_box(b, Vector3(0.4, 0.03, 0.4), Vector3(0, 0.015, 0), Color(0.95, 0.4, 0.08))
			shape.size = Vector3(0.36, 0.72, 0.36)
			b.mass = 1.8
			area = 0.16
			cp = Vector3(0, 0.35, 0)
			b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
			b.center_of_mass = Vector3(0, 0.2, 0)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.position = Vector3(0, 0.36, 0)
			b.add_child(cs)
		1:
			_box(b, Vector3(0.5, 0.4, 0.5), Vector3(0, 0.2, 0), Color(0.62, 0.48, 0.3))
			_box(b, Vector3(0.52, 0.02, 0.1), Vector3(0, 0.401, 0), Color(0.55, 0.42, 0.26))
			shape.size = Vector3(0.5, 0.4, 0.5)
			b.mass = 0.7
			area = 0.3
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.position = Vector3(0, 0.2, 0)
			b.add_child(cs)
		_:
			var col := Color(0.2, 0.42, 0.28) if _rng.randf() < 0.6 else Color(0.28, 0.3, 0.34)
			_box(b, Vector3(0.55, 0.95, 0.6), Vector3(0, 0.475, 0), col)
			_box(b, Vector3(0.58, 0.06, 0.64), Vector3(0, 0.98, 0), col.darkened(0.2))
			shape.size = Vector3(0.58, 1.0, 0.62)
			b.mass = 12.0
			area = 0.65
			cp = Vector3(0, 0.6, 0)
			b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
			b.center_of_mass = Vector3(0, 0.3, 0)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.position = Vector3(0, 0.5, 0)
			b.add_child(cs)
	l.body = b
	var plate := StaticBody3D.new()
	plate.collision_layer = PLATE_LAYER
	plate.collision_mask = 0
	var ps := CollisionShape3D.new()
	ps.shape = _plate_shape
	ps.position = Vector3(0, -0.2, 0)
	plate.add_child(ps)
	l.plate = plate
	add_child(plate)
	add_child(b)
	WindField.register(b, area, cp)
	return l


static func pick_spot(pp: Vector2, view: Rect2, rng: RandomNumberGenerator, loaded: Callable, road_at: Callable, homes_near: Callable) -> Dictionary:
	var keep_out := view.grow(VIEW_MARGIN)
	for _t in TRIES:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(SPAWN_MIN, SPAWN_MAX)
		var c := Vector3(pp.x + cos(ang) * r, 0.0, pp.y + sin(ang) * r)
		if not bool(loaded.call(c)):
			continue
		var road: Dictionary = road_at.call(c, ROAD_REACH)
		if road.is_empty():
			continue
		var dir: Vector2 = road["dir"]
		var side := Vector2(-dir.y, dir.x) * (1.0 if rng.randf() < 0.5 else -1.0)
		var off: float = float(road["edge"]["w"]) * 0.5 + 1.4
		var q: Vector2 = road["point"] + side * off
		if keep_out.has_point(q):
			continue
		if int(homes_near.call(q, HOME_RADIUS)) <= 0:
			continue
		if WaterState.depth_at(q.x, q.y) > 0.02:
			continue
		return {"pos": q}
	return {}


func _view_rect() -> Rect2:
	if camera is TopDownCamera:
		return (camera as TopDownCamera).ground_rect(player.global_position.y)
	var pp := player.global_position
	return Rect2(pp.x - 30.0, pp.z - 30.0, 60.0, 60.0)


func _try_spawn() -> void:
	if streamer == null or player == null:
		return
	var pp := player.global_position
	var spot := pick_spot(Vector2(pp.x, pp.z), _view_rect(), _rng, streamer.chunk_at_loaded, streamer.nearest_road, streamer.buildings_count_near)
	if spot.is_empty():
		return
	var q: Vector2 = spot["pos"]
	var kind := _rng.randi_range(0, 2)
	var l := _make(kind)
	var g := WorldChunk.ground_height(q.x, q.y)
	l.plate.global_position = Vector3(q.x, g - 0.0, q.y)
	l.body.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(q.x, g + 0.03, q.y))
	_props.append(l)


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var t0 := Prof.t()
	var pp := player.global_position
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn_t = _rng.randf_range(2.5, 6.0)
		if WindField.level() >= MIN_LEVEL and _props.size() < MAX_PROPS:
			_try_spawn()
	var view := _view_rect()
	var i := _props.size() - 1
	while i >= 0:
		var l := _props[i]
		if not is_instance_valid(l.body):
			l.plate.queue_free()
			_props.remove_at(i)
			i -= 1
			continue
		var bp := l.body.global_position
		var dx := bp.x - pp.x
		var dz := bp.z - pp.z
		if dx * dx + dz * dz > DESPAWN * DESPAWN and not view.grow(VIEW_MARGIN).has_point(Vector2(bp.x, bp.z)):
			l.body.queue_free()
			l.plate.queue_free()
			_props.remove_at(i)
			i -= 1
			continue
		if Terrain.water_depth(bp.x, bp.z) > WET_DEPTH:
			l.body.queue_free()
			l.plate.queue_free()
			_props.remove_at(i)
			i -= 1
			continue
		var g := WorldChunk.ground_height(bp.x, bp.z)
		l.plate.global_position = Vector3(bp.x, g, bp.z)
		if bp.y < g - 0.3:
			l.body.global_position = Vector3(bp.x, g + 0.5, bp.z)
			l.body.linear_velocity = Vector3.ZERO
		i -= 1
	Prof.add(&"wind_props", t0)
