extends SceneTree

const TOWN := Vector2(400.0, 400.0)
const PHYSICS_HZ := 120


func _initialize() -> void:
	_run.call_deferred()


func _settle(seconds: float) -> void:
	for i in int(seconds * PHYSICS_HZ):
		await physics_frame


func _run() -> void:
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var manager: PedestrianManager = scene.get("pedestrians")
	manager.max_peds = 160
	manager.spawn_max = 220.0
	manager.despawn_dist = 400.0
	scene.call("_debug_teleport", TOWN)
	for i in 40 * PHYSICS_HZ:
		await physics_frame
		manager._target = 150
	manager.set_physics_process(false)
	var spent := 0
	var n := 0
	var frames := 20 * PHYSICS_HZ
	for i in frames:
		await physics_frame
		manager._target = 150
		var t0 := Time.get_ticks_usec()
		manager._peds_step(1.0 / PHYSICS_HZ)
		spent += Time.get_ticks_usec() - t0
		n += manager.peds.size()
	var avg := float(n) / frames
	print("peds avg %.1f  %.1f us per step  %.2f us per ped" % [avg, float(spent) / frames, float(spent) / frames / maxf(avg, 1.0)])
	print("peds step %.2f ms per second of game time" % (float(spent) / 20.0 / 1000.0))
	quit(0)
