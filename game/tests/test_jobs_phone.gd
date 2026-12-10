extends SceneTree

class RouteFixture extends WorldStreamer:
	func chunk_path(_key: Vector2i) -> String:
		return "res://project.godot"


var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _run() -> void:
	var jobs := JobProgress.new()
	var inbox := PhoneInbox.new()
	_check(JobProgress.fare_pay(110.0, 10.0, 1) == 170, "Fare pays for distance and time remaining")
	_check(JobProgress.fare_pay(110.0, 10.0, 2) == 178, "Second fare receives a streak bonus")
	jobs.start(JobProgress.Kind.TAXI)
	var first := jobs.complete(110.0, 10.0)
	var second := jobs.complete(110.0, 10.0)
	_check(jobs.streak == 2 and jobs.best_taxi_streak == 2 and jobs.session_earnings == 348
		and first == 170 and second == 178, "Taxi payments accumulate and update the best streak")
	_check(not jobs.interrupt(true, false, false).is_empty() and jobs.kind == JobProgress.Kind.NONE
		and jobs.streak == 0, "Mission start cancels a taxi chain")
	jobs.start(JobProgress.Kind.COURIER)
	_check(not jobs.interrupt(false, true, false).is_empty() and jobs.kind == JobProgress.Kind.NONE,
		"Wasted or busted cancels active work")
	jobs.start(JobProgress.Kind.AMBULANCE)
	_check(jobs.interrupt(false, false, false).is_empty() and jobs.kind == JobProgress.Kind.AMBULANCE,
		"Ordinary updates preserve active work")
	_check(not jobs.interrupt(false, false, true).is_empty() and jobs.kind == JobProgress.Kind.NONE,
		"Vehicle loss cancels active work")

	inbox.push("Taxi Office", "Fare complete.")
	inbox.push("Dispatcher", "Mission started.")
	_check(inbox.unread == 2 and inbox.messages.size() == 2, "Messages arrive unread")
	var read := inbox.read(0)
	inbox.read(0)
	_check(read["sender"] == "Dispatcher" and inbox.unread == 1 and inbox.read(-1).is_empty(),
		"Reading the newest message updates unread count once")

	var payload := {"stats": jobs.to_dict(), "inbox": inbox.to_dict()}
	var data := _round_trip(payload)
	var loaded_jobs := JobProgress.new()
	var loaded_inbox := PhoneInbox.new()
	loaded_jobs.from_dict(data.get("stats", {}))
	loaded_inbox.from_dict(data.get("inbox", {}))
	_check(loaded_jobs.total_earnings == 348 and loaded_jobs.best_taxi_streak == 2
		and loaded_jobs.kind == JobProgress.Kind.NONE, "Job stats survive the save JSON round-trip")
	_check(loaded_inbox.unread == 1 and loaded_inbox.messages == inbox.messages,
		"SMS content, order and read state survive the save JSON round-trip")
	loaded_jobs.from_dict({})
	loaded_inbox.from_dict({})
	_check(loaded_jobs.total_earnings == 0 and loaded_jobs.best_taxi_streak == 0
		and loaded_inbox.unread == 0 and loaded_inbox.messages.is_empty(), "Older saves use empty defaults")
	_test_routes()
	_test_phone_input()
	print("PASS jobs and phone" if failures == 0 else "FAIL jobs and phone (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _round_trip(payload: Dictionary) -> Dictionary:
	if not OS.get_cmdline_user_args().has("--disk-save"):
		return JSON.parse_string(JSON.stringify(payload))
	var slot := -1 - int(Time.get_ticks_usec() % 1000000000)
	var path := ProjectSettings.globalize_path(SaveGame.path(slot))
	var check_dir := ProjectSettings.globalize_path("res://.godot/jobs-checks/").path_join("")
	if not path.begins_with(check_dir) or SaveGame.exists(slot):
		_check(false, "Disk save test requires isolated APPDATA under res://.godot/jobs-checks/")
		return payload
	if not SaveGame.write(slot, {"jobs_phone": payload}):
		_check(false, "SaveGame writes the phone and jobs payload")
		return payload
	var data := SaveGame.read(slot)
	var removed := DirAccess.remove_absolute(path) == OK
	_check(removed and data.has("jobs_phone"), "SaveGame writes and reads an isolated test slot")
	return data.get("jobs_phone", {})


func _test_routes() -> void:
	var streamer := RouteFixture.new()
	streamer.bounds = Rect2(-20.0, -20.0, 180.0, 100.0)
	streamer.roads = {
		"nodes": [[0, 0], [30, 0], [120, 0], [0, 18], [120, 18], [200, 0], [200, -150], [-100, -150], [-100, 0]],
		"edges": [
			{"a": 0, "b": 1, "pts": [[0, 0], [30, 0]], "cls": "residential", "w": 6, "ow": 1},
			{"a": 1, "b": 2, "pts": [[30, 0], [120, 0]], "cls": "residential", "w": 6, "ow": 1},
			{"a": 3, "b": 4, "pts": [[0, 18], [120, 18]], "cls": "residential", "w": 6},
			{"a": 2, "b": 5, "pts": [[120, 0], [200, 0]], "cls": "motorway", "w": 6, "ow": 1},
			{"a": 5, "b": 6, "pts": [[200, 0], [200, -150]], "cls": "residential", "w": 6, "ow": 1},
			{"a": 6, "b": 7, "pts": [[200, -150], [-100, -150]], "cls": "residential", "w": 6, "ow": 1},
			{"a": 7, "b": 8, "pts": [[-100, -150], [-100, 0]], "cls": "residential", "w": 6, "ow": 1},
			{"a": 8, "b": 0, "pts": [[-100, 0], [0, 0]], "cls": "residential", "w": 6, "ow": 1},
		],
	}
	streamer._index_roads()
	var routes := JobRoutes.new()
	routes.streamer = streamer
	routes.net = RoadNetwork.new()
	routes.net.setup(streamer.roads)
	routes.rng.seed = 7
	var stop := routes.pick(Vector2(5.0, 0.0), 40.0, 75.0, true)
	var vehicle_stop: Vector2 = stop.get("stop", Vector2.INF)
	var guest: Vector2 = stop.get("guest", Vector2.INF)
	_check(is_finite(vehicle_stop.x) and absf(vehicle_stop.y) < 3.0 and guest.y > vehicle_stop.y
		and float(stop.get("distance", 0.0)) >= 40.0, "Roadside stop follows a connected lane")
	_check(routes.pick(Vector2(100.0, 0.0), 40.0, 75.0).is_empty(),
		"Routing rejects the wrong way and disconnected roads")
	routes.net.turns = null
	streamer.free()


func _test_phone_input() -> void:
	InputSetup.ensure()
	var jobs := OddJobs.new()
	jobs.player = Player.new()
	jobs.hud = Hud.new()
	jobs.hud.minimap = Minimap.new()
	var missions := MissionManager.new()
	jobs.setup(jobs.player, jobs.hud, missions, null, null)
	var pause_menu := PauseMenu.new()
	root.add_child(pause_menu)
	var phone := JobPhone.new()
	phone.jobs = jobs
	root.add_child(phone)

	var open_event := InputEventKey.new()
	open_event.physical_keycode = KEY_P
	open_event.pressed = true
	root.push_input(open_event)
	_check(jobs.player.phone_input_locked and not paused, "Phone opens and locks player input without pausing")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	_check(not jobs.player.phone_input_locked and not paused and not pause_menu.open,
		"Escape closes the phone without opening the pause menu")

	jobs.progress.start(JobProgress.Kind.TAXI)
	missions.started.emit("Test mission")
	_check(jobs.progress.kind == JobProgress.Kind.NONE and jobs.inbox.unread == 2
		and jobs.hud.phone_unread == 2, "Mission signal cancels the job and updates the HUD inbox")

	phone.free()
	missions.free()
	pause_menu.free()
	jobs.hud.minimap.free()
	jobs.hud.free()
	jobs.player.free()
	jobs.free()
