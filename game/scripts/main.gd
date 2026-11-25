extends Node3D

const REGION_DIR := "res://data/worlds/normal/podlasie"

const CAR_COLORS := [
	Color(0.62, 0.1, 0.1), Color(0.15, 0.25, 0.5), Color(0.85, 0.85, 0.82), Color(0.12, 0.12, 0.13),
	Color(0.35, 0.45, 0.3), Color(0.75, 0.6, 0.2), Color(0.5, 0.52, 0.56), Color(0.4, 0.2, 0.35),
]

var streamer: WorldStreamer
var player: Player
var cam: TopDownCamera
var hud: Hud
var bus: Vehicle
var bus_driver: RouteDriver
var _focus_timer := 0.0


func _ready() -> void:
	InputSetup.ensure()
	_setup_environment()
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

	cam = TopDownCamera.new()
	cam.target = player
	add_child(cam)
	cam.snap()

	_spawn_parked_cars(spawn)
	_spawn_bus()

	hud = Hud.new()
	hud.player = player
	hud.streamer = streamer
	hud.bus_driver = bus_driver
	add_child(hud)
	hud.set_credit(streamer.region.get("attribution", ""))
	streamer.update_focus(player.global_position)


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.52, 0.4)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.84)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -32, 0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)


func _spawn_parked_cars(center: Vector3) -> void:
	var edges: Array = streamer.roads["edges"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	var placed := 0
	var c2 := Vector2(center.x, center.z)
	var order := range(edges.size())
	order.sort_custom(func(a, b): return _edge_dist(edges[a], c2) < _edge_dist(edges[b], c2))
	for i in order:
		if placed >= 10:
			break
		var e: Dictionary = edges[i]
		var pts: Array = e["pts"]
		if pts.size() < 2:
			continue
		var a := Vector2(pts[0][0], pts[0][1])
		var b := Vector2(pts[1][0], pts[1][1])
		if a.distance_to(b) < 16.0:
			continue
		var d := (b - a).normalized()
		var right := Vector2(-d.y, d.x)
		var p := a.lerp(b, rng.randf_range(0.3, 0.7)) + right * (float(e["w"]) * 0.5 - 1.3)
		var car := VehicleFactory.car(CAR_COLORS[placed % CAR_COLORS.size()], 1 if placed % 3 == 2 else 0)
		add_child(car)
		car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(p.x, 0, p.y))
		placed += 1


func _edge_dist(e: Dictionary, p: Vector2) -> float:
	var pts: Array = e["pts"]
	return Vector2(pts[0][0], pts[0][1]).distance_to(p)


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
		streamer.update_focus(fp)
