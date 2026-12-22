extends SceneTree

const KMH60 := 60.0 / 3.6

var cars: Array[Vehicle] = []
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 3
	_run.call_deferred()


func _spawn(ids: PackedStringArray) -> void:
	for i in ids.size():
		var car := VehicleFactory.make(ids[i], rng, "", Color.CORAL, 0)
		root.add_child(car)
		car.position = Vector3(i * 200.0, 0, 0)
		car.collision_mask = 0
		car.collision_layer = 0
		var drv := Node.new()
		car.add_child(drv)
		car.driver = drv
		car.fuel = car.fuel_capacity
		car.freeze = false
		cars.append(car)


func _run() -> void:
	var ids := VehicleModels.ids()
	var only := OS.get_cmdline_user_args()
	if not only.is_empty():
		ids = PackedStringArray(only)
	_spawn(ids)
	var hz := float(Engine.physics_ticks_per_second)
	await physics_frame
	await physics_frame
	var t60: Array[float] = []
	var top: Array[float] = []
	t60.resize(cars.size())
	top.resize(cars.size())
	t60.fill(-1.0)
	for tick in int(45.0 * hz):
		for i in cars.size():
			cars[i].set_controls(1.0, 0.0, 0.0, false)
		await physics_frame
		for i in cars.size():
			var v := cars[i].linear_velocity.length()
			top[i] = maxf(top[i], v * 3.6)
			if t60[i] < 0.0 and v >= KMH60:
				t60[i] = tick / hz
	var stop: Array[float] = []
	var from: Array[Vector3] = []
	var done: Array[bool] = []
	for car in cars:
		var fwd := car.forward()
		car.linear_velocity = fwd * minf(KMH60, car.linear_velocity.length())
		from.append(Vector3.ZERO)
		stop.append(-1.0)
		done.append(false)
	for tick in int(0.5 * hz):
		for i in cars.size():
			cars[i].set_controls(0.2, 0.0, 0.0, false)
		await physics_frame
	for i in cars.size():
		cars[i].linear_velocity = cars[i].forward() * minf(KMH60, top[i] / 3.6)
		from[i] = cars[i].position
	for tick in int(9.0 * hz):
		for i in cars.size():
			cars[i].auto_reverse = false
			cars[i].set_controls(0.0, 0.0 if done[i] else 1.0, 0.0, false)
		await physics_frame
		for i in cars.size():
			if not done[i] and cars[i].linear_velocity.length() < 0.6:
				done[i] = true
				stop[i] = cars[i].position.distance_to(from[i])
	var lat: Array[float] = []
	var drift: Array[float] = []
	lat.resize(cars.size())
	drift.resize(cars.size())
	for car in cars:
		car.linear_velocity = car.forward() * minf(50.0 / 3.6, car.linear_velocity.length() + 50.0 / 3.6)
	var samples := 0
	for tick in int(9.0 * hz):
		for i in cars.size():
			var want := minf(50.0 / 3.6, top[i] / 3.6 * 0.8)
			var v := cars[i].linear_velocity.length()
			cars[i].set_controls(clampf((want - v) * 0.4 + 0.15, 0.0, 1.0), 0.0, 1.0, false)
		await physics_frame
		if tick > int(6.0 * hz):
			samples += 1
			for i in cars.size():
				var vel := cars[i].linear_velocity
				var fwd := cars[i].forward()
				lat[i] += vel.length() * absf(cars[i].angular_velocity.y) / 9.81
				drift[i] += rad_to_deg(absf(atan2(vel.dot(fwd.cross(Vector3.UP)), maxf(vel.dot(fwd), 0.1))))
	print("| model | mass kg | 0-60 s | top km/h | brake 60 m | lat g | slip deg | drive | engine |")
	print("|---|---|---|---|---|---|---|---|---|")
	for i in cars.size():
		var car := cars[i]
		var drive := "pedal" if car.kind == "bike" else ("RWD" if car.rear_drive else "FWD")
		print("| %s | %d | %s | %d | %s | %.2f | %.1f | %s | %s%d |" % [car.model, roundi(car.vehicle_mass),
			"%.1f" % t60[i] if t60[i] >= 0.0 else "-", roundi(top[i]), "%.1f" % stop[i] if stop[i] >= 0.0 else "-",
			lat[i] / samples, drift[i] / samples, drive, car.engine_sound, car.engine_cyl])
	quit()
