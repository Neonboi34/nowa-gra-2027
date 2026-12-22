extends SceneTree

const Station = preload("res://scripts/world/vehicle_station.gd")
const Track = preload("res://scripts/world/test_track.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var streamer := WorldStreamer.new()
	root.add_child(streamer)
	assert(streamer.load_world("res://data/worlds/normal"))
	assert(streamer.has_track)
	for x in [44, 45]:
		var path := streamer.region_dir.path_join("chunks/c_%d_6.json.gz" % x)
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
		var before: int = data.layers.get("parking_asphalt", []).size()
		Track.patch(data)
		assert(data.layers.parking_asphalt.size() > before)
		var built := ChunkBuilder.build(data)
		assert(built.ground.has("parking_asphalt") and built.ground.has("marks"))
	for point in [Track.STATION, Station.BAY, Track.PAD, Track.CENTER + Vector2(122,0)]:
		assert(streamer.surface_at(Terrain.at2(point)).name == "asphalt")
	assert(not Track.paved(Track.CENTER))
	var station := Station.new()
	root.add_child(station)
	var p := Player.new()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(p)
	p.global_position = Terrain.at2(Track.STATION)
	station.setup(p, func(v: Vehicle) -> void: v.surface_query = streamer.surface_at)
	for i in range(1, station.choices.item_count):
		var previous := Station._sort_key(station.choices.get_item_text(i-1))
		var current := Station._sort_key(station.choices.get_item_text(i))
		assert(previous.naturalnocasecmp_to(current) <= 0)
	var event := InputEventKey.new()
	event.keycode = KEY_Y
	event.pressed = true
	station._input(event)
	assert(paused and station.menu.visible)
	var blocker := VehicleFactory.make("sedan", RandomNumberGenerator.new())
	root.add_child(blocker)
	blocker.global_position = Terrain.at2(Station.BAY)
	var car := 0
	while station.choices.get_item_metadata(car)[0] == "aircraft":
		car += 1
	station._spawn(car)
	assert(paused and station.menu.visible and station.current == null)
	blocker.free()
	station._close()
	assert(not paused and not station.menu.visible)
	for i in station.choices.item_count:
		station._input(event)
		assert(paused and station.menu.visible)
		station._spawn(i)
		assert(is_instance_valid(station.current) and not paused)
		var id: String = station.choices.get_item_metadata(i)[0]
		assert(station.current is Aircraft if id == "aircraft" else station.current.model == id)
		await process_frame
	print("PASS ", VehicleModels.ids().size(), " models, ", station.choices.item_count, " choices")
	quit()
