extends SceneTree

const Station = preload("res://scripts/world/vehicle_station.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	InputSetup.ensure()
	var scene := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var station: Node3D
	for child in scene.get_children():
		if child is Station:
			station = child
	assert(station != null)
	var start: Vector3 = scene.player.global_position
	print("Distance to track menu ", start.distance_to(station.global_position))
	assert(start.distance_to(station.global_position) < 7.0)
	var pad := station.global_position + Vector3(13,0,-2)
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		if WorldChunk.ground_height(pad.x,pad.z) - Terrain.height(pad.x,pad.z) > 0.07:
			break
		await process_frame
		OS.delay_msec(2)
	var lift := WorldChunk.ground_height(pad.x,pad.z) - Terrain.height(pad.x,pad.z)
	print("Pavement height ",lift)
	assert(lift > 0.07)
	var v := VehicleFactory.make("zuk_a", RandomNumberGenerator.new())
	v.freeze = true
	root.add_child(v)
	v.global_position = Terrain.at(pad)
	await process_frame
	v._update_tilt(true)
	for part in v.parts.parts:
		if part.kind == CarParts.WHEEL:
			var pos: Vector3 = part.node.global_position
			var clearance: float = pos.y - part.r - WorldChunk.ground_height(pos.x,pos.z)
			print("Tyre clearance ", clearance)
			assert(absf(clearance) < 0.02)
	v.freeze = false
	v.linear_velocity = v.forward() * 16.0
	v.handbrake = true
	Atmosphere.wetness = 0.0
	var fx := VehicleFx.new()
	for mode in [VehicleFx.SMOKE, VehicleFx.SPRAY, VehicleFx.DUST, VehicleFx.GRASS]:
		Atmosphere.wetness = 0.9 if mode == VehicleFx.SPRAY else 0.0
		v.surface_name = ["field","asphalt","grass","asphalt"][mode]
		fx._update_ground(v)
		assert(fx._mode == mode and fx._ground.size() == 2)
		assert(fx._ground[0].position.x < 0 and fx._ground[1].position.x > 0)
	v.freeze = true
	fx._update_ground(v)
	assert(not fx._ground[0].emitting and not fx._ground[1].emitting)
	v.free()
	scene.free()
	for task in LookPool._tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	LookPool._tasks.clear()
	await process_frame
	print("PASS track spawn, raised asphalt, tyre emitters")
	quit()
