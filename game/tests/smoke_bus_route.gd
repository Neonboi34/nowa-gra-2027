extends SceneTree

var bus: Vehicle
var drv: RouteDriver
var frame := 0
var max_dev := 0.0
var max_dev_at := Vector2.ZERO
var dev_over := 0
var stops_seen: Array[String] = []
var max_speed := 0.0


func _init() -> void:
	var f := FileAccess.open("res://data/worlds/normal/podlasie_south/region.json", FileAccess.READ)
	var region: Dictionary = JSON.parse_string(f.get_as_text())
	var route: Dictionary = region["bus_routes"][0]
	bus = VehicleFactory.city_bus(Color.YELLOW)
	drv = RouteDriver.new()
	drv.setup(bus, route)
	drv.stop_wait = 1.0
	root.add_child(bus)
	bus.global_transform = drv.start_position()
	bus.add_child(drv)
	bus.driver = drv


func _dev(p: Vector2) -> float:
	var best := INF
	for i in range(drv.path.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, drv.path[i], drv.path[i + 1])
		best = minf(best, q.distance_to(p))
	return best


func _physics_process(delta: float) -> bool:
	frame += 1
	var t := frame * delta
	max_speed = maxf(max_speed, bus.speed() * 3.6)
	if drv.current_stop_name != "" and (stops_seen.is_empty() or stops_seen[-1] != drv.current_stop_name):
		stops_seen.append(drv.current_stop_name)
	if frame % 10 == 0:
		var fwd3 := bus.forward()
		var fwd := Vector2(fwd3.x, fwd3.z).normalized()
		var c := Vector2(bus.global_position.x, bus.global_position.z)
		var right := Vector2(-fwd.y, fwd.x)
		if "dump" in OS.get_cmdline_user_args():
			for corner in [c + fwd * 5.6 + right * 1.2, c + fwd * 5.6 - right * 1.2, c - fwd * 5.6 + right * 1.2, c - fwd * 5.6 - right * 1.2]:
				print("P %.2f %.2f" % [corner.x, corner.y])
		for p in [c - fwd * bus.cg_to_rear, c + fwd * bus.cg_to_front]:
			var d := _dev(p)
			if d > max_dev:
				max_dev = d
				max_dev_at = p
			if d > 2.5:
				dev_over += 1
	if frame % 600 == 0:
		print("t=%d progress=%.0f/%.0f speed=%.1f km/h max_dev=%.2f at %s samples_over_2.5m=%d stops=%d" % [t, drv.progress, drv.total_len, bus.speed() * 3.6, max_dev, max_dev_at, dev_over, stops_seen.size()])
	if t >= 600.0 or (frame > 600 and drv.progress < 30.0 and drv.next_stop == 0 and stops_seen.size() > 2):
		print("DONE t=%.0f max_speed=%.1f max_dev=%.2f at %s over=%d stops=%s" % [t, max_speed, max_dev, max_dev_at, dev_over, stops_seen])
		quit(0)
	return false
