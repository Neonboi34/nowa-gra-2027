class_name StreetPlay
extends Node3D

const MAX_ACTORS := 12
const ACTOR_RANGE := 55.0
const HOURS := {"guest": Vector2(16.0, 23.0), "chess": Vector2(10.0, 19.0), "busker": Vector2(11.0, 21.5), "keeper": Vector2(8.0, 18.6), "courier": Vector2(7.0, 16.0)}
const RATE := 22050
const VOICES := 6

class Actor:
	var spot: Dictionary
	var root: Node3D
	var body: CharBody
	var t := 0.0
	var next := 0.0

var life: StreetLife
var actors: Dictionary = {}
var played: Dictionary = {}
var flying: Array = []
var caught: Array = []

var _rng := RandomNumberGenerator.new()
var _sounds: Dictionary = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _actor_t := 0.0
var _toy_t := 0.0
var _tune_t := 0.0
var _cloth_mats: Dictionary = {}
var _plain_mats: Dictionary = {}
var _fruit: SphereMesh
var _drop_mesh: BoxMesh


func setup(owner_life: StreetLife) -> void:
	add_to_group("street_play")
	life = owner_life
	_rng.randomize()
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.bus = Settings.AMBIENT_BUS
		v.max_distance = 45.0
		v.unit_size = 5.0
		add_child(v)
		_voices.append(v)
	for id: String in ["bell", "can", "splash", "rattle", "shout", "coin", "note"]:
		_sounds[id] = _synth(id)


func _synth(id: String) -> AudioStreamWAV:
	var dur: float = {"bell": 0.7, "can": 0.18, "splash": 0.4, "rattle": 0.35, "shout": 0.55, "coin": 0.3, "note": 0.5}[id]
	var n := int(dur * RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var lp := 0.0
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for i in n:
		var t := float(i) / RATE
		var u := float(i) / n
		var noise := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match id:
			"bell":
				v = (sin(TAU * 2090.0 * t) + 0.6 * sin(TAU * 2660.0 * t)) * exp(-fmod(t, 0.16) * 22.0) * (1.0 if t < 0.32 else exp(-(t - 0.32) * 12.0)) * 0.45
			"can":
				v = (sin(TAU * 1150.0 * t) * 0.5 + sin(TAU * 1730.0 * t) * 0.3 + noise * 0.4) * exp(-t * 26.0)
			"splash":
				lp += (noise - lp) * (0.5 - 0.35 * u)
				v = lp * sin(u * PI) * (1.0 - u)
			"rattle":
				v = noise * exp(-fmod(t, 0.07) * 90.0) * 0.6 + sin(TAU * 320.0 * t) * exp(-fmod(t, 0.07) * 60.0) * 0.3
			"shout":
				phase += TAU * (210.0 - 70.0 * u) / RATE
				for h in range(1, 7):
					v += sin(phase * h) / h * (1.0 if h < 3 else 0.7 if h < 5 else 0.3)
				v *= sin(minf(u * 1.4, 1.0) * PI) * 0.5
			"coin":
				v = (sin(TAU * 3100.0 * t) + sin(TAU * 4150.0 * t)) * exp(-t * 14.0) * 0.3
			"note":
				phase += TAU * 220.0 / RATE
				v = (sin(phase) + 0.45 * sin(phase * 2.0) + 0.2 * sin(phase * 3.0)) * exp(-t * 6.0) * 0.45
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav


func sound(id: String, at: Vector3, pitch := 1.0, volume := -8.0) -> void:
	played[id] = int(played.get(id, 0)) + 1
	for v in _voices:
		if not v.playing:
			v.stream = _sounds[id]
			v.global_position = at
			v.pitch_scale = pitch
			v.volume_db = volume
			v.play()
			return


func _part(parent: Node3D, id: StringName, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = LifeMeshes.get_mesh(id)
	mi.position = at
	mi.visibility_range_end = StreetLife.RANGE
	parent.add_child(mi)
	return mi


func _loose(c: StreetLife.Cell, id: StringName, at: Vector3, radius: float, mass: float) -> RigidBody3D:
	var plate := StaticBody3D.new()
	plate.collision_layer = WindProps.PLATE_LAYER
	plate.collision_mask = 0
	var ps := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 0.4, 8.0)
	ps.shape = box
	plate.add_child(ps)
	c.root.add_child(plate)
	plate.global_position = at + Vector3(0.0, -0.2, 0.0)
	var b := RigidBody3D.new()
	b.collision_layer = WindProps.PROP_LAYER
	b.collision_mask = WindProps.PLATE_LAYER | WindProps.PROP_LAYER | 1
	b.mass = mass
	b.angular_damp = 1.2
	b.linear_damp = 0.5
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	cs.shape = s
	b.add_child(cs)
	_part(b, id, Vector3.ZERO)
	c.root.add_child(b)
	b.global_position = at + Vector3(0.0, radius + 0.02, 0.0)
	return b


func add_stand(c: StreetLife.Cell, xf: Transform3D, goods: StringName) -> void:
	var root := Node3D.new()
	c.root.add_child(root)
	root.global_transform = xf
	_part(root, &"stand_table", Vector3.ZERO)
	var wares := _part(root, goods, Vector3.ZERO)
	var shape := life.solid(c, xf.origin, Vector3(1.8, 0.75, 0.6), xf.basis.get_euler().y)
	c.toys.append({"kind": "stand", "pos": Vector2(xf.origin.x, xf.origin.z), "radius": 1.25, "node": root, "wares": wares, "down": false, "shape": shape})


func _cloth_material(colour: Color) -> ShaderMaterial:
	if not _cloth_mats.has(colour):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/cloth_wind.gdshader")
		mat.set_shader_parameter("tint", colour)
		mat.set_shader_parameter("pin_y", 1.9)
		mat.set_shader_parameter("span", 0.75)
		mat.set_shader_parameter("strength", 2.5)
		mat.set_shader_parameter("roughness_v", 0.9)
		_cloth_mats[colour] = mat
	return _cloth_mats[colour]


func add_line(c: StreetLife.Cell, a: Vector2, b: Vector2, rng: RandomNumberGenerator) -> void:
	var dir := a.direction_to(b)
	var across := Vector3(dir.x, 0.0, dir.y)
	var basis := Basis(across, Vector3.UP, across.cross(Vector3.UP))
	var mid := StreetLife.ground((a + b) * 0.5, 2.05)
	for p: Vector2 in [a, b]:
		var post := _part(c.root, &"tpost", Vector3.ZERO)
		post.global_transform = Transform3D(basis, StreetLife.ground(p))
	var rope := _part(c.root, &"rope", Vector3.ZERO)
	rope.global_transform = Transform3D(basis.scaled_local(Vector3(a.distance_to(b), 1.0, 1.0)), mid)
	var cloths: Array = []
	var d := 0.5
	while d < a.distance_to(b) - 0.4:
		var cloth := _part(c.root, StreetLife.CLOTH_IDS[rng.randi() % StreetLife.CLOTH_IDS.size()], Vector3.ZERO)
		cloth.material_override = _cloth_material(StreetLife.CLOTHS[rng.randi() % StreetLife.CLOTHS.size()])
		cloth.global_transform = Transform3D(basis, StreetLife.ground(a + dir * d, 2.05 - 1.9))
		cloths.append(cloth)
		d += rng.randf_range(0.8, 1.1)
	c.lines.append({"a": a, "b": b, "cloths": cloths})


func fill_cell(c: StreetLife.Cell, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var town := life.pedestrians != null and life.pedestrians.net_ok and not life.pedestrians.net.nearest(rect.get_center(), 30.0).is_empty()
	if not town:
		return
	var net := life.pedestrians.net
	for attempt in 14:
		var p := rect.position + Vector2(rng.randf_range(3.0, rect.size.x - 3.0), rng.randf_range(3.0, rect.size.y - 3.0))
		var hit := net.nearest(p, 10.0)
		if hit.is_empty():
			continue
		var at: Vector2 = hit[2] + Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.9, 0.9))
		if Sight.inside_building(at) or life.pedestrians.on_road(at) or c.toys.size() > 7:
			continue
		var roll := rng.randf()
		if roll < 0.05:
			var ball := roll < 0.012
			var body := _loose(c, &"ball" if ball else &"can", StreetLife.ground(at), 0.18 if ball else 0.09, 0.5 if ball else 0.25)
			c.toys.append({"kind": "kick", "pos": at, "radius": 1.0, "node": body, "speed": 0.0, "pitch": 0.55 if ball else 1.0})
		elif roll < 0.075:
			c.toys.append({"kind": "coin", "pos": at, "radius": 7.0, "done": false})


func drop_cell(c: StreetLife.Cell) -> void:
	for spot: Dictionary in c.actors:
		var key: int = spot.get("id", 0)
		if actors.has(key):
			(actors[key] as Actor).root.queue_free()
			actors.erase(key)


func _open(spot: Dictionary) -> bool:
	var w: Vector2 = HOURS[spot["kind"]]
	return Atmosphere.hour >= w.x and Atmosphere.hour < w.y and Atmosphere.rain < 0.4


func _spawn(spot: Dictionary) -> Actor:
	var a := Actor.new()
	a.spot = spot
	a.root = Node3D.new()
	add_child(a.root)
	a.root.global_position = spot["pos"]
	a.root.rotation.y = spot["yaw"]
	a.body = CharBody.new()
	var look: CharLook = LookPool.take(LookPool.Mode.RANDOM)
	a.body.setup(look if look != null else CharLook.random(_rng))
	a.root.add_child(a.body)
	var kind: String = spot["kind"]
	if kind == "busker":
		var guitar := _part(a.root, &"guitar", Vector3(0.0, 1.45, -0.33))
		guitar.rotation = Vector3(0.0, 0.0, 0.45)
		guitar.scale = Vector3.ONE * 1.2
	elif kind == "courier":
		var truck := _part(a.root, &"handtruck", Vector3(0.0, 0.0, -0.75))
		truck.scale = Vector3.ONE * 1.25
	a.next = _rng.randf_range(0.5, 3.0)
	return a


func _refresh_actors(at: Vector3) -> void:
	var spots: Array = []
	for c: StreetLife.Cell in life.cells.values():
		for spot: Dictionary in c.actors:
			if not spot.has("gone") and _open(spot) and (spot["pos"] as Vector3).distance_to(at) < ACTOR_RANGE:
				spots.append(spot)
	spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector3).distance_squared_to(at) < (b["pos"] as Vector3).distance_squared_to(at))
	spots.resize(mini(spots.size(), MAX_ACTORS))
	var keep := {}
	var made := false
	for spot: Dictionary in spots:
		if not spot.has("id"):
			spot["id"] = hash([spot["kind"], spot["pos"]])
		var key: int = spot["id"]
		if actors.has(key):
			keep[key] = actors[key]
		elif not made:
			keep[key] = _spawn(spot)
			made = true
	for key: int in actors:
		if not keep.has(key):
			(actors[key] as Actor).root.queue_free()
	actors = keep


func _hittable(_a: Actor) -> bool:
	return Combat.inst != null and Combat.inst.pedestrians != null


func actor_on_ray(a: Vector3, b: Vector3, max_t: float, check_height: bool) -> Actor:
	var a2 := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - a2
	var l2 := ab.length_squared()
	if l2 < 0.01:
		return null
	var best: Actor = null
	var best_t := max_t
	for actor: Actor in actors.values():
		if not _hittable(actor):
			continue
		var at := actor.root.global_position
		var p := Vector2(at.x, at.z) - a2
		var t := p.dot(ab) / l2
		if t <= 0.0 or t >= best_t or (p - ab * t).length() >= 0.42:
			continue
		var height := lerpf(a.y, b.y, t) - at.y
		var seated: bool = actor.spot["kind"] in ["guest", "chess"]
		if check_height and (height < 0.0 or height > (1.4 if seated else 1.85) * CharLook.VIS):
			continue
		best_t = t
		best = actor
	return best


func actors_in_front(from: Vector2, forward: Vector2, reach: float) -> Array:
	var found: Array = []
	for actor: Actor in actors.values():
		var rel := Vector2(actor.root.global_position.x, actor.root.global_position.z) - from
		var dist := rel.length()
		if _hittable(actor) and dist <= reach and (dist <= 0.3 or rel.normalized().dot(forward) >= 0.45):
			found.append(actor)
	return found


func scare(at: Vector3, radius: float) -> void:
	for actor: Actor in actors.values():
		if _hittable(actor) and actor.root.global_position.distance_to(at) < radius:
			turn_loose(actor, Vector2(at.x, at.z))


func turn_loose(a: Actor, threat: Vector2) -> Pedestrian:
	var at := a.root.global_position
	var yaw := a.root.global_rotation.y
	a.spot["gone"] = true
	actors.erase(int(a.spot["id"]))
	var body := a.body
	a.root.remove_child(body)
	a.root.queue_free()
	body.transform = Transform3D.IDENTITY
	body.stop_gesture()
	body.clear_look()
	var ped := Combat.inst.pedestrians.spawn_loose(Vector2(at.x, at.z), threat, body)
	CarOccupants.hand_over(ped, body)
	ped.rotation.y = yaw
	return ped


func _step_actor(a: Actor, delta: float) -> void:
	a.t += delta
	a.next -= delta
	var kind: String = a.spot["kind"]
	match kind:
		"courier":
			var from: Vector3 = a.spot["pos"]
			var to: Vector3 = a.spot["to"]
			var span := maxf(from.distance_to(to), 0.5)
			var leg := span / 1.1 + 2.5
			var phase := fmod(a.t, leg * 2.0)
			var back := phase >= leg
			var u := clampf(fmod(phase, leg) / (span / 1.1), 0.0, 1.0)
			var p := from.lerp(to, 1.0 - u if back else u)
			p.y = WorldChunk.ground_height(p.x, p.z)
			a.root.global_position = p
			var dir := Vector2(to.x - from.x, to.z - from.z) * (-1.0 if back else 1.0)
			a.root.rotation.y = lerp_angle(a.root.rotation.y, StreetLife.yaw_to(dir), minf(1.0, delta * 6.0))
		"busker":
			if a.next <= 0.0:
				a.next = _rng.randf_range(2.0, 4.0)
				a.body.play(CharBody.Gesture.NOD, 1.2)
		"keeper":
			if a.next <= 0.0:
				a.next = _rng.randf_range(3.0, 9.0)
				a.body.play([CharBody.Gesture.LOOK_AROUND, CharBody.Gesture.HANDS_HIPS, CharBody.Gesture.WAVE][_rng.randi() % 3], 2.0)
		_:
			if a.body.gesture() != CharBody.Gesture.SIT:
				a.body.hold(CharBody.Gesture.SIT)
			if a.next <= 0.0:
				a.next = _rng.randf_range(2.0, 5.0)
				var front := a.root.global_position - a.root.global_basis.z * 1.0
				a.body.look_at_point(front + Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.7, 1.6), 0.0), 1.8)


func _process(delta: float) -> void:
	if life == null or not life.enabled or life.player == null or not is_instance_valid(life.player):
		return
	var at := life.player.global_position
	_actor_t -= delta
	if _actor_t <= 0.0:
		_actor_t = 0.25
		_refresh_actors(at)
	var busking := Vector3.INF
	for a: Actor in actors.values():
		_step_actor(a, delta)
		if a.spot["kind"] == "busker" and a.root.global_position.distance_to(at) < 35.0:
			busking = a.root.global_position
	_tune_t -= delta
	if busking != Vector3.INF and _tune_t <= 0.0:
		_tune_t = [0.28, 0.28, 0.56, 0.84][_rng.randi() % 4]
		sound("note", busking, [1.0, 1.122, 1.335, 1.498, 1.682, 2.0][_rng.randi() % 6], -10.0)
	_toy_t -= delta
	if _toy_t <= 0.0:
		_toy_t = 0.1
		_step_toys(at)
	_step_flying(delta)
	_step_caught(delta)


func _step_toys(at: Vector3) -> void:
	var here := Vector2(at.x, at.z)
	var walker := life.player as CharacterBody3D
	var speed := Vector2(walker.velocity.x, walker.velocity.z).length() if walker != null and walker.visible else 0.0
	var cars: Array = []
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as RigidBody3D
		if v != null and v.linear_velocity.length_squared() > 6.0 and v.global_position.distance_squared_to(at) < 3600.0:
			cars.append(v)
	_run_over(cars)
	var now := Time.get_ticks_msec() * 0.001
	for c: StreetLife.Cell in life.cells.values():
		for toy: Dictionary in c.toys:
			_toy(toy, here, speed, cars, now)
		for line: Dictionary in c.lines:
			_line(line, cars)


static func _reaches(car: Vehicle, at: Vector2, pad: float) -> bool:
	var local := car.global_transform.affine_inverse() * Vector3(at.x, car.global_position.y, at.y)
	return absf(local.x) < car.width * 0.5 + minf(pad, 0.9) and absf(local.z) < car.length * 0.5 + pad


func _run_over(cars: Array) -> void:
	if cars.is_empty() or Combat.inst == null or Combat.inst.pedestrians == null:
		return
	for actor: Actor in actors.values():
		var at := actor.root.global_position
		for v: RigidBody3D in cars:
			var car := v as Vehicle
			if car == null or absf(car.global_position.y - at.y) > 2.5 or not _reaches(car, Vector2(at.x, at.z), 0.3):
				continue
			var ped := turn_loose(actor, Vector2(car.global_position.x, car.global_position.z))
			if ped != null:
				Combat.inst.pedestrians._hit(ped, car, Vector2(car.linear_velocity.x, car.linear_velocity.z))
			break


func _toy(toy: Dictionary, here: Vector2, speed: float, cars: Array, now: float) -> void:
	var pos: Vector2 = toy["pos"]
	var radius: float = toy["radius"]
	var near := pos.distance_to(here) < radius
	var ready := now > float(toy.get("cool", 0.0))
	match String(toy["kind"]):
		"kick":
			var body: RigidBody3D = toy["node"]
			var v := body.linear_velocity.length()
			if v > 1.0 and v > float(toy["speed"]) + 0.8 and ready:
				sound("can", body.global_position, float(toy["pitch"]) * _rng.randf_range(0.9, 1.1))
				toy["cool"] = now + 0.25
			toy["speed"] = v
		"bell":
			if near and speed > 1.0 and ready:
				sound("bell", StreetLife.ground(pos, 1.0), _rng.randf_range(0.95, 1.08), -12.0)
				toy["cool"] = now + 4.0
		"mailbox":
			if near and speed > 0.5 and ready:
				sound("rattle", StreetLife.ground(pos, 1.0), _rng.randf_range(0.9, 1.1))
				toy["cool"] = now + 3.0
		"puddle":
			if not ready:
				return
			var wet := near and speed > 1.5
			for v: RigidBody3D in cars:
				wet = wet or Vector2(v.global_position.x, v.global_position.z).distance_to(pos) < radius + 0.8
			if wet:
				_splash(StreetLife.ground(pos, 0.1))
				toy["cool"] = now + 0.6
		"coin":
			if near and not toy["done"] and Pickups.inst != null:
				toy["done"] = true
				Pickups.inst.drop_cash(StreetLife.ground(pos), _rng.randi_range(1, 3))
		"stand":
			if toy["down"]:
				return
			(toy["wares"] as MeshInstance3D).visible = Atmosphere.hour >= 8.0 and Atmosphere.hour < 18.6
			var from := Vector2.INF
			var mine := false
			if near and speed > 4.2:
				from = here
				mine = true
			for v: RigidBody3D in cars:
				var car := v as Vehicle
				if car != null and _reaches(car, pos, 0.6 + car.linear_velocity.length() * 0.13):
					from = Vector2(car.global_position.x, car.global_position.z)
					mine = mine or car.driver is Player
			if from != Vector2.INF:
				knock_stand(toy, from, mine)


func knock_stand(toy: Dictionary, from: Vector2, mine := true) -> void:
	toy["down"] = true
	var shape: Variant = toy.get("shape")
	if is_instance_valid(shape):
		(shape as CollisionShape3D).set_deferred("disabled", true)
	var node: Node3D = toy["node"]
	var at := node.global_position
	var away := (Vector2(at.x, at.z) - from).normalized()
	var axis := Vector3(away.y, 0.0, -away.x).normalized()
	var start := node.global_transform
	var tween := node.create_tween()
	tween.tween_method(func(a: float) -> void:
		node.global_transform = Transform3D(Basis(axis, a) * start.basis, start.origin + Vector3(0.0, sin(a) * 0.25, 0.0)), 0.0, 1.45, 0.35)
	(toy["wares"] as MeshInstance3D).visible = false
	if _fruit == null:
		_fruit = SphereMesh.new()
		_fruit.radius = 0.07
		_fruit.height = 0.14
		_fruit.radial_segments = 6
		_fruit.rings = 3
	for i in 10:
		var mi := MeshInstance3D.new()
		mi.mesh = _fruit
		mi.material_override = _plain(StreetLife.PAINTS[i % StreetLife.PAINTS.size()])
		add_child(mi)
		mi.global_position = at + Vector3(_rng.randf_range(-0.7, 0.7), 0.85, _rng.randf_range(-0.2, 0.2))
		var push := Vector3(away.x, 0.0, away.y) * _rng.randf_range(0.8, 2.6)
		flying.append({"node": mi, "vel": push + Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(1.0, 2.8), _rng.randf_range(-1.2, 1.2)), "life": 12.0})
	sound("shout", at + Vector3(0.0, 2.0, 0.0), _rng.randf_range(0.85, 1.15), -2.0)
	for a: Actor in actors.values():
		if a.spot["kind"] == "keeper" and a.root.global_position.distance_to(at) < 3.0:
			a.body.play(CharBody.Gesture.FIST, 3.0)
			a.next = 5.0
	if mine:
		Wanted.crime_at(0.25, at)


func _plain(colour: Color) -> StandardMaterial3D:
	if not _plain_mats.has(colour):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		_plain_mats[colour] = m
	return _plain_mats[colour]


func _line(line: Dictionary, cars: Array) -> void:
	var cloths: Array = line["cloths"]
	if cloths.is_empty():
		return
	for v: RigidBody3D in cars:
		var p := Vector2(v.global_position.x, v.global_position.z)
		for i in cloths.size():
			var cloth: MeshInstance3D = cloths[i]
			if Vector2(cloth.global_position.x, cloth.global_position.z).distance_to(p) < 1.6:
				cloths.remove_at(i)
				var keep := cloth.global_transform
				cloth.get_parent().remove_child(cloth)
				add_child(cloth)
				cloth.global_transform = keep
				caught.append({"node": cloth, "car": v, "life": 6.0})
				sound("rattle", cloth.global_position, 0.6, -10.0)
				return


func _splash(at: Vector3) -> void:
	sound("splash", at, _rng.randf_range(0.9, 1.15), -10.0)
	if _drop_mesh == null:
		_drop_mesh = BoxMesh.new()
		_drop_mesh.size = Vector3(0.05, 0.08, 0.05)
	for i in 8:
		var mi := MeshInstance3D.new()
		mi.mesh = _drop_mesh
		mi.material_override = _plain(Color(0.7, 0.8, 0.9))
		add_child(mi)
		mi.global_position = at
		var a := i * TAU / 8.0
		flying.append({"node": mi, "vel": Vector3(cos(a) * 1.2, _rng.randf_range(1.6, 2.8), sin(a) * 1.2), "life": 0.6})


func _step_flying(delta: float) -> void:
	for i in range(flying.size() - 1, -1, -1):
		var f: Dictionary = flying[i]
		var node: Node3D = f["node"]
		f["life"] = float(f["life"]) - delta
		if float(f["life"]) <= 0.0:
			node.queue_free()
			flying.remove_at(i)
			continue
		var vel: Vector3 = f["vel"]
		vel.y -= 9.8 * delta
		var p := node.global_position + vel * delta
		var floor_y := WorldChunk.ground_height(p.x, p.z) + 0.07
		if p.y < floor_y:
			p.y = floor_y
			vel = Vector3(vel.x * 0.6, -vel.y * 0.3, vel.z * 0.6)
		f["vel"] = vel
		node.global_position = p


func _step_caught(delta: float) -> void:
	for i in range(caught.size() - 1, -1, -1):
		var f: Dictionary = caught[i]
		var cloth: MeshInstance3D = f["node"]
		f["life"] = float(f["life"]) - delta
		if float(f["life"]) <= 0.0 or not is_instance_valid(f["car"]):
			cloth.queue_free()
			caught.remove_at(i)
			continue
		var car: RigidBody3D = f["car"]
		var roof := car.global_position + Vector3(0.0, 1.75, 0.0)
		cloth.global_transform = Transform3D(car.global_basis.orthonormalized() * Basis(Vector3.RIGHT, 1.35), roof) * Transform3D(Basis.IDENTITY, Vector3(0.0, -1.55, 0.0))
