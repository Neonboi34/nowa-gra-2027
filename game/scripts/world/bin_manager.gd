class_name BinManager
extends Node3D

const PICKUP_AFTER := 60.0
const FORCE_AFTER := 300.0
const FULL := 4
const MAX_SPILLS := 8

class Spill:
	var prop: Breakables.Prop
	var nodes: Array[Node] = []
	var age := 0.0
	var spot := Vector2.ZERO
	var visited := 0

var player: Node3D
var camera: Camera3D
var pedestrians: PedestrianManager
var litter: WindLitter
var birds: BirdManager
var animals: YardAnimalManager
var spills: Array[Spill] = []
var fill: Dictionary = {}
var thrown := 0

var _rng := RandomNumberGenerator.new()
var _throw_t := 1.0
var _flying: Array = []
var _plate: BoxShape3D
var _mats: Dictionary = {}
var _lid: Mesh
var _scrap: Mesh


func setup(p: Node3D, cam: Camera3D, peds: PedestrianManager, wind: WindLitter, bird: BirdManager, yard: YardAnimalManager) -> void:
	player = p
	camera = cam
	pedestrians = peds
	litter = wind
	birds = bird
	animals = yard
	_rng.randomize()
	_plate = BoxShape3D.new()
	_plate.size = Vector3(6.0, 0.4, 6.0)
	Breakables.spill_sink = spill


func _exit_tree() -> void:
	Breakables.spill_sink = Callable()


static func mesh_id(kind: int) -> int:
	if kind == 5:
		return PropMeshes.BIN
	if kind == 16:
		return PropMeshes.CONTAINER
	return PropMeshes.BIN_SLATTED + kind - 54


func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.8
		_mats[c] = m
	return _mats[c]


func _body(mesh: Mesh, material: Material, at: Vector3, mass: float, cylinder: bool, scale_by := 1.0) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.collision_layer = WindProps.PROP_LAYER
	b.collision_mask = WindProps.PLATE_LAYER | WindProps.PROP_LAYER | 1
	b.mass = mass
	b.angular_damp = 0.8
	b.linear_damp = 0.15
	var box := mesh.get_aabb()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.scale = Vector3.ONE * scale_by
	mi.position = -box.get_center() * scale_by
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var size := box.size * scale_by
	if cylinder:
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(size.x, size.z) * 0.5
		cyl.height = maxf(size.y, 0.08)
		cs.shape = cyl
	else:
		var shape := BoxShape3D.new()
		shape.size = size.max(Vector3.ONE * 0.06)
		cs.shape = shape
	b.add_child(cs)
	add_child(b)
	b.global_position = at + Vector3(0.0, box.get_center().y * scale_by, 0.0)
	return b


func spill(prop: Breakables.Prop, incoming: Vector3) -> void:
	if spills.size() >= MAX_SPILLS:
		_collect(0)
	var s := Spill.new()
	s.prop = prop
	var at := prop.position
	s.spot = Vector2(at.x, at.z)
	var kind: int = prop.kind
	var mesh := PropMeshes.mesh(mesh_id(kind))
	var big := kind == 16 or kind == 58
	var push := Vector3(incoming.x, 0.0, incoming.z).limit_length(14.0)
	if push.length() < 0.5:
		push = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, _rng.randf() * TAU) * 2.0
	var plate := StaticBody3D.new()
	plate.collision_layer = WindProps.PLATE_LAYER
	plate.collision_mask = 0
	var ps := CollisionShape3D.new()
	ps.shape = _plate
	plate.add_child(ps)
	add_child(plate)
	plate.global_position = Vector3(at.x, at.y - 0.2, at.z)
	s.nodes.append(plate)
	var skin: Material = PropMeshes.material(mesh_id(kind))
	if not prop.visuals.is_empty():
		var mm: MultiMesh = prop.visuals[0][0]
		if mm.use_colors and mm.get_instance_color(prop.visuals[0][1]) != Color.WHITE:
			var painted := SoftMesh.matte(0.7)
			painted.albedo_color = mm.get_instance_color(prop.visuals[0][1])
			skin = painted
	var bin := _body(mesh, skin, at + Vector3(0.0, 0.05, 0.0), 160.0 if big else 45.0, kind != 57 and kind != 58 and kind != 16)
	bin.linear_velocity = push * (0.18 if big else 0.34) + Vector3(0.0, 1.0, 0.0)
	bin.angular_velocity = Vector3.UP.cross(push.normalized()) * (1.6 if big else 4.5)
	s.nodes.append(bin)
	if _lid == null:
		var lid := SoftMesh.new()
		lid.cyl(Vector3.ZERO, 0.31, 0.29, 0.06, Color.WHITE, 10)
		_lid = lid.mesh(null)
	var top := at + Vector3(0.0, mesh.get_aabb().end.y, 0.0)
	var cap := _body(_lid, _mat(Color(0.14, 0.17, 0.15)), top, 3.0, true)
	cap.linear_velocity = push * 0.5 + Vector3(_rng.randf_range(-1.0, 1.0), 2.6, _rng.randf_range(-1.0, 1.0))
	cap.angular_velocity = Vector3(_rng.randf_range(-7.0, 7.0), 2.0, _rng.randf_range(-7.0, 7.0))
	s.nodes.append(cap)
	var bag := PropMeshes.mesh(PropMeshes.BAG_ONE)
	var bags := 2 + mini(int(fill.get(prop, 1)), FULL) / 2 + (2 if big else 0)
	for i in bags:
		var b := _body(bag, _mat(Color(0.14, 0.15, 0.17) if i % 3 != 2 else Color(0.62, 0.62, 0.58)), at + Vector3(0.0, 0.4 + 0.2 * i, 0.0), 4.0, true, 0.6)
		b.linear_velocity = push * _rng.randf_range(0.2, 0.45) + Vector3(_rng.randf_range(-1.5, 1.5), 1.5, _rng.randf_range(-1.5, 1.5))
		s.nodes.append(b)
	if litter != null:
		litter.spill(at + push.normalized() * 0.6, 8 + int(fill.get(prop, 0)) * 2)
	fill.erase(prop)
	_clear_overflow(prop)
	spills.append(s)


func _collect(i: int) -> void:
	var s := spills[i]
	for n: Node in s.nodes:
		n.queue_free()
	Breakables.restore(s.prop)
	spills.remove_at(i)


func _seen(p: Vector3) -> bool:
	if player == null:
		return false
	if camera != null and is_instance_valid(camera) and camera.is_position_in_frustum(p):
		return true
	return p.distance_to(player.global_position) < 22.0


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	for i in range(spills.size() - 1, -1, -1):
		var s := spills[i]
		s.age += delta
		if not is_instance_valid(s.prop.body):
			_collect(i)
			continue
		if s.visited == 0 and s.age > 3.0:
			s.visited = 1
			if animals != null:
				animals.visit(s.spot + Vector2(0.7, 0.3))
		elif s.visited == 1 and s.age > 9.0:
			s.visited = 2
			if birds != null:
				birds.visit(s.spot)
		if (s.age > PICKUP_AFTER and not _seen(s.prop.position)) or s.age > FORCE_AFTER:
			_collect(i)
	_step_throws(delta)
	_throw_t -= delta
	if _throw_t <= 0.0:
		_throw_t = _rng.randf_range(0.8, 1.6)
		_try_throw()


func _sweep() -> void:
	for prop: Breakables.Prop in fill.keys():
		if not is_instance_valid(prop.body):
			fill.erase(prop)
			_clear_overflow(prop)


func _try_throw() -> void:
	_sweep()
	if pedestrians == null or _flying.size() > 3:
		return
	var at := Vector2(player.global_position.x, player.global_position.z)
	for prop: Breakables.Prop in Breakables.live_bins():
		var p := Vector2(prop.position.x, prop.position.z)
		if prop.broken or p.distance_squared_to(at) > 3600.0:
			continue
		if int(fill.get(prop, 0)) > 0 and not _seen(prop.position) and _rng.randf() < 0.02:
			fill.erase(prop)
			_clear_overflow(prop)
		for o in pedestrians.peds:
			var ped := o as Pedestrian
			if not is_instance_valid(ped) or ped.has_meta(&"binned") or not ped.available() or ped.pos2().distance_squared_to(p) > 9.0:
				continue
			ped.set_meta(&"binned", true)
			if _rng.randf() < 0.5:
				toss(ped, prop)
				return


func toss(ped: Pedestrian, prop: Breakables.Prop) -> void:
	ped.body.play(CharBody.Gesture.THROW)
	ped.body.look_at_point(prop.position + Vector3.UP, 0.8)
	if _scrap == null:
		var box := BoxMesh.new()
		box.size = Vector3(0.14, 0.11, 0.14)
		_scrap = box
	var mi := MeshInstance3D.new()
	mi.mesh = _scrap
	mi.material_override = _mat(Color(0.86, 0.84, 0.76))
	add_child(mi)
	var from := ped.global_position + Vector3(0.0, 1.6, 0.0)
	var to := prop.position + Vector3(0.0, PropMeshes.mesh(mesh_id(prop.kind)).get_aabb().end.y - 0.05, 0.0)
	mi.global_position = from
	_flying.append({"node": mi, "from": from, "to": to, "t": 0.0, "prop": prop})


func _step_throws(delta: float) -> void:
	for i in range(_flying.size() - 1, -1, -1):
		var f: Dictionary = _flying[i]
		f["t"] = float(f["t"]) + delta / 0.55
		var u := minf(1.0, float(f["t"]))
		var node: Node3D = f["node"]
		node.global_position = (f["from"] as Vector3).lerp(f["to"], u) + Vector3(0.0, sin(u * PI) * 0.8, 0.0)
		if u >= 1.0:
			thrown += 1
			var prop: Breakables.Prop = f["prop"]
			if not prop.broken:
				fill[prop] = mini(int(fill.get(prop, 0)) + 1, FULL)
				if fill[prop] == FULL:
					_overflow(prop)
			node.queue_free()
			_flying.remove_at(i)


func _overflow(prop: Breakables.Prop) -> void:
	_clear_overflow(prop)
	var mi := MeshInstance3D.new()
	mi.name = "Over%d" % prop.get_instance_id()
	mi.mesh = PropMeshes.mesh(PropMeshes.BAG_ONE)
	mi.material_override = _mat(Color(0.14, 0.15, 0.17))
	mi.scale = Vector3.ONE * 0.55
	mi.visibility_range_end = StreetLife.RANGE
	add_child(mi)
	mi.global_position = prop.position + Vector3(0.0, PropMeshes.mesh(mesh_id(prop.kind)).get_aabb().end.y - 0.12, 0.0)


func _clear_overflow(prop: Breakables.Prop) -> void:
	var n := get_node_or_null("Over%d" % prop.get_instance_id())
	if n != null:
		remove_child(n)
		n.queue_free()
