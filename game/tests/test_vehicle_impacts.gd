extends SceneTree

var _failures := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	InputSetup.ensure()
	_rng.seed = 27
	await _case("sign", "sedan", 24, 30.0, true, 0.94, 1.0, 0.0, 0.1)
	await _case("lamp slow", "sedan", 1, 15.0, false, 0.0, 0.30, 0.0, 0.1)
	await _case("lamp fast", "sedan", 1, 50.0, true, 0.75, 0.95, 0.0, 0.8)
	await _case("concrete", "sedan", -1, 50.0, false, 0.0, 0.25, 10.0, INF)
	await _case("pedestrian capsule", "sedan", -2, 40.0, false, 0.70, 1.05, 0.0, 0.1)
	await _case("truck lamp", "box_truck", 1, 20.0, true, 0.75, 0.95, 0.0, 0.1, PI * 0.5)
	await _vehicle_pair()
	await _shared_chunk_shapes()
	await _shared_chunk_shapes(true)
	print("Vehicle impacts: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _case(label: String, model: String, kind: int, kmh: float, should_break: bool,
		min_speed: float, max_speed: float, min_damage: float, max_damage: float, yaw := 0.0) -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var manager := Breakables.new()
	scene.add_child(manager)
	var vehicle := VehicleFactory.make(model, _rng, "", Color.CORAL, 0)
	vehicle.rotation.y = yaw
	var forward := -vehicle.transform.basis.z
	vehicle.position = -forward * (vehicle.length * 0.5 + 0.55)
	scene.add_child(vehicle)

	var obstacle: PhysicsBody3D
	var shape := CollisionShape3D.new()
	shape.position.y = 0.65
	if kind == -2:
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.2
		capsule.height = 1.3
		shape.shape = capsule
		var walker := RigidBody3D.new()
		walker.mass = 75.0
		walker.gravity_scale = 0.0
		walker.collision_layer = 16
		walker.collision_mask = 2
		obstacle = walker
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(0.35, 1.3, 0.35)
		shape.shape = box
		obstacle = StaticBody3D.new()
		obstacle.collision_layer = 1
		obstacle.collision_mask = 0
	obstacle.add_child(shape)
	scene.add_child(obstacle)

	var prop: Breakables.Prop
	var sibling: Breakables.Prop
	var visuals: MultiMesh
	if kind >= 0:
		visuals = MultiMesh.new()
		visuals.transform_format = MultiMesh.TRANSFORM_3D
		visuals.mesh = BoxMesh.new()
		visuals.instance_count = 2
		visuals.set_instance_transform(0, Transform3D.IDENTITY)
		visuals.set_instance_transform(1, Transform3D(Basis.IDENTITY, Vector3(20, 0, 20)))
		prop = manager.register(obstacle as StaticBody3D, PackedInt32Array([0]), kind, [[visuals, 0]], Vector3.ZERO)
		var adjacent := CollisionShape3D.new()
		adjacent.position = Vector3(20, 0.65, 20)
		adjacent.shape = shape.shape
		obstacle.add_child(adjacent)
		sibling = manager.register(obstacle as StaticBody3D, PackedInt32Array([1]), kind, [[visuals, 1]], Vector3(20, 0, 20))

	var initial_hp := vehicle.hp
	var speed := kmh / 3.6
	vehicle.linear_velocity = forward * speed
	for i: int in 18:
		await physics_frame
	var damage := initial_hp - vehicle.hp
	var dent := 0.0
	for bins: PackedFloat32Array in vehicle.deform._bins:
		for depth: float in bins:
			dent = maxf(dent, depth)
	var retained := maxf(0.0, vehicle.linear_velocity.dot(forward)) / speed
	var broken := prop != null and prop.broken
	var shapes_ok := prop == null or (
		_world_hit(Vector3.ZERO) != broken and _world_hit(Vector3(20, 0, 20)) and not sibling.broken)
	var expected_dent := dent >= 0.10 if kind == -1 else dent <= 0.035
	var passed := broken == should_break and shapes_ok and expected_dent and retained >= min_speed and retained <= max_speed and damage >= min_damage and damage <= max_damage
	if not passed:
		_failures += 1
	print("%s %s: %s %.0f kg at %.1f km/h, broken=%s, exit=%.2f km/h, HP loss=%.3f, dent=%.3f m, shape mapping=%s" %
		["PASS" if passed else "FAIL", label, model, vehicle.vehicle_mass, kmh, broken, retained * kmh, damage, dent, shapes_ok])
	scene.queue_free()
	await physics_frame


func _world_hit(pos: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 5.0, pos - Vector3.UP, 1)
	return not root.world_3d.direct_space_state.intersect_ray(query).is_empty()


func _vehicle_pair() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var sedan := VehicleFactory.make("sedan", _rng, "", Color.CORAL, 0)
	var truck := VehicleFactory.make("box_truck", _rng, "", Color.CORAL, 0)
	truck.rotation.y = PI
	sedan.position.z = sedan.length * 0.5 + 0.20
	truck.position.z = -truck.length * 0.5 - 0.20
	scene.add_child(sedan)
	scene.add_child(truck)
	var sedan_hp := sedan.hp
	var truck_hp := truck.hp
	sedan.linear_velocity.z = -8.0
	truck.linear_velocity.z = 8.0
	for i: int in 18:
		await physics_frame
	var sedan_loss := sedan_hp - sedan.hp
	var truck_loss := truck_hp - truck.hp
	var passed := sedan_loss >= 80.0 and truck_loss > 0.0 and truck_loss < sedan_loss * 0.3
	if not passed:
		_failures += 1
	print("%s moving sedan vs moving truck: approach=57.6 km/h, sedan HP loss=%.3f, truck HP loss=%.3f" %
		["PASS" if passed else "FAIL", sedan_loss, truck_loss])
	scene.queue_free()
	await physics_frame


func _shared_chunk_shapes(with_origin := false) -> void:
	var rows: Array = [[0.0, 0.0, 0.0, 37, 1], [2.5, 0.0, 0.0, 37, 1], [5.0, 0.0, 0.0, 13],
		[7.5, 0.0, 0.0, 13], [0.0, 6.0, 0.0, 1], [2.5, 6.0, 0.0, 33], [15.0, 0.0, 0.0, 42]]
	var props := Breakables.build_props(rows, [0.0, 0.0], {}, ChunkBuilder._prop_buffers)
	var tree_rows: Array = [[20.0, 20.0, 0.8, 0], [25.0, 20.0, 5.0, 1]]
	var trees := Breakables.build_trees(tree_rows, [0.0, 0.0], {}, ChunkBuilder._tree_transforms)
	var built := {"props": props, "trees": trees, "ground": {}, "walls": [], "roofs": [], "faces": props["box_faces"]}
	props.erase("box_faces")
	props.erase("cols")
	if with_origin:
		built["origin"] = [0.0, 0.0]
	WorldChunk.prepare(built)
	var chunk := WorldChunk.new()
	root.add_child(chunk)
	chunk._apply_props(built)
	chunk._apply_trees(built)
	chunk._add_trunk_collision(built["trees"]["cols"])
	chunk._apply_faces(built)
	Breakables.attach(chunk, built)
	await physics_frame
	var pos := Vector3(0, 0, 0)
	var neighbor := Vector3(2.5, 0, 0)
	var wall := Vector3(5, 0, 0)
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 5.0, pos - Vector3.UP, 1)
	var hit := root.world_3d.direct_space_state.intersect_ray(query)
	var prop := Breakables.lookup(hit.get("collider"), hit.get("shape", -1))
	var lamp_entries: Array = props["breakables"]
	var lamp_spans: Array = lamp_entries[3]["visuals"]
	var wash_post := Vector3(13, 0, 0)
	var second_post := Vector3(17, 0, 0)
	var small_tree := Vector3(20, 0, 20)
	var mature_tree := Vector3(25, 0, 20)
	var passed := prop != null and prop.visuals.size() == 1 and lamp_spans.size() == 3 and _world_hit(neighbor) and _world_hit(wall)
	if prop != null:
		Breakables.strike(prop, 100000.0, Vector3.FORWARD)
	for location: Vector3 in [wash_post, small_tree]:
		query.from = location + Vector3.UP * 5.0
		query.to = location - Vector3.UP
		hit = root.world_3d.direct_space_state.intersect_ray(query)
		var assembly := Breakables.lookup(hit.get("collider"), hit.get("shape", -1))
		passed = passed and assembly != null and assembly.visuals.size() == 2
		if assembly != null:
			Breakables.strike(assembly, 100000.0, Vector3.FORWARD)
	await physics_frame
	await physics_frame
	passed = passed and not _world_hit(pos) and _world_hit(neighbor) and _world_hit(wall)
	passed = passed and not _world_hit(wash_post) and not _world_hit(second_post) and not _world_hit(small_tree) and _world_hit(mature_tree)
	var manager := chunk.get_node("Breakables") as Breakables
	var pool_ok := manager._debris.size() == 9
	if pool_ok:
		var fragment := manager._debris[0]
		var start := fragment.global_position
		for i: int in 10:
			await physics_frame
		pool_ok = fragment.visible and fragment.global_position.distance_to(start) > 0.05
	for i: int in ceili(Engine.physics_ticks_per_second * Breakables.DEBRIS_LIFETIME):
		await physics_frame
	pool_ok = pool_ok and not manager.is_physics_processing() and not manager._debris[0].visible
	passed = passed and pool_ok
	if not passed:
		_failures += 1
	print("%s chunk mapping: separate pickets, multi-shape wash line, small and mature trees, solid wall and lamp light spans. Debris pool cleanup=%s" %
		["PASS" if passed else "FAIL", pool_ok])
	chunk.queue_free()
	await physics_frame
	WorldChunk.free_shared()
