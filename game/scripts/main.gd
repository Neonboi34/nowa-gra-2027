extends Node3D

const REGION_DIR := "res://data/worlds/normal/podlasie"

var streamer: WorldStreamer
var player: Player
var cam: TopDownCamera
var hud: Hud
var bus: Vehicle
var bus_driver: RouteDriver
var traffic: TrafficManager
var pedestrians: PedestrianManager
var parking: ParkingManager
var atmosphere: Atmosphere
var _focus_timer := 0.0


func _ready() -> void:
	InputSetup.ensure()
	atmosphere = Atmosphere.new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	streamer = WorldStreamer.new()
	streamer.name = "World"
	add_child(streamer)
	if not streamer.load_region(REGION_DIR):
		return
	var sp: Array = streamer.region["spawn"]
	var spawn := Vector3(sp[0], 0, sp[1])

	player = Player.new()
	player.name = "Player"
	add_child(player)
	var road := streamer.nearest_road(spawn, 60.0)
	if not road.is_empty():
		var dir: Vector2 = road["dir"]
		var side := Vector2(-dir.y, dir.x)
		var off: float = road["edge"]["w"] * 0.5 + 2.0
		var q: Vector2 = road["point"] + side * off
		player.global_position = Vector3(q.x, 0, q.y)
	else:
		player.global_position = spawn

	var skids := SkidMarks.new()
	skids.name = "SkidMarks"
	add_child(skids)

	_spawn_bus()
	if bus_driver:
		var bp := bus_driver.point_at(0.0)
		var bq := bus_driver.point_at(6.0)
		var bd := (bq - bp).normalized()
		var side := Vector2(-bd.y, bd.x)
		var pp := bp + side * 4.5 - bd * 18.0
		player.global_position = Vector3(pp.x, 0, pp.y)
		spawn = player.global_position

	cam = TopDownCamera.new()
	cam.target = player
	add_child(cam)
	cam.snap()
	atmosphere.camera = cam

	for v in get_tree().get_nodes_in_group("vehicles"):
		_hook_vehicle(v as Vehicle)
	traffic = TrafficManager.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.car_spawned.connect(_hook_vehicle)
	traffic.setup(streamer, player, cam)
	if bus_driver:
		bus_driver.attach_traffic(traffic)
	pedestrians = PedestrianManager.new()
	pedestrians.name = "Pedestrians"
	add_child(pedestrians)
	pedestrians.setup(streamer, traffic, player, cam)
	parking = ParkingManager.new()
	parking.name = "Parking"
	add_child(parking)
	parking.car_spawned.connect(_hook_vehicle)
	parking.setup(streamer, player, cam)

	hud = Hud.new()
	hud.player = player
	hud.streamer = streamer
	hud.bus_driver = bus_driver
	hud.traffic = traffic
	hud.camera = cam
	hud.atmosphere = atmosphere
	add_child(hud)
	hud.set_credit(streamer.region.get("attribution", ""))
	hud.minimap.setup(REGION_DIR, streamer.region)
	hud.minimap.player = player
	if bus:
		hud.minimap.markers.append([bus, Color(1.0, 0.85, 0.1)])
	streamer.update_focus(player.global_position)


func _hook_vehicle(v: Vehicle) -> void:
	v.surface_query = streamer.surface_at
	v.impact.connect(func(strength: float) -> void:
		if player and (player.vehicle == v or player.riding == v):
			cam.add_shake(clampf(strength / 8.0, 0.1, 1.2)))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("time_skip"):
		atmosphere.skip_hours(1.0)
	elif event.is_action_pressed("toggle_rain"):
		atmosphere.toggle_rain()


func _spawn_bus() -> void:
	var routes: Array = streamer.region.get("bus_routes", [])
	if routes.is_empty():
		return
	bus = VehicleFactory.city_bus(Color(0.85, 0.72, 0.1))
	bus.name = "Bus"
	bus_driver = RouteDriver.new()
	bus_driver.setup(bus, routes[0])
	add_child(bus)
	bus.global_transform = bus_driver.start_position()
	bus.add_child(bus_driver)
	bus.driver = bus_driver


func _process(delta: float) -> void:
	if player == null:
		return
	_focus_timer -= delta
	if _focus_timer <= 0.0:
		_focus_timer = 0.25
		var fp := player.global_position
		if player.vehicle:
			fp += player.vehicle.linear_velocity * 1.5
		elif player.riding:
			fp += player.riding.linear_velocity * 1.5
		streamer.update_focus(fp)
