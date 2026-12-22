class_name BikeRider
extends Node3D

var vehicle: Vehicle
var body: CharBody

var _crank := 0.0
var _player := false
var bag: BoneAttachment3D
var rifle: Node3D


static func make(v: Vehicle) -> BikeRider:
	var drv := v.driver
	var look: CharLook = null
	var pl := drv as Player
	if pl != null:
		look = pl.body.look
		var mi := pl.body.skel.get_node_or_null("Mesh") as MeshInstance3D
		if mi != null and mi.mesh is ArrayMesh:
			CharMesh.store(look, mi.mesh as ArrayMesh)
	else:
		look = LookPool.take(LookPool.Mode.RANDOM)
	if look == null:
		return null
	var r := BikeRider.new()
	r.name = "Rider"
	r.vehicle = v
	r._player = pl != null
	r.body = CharBody.new()
	r.body.setup(look)
	r.add_child(r.body)
	if r._player:
		CharMesh.set_outline(r.body.skel, 1.0)
	r.body.set_ride(VehicleModels.spec(v.model)["ride"])
	if r._player:
		r._carry(pl)
	return r


func _carry(pl: Player) -> void:
	bag = preload("res://scripts/player/shoulder_bag.gd").new()
	bag.setup(body)
	if pl.carrying():
		rifle = preload("res://scripts/player/rifle_carry.gd").new()
		rifle.setup(body)
		rifle.set_state(true, Vector3.ZERO, 0.0)
		body.pose_hook = Callable()


func take_body() -> CharBody:
	var b := body
	body = null
	if b != null and is_instance_valid(b):
		b.clear_ride()
	queue_free()
	return b


func chest_position() -> Vector3:
	return body.skel.to_global(body.skel.get_bone_global_pose(CharMesh.CHEST).origin)


func _process(delta: float) -> void:
	if not is_instance_valid(vehicle) or vehicle.driver == null or not is_instance_valid(vehicle.driver):
		queue_free()
		return
	if body == null or not is_instance_valid(body):
		return
	var spd := vehicle.speed()
	if vehicle.engine_sound == "none" and absf(spd) > 0.5:
		_crank = fposmod(_crank + vehicle.rpm / 60.0 * TAU * delta, TAU)
	if vehicle.kind == "bike" and vehicle.parts:
		vehicle.parts.set_crank(_crank)
	body.ride_tick(delta, _crank, spd, vehicle.steer / maxf(vehicle.steer_max, 0.01))
	if bag:
		bag.update_pose(body, Vector3.ZERO, false, delta)
