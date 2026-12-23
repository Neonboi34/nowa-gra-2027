extends RefCounted

enum Temper { CALM, NERVOUS, AGGRESSIVE, COWARD }
enum Action { STOP, HONK, INSPECT, FIGHT, DRIVE, RUN, REPORT }
const TAP := 3.5
const HEAVY := 9.0
const STOP_SPEED := 0.65
const MAX_WAIT := 8.0

var action := Action.STOP
var temper := Temper.CALM
var remaining := 0.0
var elapsed := 0.0
var cooldown := 0.0
var panic := 0.0
var danger := Vector3.INF
var honk_time := 0.0
var strength := 0.0
var horn: AudioStreamPlayer3D
var blame_player := false


static func personality(driver_seed: int) -> Temper:
	return posmod(hash(driver_seed), 4) as Temper


static func choose(driver_seed: int, dv: float, involved: bool, armed: bool, stars: int, cops: bool, health: float) -> Action:
	var mood := personality(driver_seed)
	var roll := posmod(hash(driver_seed ^ 73571), 100)
	if dv < TAP:
		return Action.HONK if mood == Temper.AGGRESSIVE or roll < 40 else Action.STOP
	if health < 0.22:
		return Action.RUN
	if involved and (armed or stars >= 2 or cops):
		if cops or (mood == Temper.CALM and roll < 70):
			return Action.REPORT
		return Action.RUN if dv >= HEAVY or health < 0.5 else Action.DRIVE
	match mood:
		Temper.AGGRESSIVE:
			return Action.FIGHT if involved and roll < 80 else Action.INSPECT
		Temper.COWARD:
			return Action.RUN if dv >= HEAVY or roll < 25 else Action.DRIVE
		Temper.NERVOUS:
			if involved and roll < 45:
				return Action.REPORT
			return Action.HONK if dv < HEAVY else Action.RUN
	return Action.INSPECT if dv >= HEAVY or roll < 58 else Action.STOP


func gunfire(driver: TrafficDriver, pos: Vector3) -> void:
	if panic > 0.0 or remaining > 0.0 or not driver.enabled:
		return
	temper = personality(driver.rng.seed)
	var to_shot := pos - driver.vehicle.global_position
	if temper in [Temper.CALM, Temper.AGGRESSIVE] and driver.vehicle.forward().dot(to_shot.normalized()) < 0.55:
		panic = 6.0
		return
	danger = pos
	blame_player = false
	action = Action.RUN
	strength = HEAVY
	elapsed = 0.0
	remaining = 0.2
	cooldown = MAX_WAIT
	if driver.manager:
		driver.manager.release_all(driver)
	driver.vehicle.set_controls(0, 1, 0, false)


func honk(driver: TrafficDriver) -> void:
	CharEvents.emit(driver.vehicle.global_position, 20.0, CharEvents.Kind.HORN, 0.8)
	honk_time = 0.65
	if not is_instance_valid(horn) and Sfx.inst:
		horn = AudioStreamPlayer3D.new()
		driver.add_child(horn)
		horn.global_position = driver.vehicle.global_position
		horn.stream = Sfx.stream("horn")
		horn.play()


func impact(driver: TrafficDriver, dv: float, involved: bool, player: Player) -> void:
	if cooldown > 0.0 and (dv < HEAVY or strength >= HEAVY) and not (involved and not blame_player and dv >= TAP):
		return
	danger = Vector3.INF
	var v := driver.vehicle
	var law := Wanted.inst
	var stars := law.stars() if law else 0
	var armed := involved and player.inventory.current != WeaponDefs.FISTS
	var cops := involved and law != null and law.cop_sees_player()
	temper = personality(driver.rng.seed)
	action = choose(driver.rng.seed, dv, involved, armed, stars, cops, v.hp / v.max_hp)
	blame_player = involved
	strength = dv
	elapsed = 0.0
	panic = 0.0
	remaining = 0.55 if dv < TAP else (3.4 if dv >= HEAVY else 1.65)
	if action == Action.REPORT:
		remaining += 1.8
	cooldown = remaining + MAX_WAIT
	if driver.manager:
		driver.manager.release_all(driver)
	v.set_indicator(2)
	v.set_controls(0, 1, 0, false)


func hush() -> void:
	if action == Action.REPORT:
		action = Action.STOP


func cancel() -> void:
	remaining = 0.0
	if is_instance_valid(horn):
		horn.queue_free()
		horn = null


func tick(driver: TrafficDriver, delta: float) -> bool:
	if honk_time > 0.0:
		honk_time -= delta
		if honk_time <= 0.0 and is_instance_valid(horn):
			horn.queue_free()
			horn = null
	cooldown -= delta
	panic = maxf(0.0, panic - delta)
	if remaining <= 0.0:
		return false
	var v := driver.vehicle
	elapsed += delta
	var stopped := v.linear_velocity.length() < STOP_SPEED
	v.set_controls(0, 1, 0, stopped)
	if action == Action.HONK and elapsed < 0.8:
		if not is_instance_valid(horn):
			horn = AudioStreamPlayer3D.new()
			driver.add_child(horn)
			horn.global_position = v.global_position
			horn.stream = Sfx.stream("horn")
			horn.play()
	elif is_instance_valid(horn):
		horn.queue_free()
	if stopped or strength < TAP:
		remaining -= delta
	if remaining > 0.0 and elapsed < MAX_WAIT:
		return true
	cancel()
	cooldown = 3.0
	if action == Action.DRIVE:
		panic = 6.0
	if action == Action.REPORT and Wanted.inst:
		Wanted.inst.report(0.45, v.global_position)
	if stopped and action in [Action.RUN, Action.INSPECT, Action.FIGHT] and not is_instance_valid(v.entry_user):
		if _npc_exit_vehicle(driver, v, action == Action.RUN):
			return true
		if danger.is_finite():
			panic = 6.0
	v.set_indicator(0)
	v.clear_controls()
	return false


func _npc_exit_vehicle(driver: TrafficDriver, vehicle: Vehicle, urgent: bool) -> bool:
	var combat := Combat.inst
	if not combat or not combat.player:
		return false
	var spot := vehicle.exit_point(-1)
	if not combat.free_spot(spot):
		spot = vehicle.exit_point(1)
		if not combat.free_spot(spot):
			return false
	driver.release()
	vehicle.driver = null
	vehicle.clear_controls()
	vehicle.handbrake = true
	var f := combat.spawn_fighter("rage", spot, WeaponDefs.FISTS, 60.0, 0.0)
	f.style = temper
	f.incident_car = vehicle
	f.blame_player = blame_player
	f.home_car = vehicle
	f.return_driver = driver
	var fight := not urgent and action == Action.FIGHT and spot.distance_to(combat.player.target_position()) < 11.0
	if urgent:
		f.escape_time = 6.0
		f.escape_from = danger
	elif fight:
		f.give_up = 18.0
		f.inspect_time = 1.3
	else:
		f.inspect_time = 5.0
	var layer := f.collision_layer
	f.collision_layer = 0
	f.set_physics_process(false)
	var e := VehicleExit.create(f.body, vehicle, false, f)
	e.finished.connect(func(_mode: int) -> void:
		if not is_instance_valid(f):
			return
		f.collision_layer = layer
		f.set_physics_process(true)
		if not urgent:
			f.say("Watch where you're going!")
		f.body.play(CharBody.Gesture.HANDS_HIPS, f.inspect_time if not urgent else 0.1))
	e.start()
	return true
