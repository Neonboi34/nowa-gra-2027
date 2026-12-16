extends SceneTree

class Car extends Vehicle:
	func _ready() -> void:
		pass

var manager: PedestrianManager = PedestrianManager.new()
var created_peds: Array[Pedestrian] = []
var created_cars: Array[Car] = []
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("ok " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _make_ped(start: Vector2, end: Vector2, kind: int, progress: float, seed_val: int) -> Pedestrian:
	var ped: Pedestrian = Pedestrian.new()
	ped.manager = manager
	manager.add_child(ped)
	ped.reseed(seed_val)
	var at: Vector2 = start.lerp(end, progress)
	ped.global_position = Vector3(at.x, 0.0, at.y)
	ped.start_lead(PackedVector2Array([start, end]), kind, -1)
	ped.path_d = ped.path_len * progress
	created_peds.append(ped)
	return ped


func _set_traits(ped: Pedestrian, nervous: float, energy: float, curiosity: float, age: float, arms: CharLook.Arms = CharLook.Arms.FREE) -> void:
	ped.body.look.nervous = nervous
	ped.body.look.energy = energy
	ped.body.look.curiosity = curiosity
	ped.body.look.age = age
	ped.body.look.arms = arms


func _car_entry(pos: Vector2, vel: Vector2) -> Array:
	var car: Car = Car.new()
	manager.add_child(car)
	car.global_position = Vector3(pos.x, 0.0, pos.y)
	created_cars.append(car)
	var reach: float = car.length * 0.5 + vel.length() * 1.8 + 2.0
	return [car, pos, vel, reach * reach]


func _clear() -> void:
	for ped: Pedestrian in created_peds:
		if is_instance_valid(ped):
			ped.free()
	created_peds.clear()
	for car: Car in created_cars:
		if is_instance_valid(car):
			car.free()
	created_cars.clear()


func _run() -> void:
	manager.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(manager)
	manager.streamer = WorldStreamer.new()
	manager.add_child(manager.streamer)

	var a: Vector2 = Vector2.ZERO
	var b: Vector2 = Vector2(10.0, 0.0)

	var reactive: Pedestrian = _make_ped(a, b, PedNetwork.CROSSING, 0.75, 101)
	_set_traits(reactive, 0.85, 1.2, 0.7, 0.2)
	var c1: Array = _car_entry(Vector2(7.5, -9.0), Vector2(0.0, 12.0))
	manager._vehicle_check(reactive, [c1], true)
	var reacted: bool = reactive.state == Pedestrian.State.DODGE or reactive._hurry > 1.5 or reactive._back_left > 0.0
	_check(reacted and reactive._hurry >= 1.8, "reactive crossing ped past middle hurries")
	var d_before: float = reactive.path_d
	for i: int in 4:
		reactive.tick(0.1)
	_check(reactive.path_d > d_before, "hurrying ped advances along crossing")
	_clear()

	var calm: Pedestrian = _make_ped(a, b, PedNetwork.CROSSING, 0.25, 102)
	_set_traits(calm, 0.05, 0.55, 0.1, 0.9)
	var c2: Array = _car_entry(Vector2(2.5, -9.0), Vector2(0.0, 12.0))
	manager._vehicle_check(calm, [c2], true)
	_check(calm.state == Pedestrian.State.WALK and is_equal_approx(calm._hurry, 1.0) and calm._back_left == 0.0 and calm._back_wait == 0.0, "non-reactive crossing ped keeps walking")
	_clear()

	var retreater: Pedestrian = _make_ped(a, b, PedNetwork.CROSSING, 0.35, 103)
	_set_traits(retreater, 0.85, 1.2, 0.7, 0.2)
	var d0: float = retreater.path_d
	var c3: Array = _car_entry(Vector2(3.5, -9.0), Vector2(0.0, 12.0))
	manager._vehicle_check(retreater, [c3], true)
	_check(retreater.state == Pedestrian.State.WALK and retreater._back_left > 0.0 and retreater._rev < 0.0, "reactive crossing ped before middle starts backing")
	var back0: float = retreater._back_left
	retreater.tick(0.15)
	var back1: float = retreater._back_left
	manager._vehicle_check(retreater, [c3], true)
	_check(retreater.path_d < d0 and retreater._back_left <= back1 + 0.001 and back1 < back0, "retreat decreases path_d and is not restarted")
	_clear()

	var close_ped: Pedestrian = _make_ped(a, b, PedNetwork.CROSSING, 0.4, 104)
	_set_traits(close_ped, 0.85, 1.2, 0.7, 0.2)
	var c4: Array = _car_entry(Vector2(4.0, -4.5), Vector2(0.0, 12.0))
	manager._vehicle_check(close_ped, [c4], true)
	_check(close_ped.state == Pedestrian.State.DODGE, "very close car makes crossing ped dodge")
	_clear()

	var phone_ped: Pedestrian = _make_ped(a, b, PedNetwork.CROSSING, 0.65, 105)
	_set_traits(phone_ped, 0.85, 1.2, 0.7, 0.2, CharLook.Arms.TEXTING)
	var c5: Array = _car_entry(Vector2(6.5, -9.0), Vector2(0.0, 12.0))
	manager._vehicle_check(phone_ped, [c5], true)
	_check(phone_ped.state == Pedestrian.State.WALK and is_equal_approx(phone_ped._hurry, 1.0) and phone_ped._back_left == 0.0, "distracted crossing ped misses early warning")
	var c5_late: Array = _car_entry(Vector2(6.5, -6.0), Vector2(0.0, 12.0))
	manager._vehicle_check(phone_ped, [c5_late], true)
	_check(phone_ped._hurry > 1.5, "distracted reactive crossing ped reacts late when close")
	_clear()

	var sidewalk_ped: Pedestrian = _make_ped(a, b, PedNetwork.SIDEWALK, 0.25, 106)
	_set_traits(sidewalk_ped, 0.05, 0.55, 0.1, 0.9)
	var c6: Array = _car_entry(Vector2(2.5, -9.0), Vector2(0.0, 12.0))
	manager._vehicle_check(sidewalk_ped, [c6], true)
	_check(sidewalk_ped.state == Pedestrian.State.DODGE, "non-crossing sidewalk ped still dodges")
	_clear()

	manager.free()
	quit(0 if failures == 0 else 1)
