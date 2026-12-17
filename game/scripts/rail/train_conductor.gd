class_name TrainConductor
extends Node3D

const SPEED := 1.25
const REACH := 1.25
const FLOOR := TrainMeshes.FLOOR

var body: CharBody
var system: TrainSystem
var train: Train
var car: TrainCar
var z := 0.0
var step_dir := 1.0
var pause := 0.0
var seek_t := 0.0


static func make(rng: RandomNumberGenerator, sys: TrainSystem, t: Train, c: TrainCar) -> TrainConductor:
	var k := TrainConductor.new()
	var look := CharLook.random(rng, false)
	look.jacket = Color("#1c3a6e")
	look.trousers = Color("#14203a")
	look.short_sleeves = false
	look.backpack = false
	k.body = CharBody.new()
	k.body.setup(look)
	k.add_child(k.body)
	var tag := Label3D.new()
	tag.text = "Conductor"
	tag.font = ThemeDB.fallback_font
	tag.font_size = 32
	tag.pixel_size = 0.005
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = false
	tag.shaded = false
	tag.modulate = Color("#f2d060")
	tag.position = Vector3(0.0, 2.25, 0.0)
	k.add_child(tag)
	k.system = sys
	k.train = t
	k.attach(c, (rng.randf() * 2.0 - 1.0) * 3.0)
	return k


func attach(c: TrainCar, at_z: float) -> void:
	if get_parent() != null:
		get_parent().remove_child(self)
	car = c
	c.add_child(self)
	z = at_z
	body.motion_frame = c
	_place()


func limit() -> float:
	return float((car.spec["interior_box"] as AABB).end.z) - 0.55


func _place() -> void:
	position = Vector3(0.0, FLOOR, z)
	rotation = Vector3(0.0, atan2(0.0, -step_dir), 0.0)


func world_flat() -> Vector2:
	var p := global_position
	return Vector2(p.x, p.z)


func update(delta: float, target_car: TrainCar, target_z: float, seeking: bool) -> void:
	if not is_instance_valid(car):
		return
	if train.phase != Train.Phase.RUN and not seeking:
		return
	if pause > 0.0:
		pause -= delta
		return
	if seeking and target_car == car:
		var dz := target_z - z
		if absf(dz) < REACH:
			return
		step_dir = signf(dz)
	z += step_dir * SPEED * delta
	var lim := limit()
	if absf(z) > lim:
		var nxt := system.neighbour_car(train, car, signf(z))
		if nxt != null and (not seeking or target_car != car):
			var probe := car.global_transform * Vector3(0.0, FLOOR, signf(z) * (car.half + 1.5))
			var nl := nxt.global_transform.affine_inverse() * probe
			var nlim := float((nxt.spec["interior_box"] as AABB).end.z) - 0.55
			attach(nxt, clampf(nl.z, -nlim, nlim))
			step_dir = -signf(z) if absf(z) > 0.01 else step_dir
			return
		z = clampf(z, -lim, lim)
		step_dir = -step_dir
		pause = 2.5
	_place()
