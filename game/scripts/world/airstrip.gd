class_name Airstrip
extends Node3D

signal plane_spawned(v: Vehicle)

const CHECK_PERIOD := 1.0
const FAR_PLANE := 320.0
const NEAR_HANGAR := 160.0
const RESPAWN_COOLDOWN := 8.0
const FUEL_REACH := 16.0
const FUEL_RATE := 14.0
const STREAM_MAX := 520.0
const SOCK_SCALE := 2.3

var player: Player
var streamer: WorldStreamer
var strips: Array = []
var plane: Aircraft
var respawns := 0

var _timer := 0.0
var _cooldown := 0.0
var _base_load := 330.0
var _base_unload := 480.0
var _fuel_msg := 0
var _fuel_spot := Vector3.ZERO


func setup(p: Player, s: WorldStreamer) -> void:
	player = p
	streamer = s
	_base_load = s.load_radius
	_base_unload = s.unload_radius
	strips = s.region.get("airstrips", [])
	if strips.is_empty():
		return
	for strip: Dictionary in strips:
		_build_strip(strip)
	plane = _spawn_plane(strips[0])


func _build_strip(strip: Dictionary) -> void:
	for sp: Array in strip.get("windsocks", []):
		var sock := Windsock.make_windsock()
		add_child(sock)
		sock.scale = Vector3.ONE * SOCK_SCALE
		sock.global_position = Terrain.at2(Vector2(float(sp[0]), float(sp[1])))
	var fuel: Array = strip.get("fuel", [])
	if fuel.size() == 2:
		_build_fuel(Vector2(float(fuel[0]), float(fuel[1])))


func _build_fuel(at: Vector2) -> void:
	var root := StaticBody3D.new()
	root.name = "FuelTank"
	root.collision_layer = 1
	root.collision_mask = 0
	add_child(root)
	root.global_position = Terrain.at2(at)
	_fuel_spot = root.global_position
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.72, 0.16, 0.12)
	red.roughness = 0.6
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.5, 0.52, 0.55)
	grey.roughness = 0.7
	var tank := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.2
	cm.bottom_radius = 1.2
	cm.height = 5.0
	cm.radial_segments = 14
	tank.mesh = cm
	tank.material_override = red
	tank.rotation_degrees = Vector3(0, 0, 90)
	tank.position = Vector3(0, 1.9, 0)
	root.add_child(tank)
	for sx in [-1.6, 1.6]:
		var leg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.8, 2.0)
		leg.mesh = bm
		leg.material_override = grey
		leg.position = Vector3(sx, 0.4, 0)
		root.add_child(leg)
	var pump := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.9, 1.6, 0.9)
	pump.mesh = pb
	pump.material_override = grey
	pump.position = Vector3(3.6, 0.8, 0.0)
	root.add_child(pump)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(5.6, 3.2, 2.6)
	col.shape = bs
	col.position = Vector3(0, 1.6, 0)
	root.add_child(col)
	var col2 := CollisionShape3D.new()
	var bs2 := BoxShape3D.new()
	bs2.size = Vector3(0.9, 1.6, 0.9)
	col2.shape = bs2
	col2.position = Vector3(3.6, 0.8, 0.0)
	root.add_child(col2)


func _spawn_plane(strip: Dictionary) -> Aircraft:
	var a := Aircraft.new()
	a.name = "Aircraft"
	a.accent = Color(0.78, 0.14, 0.1)
	var th: Array = strip["threshold"]
	var d: Array = strip.get("dir", [1.0, 0.0])
	var yaw := atan2(-float(d[0]), -float(d[1]))
	a.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	a.freeze = true
	add_child(a)
	var at := Terrain.at2(Vector2(float(th[0]), float(th[1])))
	a.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0.0, AircraftMesh.CG_Y * AircraftMesh.S, 0.0))
	a.handbrake = true
	plane_spawned.emit(a)
	return a


func home() -> Vector2:
	if strips.is_empty():
		return Vector2(INF, INF)
	var th: Array = strips[0]["threshold"]
	return Vector2(float(th[0]), float(th[1]))


func _process(delta: float) -> void:
	if player == null or strips.is_empty():
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_adjust_streaming(delta)
	_refuel(delta)
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_PERIOD
	_check_respawn()


func _adjust_streaming(delta: float) -> void:
	var want := _base_load
	var ac := player.vehicle as Aircraft
	if ac != null and ac.airborne:
		want = clampf(_base_load + ac.altitude * 1.0, _base_load, STREAM_MAX)
	streamer.load_radius = move_toward(streamer.load_radius, want, 80.0 * delta)
	streamer.unload_radius = streamer.load_radius + (_base_unload - _base_load)


func _refuel(delta: float) -> void:
	var ac := player.vehicle as Aircraft
	if ac == null or ac.wrecked:
		_fuel_msg = 0
		return
	var near := ac.global_position.distance_to(_fuel_spot) < FUEL_REACH and ac.ground_speed() < 1.5 and ac.flight.is_grounded()
	if not near:
		_fuel_msg = 0
		return
	if ac.fuel_ratio() < 0.995:
		ac.refuel(FUEL_RATE * delta)
		if _fuel_msg == 0 and Hud.inst:
			Hud.inst.toast("Refuelling")
			_fuel_msg = 1
	elif _fuel_msg == 1 and Hud.inst:
		Hud.inst.toast("Tank full")
		_fuel_msg = 2


func _check_respawn() -> void:
	if _cooldown > 0.0 or player.vehicle != null or player.riding != null or player.dead:
		return
	var h := home()
	var pp := Vector2(player.global_position.x, player.global_position.z)
	if pp.distance_to(h) > NEAR_HANGAR:
		return
	var lost := plane == null or not is_instance_valid(plane)
	if not lost:
		var pl := Vector2(plane.global_position.x, plane.global_position.z)
		lost = plane.wrecked or pl.distance_to(h) > FAR_PLANE
		if lost and pl.distance_to(pp) < 14.0 and not plane.wrecked:
			lost = false
	if not lost:
		return
	if plane != null and is_instance_valid(plane):
		plane.queue_free()
	plane = _spawn_plane(strips[0])
	respawns += 1
	_cooldown = RESPAWN_COOLDOWN
