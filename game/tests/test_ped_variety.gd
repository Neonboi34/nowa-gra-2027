extends SceneTree

const TOWN := Vector2(400.0, 400.0)
const PHYSICS_HZ := 120
const FAR := Vector2(12800.0, 12800.0)

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: float) -> void:
	for i in int(seconds * PHYSICS_HZ):
		await physics_frame


func _walk_edge(net: PedNetwork) -> int:
	for ei in net.e_a.size():
		if net.e_kind[ei] != PedNetwork.SIDEWALK or net.e_len[ei] < 100.0 or net.e_pts[ei].size() != 2:
			continue
		var mid := net.e_pts[ei][0].lerp(net.e_pts[ei][1], 0.5)
		if mid.distance_to(TOWN) < 160.0:
			return ei
	return -1


func _make(manager: PedestrianManager, line: PackedVector2Array, kind: int, end_node: int, value: int) -> Pedestrian:
	var ped := Pedestrian.new()
	ped.manager = manager
	manager.add_child(ped)
	ped.global_position = Terrain.at2(line[0])
	ped._snap_feet(0.0)
	ped.reseed(value)
	ped.speed = 1.3
	ped.start_lead(line, kind, end_node)
	manager.peds.append(ped)
	return ped


func _clear(manager: PedestrianManager) -> void:
	for p in manager.peds:
		if is_instance_valid(p):
			p.queue_free()
	manager.peds.clear()


func _empty_streets(scene: Node) -> void:
	var traffic: TrafficManager = scene.get("traffic")
	var parking: ParkingManager = scene.get("parking")
	traffic.enabled = false
	parking.process_mode = Node.PROCESS_MODE_DISABLED
	for v in Vehicle.all.duplicate():
		if v.driver is TrafficDriver:
			traffic.release_all(v.driver)
		elif v.driver != null:
			continue
		v.queue_free()
	traffic.cars.clear()
	parking.cars.clear()
	await _settle(0.2)


func _lateral(p: Vector2, a: Vector2, b: Vector2) -> float:
	var d := (b - a).normalized()
	return (p - a).dot(Vector2(-d.y, d.x))


func _lanes(manager: PedestrianManager, ei: int) -> void:
	var net := manager.net
	var a := net.e_pts[ei][0]
	var b := net.e_pts[ei][1]
	var dir := (b - a).normalized()
	var peds: Array[Pedestrian] = []
	for i in 8:
		var start := a + dir * (6.0 + i * 3.0)
		peds.append(_make(manager, PackedVector2Array([start, b]), PedNetwork.SIDEWALK, net.e_b[ei], 1000 + i * 17))
	var sums: Array[float] = []
	var counts: Array[int] = []
	var worst := 0.0
	var bad := 0
	for i in 8:
		sums.append(0.0)
		counts.append(0)
	for f in 22 * PHYSICS_HZ:
		await physics_frame
		for i in 8:
			var ped := peds[i]
			if not is_instance_valid(ped):
				continue
			var p := ped.pos2()
			if manager.on_road(p) or Sight.inside_building(p):
				bad += 1
			if f > 6 * PHYSICS_HZ and f % 12 == 0:
				var l := _lateral(p, a, b)
				sums[i] += l
				counts[i] += 1
				worst = maxf(worst, absf(l))
	var lo := INF
	var hi := -INF
	for i in 8:
		if counts[i] > 0:
			var mean := sums[i] / counts[i]
			lo = minf(lo, mean)
			hi = maxf(hi, mean)
	var cap := net.e_w[ei] * 0.5
	print("lane spread %.2f m (mean offsets %.2f .. %.2f), worst |offset| %.2f, half width %.2f" % [hi - lo, lo, hi, worst, cap])
	_check(hi - lo >= 0.35, "pedestrians with different seeds walk at different lateral offsets")
	_check(worst <= cap + 0.1, "lateral offsets stay inside the walkable width")
	_check(bad == 0, "no pedestrian steps onto the road or into a building (%d bad frames)" % bad)
	_clear(manager)


func _head_on(manager: PedestrianManager, ei: int) -> void:
	var net := manager.net
	var a := net.e_pts[ei][0] + (net.e_pts[ei][1] - net.e_pts[ei][0]).normalized() * 10.0
	var b := net.e_pts[ei][1]
	var end_a := a + (b - a).normalized() * 50.0
	var one := _make(manager, PackedVector2Array([a, end_a]), PedNetwork.SIDEWALK, net.e_b[ei], 7)
	var two := _make(manager, PackedVector2Array([end_a, a]), PedNetwork.SIDEWALK, net.e_a[ei], 9)
	for p: Pedestrian in [one, two]:
		p.lane_pref = 0.0
		p._lane_amp = 0.0
	var closest := INF
	var line_worst := 0.0
	var done_one := false
	var done_two := false
	for f in 90 * PHYSICS_HZ:
		await physics_frame
		if not is_instance_valid(one) or not is_instance_valid(two):
			break
		if not (done_one and done_two):
			closest = minf(closest, one.pos2().distance_to(two.pos2()))
		if not done_one:
			line_worst = maxf(line_worst, absf(_lateral(one.pos2(), a, end_a)))
			done_one = one.pos2().distance_to(end_a) < 1.0
		if not done_two:
			line_worst = maxf(line_worst, absf(_lateral(two.pos2(), a, end_a)))
			done_two = two.pos2().distance_to(a) < 1.0
		if done_one and done_two:
			print("head-on finished after %.1f s" % (float(f) / PHYSICS_HZ))
			break
	var ok_end := done_one and done_two
	if not ok_end and is_instance_valid(one) and is_instance_valid(two):
		print("head-on ends %.1f %.1f  vel %.2f %.2f" % [one.pos2().distance_to(end_a), two.pos2().distance_to(a), one._vel_s, two._vel_s])
	print("head-on closest %.2f m, worst lateral %.2f m" % [closest, line_worst])
	_check(closest >= 0.45, "two pedestrians meeting head on keep their distance")
	_check(ok_end, "both pedestrians reach the far end of their route")
	_check(line_worst <= 1.3, "avoidance keeps them on the walkway")
	_clear(manager)


func _pair(manager: PedestrianManager, ei: int) -> void:
	var net := manager.net
	var a := net.e_pts[ei][0] + (net.e_pts[ei][1] - net.e_pts[ei][0]).normalized() * 12.0
	var b := net.e_pts[ei][1]
	var lead := _make(manager, PackedVector2Array([a, b]), PedNetwork.SIDEWALK, net.e_b[ei], 31)
	var mate := _make(manager, PackedVector2Array([a - (b - a).normalized() * 0.9, b]), PedNetwork.SIDEWALK, net.e_b[ei], 47)
	mate._speed_k = lead._speed_k * 1.2
	lead.buddy = mate
	mate.leader = lead
	var worst := 0.0
	var paired := true
	for f in 24 * PHYSICS_HZ:
		await physics_frame
		if mate.leader == null:
			paired = false
		if f > 4 * PHYSICS_HZ:
			worst = maxf(worst, lead.pos2().distance_to(mate.pos2()))
	print("pair worst separation %.2f m" % worst)
	_check(paired and worst < 3.5, "a walking pair stays together at a shared pace")
	_clear(manager)


func _building_ring() -> PackedVector2Array:
	return PackedVector2Array([FAR + Vector2(0, 0), FAR + Vector2(10, 0), FAR + Vector2(10, 6), FAR + Vector2(0, 6)])


func _register_building() -> void:
	var key := Vector2i(floori(FAR.x / Sight.CHUNK), floori(FAR.y / Sight.CHUNK))
	var org := Vector2(key.x * Sight.CHUNK, key.y * Sight.CHUNK)
	var flat: Array = []
	for p in _building_ring():
		flat.append(p.x - org.x)
		flat.append(p.y - org.y)
	var index := Sight.build_index([{"r": flat, "h": 6.0}], [org.x, org.y])
	Sight.register(key, 424242, index)


func _add_box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	body.global_position = at
	return body


func _dog(scene: Node) -> void:
	var ym: YardAnimalManager = scene.get("yard_animals")
	ym.enabled = false
	_register_building()
	_add_box(Vector3(10.0, 3.0, 6.0), Vector3(FAR.x + 5.0, 1.5, FAR.y + 3.0))
	var fence_at := FAR + Vector2(20.0, 0.0)
	_add_box(Vector3(0.3, 1.2, 12.0), Vector3(fence_at.x, 0.6, fence_at.y))
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var inside := 0
	var steps := 0
	for case in 2:
		ym._animals.clear()
		ym._known.clear()
		var home := FAR + (Vector2(-3.0, 3.0) if case == 0 else Vector2(17.0, 0.0))
		ym._spawn_dog(Vector2i(case, 1), home, 0.0, true)
		if ym._animals.is_empty():
			_check(false, "dog %d spawned" % case)
			continue
		var a: YardAnimalManager.Animal = ym._animals[0]
		a.radius = 6.0
		a.chain = false
		for i in 1500:
			ym._space = root.get_world_3d().direct_space_state
			if i % 90 == 0:
				var ang := rng.randf() * TAU
				a.tgt = Vector2(a.home.x, a.home.y) + Vector2.from_angle(ang) * 9.0
				a.goal = a.tgt
				a.state = YardAnimalManager.State.WALK
				a.want = 4.0
				a.timer = 3.0
				a.lie = 0.0
			ym._update(a, 1.0 / 60.0, FAR + Vector2(100.0, 100.0))
			var p := Vector2(a.pos.x, a.pos.z)
			steps += 1
			if Sight.inside_building(p) or absf(p.x - fence_at.x) < 0.12 and absf(p.y - fence_at.y) < 6.0:
				inside += 1
			if i % 4 == 0:
				await physics_frame
	_check(inside == 0, "dogs never end a step inside a building or fence over %d steps (%d violations)" % [steps, inside])
	ym._animals.clear()


func _slide() -> void:
	var space := root.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var bad := 0
	for i in 4000:
		var p := FAR + Vector2(rng.randf_range(-6.0, 16.0), rng.randf_range(-5.0, 11.0))
		if Sight.inside_building(p):
			continue
		var move := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.02, 0.35)
		var allowed := GroundClear.step(space, p, move, 0.4, 0.3)
		if Sight.inside_building(p + allowed):
			bad += 1
	_check(bad == 0, "sliding step never ends inside a building (%d of 4000)" % bad)


func _recover(manager: PedestrianManager) -> void:
	var ped := manager.spawn_loose(FAR + Vector2(0.4, 3.0), FAR + Vector2(-5.0, 3.0))
	ped.state = Pedestrian.State.WALK
	ped.clear_route()
	_check(Sight.inside_building(ped.pos2()), "recovery pedestrian starts inside the footprint")
	for f in 4 * PHYSICS_HZ:
		await physics_frame
		if is_instance_valid(ped):
			ped.tick(1.0 / PHYSICS_HZ)
	_check(is_instance_valid(ped) and not Sight.inside_building(ped.pos2()) and manager.net_ok, "a pedestrian inside a footprint walks back out to free space")
	if is_instance_valid(ped):
		ped.queue_free()
		manager.peds.erase(ped)


func _looks() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 827
	b.seed = a.seed
	var seen: Dictionary = {}
	var consistent := true
	var valid := true
	for i in 2000:
		var winter := i % 2 == 0
		var l := CharLook.random(a, winter)
		var other := CharLook.random(b, winter)
		valid = valid and (winter or l.hair_style != CharLook.Hair.USHANKA)
		consistent = consistent and l.key() == other.key() and l.pace == other.pace
		var build := false
		for option: int in [l.hair_style, 100 + l.outfit, 200 + l.carry, 300 + l.foot, 400 + l.beard, 500 + l.specs]:
			if not seen.has(option):
				seen[option] = true
				build = true
		if build:
			var mesh := CharMesh.build_mesh(l)
			valid = valid and mesh.get_surface_count() == 1 and mesh.get_aabb().is_finite()
	_check(consistent, "seeded looks and pace repeat")
	_check(valid and seen.size() == CharLook.Hair.size() + CharLook.Outfit.size() + CharLook.Carry.size() + CharLook.Foot.size() + CharLook.Beard.size() + CharLook.Specs.size(), "all appearance options generate finite single-surface meshes")


func _accessories() -> void:
	var shopper := CharLook.new()
	shopper.carry = CharLook.Carry.TWO
	shopper.bag = true
	var carrier := CharBody.new()
	carrier.setup(shopper)
	for gesture in [CharBody.Gesture.SCRATCH, CharBody.Gesture.STRETCH, CharBody.Gesture.PHONE]:
		carrier.hold(gesture)
		_check(carrier.gesture() == CharBody.Gesture.NOD and is_finite(carrier._g_len), "busy hands must use a brief hands-free gesture")
	_check(carrier._carry_l and carrier._carry_r, "both shopping bags should use wrist springs")
	carrier.free()
	var l := CharLook.new()
	l.carry = CharLook.Carry.UMBRELLA
	l.bag = true
	var body := CharBody.new()
	body.setup(l)
	var rain := Atmosphere.rain
	Atmosphere.rain = 0.8
	body._update_umbrella()
	var open := body._canopy.scale.x
	Atmosphere.rain = 0.0
	body._update_umbrella()
	_check(open > body._canopy.scale.x * 5.0, "umbrella has distinct wet and dry silhouettes")
	Atmosphere.rain = rain
	body.free()
	var yard := YardAnimalManager.new()
	yard._build_multimeshes()
	for kind: int in AnimalMeshes.SPEC:
		var animal := YardAnimalManager.Animal.new()
		animal.kind = kind
		animal.cat = AnimalMeshes.is_cat(kind)
		yard._animals.append(animal)
	yard._flush()
	var ok := true
	for i in AnimalMeshes.SPEC.size():
		ok = ok and yard._bodies[i].visible_instance_count == 1 and yard._heads[i].visible_instance_count == 1
	yard._animals.clear()
	yard._flush()
	for i in AnimalMeshes.SPEC.size():
		ok = ok and yard._bodies[i].visible_instance_count == 0 and yard._heads[i].visible_instance_count == 0
	_check(ok, "every animal breed batch follows animal visibility")
	yard.free()


func _run() -> void:
	_looks()
	_accessories()
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var manager: PedestrianManager = scene.get("pedestrians")
	if manager == null or not manager.net_ok:
		_check(false, "testmap boots with a walk network")
		quit(1)
		return
	scene.call("_debug_teleport", TOWN)
	await _settle(4.0)
	manager.max_peds = 0
	_clear(manager)
	await _empty_streets(scene)
	var ei := _walk_edge(manager.net)
	_check(ei >= 0, "a long straight sidewalk exists near the town")
	if ei >= 0:
		await _lanes(manager, ei)
		await _head_on(manager, ei)
		await _pair(manager, ei)
	manager.enabled = false
	await _dog(scene)
	_slide()
	await _recover(manager)
	scene.queue_free()
	await process_frame
	print("PASS ped_variety" if failures == 0 else "FAIL ped_variety (%d)" % failures)
	quit(0 if failures == 0 else 1)
