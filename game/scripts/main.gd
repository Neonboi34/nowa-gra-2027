extends Node3D

const WORLDS_DIR := "res://data/worlds"
const DEFAULT_WORLD := "normal"
const DEFAULT_REGION := "podlasie_south"

@export var world := DEFAULT_WORLD

var world_name := DEFAULT_WORLD
var world_dir := ""
var region_dir := ""
var streamer: WorldStreamer
var player: Player
var cam: TopDownCamera
var hud: Hud
var bus: Vehicle
var bus_driver: RouteDriver
var traffic: TrafficManager
var pedestrians: PedestrianManager
var birds: BirdManager
var wind_litter: WindLitter
var wind: WindField
var wind_props: WindProps
var clouds: CloudLayer
var airstrip: Airstrip
var trains: TrainSystem
var aircraft: AircraftManager
var yard_animals: YardAnimalManager
var street_life: StreetLife
var bin_manager: BinManager
var parking: ParkingManager
var special: SpecialVehicles
var atmosphere: Atmosphere
var combat: Combat
var wanted: Wanted
var pickups: Pickups
var sfx: Sfx
var perf: PerfTracker
var snap: DebugSnap
var pixel: PixelFilter
var outline: OutlinePass
var sight: SightSystem
var pause_menu: PauseMenu
var shop_menu: ShopMenu
var shops: Shops
var missions: MissionManager
var jobs: OddJobs
var interiors: InteriorManager
var outside_doors: OutsideDoors
var phone: JobPhone
var growth: Growth
var trait_screen: TraitScreen
@export var start_at_track := true
var spawn_point := Vector3.ZERO
var _focus_timer := 0.0
var _plant_bend := PlantBend.new()
var grass: GrassField
var _respawn_t := -1.0
var _respawn_busted := false
var _bus_check_t := 0.0
var bus_respawns := 0
var _next_bus: RouteDriver = null
const BUS_COLOR := Color(1.0, 0.85, 0.1)
const START_ROUNDS := 15
const DEV_ROUNDS := 9999


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if OS.get_cmdline_user_args().has("--editor"):
		get_tree().change_scene_to_file.call_deferred("res://scenes/map_editor.tscn")
		return
	InteriorState.reset()
	world_name = _pick_world()
	world_dir = WORLDS_DIR.path_join(world_name)
	region_dir = world_dir.path_join(String(WorldPieces.read_json(world_dir.path_join("world.json")).get("spawn_region", DEFAULT_REGION)))
	SaveGame.world = "" if world_name == DEFAULT_WORLD else world_name
	InputSetup.ensure()
	Settings.load_all()
	if InputSetup.dev_tools():
		perf = PerfTracker.new()
		perf.name = "PerfTracker"
		add_child(perf)
	snap = DebugSnap.new()
	snap.name = "DebugSnap"
	snap.state_provider = _debug_state
	add_child(snap)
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
	grass = GrassField.new()
	grass.name = "Grass"
	add_child(grass)
	if not streamer.load_world(world_dir, region_dir):
		return
	var sp: Array = streamer.region["spawn"]
	var spawn := Vector3(sp[0], 0, sp[1])

	player = Player.new()
	player.name = "Player"
	add_child(player)
	growth = Growth.new()
	growth.name = "Growth"
	growth.player = player
	add_child(growth)
	player.inventory.give(WeaponDefs.LEVER, DEV_ROUNDS if OS.is_debug_build() else START_ROUNDS)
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
	if bus_driver and (streamer.world_pieces == null or not (streamer.world_pieces.spawn["info"].get("bus_routes", []) as Array).is_empty()):
		var bp := bus_driver.point_at(0.0)
		var bq := bus_driver.point_at(6.0)
		var bd := (bq - bp).normalized()
		var side := Vector2(-bd.y, bd.x)
		var pp := bp + side * 4.5 - bd * 18.0
		player.global_position = Terrain.at2(pp)
		spawn = player.global_position
	var edited_spawn := streamer.edits.spawn_point()
	if edited_spawn.size() == 2:
		player.global_position = Terrain.at2(Vector2(edited_spawn[0], edited_spawn[1]))
		spawn = player.global_position
	if start_at_track and streamer.has_track:
		var station_pos := streamer.track_center + WorldStreamer.Track.STATION - WorldStreamer.Track.CENTER
		player.global_position = Terrain.at2(station_pos + Vector2(3, 2))
	player._snap_ground(0.0)

	cam = TopDownCamera.new()
	cam.target = player
	add_child(cam)
	cam.set_mode(Settings.cam_mode, true)
	cam.face_target(true)
	cam.snap()
	pixel = PixelFilter.new()
	pixel.name = "PixelFilter"
	pixel.camera = cam
	add_child(pixel)
	outline = OutlinePass.new()
	outline.name = "Outline"
	outline.pixel = pixel
	cam.add_child(outline)
	var sight_pass := SightPass.new()
	sight_pass.name = "SightPass"
	cam.add_child(sight_pass)
	sight = SightSystem.new()
	sight.name = "Sight"
	sight.player = player
	sight.camera = cam
	sight.pass_node = sight_pass
	add_child(sight)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)
	pause_menu.cam_mode_changed.connect(_set_cam_mode)
	atmosphere.camera = cam
	atmosphere.setup_places(streamer.region)
	player.camera = cam
	sfx.listener = player
	spawn_point = player.global_position

	for v in get_tree().get_nodes_in_group("vehicles"):
		_hook_vehicle(v as Vehicle)
	VehicleFactory.prewarm()
	VehicleFactory.warm_parts(self)
	ParticleKit.warm_up()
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
	if world_name == "test":
		pedestrians.work_share = 0.05
		pedestrians.work_min_density = 0.0
		pedestrians.bench_share = 0.7
		pedestrians.chat_share = 0.25
		pedestrians.chat_min_density = 0.0
	sight.pedestrians = pedestrians
	parking = ParkingManager.new()
	parking.name = "Parking"
	add_child(parking)
	parking.car_spawned.connect(_hook_vehicle)
	parking.setup(streamer, player, cam)
	special = SpecialVehicles.new()
	special.name = "Special"
	add_child(special)
	special.car_spawned.connect(_hook_vehicle)
	special.setup(streamer, player, cam)
	combat.setup(player, streamer, traffic, pedestrians, cam)
	birds = BirdManager.new()
	birds.name = "Birds"
	add_child(birds)
	birds.setup(player, streamer, pedestrians, cam)
	combat.shot_fired.connect(birds.on_gunshot)
	wind_litter = WindLitter.new()
	wind_litter.name = "WindLitter"
	add_child(wind_litter)
	wind_litter.setup(player, streamer, pedestrians)
	wind_litter.camera = cam
	wind = WindField.new()
	wind.name = "Wind"
	add_child(wind)
	wind.setup(player, atmosphere, null)
	wind_props = WindProps.new()
	wind_props.name = "WindProps"
	add_child(wind_props)
	wind_props.setup(player, streamer)
	wind_props.camera = cam
	clouds = CloudLayer.new()
	clouds.name = "Clouds"
	add_child(clouds)
	clouds.setup(cam, atmosphere, player)
	if world_name == "test":
		for sock_at: Vector2 in [Vector2(338.0, 340.0), Vector2(314.0, 358.0)]:
			var sock := Windsock.make_windsock()
			add_child(sock)
			sock.global_position = Terrain.at2(sock_at)
	airstrip = Airstrip.new()
	airstrip.name = "Airstrip"
	add_child(airstrip)
	airstrip.plane_spawned.connect(_on_plane_spawned)
	airstrip.setup(player, streamer)
	aircraft = AircraftManager.new()
	aircraft.name = "AmbientAircraft"
	add_child(aircraft)
	aircraft.setup(player, streamer, cam)
	yard_animals = YardAnimalManager.new()
	yard_animals.name = "YardAnimals"
	add_child(yard_animals)
	yard_animals.setup(player, streamer, pedestrians, cam)
	street_life = StreetLife.new()
	street_life.name = "StreetLife"
	add_child(street_life)
	street_life.setup(player, streamer, pedestrians, cam, yard_animals)
	bin_manager = BinManager.new()
	bin_manager.name = "Bins"
	add_child(bin_manager)
	bin_manager.setup(player, cam, pedestrians, wind_litter, birds, yard_animals)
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
	wind.set_hud(hud)
	var radio := CarRadio.new()
	radio.player = player
	radio.hud = hud
	add_child(radio)
	var ambient := AmbientSound.new()
	ambient.name = "Ambient"
	ambient.player = player
	ambient.traffic = traffic
	add_child(ambient)
	var tyres := TyreSounds.new()
	tyres.name = "TyreSounds"
	tyres.player = player
	add_child(tyres)
	var footsteps := Footsteps.new()
	footsteps.name = "Footsteps"
	footsteps.player = player
	footsteps.streamer = streamer
	add_child(footsteps)
	var interact := PlayerInteract.new()
	interact.name = "PlayerInteract"
	interact.player = player
	interact.peds = pedestrians
	interact.birds = birds
	interact.yard = yard_animals
	interact.hud = hud
	add_child(interact)
	player.interact = interact
	interiors = InteriorManager.new()
	interiors.name = "Interiors"
	interiors.player = player
	interiors.streamer = streamer
	interiors.cam = cam
	interiors.hud = hud
	interiors.atmosphere = atmosphere
	interiors.sight = sight
	interiors.outside = [streamer, traffic, pedestrians, birds, wind_litter, wind_props, clouds, airstrip, aircraft, yard_animals, parking, special, grass]
	add_child(interiors)
	interact.interiors = interiors
	var field_work := FieldWork.new()
	field_work.name = "FieldWork"
	field_work.player = player
	field_work.interiors = interiors
	field_work.hud = hud
	add_child(field_work)
	interact.field_work = field_work
	pedestrians.doors = interiors
	outside_doors = OutsideDoors.new()
	outside_doors.name = "OutsideDoors"
	outside_doors.player = player
	outside_doors.streamer = streamer
	outside_doors.peds = pedestrians
	outside_doors.manager = interiors
	add_child(outside_doors)
	hud.set_credit(streamer.region.get("attribution", ""))
	if streamer.world_pieces == null:
		hud.minimap.setup(streamer.region_dir, streamer.region)
	else:
		hud.minimap.setup_pieces(streamer.world_pieces.pieces)
	hud.minimap.player = player
	if streamer.has_track:
		var station := preload("res://scripts/world/vehicle_station.gd").new()
		add_child(station)
		station.setup(player, _hook_vehicle, streamer.track_center)
		hud.minimap.markers.append([station, Color.GOLD, false, "Tor testowy"])
	if not hud.minimap.apply_road_edits(streamer.road_edits()):
		hud.minimap.overlay_roads = streamer.overlay_polylines()
	if bus:
		hud.minimap.markers.append([bus, BUS_COLOR])
	if airstrip.plane != null:
		hud.minimap.markers.append([airstrip.plane, Color(0.35, 0.85, 1.0)])
	if streamer.has_track:
		hud.minimap.overlay_roads.append_array(WorldStreamer.Track.map_lines(streamer.track_center))
	var rail_net := RailNetwork.from_region(streamer.region)
	if rail_net != null:
		trains = TrainSystem.new()
		trains.name = "Trains"
		add_child(trains)
		trains.setup(rail_net, player, cam, hud, atmosphere)
		trains.wanted = wanted
		trains.peds = pedestrians
		hud.minimap.rail = trains
	if InputSetup.dev_tools():
		hud.minimap.debug_teleport = true
		hud.minimap.teleport_requested.connect(_debug_teleport)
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
	jobs = OddJobs.new()
	jobs.setup(player, hud, missions, streamer, traffic.net)
	add_child(jobs)
	phone = JobPhone.new()
	phone.jobs = jobs
	add_child(phone)
	var character := CharacterScreen.new()
	character.name = "CharacterScreen"
	character.player = player
	character.hud = hud
	add_child(character)
	trait_screen = TraitScreen.new()
	trait_screen.name = "TraitScreen"
	trait_screen.load_requested.connect(func() -> void:
		if _quick_load():
			trait_screen.close())
	add_child(trait_screen)
	streamer.update_focus(player.global_position)
	_setup_perf()
	if Bench.wanted():
		var b := Bench.new()
		b.name = "Bench"
		add_child(b)
		b.setup(player, streamer)
	if JitterProbe.wanted():
		var jp := JitterProbe.new()
		jp.name = "JitterProbe"
		add_child(jp)
		jp.setup(player, streamer, cam)
	if ShotTour.wanted():
		var st := ShotTour.new()
		st.name = "ShotTour"
		add_child(st)
		st.setup(self, player, streamer, cam, atmosphere, hud)
	if TraitScreen.wanted():
		trait_screen.show_screen()


func _pick_world() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--world="):
			return arg.trim_prefix("--world=")
	return world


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


func _debug_teleport(p: Vector2) -> void:
	if player.dead:
		return
	var v := player.vehicle
	if v:
		var yaw := v.global_rotation.y
		v.global_transform = Transform3D(Basis(Vector3.UP, yaw), Terrain.at2(p, 0.6))
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
	else:
		interiors.force_exit()
		player.place_at(Vector3(p.x, 0.0, p.y))
	streamer.update_focus(Vector3(p.x, 0.0, p.y))
	cam.snap()
	hud.set_big_map(false)
	hud.toast("Teleported to %d, %d" % [roundi(p.x), roundi(p.y)])
	Prof.event("debug teleport %d %d" % [roundi(p.x), roundi(p.y)])


func _debug_state() -> Dictionary:
	var d := {"region": region_dir}
	if player == null or not is_instance_valid(player):
		return d
	var p := player.global_position
	var inv := player.inventory
	d["player"] = {
		"pos": DebugSnap.vec(p),
		"chunk": [floori(p.x / 256.0), floori(p.z / 256.0)],
		"terrain_y": snappedf(Terrain.at(p).y, 0.01),
		"velocity": DebugSnap.vec(player.velocity),
		"speed_kmh": snappedf(absf(player.current_speed()) * 3.6, 0.1),
		"hp": snappedf(player.hp, 0.1), "armor": snappedf(player.armor, 0.1),
		"stamina": snappedf(player.stamina, 0.1), "money": player.money,
		"dead": player.dead, "water_state": player.water_state, "swimming": player.is_swimming(),
		"aiming": player.aiming, "aim_point": DebugSnap.vec(player.aim_point),
		"weapon": String(WeaponDefs.LIST[inv.current]["name"]), "rounds": inv.rounds_left(inv.current),
		"in_vehicle": player.vehicle != null,
		"riding": String(player.riding.name) if player.riding else "",
	}
	var v := player.vehicle
	if v:
		d["vehicle"] = {
			"name": String(v.name), "pos": DebugSnap.vec(v.global_position),
			"rot_deg": DebugSnap.vec(v.global_rotation_degrees, 0.1),
			"velocity": DebugSnap.vec(v.linear_velocity), "kmh": snappedf(v.speed() * 3.6, 0.1),
			"gear": v.gear_label(), "rpm": int(v.rpm), "throttle": snappedf(v.throttle, 0.01),
			"brake": snappedf(v.brake, 0.01), "steer": snappedf(v.steer, 0.01),
			"surface": v.surface_name, "grip": snappedf(v.surface_grip, 0.01),
			"sliding": snappedf(v.sliding, 0.01), "hp": snappedf(v.hp, 0.1), "wrecked": v.wrecked,
		}
	if interiors:
		d["interior"] = interiors.debug()
	if streamer:
		var world := {"place": String(streamer.nearest_place(p).get("name", ""))}
		var rd := streamer.nearest_road(p, 25.0)
		if not rd.is_empty():
			var edge: Dictionary = rd.get("edge", {})
			var e := {}
			for k in edge:
				var ev: Variant = edge[k]
				if ev is String or ev is int or ev is float or ev is bool:
					e[k] = ev
			world["road"] = e
		world["chunks_loaded"] = streamer.loaded_count()
		d["world"] = world
	if atmosphere:
		d["atmosphere"] = {"clock": atmosphere.clock_text(), "weather": atmosphere.weather_text(),
			"hour": snappedf(Atmosphere.hour, 0.01), "raining": atmosphere.raining,
			"rain": snappedf(Atmosphere.rain, 0.01), "wetness": snappedf(Atmosphere.wetness, 0.01),
			"night": snappedf(Atmosphere.night, 0.01), "lights_on": Atmosphere.lights_on}
	if cam:
		d["camera"] = {"zoom": snappedf(cam.zoom, 0.01), "effective_zoom": snappedf(cam.effective_zoom(), 0.01),
			"mode": Settings.cam_mode_label(cam.mode()), "pos": DebugSnap.vec(cam.global_position),
			"rot_deg": DebugSnap.vec(cam.global_rotation_degrees, 0.1)}
	if wanted:
		d["wanted"] = {"level": snappedf(wanted.level, 0.01), "stars": wanted.stars()}
	if combat:
		d["combat"] = {"kills": combat.kills, "wrecks": combat.wrecks}
	if missions:
		d["mission"] = {"active": String(missions.mission.get("id", "")) if missions.active() else "",
			"completed": Array(missions.completed)}
	if bus_driver and is_instance_valid(bus_driver):
		d["bus"] = {"route": bus_driver.route_name, "next_stop": bus_driver.next_stop_name(),
			"waiting": snappedf(bus_driver.waiting, 0.1), "respawns": bus_respawns,
			"stopped_t": snappedf(bus_driver.stopped_t, 0.1)}
	d["settings"] = {"pixel": Settings.pixel, "outline": Settings.outline, "char_read": Settings.char_read, "char_ring": Settings.char_ring, "look": Settings.look,
		"fullscreen": Settings.fullscreen, "vsync": Settings.vsync}
	if special:
		d["special"] = special.debug_info()
	if sight:
		d["sight"] = sight.debug()
	d["respawn_t"] =snappedf(_respawn_t, 0.01)
	return d


func _on_plane_spawned(v: Vehicle) -> void:
	_hook_vehicle(v)
	if hud and hud.minimap:
		hud.minimap.markers.append([v, Color(0.35, 0.85, 1.0)])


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
	elif event.is_action_pressed("toggle_view") and cam:
		_set_cam_mode((cam.mode() + 1) % Settings.CamMode.COUNT)
	elif event.is_action_pressed("rotate_view_left") and cam:
		cam.rotate_view(-1)
	elif event.is_action_pressed("rotate_view_right") and cam:
		cam.rotate_view(1)
	elif event.is_action_pressed("face_view") and cam:
		cam.face_target()
	elif event.is_action_pressed("toggle_auto_tilt") and cam:
		Settings.iso_auto_tilt = not Settings.iso_auto_tilt
		Settings.save_all()
		if hud:
			hud.toast("Auto tilt: On" if Settings.iso_auto_tilt else "Auto tilt: Off")
	elif event.is_action_pressed("quick_save"):
		_quick_save()
	elif event.is_action_pressed("quick_load"):
		_quick_load()


func _set_cam_mode(m: int) -> void:
	if interiors != null and interiors.is_inside():
		return
	cam.set_mode(m)
	Settings.cam_mode = m
	Settings.iso_view = m != Settings.CamMode.TOP
	if hud:
		hud.toast("View: " + Settings.cam_mode_label(m))


func _on_player_downed(was_busted: bool) -> void:
	if jobs:
		jobs.on_player_downed()
		phone.close()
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
	var data := {"player": player.to_dict(), "hour": Atmosphere.hour, "date": GameDate.to_dict(), "raining": atmosphere.raining,
		"kills": combat.kills, "wrecks": combat.wrecks, "missions": missions.to_dict(), "jobs_phone": jobs.to_dict(), "growth": growth.to_dict()}
	if interiors.is_inside():
		(data["player"] as Dictionary)["pos"] = [interiors.exit_xz().x, interiors.exit_xz().y]
	if SaveGame.write(1, data):
		hud.toast("Game saved.")
		Prof.event("quick save")
	else:
		hud.toast("Saving failed.")


func _quick_load() -> bool:
	var data := SaveGame.read(1)
	if data.is_empty():
		hud.toast("Could not read saved game." if SaveGame.exists(1) else "No saved game.")
		return false
	if not SaveGame.valid_player(data):
		hud.toast("Invalid player data in saved game.")
		return false
	if player.dead:
		_respawn_t = -1.0
		player.respawn(spawn_point, false)
	missions.abort()
	wanted.clear()
	interiors.force_exit()
	InteriorState.alarmed.clear()
	pickups.clear_drops()
	var pd: Dictionary = data.get("player", {})
	var pos: Array = pd.get("pos", [spawn_point.x, spawn_point.z])
	player.place_at(Vector3(float(pos[0]), 0, float(pos[1])))
	growth.from_dict(data.get("growth", {}))
	player.from_dict(pd)
	Atmosphere.hour = float(data.get("hour", Atmosphere.hour))
	GameDate.from_dict(data.get("date", {}))
	atmosphere.raining = bool(data.get("raining", false))
	combat.kills = int(data.get("kills", 0))
	combat.wrecks = int(data.get("wrecks", 0))
	missions.from_dict(data.get("missions", {}))
	jobs.from_dict(data.get("jobs_phone", {}))
	cam.snap()
	streamer.update_focus(player.global_position)
	hud.toast("Game loaded.")
	Prof.event("quick load")
	return true


func _make_bus() -> RouteDriver:
	var routes: Array = streamer.region.get("bus_routes", [])
	if routes.is_empty():
		return null
	var v := VehicleFactory.city_bus(Color(0.85, 0.72, 0.1))
	v.name = "Bus"
	var drv := RouteDriver.new()
	drv.setup(v, routes[0])
	v.add_child(drv)
	return drv


func _spawn_bus(drv: RouteDriver = null, start_d := 0.0) -> void:
	if drv == null:
		drv = _make_bus()
	if drv == null:
		return
	bus_driver = drv
	bus = drv.vehicle
	var xf := drv.place_at(start_d)
	add_child(bus)
	bus.global_transform = xf
	bus.driver = drv


func _bus_state() -> int:
	if not is_instance_valid(bus) or not is_instance_valid(bus_driver):
		return 2
	if bus.wrecked or bus.flooded or bus.driver != bus_driver:
		return 2
	if bus_driver.waiting <= 0.0 and bus_driver.stopped_t > 60.0:
		return 1
	if bus_driver.off_route() > 30.0:
		return 1
	return 0


func _exit_tree() -> void:
	InteriorState.reset()
	_plant_bend.clear()
	if _next_bus != null and is_instance_valid(_next_bus.vehicle):
		_next_bus.vehicle.free()
	_next_bus = null


func _check_bus(delta: float) -> void:
	_bus_check_t -= delta
	if _bus_check_t > 0.0 or bus_driver == null or traffic == null or hud == null:
		return
	_bus_check_t = 1.0
	if player.riding != null and player.riding == bus:
		return
	var state := _bus_state()
	if state == 0:
		return
	var fp := Vector2(player.global_position.x, player.global_position.z)
	if state == 1 and traffic._on_screen(bus.global_position, fp):
		return
	if _next_bus == null:
		_next_bus = _make_bus()
		if _next_bus == null:
			return
	var d := _bus_spawn_dist(fp, _next_bus)
	if d >= 0.0:
		_replace_bus(d, fp)


func _bus_spawn_dist(fp: Vector2, drv: RouteDriver) -> float:
	var min_d := traffic._view_radius() + 30.0
	var best := -1.0
	var best_e := INF
	var s := 0.0
	while s < drv.total_len:
		var p := drv.point_at(s)
		var e := p.distance_to(fp)
		if e >= min_d and e < best_e and streamer.ready_at(p) and _bus_spot_free(p):
			best_e = e
			best = s
		s += 10.0
	return best


func _bus_spot_free(p: Vector2) -> bool:
	for v in Vehicle.all:
		if is_instance_valid(v) and Vector2(v.global_position.x, v.global_position.z).distance_to(p) < 14.0:
			return false
	return true


func _replace_bus(d: float, fp: Vector2) -> void:
	var old: Object = bus if is_instance_valid(bus) else null
	if is_instance_valid(bus_driver):
		traffic.release_all(bus_driver)
		bus_driver.release()
	traffic.routed = traffic.routed.filter(func(c: Variant) -> bool: return is_instance_valid(c) and c != old)
	hud.minimap.markers = hud.minimap.markers.filter(func(m: Array) -> bool: return is_instance_valid(m[0]) and m[0] != old)
	if old != null:
		var ov := old as Vehicle
		if ov.driver == bus_driver:
			ov.driver = null
		if player.vehicle != ov and not traffic._on_screen(ov.global_position, fp):
			ov.queue_free()
		else:
			traffic.cars.append(ov)
	_spawn_bus(_next_bus, d)
	_next_bus = null
	_hook_vehicle(bus)
	bus_driver.attach_traffic(traffic)
	hud.bus_driver = bus_driver
	hud.minimap.markers.append([bus, BUS_COLOR])
	bus_respawns += 1
	Prof.event("bus respawn %d at %d %d" % [bus_respawns, roundi(bus.global_position.x), roundi(bus.global_position.z)])


func _process(delta: float) -> void:
	if player == null:
		return
	Vehicle.focus = player.global_position
	_plant_bend.update(player, delta)
	grass.update(player.global_position, _plant_bend, delta, cam.effective_zoom() if cam else 1.0)
	if _respawn_t > 0.0:
		_respawn_t -= delta
		if _respawn_t <= 0.0:
			_respawn()
	_check_bus(delta)
	_focus_timer -= delta
	if _focus_timer <= 0.0:
		_focus_timer = 0.25
		var fp := player.global_position
		if player.vehicle:
			fp += player.vehicle.linear_velocity * 1.5
		elif player.riding:
			fp += player.riding.linear_velocity * 1.5
		streamer.update_focus(fp)
