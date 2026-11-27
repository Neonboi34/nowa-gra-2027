extends Node3D

const REGION_DIR := "res://data/worlds/normal/podlasie_south"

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
var combat: Combat
var wanted: Wanted
var pickups: Pickups
var sfx: Sfx
var perf: PerfTracker
var pixel: PixelFilter
var outline: OutlinePass
var pause_menu: PauseMenu
var shop_menu: ShopMenu
var shops: Shops
var missions: MissionManager
var spawn_point := Vector3.ZERO
var _focus_timer := 0.0
var _respawn_t := -1.0
var _respawn_busted := false


func _ready() -> void:
	InputSetup.ensure()
	Settings.load_all()
	if OS.is_debug_build():
		perf = PerfTracker.new()
		perf.name = "PerfTracker"
		add_child(perf)
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	combat = Combat.new()
	combat.name = "Combat"
	add_child(combat)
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
		player.global_position = Terrain.at2(q)
	else:
		player.global_position = Terrain.at(spawn)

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
		player.global_position = Terrain.at2(pp)
		spawn = player.global_position

	cam = TopDownCamera.new()
	cam.target = player
	add_child(cam)
	cam.snap()
	pixel = PixelFilter.new()
	pixel.name = "PixelFilter"
	pixel.camera = cam
	add_child(pixel)
	outline = OutlinePass.new()
	outline.name = "Outline"
	outline.pixel = pixel
	cam.add_child(outline)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.pixel_changed.connect(pixel.set_height)
	pause_menu.outline_changed.connect(outline.set_enabled)
	atmosphere.camera = cam
	player.camera = cam
	sfx.listener = player
	spawn_point = player.global_position

	for v in get_tree().get_nodes_in_group("vehicles"):
		_hook_vehicle(v as Vehicle)
	VehicleFactory.prewarm()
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
	combat.setup(player, streamer, traffic, pedestrians, cam)
	wanted = Wanted.new()
	wanted.name = "Wanted"
	add_child(wanted)
	wanted.setup(player, combat, traffic, streamer, pedestrians, cam)
	wanted.busted.connect(player.get_busted)
	player.downed.connect(_on_player_downed)
	pickups = Pickups.new()
	pickups.name = "Pickups"
	add_child(pickups)
	pickups.setup(player, streamer, spawn_point)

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
	shop_menu = ShopMenu.new()
	shop_menu.name = "ShopMenu"
	shop_menu.player = player
	add_child(shop_menu)
	shops = Shops.new()
	shops.name = "Shops"
	add_child(shops)
	shops.setup(player, streamer, hud, shop_menu, spawn_point)
	missions = MissionManager.new()
	missions.name = "Missions"
	add_child(missions)
	missions.setup(player, streamer, combat, hud, spawn_point, _hook_vehicle)
	streamer.update_focus(player.global_position)
	_setup_perf()
	if Bench.wanted():
		var b := Bench.new()
		b.name = "Bench"
		add_child(b)
		b.setup(player, streamer)


func _setup_perf() -> void:
	if perf == null or not is_instance_valid(perf):
		return
	var tree := get_tree()
	perf.gauge("chunks", streamer.loaded_count)
	perf.gauge("chunks_pending", streamer.pending_count)
	perf.gauge("chunks_ready", streamer.ready_count)
	perf.gauge("vehicles", func() -> int: return tree.get_node_count_in_group("vehicles"))
	perf.gauge("traffic", func() -> int: return traffic.cars.size())
	perf.gauge("parked", func() -> int: return parking.cars.size())
	perf.gauge("peds", func() -> int: return pedestrians.peds.size())
	perf.gauge("fighters", func() -> int: return tree.get_node_count_in_group("fighters"))
	perf.gauge("police_cars", func() -> int: return tree.get_node_count_in_group("police_cars"))
	perf.gauge("wanted", func() -> float: return wanted.level)
	perf.gauge("x", func() -> float: return roundf(player.global_position.x))
	perf.gauge("z", func() -> float: return roundf(player.global_position.z))
	perf.gauge("kmh", func() -> float: return roundf(absf(player.vehicle.speed()) * 3.6) if player.vehicle else 0.0)
	perf.gauge("zoom", func() -> float: return snappedf(cam.zoom, 0.01))


func _hook_vehicle(v: Vehicle) -> void:
	v.surface_query = streamer.surface_at
	v.hit_vehicle.connect(func(other: Vehicle, dv: float) -> void:
		if combat:
			combat.on_vehicle_hit(v, other, dv))
	v.impact.connect(func(strength: float) -> void:
		if player and (player.vehicle == v or player.riding == v):
			cam.add_shake(clampf(strength / 8.0, 0.1, 1.2)))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("time_skip"):
		atmosphere.skip_hours(1.0)
	elif event.is_action_pressed("toggle_rain"):
		atmosphere.toggle_rain()
	elif event.is_action_pressed("pixel_filter") and pixel:
		var msg := pixel.cycle()
		if hud:
			hud.toast(msg)
	elif event.is_action_pressed("toggle_outline") and outline:
		var omsg := outline.toggle()
		if hud:
			hud.toast(omsg)
	elif event.is_action_pressed("quick_save"):
		_quick_save()
	elif event.is_action_pressed("quick_load"):
		_quick_load()


func _on_player_downed(was_busted: bool) -> void:
	if missions:
		missions.on_player_downed()
	_respawn_busted = was_busted
	_respawn_t = 4.0
	if was_busted:
		hud.show_big("BUSTED", "The police took you in.", 4.5)
	else:
		hud.show_big("WASTED", "You were taken to the hospital.", 4.5)


func _respawn() -> void:
	_respawn_t = -1.0
	wanted.clear()
	var fee := player.respawn(spawn_point, _respawn_busted)
	cam.snap()
	streamer.update_focus(player.global_position)
	if fee > 0:
		hud.toast(("Fine: -%d zł" if _respawn_busted else "Hospital bill: -%d zł") % fee)
	if _respawn_busted:
		hud.toast("Half of your ammo was confiscated.")


func _quick_save() -> void:
	if player.dead:
		return
	if wanted.level > 0.0:
		hud.toast("You can't save while the police are after you.")
		return
	if missions.active():
		hud.toast("You can't save during a mission.")
		return
	var data := {"player": player.to_dict(), "hour": Atmosphere.hour, "raining": atmosphere.raining,
		"kills": combat.kills, "wrecks": combat.wrecks, "missions": missions.to_dict()}
	if SaveGame.write(1, data):
		hud.toast("Game saved.")
		Prof.event("quick save")
	else:
		hud.toast("Saving failed.")


func _quick_load() -> void:
	var data := SaveGame.read(1)
	if data.is_empty():
		hud.toast("No saved game.")
		return
	if player.dead:
		_respawn_t = -1.0
		player.respawn(spawn_point, false)
	wanted.clear()
	var pd: Dictionary = data.get("player", {})
	var pos: Array = pd.get("pos", [spawn_point.x, spawn_point.z])
	player.place_at(Vector3(float(pos[0]), 0, float(pos[1])))
	player.from_dict(pd)
	Atmosphere.hour = float(data.get("hour", Atmosphere.hour))
	atmosphere.raining = bool(data.get("raining", false))
	combat.kills = int(data.get("kills", 0))
	combat.wrecks = int(data.get("wrecks", 0))
	missions.from_dict(data.get("missions", {}))
	cam.snap()
	streamer.update_focus(player.global_position)
	hud.toast("Game loaded.")
	Prof.event("quick load")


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
	Vehicle.focus = player.global_position
	if _respawn_t > 0.0:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			_respawn()
	_focus_timer -= delta
	if _focus_timer <= 0.0:
		_focus_timer = 0.25
		var fp := player.global_position
		if player.vehicle:
			fp += player.vehicle.linear_velocity * 1.5
		elif player.riding:
			fp += player.riding.linear_velocity * 1.5
		streamer.update_focus(fp)
