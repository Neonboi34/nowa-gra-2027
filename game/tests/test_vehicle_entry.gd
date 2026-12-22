extends SceneTree

var failures := 0
var player: Player
var combat: Combat
var pedestrians: PedestrianManager
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press_entry() -> void:
	var event := InputEventAction.new()
	event.action = &"enter_vehicle"
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _spawn_vehicle(id: String) -> Vehicle:
	var v := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
	v.freeze = true
	root.add_child(v)
	return v


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 7
	for id in VehicleModels.ids():
		var geo := VehicleBody.entry_meshes(id, "", 0)
		var is_bike: bool = VehicleModels.spec(id)["two_wheel"]
		_check(geo.has("door") != is_bike, id + " entry geometry")
		if geo.has("door"):
			var panel: ArrayMesh = geo["door"]
			_check(panel.get_aabb().size.y > 0.25, id + " moving panel should contain the original bodywork")

	player = Player.new()
	root.add_child(player)
	combat = Combat.new()
	root.add_child(combat)
	pedestrians = PedestrianManager.new()
	root.add_child(pedestrians)
	pedestrians.set_physics_process(false)
	combat.player = player
	combat.pedestrians = pedestrians
	combat._rng.seed = 7

	var car := _spawn_vehicle("sedan")
	var driver := TrafficDriver.new()
	car.add_child(driver)
	driver.set_physics_process(false)
	car.driver = driver
	player.place_at(Vector3(-(car.width * 0.5 + 0.8), 0, 0))
	await _frames(3)
	_press_entry()
	await _frames(10)
	_check(player.vehicle == null and car.driver == driver and car._door_angle == 0.0, "Entry must start with a walk to the nearer door")
	var opened := false
	var dragged := false
	var grip_error := 0.0
	var roof_error := 0.0
	for i in 6 * Engine.physics_ticks_per_second:
		await physics_frame
		if player._entry_time > 0.36 and player._entry_time < 0.70:
			var hand := player.body.skel.to_global(player.body.skel.get_bone_global_pose(CharMesh.HAND_L).origin)
			grip_error = maxf(grip_error, hand.distance_to(car.entry_grip(car._door_angle, -1.0)))
		if player.body._entry_mount > 0.12 and player.body._entry_mount < 0.90:
			var head := player.body.skel.get_bone_global_pose(CharMesh.HEAD).origin
			var crown := player.body.skel.to_global(head + Vector3.UP * 0.23 * player.body.look.body_scale())
			roof_error = maxf(roof_error, crown.y - car.entry_roof_height(-1.0))
		if car._door_angle > 0.4:
			opened = true
			_check(car.to_local(player.global_position).x < 0.0, "Door must open from the driver side")
		if car.driver == null and car._door_angle > 0.4 and player.visible:
			dragged = true
		if player.vehicle == car:
			break
	_check(grip_error < 0.18, "Opening hand must follow the rotating handle (%.3f m)" % grip_error)
	_check(roof_error < 0.04, "Head must fit below the roof while crossing (%.3f m)" % roof_error)
	_check(opened and dragged and player.vehicle == car and car._door_angle == 0.0, "Car takeover must walk, open, pull the driver out, enter and close")
	_check(not driver.enabled and (not pedestrians.peds.is_empty() or get_nodes_in_group("fighters").size() > 0), "Ejection should leave an NPC outside")
	player.place_at(Vector3(10, 0, 10))
	car.queue_free()
	await _frames(4)

	await _test_two_wheel("bicycle", -1.0)
	await _test_two_wheel("moto_sport", 1.0)
	await _test_coupe_clearance_and_cancel()

	var van := _spawn_vehicle("van")
	var stand := van.entry_stand(-1.0)
	player.place_at(van.to_global(stand + Vector3(-1.0, 0.0, 0.0)))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.35, 2.0, 3.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = van.to_global(stand + Vector3(0.0, 1.0, 0.0))
	root.add_child(wall)
	await _frames(4)
	_press_entry()
	await _frames(90)
	_check(van.driver == null and van._door_angle == 0.0 and player.vehicle == null, "A blocked door must prevent entry")
	wall.queue_free()
	await _frames(4)
	_press_entry()
	await _frames(Engine.physics_ticks_per_second * 4 / 5)
	_check(van._door_angle > 0.0, "The door should be visibly open before the commit check")
	_press_entry()
	await _frames(3 * Engine.physics_ticks_per_second)
	_check(player.vehicle == van and van.driver == player and not player.visible, "Parked van must be enterable after clearing the doorway, and the enter key must not cancel a committed entry")

	player.place_at(Vector3(10, 0, 10))
	van.queue_free()
	await _test_inspection()
	player.queue_free()
	pedestrians.queue_free()
	combat.queue_free()
	await _frames(3)
	# NPC spawning schedules background mesh builds. Drain them before tearing down the scene.
	for task in LookPool._tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	LookPool._tasks.clear()
	if failures == 0:
		print("Vehicle entry OK")
	quit.call_deferred(1 if failures else 0)


func _test_inspection() -> void:
	var car := _spawn_vehicle("kant")
	car.position.x = 16.0
	var driver := TrafficDriver.new()
	car.add_child(driver)
	driver.set_physics_process(false)
	driver.vehicle = car
	car.driver = driver
	await _frames(3)
	_check(driver.response._npc_exit_vehicle(driver, car, false), "Driver should leave to inspect damage")
	_check(car.driver == null and not driver.enabled, "Traffic must pause during inspection")
	await _frames(9 * Engine.physics_ticks_per_second)
	_check(car.driver == driver and driver.enabled and not car.handbrake, "After inspection the same driver must resume the route")
	car.queue_free()


func _test_coupe_clearance_and_cancel() -> void:
	var mesh := player.body.skel.get_node("Mesh") as MeshInstance3D
	var normal_material := mesh.material_override
	var coupe := _spawn_vehicle("coupe")
	coupe.position.x = 24.0
	player.place_at(coupe.to_global(coupe.entry_stand(1.0)))
	await _frames(3)
	_press_entry()
	var roof_error := 0.0
	var advanced := false
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		if player.body._entry_active and player.body._entry_mount > 0.04:
			roof_error = maxf(roof_error, _mesh_roof_penetration(coupe))
			if player.body._entry_mount >= 0.66:
				_check(coupe._door.transform == Transform3D.IDENTITY and coupe._passenger_door.transform != Transform3D.FLIP_X, "Only the passenger door opens for right-side entry")
				advanced = true
				break
	_check(advanced, "Coup? test should reach the middle of the entry")
	_check(mesh.material_override == CharMesh.entry_material(), "Cabin occlusion should be active during entry")
	_check(roof_error < 0.035, "Skinned character must stay below the coup? roof (%.3f m)" % roof_error)
	Input.action_press("move_left")
	await _frames(Engine.physics_ticks_per_second / 12)
	_check(not player._entry_reversing and player._entry_car == coupe, "Movement must not cancel a committed entry")
	await _frames(2 * Engine.physics_ticks_per_second)
	Input.action_release("move_left")
	_check(player.vehicle == coupe and coupe.driver == player and not player.visible, "A committed entry must finish while movement is held")
	_check(mesh.material_override == normal_material, "Finishing the entry should restore the ordinary character material")
	_check(coupe.entry_user == null and coupe._door_angle == 0.0, "A finished entry should leave the door shut and release the entry lock")
	player.vehicle = null
	coupe.driver = null
	player.visible = true
	player._set_collisions(true)
	coupe.queue_free()
	await _frames(4)


func _mesh_roof_penetration(car: Vehicle) -> float:
	var skel := player.body.skel
	var mesh := skel.get_node("Mesh") as MeshInstance3D
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var transforms: Array[Transform3D] = []
	var from_skeleton := car._tilt.global_transform.affine_inverse() * skel.global_transform
	for i in mesh.skin.get_bind_count():
		var bone := mesh.skin.get_bind_bone(i)
		transforms.append(from_skeleton * skel.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(i))
	var limits: Array = car._spec["anchors"]["roof"]
	var highest := 0.0
	for i in vertices.size():
		var p := Vector3.ZERO
		for influence in 4:
			var idx := i * 4 + influence
			if weights[idx] > 0.0:
				p += (transforms[bones[idx]] * vertices[i]) * weights[idx]
		if p.x > float(limits[0]) and p.x < float(limits[2]) and p.z > float(limits[1]) and p.z < float(limits[3]):
			highest = maxf(highest, p.y - float(limits[4]))
	return highest


func _test_two_wheel(id: String, side: float) -> void:
	var bike := _spawn_vehicle(id)
	bike.position.x = 16.0 if side > 0.0 else 8.0
	var driver := TrafficDriver.new()
	bike.add_child(driver)
	driver.set_physics_process(false)
	bike.driver = driver
	player.place_at(bike.to_global(bike.entry_stand(side)))
	await _frames(3)
	_press_entry()
	await _frames(5)
	_check(bike.driver == driver and player.vehicle == null, id + " rider should stay on until the push")
	await _frames(Engine.physics_ticks_per_second / 2)
	_check(bike.driver == null and not driver.enabled and player.visible, id + " rider should fall before mounting")
	await _frames(Engine.physics_ticks_per_second)
	_check(player.vehicle == bike and bike.driver == player, id + " should be mounted after the push")
	_check(is_instance_valid(bike.rider) and bike.rider.body.look == player.body.look, id + " should show the player as the rider")
	player.place_at(Vector3(10, 0, 10))
	bike.queue_free()
	await _frames(4)
