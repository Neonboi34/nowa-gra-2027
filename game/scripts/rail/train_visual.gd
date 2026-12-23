class_name TrainVisual
extends Node3D

const MAX_FOLK := 22

var train: Train
var line: RailLine
var cars: Array[TrainCar] = []
var chime: AudioStreamPlayer3D
var warning: AudioStreamPlayer3D
var horn: AudioStreamPlayer3D
var rumble: AudioStreamPlayer3D
var cutaway := false
var night := false
var folk_count := 0
var _spot := Vector3.INF


func build(t: Train, l: RailLine, rng: RandomNumberGenerator) -> void:
	train = t
	line = l
	var count := t.car_kinds.size()
	for i in count:
		var car := TrainCar.new()
		var is_cab := t.kind != "emu" or i == 0 or i == count - 1
		var pantograph := t.kind == "emu" and i == count / 2
		car.setup(t.car_kinds[i], t.livery, (t.id + i) % 3, t.car_flip[i], is_cab, pantograph, i)
		add_child(car)
		cars.append(car)
	for pair in [["chime", TrainAudio.chime(), -2.0, 60.0], ["warning", TrainAudio.warning(), -3.0, 60.0],
			["horn", TrainAudio.horn(), 2.0, 140.0], ["rumble", TrainAudio.rumble(), -80.0, 90.0]]:
		var p := AudioStreamPlayer3D.new()
		p.stream = pair[1]
		p.volume_db = pair[2]
		p.max_distance = pair[3]
		p.unit_size = 14.0
		add_child(p)
		set(pair[0], p)
	rumble.play()
	update_pose()
	_seat_folk(rng)


func _seat_folk(rng: RandomNumberGenerator) -> void:
	for ci in cars.size():
		var car := cars[ci]
		var occ: PackedByteArray = train.car_seats[ci]
		for i in occ.size():
			if occ[i] == 1 and folk_count < MAX_FOLK:
				spawn_seated(car, i, rng)


func spawn_seated(car: TrainCar, seat_i: int, rng: RandomNumberGenerator) -> TrainFolk:
	if car.folk.has(seat_i):
		return car.folk[seat_i]
	var f := TrainFolk.make(rng)
	f.train_id = train.id
	f.car_index = car.index
	add_child(f)
	f.sit_in(car, seat_i)
	folk_count += 1
	return f


func update_pose() -> void:
	var lane := train.lane()
	var spot := Vector3(train.head, lane, train.dir)
	if spot == _spot:
		return
	_spot = spot
	for i in cars.size():
		var car := cars[i]
		var s := train.car_s(i)
		var sp := absf((car.spec["bogies"] as PackedVector3Array)[1].z)
		var front := line.lane_pos(s + sp, lane)
		var back := line.lane_pos(s - sp, lane)
		var span := front - back
		var dirv := span.normalized() if span.length_squared() > 0.0001 else line.tangent(s)
		if dirv.length_squared() < 0.0001:
			dirv = Vector3.FORWARD
		var fwd := -dirv if car.flip else dirv
		car.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), (front + back) * 0.5)


func update_state(net: RailNetwork, lights_on: bool) -> void:
	var o3 := Vector3(train.door_o.x, 0.0, train.door_o.y)
	var travel := line.tangent(train.head) * train.dir
	for car in cars:
		var right := car.global_transform.basis.x
		var amount := train.door
		var open_right := 0.0
		var open_left := 0.0
		if train.phase == Train.Phase.DWELL and o3 != Vector3.ZERO:
			var d := right.dot(o3)
			if d > 0.3:
				open_right = amount
			elif d < -0.3:
				open_left = amount
		car.set_doors([open_right, open_left])
		var fwd := -car.global_transform.basis.z
		car.set_lamps(-1.0 if fwd.dot(travel) > 0.0 else 1.0, lights_on)
		car.set_cabin_light(lights_on or cutaway)
		car.set_roof_visible(not cutaway)
	var mid := cars[cars.size() / 2].global_position
	for p in [chime, warning, horn]:
		p.global_position = mid
	rumble.global_position = mid
	rumble.volume_db = -80.0 if train.v < 0.5 else lerpf(-24.0, -6.0, clampf(train.v / 20.0, 0.0, 1.0))
	rumble.pitch_scale = 0.7 + clampf(train.v / 20.0, 0.0, 1.0) * 0.6


func play_event(kind: String) -> void:
	match kind:
		"chime_open":
			chime.play()
		"chime_close":
			warning.play()
		"horn":
			horn.play()


func car_containing(p: Vector3, margin := 0.0) -> TrainCar:
	for car in cars:
		var l := car.global_transform.affine_inverse() * p
		if absf(l.x) < 1.9 and absf(l.z) < car.half + margin and l.y > -0.5 and l.y < 5.5:
			return car
	return null
