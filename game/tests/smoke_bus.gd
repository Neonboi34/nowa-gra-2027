extends SceneTree

var bus: Vehicle
var drv: RouteDriver
var frame := 0
var max_dev := 0.0
var stops_hit: Array[String] = []
var last_wait := false


func _init() -> void:
	var region = JSON.parse_string(FileAccess.get_file_as_string("res://data/worlds/normal/podlasie_south/region.json"))
	var route: Dictionary = region["bus_routes"][0]
	bus = VehicleFactory.city_bus(Color.YELLOW)
	drv = RouteDriver.new()
	drv.setup(bus, route)
	root.add_child(bus)
	bus.transform = drv.start_position()
	bus.add_child(drv)
	bus.driver = drv
	print("route length %.0f m, stops %d" % [drv.total_len, drv.stops.size()])


func _physics_process(delta: float) -> bool:
	frame += 1
	var t := frame * delta
	var p := Vector2(bus.position.x, bus.position.z)
	var dev := p.distance_to(drv.point_at(drv.progress))
	max_dev = maxf(max_dev, dev)
	var w := drv.waiting > 0.0
	if w and not last_wait:
		stops_hit.append(drv.current_stop_name)
	last_wait = w
	if frame % 1200 == 0:
		print("t=%.0fs progress=%.0f/%.0f speed=%.0f km/h dev=%.1f maxdev=%.1f stops=%d" % [t, drv.progress, drv.total_len, bus.speed() * 3.6, dev, max_dev, stops_hit.size()])
	if t >= 240.0:
		print("stops visited: ", ", ".join(stops_hit.slice(0, 8)))
		quit(0)
	return false
