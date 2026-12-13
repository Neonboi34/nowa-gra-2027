extends SceneTree

const OUT := "res://../tools/vehicles/cache/handling"
const STAGES := ["accel", "brake50", "brake100", "circle30", "circle60", "hold60", "lift60", "handbrake60",
	"j30", "j40", "j50", "j60", "j70", "j80", "j90", "j100", "j110", "j120", "top_pulse", "brake_wet50", "brake_gravel50", "brake_grass50"]

class Sample:
	var car: Vehicle
	var result: Dictionary = {}
	var start := Vector3.ZERO
	var previous := Vector3.ZERO
	var lateral_g := 0.0
	var yaw := 0.0
	var speed_sum := 0.0
	var yaw_rate_sum := 0.0
	var count := 0
	var slip := 0.0
	var delay := -1.0
	var lift_g := -1.0
	var tipped := false
	var speed_error_integral := 0.0
	var speed_kmh := 0.0

var rng := RandomNumberGenerator.new()
var driver: Node
var ids := PackedStringArray()
var rows: Dictionary = {}
var samples: Dictionary[String, Sample] = {}
var time := 0.0
var stage := -1
var advancing := false
var label := "handling"
var human := false
var failed := false


func _initialize() -> void:
	var model := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model="):
			model = arg.substr(8)
		elif arg.begins_with("--label="):
			label = arg.substr(8).validate_filename()
		elif arg == "--player":
			human = true
	ids = VehicleModels.ids()
	if model != "":
		if model not in ids:
			push_error("Unknown benchmark model: " + model)
			quit(2)
			return
		ids = PackedStringArray([model])
	rng.seed = 73
	driver = Player.new() if human else Node.new()
	for id in ids:
		rows[id] = {"t50_s": null, "t100_s": null, "top_kmh": 0.0, "first_wheel_lift_kmh": null,
			"first_rollover_kmh": null, "max_j_test_kmh": null}
	call_deferred("_next_stage")


func _next_stage() -> void:
	advancing = false
	for sample in samples.values():
		sample.car.free()
	samples.clear()
	stage += 1
	time = 0.0
	if stage == STAGES.size():
		_finish()
		return
	var scenario: String = STAGES[stage]
	Atmosphere.wetness = 1.0 if scenario == "brake_wet50" else 0.0
	for id in ids:
		var result: Dictionary = rows[id]
		var speed_kmh := _entry_speed(scenario, float(result["top_kmh"]))
		if scenario != "accel" and speed_kmh > float(result["top_kmh"]) + 0.2:
			continue
		var sample := Sample.new()
		sample.result = result
		sample.speed_kmh = speed_kmh
		var car := VehicleFactory.make(id, rng)
		sample.car = car
		car.auto_reverse = false
		root.add_child(car)
		car.collision_layer = 0
		car.collision_mask = 0
		car.set_process(false)
		car.driver = driver
		car.uses_fuel = false
		if scenario == "brake_gravel50":
			car.set_surface(0.85, 2.0, "yard")
		elif scenario == "brake_grass50":
			car.set_surface(0.68, 4.5, "grass")
		car.linear_velocity = car.forward() * speed_kmh / 3.6
		sample.previous = car.linear_velocity
		sample.start = car.position
		samples[id] = sample


func _entry_speed(scenario: String, top_kmh: float) -> float:
	if scenario == "accel":
		return 0.0
	if scenario == "top_pulse":
		return top_kmh
	if scenario.begins_with("j"):
		return float(scenario.substr(1))
	if scenario.ends_with("100"):
		return 100.0
	if scenario.ends_with("50"):
		return 50.0
	return 30.0 if scenario.ends_with("30") else 60.0


func _physics_process(delta: float) -> bool:
	if advancing or stage < 0 or stage >= STAGES.size():
		return false
	var scenario: String = STAGES[stage]
	var duration := 5.0
	if scenario == "accel":
		duration = 90.0
	elif scenario.begins_with("brake"):
		duration = 9.0
	elif scenario.begins_with("circle"):
		duration = 7.0
	var focus := Vector3.ZERO
	for sample in samples.values():
		focus += sample.car.position
	Vehicle.focus = focus / maxf(float(samples.size()), 1.0)
	for id in samples:
		_tick(samples[id], scenario, delta)
	time += delta
	if time >= duration or samples.is_empty():
		for sample in samples.values():
			_record(sample, scenario)
		advancing = true
		call_deferred("_next_stage")
	return false


func _tick(sample: Sample, scenario: String, delta: float) -> void:
	var car := sample.car
	var v := car.linear_velocity
	var forward := car.forward()
	var speed := v.length()
	if not v.is_finite() or not car.position.is_finite():
		failed = true
		return
	if scenario == "accel":
		car.set_controls(1.0, 0.0, 0.0, false)
		sample.result["top_kmh"] = maxf(float(sample.result["top_kmh"]), speed * 3.6)
		for threshold in [50, 100]:
			var key := "t%d_s" % threshold
			if sample.result[key] == null and speed * 3.6 >= float(threshold):
				sample.result[key] = time
		return
	if scenario.begins_with("brake"):
		car.set_controls(0.0, 1.0, 0.0, false)
		if sample.result.get(scenario + "_m") == null and speed < 0.4:
			sample.result[scenario + "_m"] = car.position.distance_to(sample.start)
		return

	var throttle := 0.35
	var brake := 0.0
	var steer := 0.45
	var handbrake := false
	if scenario.begins_with("circle"):
		var error := sample.speed_kmh / 3.6 - speed
		sample.speed_error_integral = clampf(sample.speed_error_integral + error * delta * 0.35, 0.0, 1.0)
		var effort := sample.speed_error_integral + error * 0.35
		throttle = clampf(effort, 0.0, 1.0)
		brake = clampf(-effort, 0.0, 1.0)
	elif scenario.begins_with("j"):
		steer = 1.0 if time < 1.4 else (-1.0 if time < 2.8 else 0.0)
	elif scenario == "top_pulse":
		throttle = 1.0
		steer = 0.2 if time < 0.5 else 0.0
	elif time >= 0.6:
		if scenario == "lift60":
			throttle = 0.0
		elif scenario == "handbrake60":
			handbrake = time < 1.2
		if time >= 1.2 and scenario == "handbrake60":
			steer = 0.0
	car.set_controls(throttle, brake, steer, handbrake)

	var right := forward.cross(Vector3.UP).normalized()
	var lateral_g := absf((v - sample.previous).dot(right)) / (9.81 * delta)
	var yaw_rate := car.angular_velocity.y
	var slip := absf(rad_to_deg(atan2(v.dot(right), v.dot(forward)))) if speed > 1.0 else 0.0
	sample.previous = v
	if time >= 0.6 or scenario.begins_with("circle") or scenario.begins_with("j") or scenario == "top_pulse":
		sample.lateral_g = maxf(sample.lateral_g, lateral_g)
		sample.slip = maxf(sample.slip, slip)
		sample.yaw += rad_to_deg(yaw_rate) * delta
	if absf(yaw_rate) >= 0.1 and sample.delay < 0.0:
		sample.delay = time
	if time >= 4.0:
		sample.speed_sum += speed
		sample.yaw_rate_sum += absf(yaw_rate)
		sample.count += 1
	if not car.two_wheel and car.roll.wheels_down < 2 and sample.lift_g < 0.0:
		sample.lift_g = lateral_g
	sample.tipped = sample.tipped or car.is_tipped()


func _record(sample: Sample, scenario: String) -> void:
	var result := sample.result
	if scenario.begins_with("j"):
		result["max_j_test_kmh"] = sample.speed_kmh
		if sample.lift_g >= 0.0 and result["first_wheel_lift_kmh"] == null:
			result["first_wheel_lift_kmh"] = sample.speed_kmh
			result["wheel_lift_g"] = sample.lift_g
		if sample.tipped and result["first_rollover_kmh"] == null:
			result["first_rollover_kmh"] = sample.speed_kmh
	elif scenario.begins_with("circle"):
		var yaw_rate := sample.yaw_rate_sum / maxf(float(sample.count), 1.0)
		var speed := sample.speed_sum / maxf(float(sample.count), 1.0)
		result[scenario] = {"diameter_m": 2.0 * speed / yaw_rate if yaw_rate > 0.02 else null,
			"actual_kmh": speed * 3.6, "peak_g": sample.lateral_g, "response_s": sample.delay}
	elif scenario in ["hold60", "lift60", "handbrake60", "top_pulse"]:
		result[scenario] = {"peak_slip_deg": sample.slip, "yaw_deg": sample.yaw,
			"residual_yaw_deg_s": rad_to_deg(sample.yaw_rate_sum / maxf(float(sample.count), 1.0)),
			"tipped": sample.tipped}


func _cell(value: Variant) -> String:
	return "-" if value == null else "%.2f" % float(value)


func _finish() -> void:
	print("%-17s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s" % [
		"model", "0-50", "0-100", "top", "B50 m", "B100 m", "D30 m", "D60 m", "g30", "g60",
		"lag s", "lift", "roll", "HB slip", "lift d", "top yaw"])
	for id in ids:
		var row: Dictionary = rows[id]
		var c30: Dictionary = row.get("circle30", {})
		var c60: Dictionary = row.get("circle60", {})
		var lift: Dictionary = row.get("lift60", {})
		var hold: Dictionary = row.get("hold60", {})
		var lift_delta: Variant = null if lift.is_empty() else float(lift["peak_slip_deg"]) - float(hold["peak_slip_deg"])
		print("%-17s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s %7s" % [
			id, _cell(row["t50_s"]), _cell(row["t100_s"]), _cell(row["top_kmh"]), _cell(row.get("brake50_m")),
			_cell(row.get("brake100_m")), _cell(c30.get("diameter_m")), _cell(c60.get("diameter_m")),
			_cell(c30.get("peak_g")), _cell(c60.get("peak_g")), _cell(c30.get("response_s")),
			_cell(row["first_wheel_lift_kmh"]), _cell(row["first_rollover_kmh"]),
			_cell(row.get("handbrake60", {}).get("peak_slip_deg")), _cell(lift_delta),
			_cell(row.get("top_pulse", {}).get("residual_yaw_deg_s"))])
	var folder := ProjectSettings.globalize_path(OUT)
	var err := DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(folder.path_join(label + ".json"), FileAccess.WRITE) if err == OK else null
	if file == null:
		push_error("Could not write handling results to " + folder)
		failed = true
	else:
		file.store_string(JSON.stringify({"player": human, "models": rows}, "\t"))
	driver.free()
	quit(1 if failed else 0)
