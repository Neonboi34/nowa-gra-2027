extends SceneTree

var car: Vehicle
var frame := 0
var log_lines: Array[String] = []


func _init() -> void:
	car = Vehicle.new()
	root.add_child(car)
	car.position = Vector3.ZERO


func _physics_process(delta: float) -> bool:
	frame += 1
	var t := frame * delta
	if t < 4.0:
		car.set_controls(1.0, 0.0, 0.0, false)
	elif t < 6.0:
		car.set_controls(0.6, 0.0, 1.0, false)
	elif t < 7.5:
		car.set_controls(1.0, 0.0, -1.0, true)
	elif t < 10.0:
		car.set_controls(0.0, 1.0, 0.0, false)
	else:
		car.set_controls(0.0, 1.0, 0.0, false)
	if frame % 60 == 0:
		var p := car.global_position
		log_lines.append("t=%.1f pos=(%.1f, %.1f) speed=%.1f km/h yaw=%.0f slide=%.2f" % [t, p.x, p.z, car.speed() * 3.6, rad_to_deg(car.rotation.y), car.sliding])
	if t >= 12.0:
		for l in log_lines:
			print(l)
		quit(0)
	return false
