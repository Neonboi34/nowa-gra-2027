class_name TrainFolk
extends Node3D

enum Mode { STAND, WALK, SEATED, GONE }

const SEAT_DROP := 0.2

var body: CharBody
var mode := Mode.STAND
var path: Array[Vector3] = []
var speed := 1.4
var car: TrainCar
var seat_index := -1
var on_arrive: Callable = Callable()
var fade_out := false
var train_id := -1
var car_index := -1
var wait_station := -1
var face_yaw := 0.0
var blocked := false


static func make(rng: RandomNumberGenerator) -> TrainFolk:
	var f := TrainFolk.new()
	var look: CharLook = LookPool.take(LookPool.Mode.RANDOM)
	f.body = CharBody.new()
	f.body.setup(look if look != null else CharLook.random(rng))
	f.add_child(f.body)
	f.speed = 1.15 + rng.randf() * 0.5
	return f


func stand_at(p: Vector3, yaw: float) -> void:
	mode = Mode.STAND
	global_position = p
	rotation.y = yaw


func walk_path(points: Array[Vector3], arrive: Callable = Callable()) -> void:
	path = points.duplicate()
	on_arrive = arrive
	mode = Mode.WALK


func sit_in(target: TrainCar, seat_i: int) -> void:
	car = target
	seat_index = seat_i
	mode = Mode.SEATED
	if get_parent() != null:
		get_parent().remove_child(self)
	target.add_child(self)
	var seat: Dictionary = (target.spec["seats"] as Array)[seat_i]
	var sp: Vector3 = seat["position"]
	var f: Vector3 = seat["facing"]
	position = Vector3(sp.x, TrainMeshes.FLOOR + SEAT_DROP, sp.z)
	rotation = Vector3(0.0, atan2(-f.x, -f.z), 0.0)
	body.motion_frame = target
	body.hold(CharBody.Gesture.SIT)
	target.folk[seat_i] = self


func remaining() -> float:
	if path.is_empty():
		return 0.0
	var d := Vector2(path[0].x - global_position.x, path[0].z - global_position.z).length()
	for i in range(1, path.size()):
		d += Vector2(path[i].x - path[i - 1].x, path[i].z - path[i - 1].z).length()
	return d


func release_seat() -> void:
	if car != null and is_instance_valid(car):
		car.folk.erase(seat_index)
	car = null
	if body != null:
		body.motion_frame = null
		body.stop_gesture(CharBody.Gesture.SIT)


func _physics_process(delta: float) -> void:
	if mode != Mode.WALK:
		if mode == Mode.STAND:
			global_position.y = WorldChunk.ground_height(global_position.x, global_position.z)
		return
	if path.is_empty():
		mode = Mode.STAND
		if on_arrive.is_valid():
			on_arrive.call(self)
		return
	if blocked:
		return
	var target := path[0]
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var step := speed * delta
	if flat.length() <= step:
		global_position = Vector3(target.x, global_position.y, target.z)
		path.pop_front()
	else:
		var dir := flat.normalized()
		global_position += dir * step
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-9.0 * delta))
	var gy := WorldChunk.ground_height(global_position.x, global_position.z)
	var y_goal := target.y if target.y - gy > 0.25 else gy
	global_position.y = lerpf(global_position.y, y_goal, 1.0 - exp(-14.0 * delta))
