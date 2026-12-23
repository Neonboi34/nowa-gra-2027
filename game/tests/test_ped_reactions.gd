extends SceneTree

class Observer extends Player:
	func _ready() -> void:
		pass

class Car extends Vehicle:
	func _ready() -> void:
		pass

var manager := PedestrianManager.new()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("OK " if ok else "FAILED ") + label)
	if not ok:
		failures += 1


func _make(p: Vector2, dir := Vector2.RIGHT) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.manager = manager
	manager.add_child(ped)
	ped.reseed(100 + manager.peds.size())
	ped.global_position = Terrain.at2(p)
	ped.start_lead(PackedVector2Array([p, p + dir * 30.0]), PedNetwork.SIDEWALK, -1)
	ped.body.look.curiosity = 1.0
	ped.body.look.friendly = 0.7
	manager.peds.append(ped)
	return ped


func _clear() -> void:
	for ped: Pedestrian in manager.peds:
		ped.free()
	manager.peds.clear()
	manager._rays = 12
	CharEvents.incidents.clear()


func _run() -> void:
	manager.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(manager)
	manager.streamer = WorldStreamer.new()
	manager.add_child(manager.streamer)
	var player := Observer.new()
	manager.add_child(player)
	manager.focus = player
	var left := _make(Vector2(5, 5))
	var right := _make(Vector2(5, 5))
	right.state = Pedestrian.State.FLEE
	manager._resolve_contacts()
	_check(left.pos2().distance_to(right.pos2()) >= manager.PED_GAP - 0.001, "coincident walkers separate during flight")
	_clear()
	player.inventory.current = WeaponDefs.PISTOL
	player.aiming = true
	player.aim_point = Vector3(12, 1, 0)
	var one := _make(Vector2(6, 0))
	var outside := _make(Vector2(0, 6))
	one.body.look.nervous = 0.3
	one.body.look.energy = 0.9
	manager._update_crowd()
	one.tick(0.5)
	_check(one.body.gesture() == CharBody.Gesture.HANDS_UP and outside.state == Pedestrian.State.WALK, "aim cone and hands up")
	player.aiming = false
	one.tick(2.1)
	_check(one.state == Pedestrian.State.WALK and one.body.gesture() != CharBody.Gesture.HANDS_UP, "aim release")
	_clear()
	for i in 5:
		_make(Vector2.from_angle(i * TAU / 5.0) * 9.0)
	CharEvents.emit(Vector3.ZERO, 20.0, CharEvents.Kind.CRASH)
	manager._incident_tick = 0.0
	manager._update_crowd()
	var count := 0
	for ped: Pedestrian in manager.peds:
		for i in 80:
			ped.tick(0.05)
		if ped.reaction == Pedestrian.Reaction.WATCH and ped.pos2().length() >= 4.0 and ped.pos2().length() <= 7.0 and ped._arrived:
			count += 1
	_check(count == 5, "five gawkers reach ring")
	manager.panic_around(Vector2.ZERO, 20.0, 6.0)
	_check(manager.peds.all(func(p: Pedestrian) -> bool: return p.state == Pedestrian.State.FLEE), "ring disperses")
	_clear()
	one = _make(Vector2(2, 0))
	var two := _make(Vector2(10, 0), Vector2.LEFT)
	manager.panic_around(Vector2.ZERO, 4.0, 6.0)
	manager._update_crowd()
	_check(two.state == Pedestrian.State.WALK and two.panic_delay >= 0.3, "panic delayed")
	two.tick(1.05)
	_check(two.state == Pedestrian.State.FLEE and two.generation == 1, "panic spreads")
	_clear()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 10, 6)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	one = _make(Vector2(14, 0))
	two = _make(Vector2(0, 14))
	wall.global_position = one.global_position - Vector3(7, 0, 0)
	await physics_frame
	await physics_frame
	manager.panic_around(Vector2.ZERO, 18.0, 6.0)
	_check(one.state == Pedestrian.State.WALK and two.state == Pedestrian.State.FLEE, "wall blocks distant panic")
	_clear()
	player.position = Vector3(100, 0, 100)
	one = _make(Vector2.ZERO)
	two = _make(Vector2(2, 0), Vector2.LEFT)
	for i in 1000:
		manager._reactions.seed = i
		if manager._reactions.randf() < 0.03:
			manager._reactions.seed = i
			break
	manager._update_crowd()
	one.tick(0.1)
	two.tick(0.1)
	_check(one.reaction == Pedestrian.Reaction.MEET and two.reaction == Pedestrian.Reaction.MEET and one.body.gesture() != two.body.gesture(), "meeting conversation")
	var remaining := ceili(one.timer * 10.0)
	for i in remaining + 10:
		manager._update_crowd()
		one.tick(0.1)
		two.tick(0.1)
	_check(one.moving() and two.moving() and one.path_d > 0.0 and two.path_d > 0.0, "both resume routes")
	_clear()
	one = _make(Vector2(0, -6))
	two = _make(Vector2(0, 6))
	one.body.look.nervous = 0.1
	one.body.set(&"_carry_r", false)
	var car := Car.new()
	manager.add_child(car)
	manager._cars.append([car])
	CharEvents.emit(Vector3.ZERO, 20.0, CharEvents.Kind.HORN)
	manager._update_crowd()
	_check(one.state == Pedestrian.State.DODGE and one.body.gesture() == CharBody.Gesture.FIST and two.state == Pedestrian.State.WALK, "horn affects only pedestrians ahead")
	_clear()
	one = _make(Vector2(12, 0))
	one.body.look.carry = CharLook.Carry.NONE
	var dry := one.walk_speed()
	Atmosphere.rain = 0.8
	_check(one.walk_speed() >= dry * 1.3 and one.walk_speed() <= dry * 1.6, "rain hurry")
	one.body.look.carry = CharLook.Carry.UMBRELLA
	_check(is_equal_approx(one.walk_speed(), dry), "umbrella keeps normal pace")
	one.body.look.carry = CharLook.Carry.NONE
	manager._shelter(one)
	for i in 100:
		one.tick(0.1)
	_check(one.reaction == Pedestrian.Reaction.SHELTER and one._arrived, "wait near wall")
	Atmosphere.rain = 0.0
	one.tick(0.1)
	_check(one.state == Pedestrian.State.WALK, "leave shelter after rain")
	manager.free()
	wall.free()
	quit(0 if failures == 0 else 1)
