extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	var fill := ArrivalFill.new()
	var p := Vector2.ZERO
	var before := fill.left
	_check(not fill.step(p, 0.5, false) and fill.left == before, "waits for the ground to load")
	while fill.step(p, 0.5, true):
		pass
	var pops := 0
	for i in 200:
		p.x += 17.5
		if fill.step(p, 0.35, true):
			pops += 1
	_check(pops == 0, "fast driving never fills in view")
	_check(fill.step(p + Vector2(300.0, 0.0), 0.35, true), "arrival after a jump fills")
	var scene: Node = load("res://scenes/testmap.tscn").instantiate()
	root.add_child(scene)
	for i in 480:
		await physics_frame
	scene.call("_debug_teleport", Vector2(372, 326))
	for i in 480:
		await physics_frame
	var parking: ParkingManager = scene.get("parking")
	var near := 0
	for v: Variant in parking.cars.values():
		if is_instance_valid(v) and (v as Vehicle).global_position.distance_to((scene.get("player") as Node3D).global_position) < 55.0:
			near += 1
	_check(near >= 2, "parked cars around an arriving player (%d)" % near)
	quit(1 if failures > 0 else 0)
