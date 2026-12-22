extends SceneTree

const SECONDS := 70

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _run() -> void:
	var scene: Node = load("res://scenes/testmap.tscn").instantiate()
	root.add_child(scene)
	for i in 240:
		await physics_frame
	scene.call("_debug_teleport", Vector2(400, 331))
	for i in 300:
		await physics_frame
	var traffic: TrafficManager = scene.get("traffic")
	var parking: ParkingManager = scene.get("parking")
	var still: Dictionary = {}
	var worst: Dictionary = {}
	var moved: Dictionary = {}
	for s in SECONDS:
		for i in 60:
			await physics_frame
		for c: Variant in traffic.cars:
			if not is_instance_valid(c) or not (c as Vehicle).driver is TrafficDriver:
				continue
			var v := c as Vehicle
			var id := v.get_instance_id()
			if v.linear_velocity.length() < 0.4:
				still[id] = int(still.get(id, 0)) + 1
			else:
				still[id] = 0
				moved[id] = true
			worst[id] = maxi(int(worst.get(id, 0)), int(still[id]))
	var stuck := 0
	for id: int in worst:
		if worst[id] >= 40:
			stuck += 1
			var v := instance_from_id(id) as Vehicle
			if v:
				print("STUCK ", v.model, " ", v.global_position, " ", worst[id], " s")
	var bumped := 0
	for i: Variant in parking.cars:
		var car: Variant = parking.cars[i]
		if not is_instance_valid(car) or (car as Vehicle).driver != null:
			continue
		var pc := car as Vehicle
		var spot: Array = parking._spots[i]
		var off := Vector2(pc.global_position.x - float(spot[0]), pc.global_position.z - float(spot[1])).length()
		if off > 0.35 or pc.health_ratio() < 0.9:
			bumped += 1
			print("BUMPED ", pc.model, " ", pc.global_position, " off ", snappedf(off, 0.01), " health ", snappedf(pc.health_ratio(), 0.01))
	print("cars ", worst.size(), " moved ", moved.size(), " parked ", parking.cars.size())
	_check(moved.size() >= 6, "traffic moves past parked cars (%d)" % moved.size())
	_check(stuck <= maxi(1, worst.size() / 10), "no jams beside parked cars (%d of %d)" % [stuck, worst.size()])
	_check(bumped <= 1, "parked cars are not hit (%d)" % bumped)
	quit(1 if failures > 0 else 0)
