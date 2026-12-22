class_name OddJobs
extends Node3D

signal changed

const CONTACTS := {
	JobProgress.Kind.TAXI: "Taxi Office",
	JobProgress.Kind.COURIER: "Courier Depot",
	JobProgress.Kind.AMBULANCE: "Medical Dispatch",
	JobProgress.Kind.FIRE: "Fire Dispatch",
}
const DESCRIPTIONS := {
	JobProgress.Kind.TAXI: "Pick up roadside passengers in a taxi and chain timed fares.",
	JobProgress.Kind.COURIER: "Collect parcels and make three timed deliveries.",
	JobProgress.Kind.AMBULANCE: "Pick up a patient and drive them to a medical handoff.",
	JobProgress.Kind.FIRE: "Drive a fire truck to the scene and hold position to put out the fire.",
}
const MARKER_COLOR := Color(0.30, 0.88, 1.0)

var progress := JobProgress.new()
var inbox := PhoneInbox.new()
var routes := JobRoutes.new()
var player: Player
var hud: Hud
var missions: MissionManager
var remaining := 0.0
var _target := Vector2.ZERO
var _distance := 0.0
var _outbound := false
var _deliveries := 0
var _hold := 0.0
var _vehicle: Vehicle
var _had_vehicle := false
var _guest: Pedestrian
var _marker: Node3D
var _fire: Node3D
var _marker_entry: Array = []
var _objective := ""


func setup(p: Player, h: Hud, m: MissionManager, streamer: WorldStreamer, net: RoadNetwork) -> void:
	player = p
	hud = h
	missions = m
	routes.streamer = streamer
	routes.net = net
	routes.rng.randomize()
	inbox.received.connect(_notify)
	missions.started.connect(_mission_started)
	missions.finished.connect(_mission_finished)


func call_contact(kind: JobProgress.Kind) -> String:
	if player.dead or missions.active():
		return "Dispatch is unavailable right now."
	if progress.kind != JobProgress.Kind.NONE:
		if progress.kind == kind:
			return "Your assignment is already active."
		return "Finish your current assignment first."
	var car := _driven_vehicle()
	match kind:
		JobProgress.Kind.TAXI:
			if car == null or not car.livery.begins_with("taxi_"):
				return "Get behind the wheel of a taxi first."
		JobProgress.Kind.AMBULANCE:
			if car == null or car.livery != "ambulance":
				return "Get behind the wheel of an ambulance first."
		JobProgress.Kind.FIRE:
			if car == null or car.model != "fire_truck":
				return "Get behind the wheel of a fire truck first."
		JobProgress.Kind.COURIER:
			if player.riding != null or player.water_state == WaterState.SWIM:
				return "Call again from a street."
		_:
			return "Dispatch is unavailable."
	progress.start(kind)
	_vehicle = car
	_had_vehicle = car != null
	_deliveries = 0
	if not _first_stop():
		_reset()
		return "No reachable assignments nearby. Try another street."
	var reply := "Assignment accepted. Follow the blue marker."
	inbox.push(CONTACTS[kind], reply)
	return reply


func cancel(reason: String) -> void:
	if progress.kind == JobProgress.Kind.NONE:
		return
	var contact := String(CONTACTS[progress.kind])
	_reset()
	inbox.push(contact, "Job ended. " + reason)


func on_player_downed() -> void:
	_interrupt(false, true, false)


func _mission_started(title: String) -> void:
	_interrupt(true, false, false)
	inbox.push("Dispatcher", "Mission started. " + title)


func _mission_finished(title: String, passed: bool) -> void:
	var result := "Mission completed. " if passed else "Mission failed. "
	inbox.push("Dispatcher", result + title)


func _interrupt(mission_active: bool, downed: bool, vehicle_lost: bool) -> bool:
	var kind := progress.kind
	var reason := progress.interrupt(mission_active, downed, vehicle_lost)
	if reason.is_empty():
		return false
	_reset()
	inbox.push(CONTACTS[kind], "Job ended. " + reason)
	return true


func _process(delta: float) -> void:
	if progress.kind == JobProgress.Kind.NONE:
		return
	var car := _driven_vehicle()
	var courier := progress.kind == JobProgress.Kind.COURIER
	var lost := _had_vehicle and (not is_instance_valid(_vehicle) or _vehicle.wrecked or _vehicle.flooded)
	if _interrupt(missions.active(), player.dead, lost or (not courier and car != _vehicle)):
		return
	if courier and car != null:
		_vehicle = car
		_had_vehicle = true
	if is_instance_valid(_guest) and _guest.state != Pedestrian.State.WALK:
		cancel("The pickup is no longer available.")
		return
	remaining -= delta
	if remaining <= 0.0:
		cancel("Time ran out.")
		return
	hud.job_status = "%s   |   %ds   |   Earned %d" % [_objective, ceili(remaining), progress.session_earnings]
	var stopped := car == null or car.linear_velocity.length() < 1.4
	if player.riding != null or not stopped or _position().distance_to(_target) > 4.0:
		_hold = 0.0
		if is_instance_valid(_fire):
			_fire.scale = Vector3.ONE
		return
	if progress.kind == JobProgress.Kind.FIRE:
		_hold += delta
		_fire.scale.y = maxf(0.1, 1.0 - _hold / 4.0)
		if _hold < 4.0:
			hud.job_status += "   |   Suppressing %d%%" % int(_hold * 25.0)
			return
	if not _outbound:
		if not _destination():
			cancel("No reachable destination nearby.")
		return
	_complete_stop()


func _first_stop() -> bool:
	_outbound = progress.kind == JobProgress.Kind.FIRE
	_hold = 0.0
	var passenger := progress.kind == JobProgress.Kind.TAXI or progress.kind == JobProgress.Kind.AMBULANCE
	var stop := routes.pick(_position(), 35.0 if _outbound else 20.0, 170.0 if _outbound else 55.0, passenger or _outbound)
	if stop.is_empty():
		return false
	var label := "Parcel pickup"
	_objective = "Collect the parcels"
	remaining = 45.0
	match progress.kind:
		JobProgress.Kind.TAXI:
			label = "Passenger"
			_objective = "Stop beside the waiting passenger"
		JobProgress.Kind.AMBULANCE:
			label = "Patient"
			_objective = "Stop beside the waiting patient"
		JobProgress.Kind.FIRE:
			label = "Fire scene"
			_objective = "Stop at the fire scene and hold position"
			remaining = 80.0
	_set_marker(stop["stop"], label)
	_distance = float(stop["distance"])
	if progress.kind == JobProgress.Kind.FIRE:
		_place_fire(stop["guest"])
	if passenger:
		_guest = Pedestrian.new()
		_guest.mode = Pedestrian.Mode.IDLE
		add_child(_guest)
		Terrain.place(_guest, stop["guest"])
	return true


func _destination() -> bool:
	var stop := routes.pick(_target, 60.0, 300.0)
	if stop.is_empty():
		return false
	_clear_guest()
	_outbound = true
	_distance = float(stop["distance"])
	var label := "Delivery %d/3" % (_deliveries + 1)
	match progress.kind:
		JobProgress.Kind.TAXI:
			label = "Passenger drop-off"
			_objective = "Drop off the passenger   |   Streak %d" % progress.streak
			remaining = 12.0 + _distance / 15.0
		JobProgress.Kind.COURIER:
			_objective = "Deliver parcel %d/3" % (_deliveries + 1)
			remaining = 25.0 + _distance / (2.8 if _driven_vehicle() == null else 13.0)
		JobProgress.Kind.AMBULANCE:
			label = "Medical handoff"
			_objective = "Take the patient to the handoff"
			remaining = 25.0 + _distance / 15.0
	_set_marker(stop["stop"], label)
	return true


func _complete_stop() -> void:
	var kind := progress.kind
	var pay := progress.complete(_distance, remaining)
	player.money += pay
	var sender := String(CONTACTS[kind])
	var receipt := "Stop completed. Earned %d." % pay
	match kind:
		JobProgress.Kind.TAXI:
			Growth.award("xp_job")
			inbox.push(sender, "%s Fare streak %d." % [receipt, progress.streak])
			if not _first_stop():
				cancel("No more fares nearby.")
			return
		JobProgress.Kind.COURIER:
			_deliveries += 1
			if _deliveries < 3:
				inbox.push(sender, receipt)
				if not _destination():
					cancel("No reachable delivery nearby.")
				return
	Growth.award("xp_job")
	var total := progress.session_earnings
	_reset()
	inbox.push(sender, "Assignment complete. Total earned %d." % total)


func _driven_vehicle() -> Vehicle:
	if not is_instance_valid(player.vehicle):
		return null
	var car := player.vehicle
	return car if car.driver == player and not car.wrecked and not car.flooded else null


func _position() -> Vector2:
	var point := player.target_position()
	return Vector2(point.x, point.z)


func _set_marker(at: Vector2, label: String) -> void:
	_clear_marker()
	_target = at
	_marker = RoadSpots.ring(MARKER_COLOR, 2.5, label)
	add_child(_marker)
	Terrain.place(_marker, at)
	_marker_entry = [_marker, MARKER_COLOR, true]
	hud.minimap.markers.append(_marker_entry)


func _place_fire(at: Vector2) -> void:
	_fire = Node3D.new()
	_marker.add_child(_fire)
	Terrain.place(_fire, at)
	for i in 5:
		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.28
		cone.height = 0.75 + 0.13 * i
		cone.radial_segments = 5
		flame.mesh = cone
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.26 + 0.13 * i, 0.05)
		flame.material_override = material
		_fire.add_child(flame)
		var offset := Vector2.from_angle(i * TAU / 5.0) * 0.39
		flame.position = Vector3(offset.x, cone.height * 0.5, offset.y)


func _clear_marker() -> void:
	if is_instance_valid(_marker):
		hud.minimap.markers.erase(_marker_entry)
		_marker.queue_free()
		_marker = null
	_fire = null


func _clear_guest() -> void:
	if is_instance_valid(_guest):
		_guest.queue_free()
		_guest = null


func _reset() -> void:
	progress.cancel()
	_vehicle = null
	_had_vehicle = false
	_clear_guest()
	_clear_marker()
	hud.job_status = ""


func _notify(sender: String) -> void:
	hud.phone_unread = inbox.unread
	hud.toast("New message from %s" % sender)
	changed.emit()


func to_dict() -> Dictionary:
	return {"stats": progress.to_dict(), "inbox": inbox.to_dict()}


func from_dict(data: Dictionary) -> void:
	_reset()
	progress.from_dict(data.get("stats", {}))
	inbox.from_dict(data.get("inbox", {}))
	hud.phone_unread = inbox.unread
	changed.emit()
