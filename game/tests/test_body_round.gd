extends SceneTree

const DT := 1.0 / 60.0
const SIZE := 201

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _ground(height: Callable) -> void:
	var data := PackedFloat32Array()
	data.resize(SIZE * SIZE)
	for z in SIZE:
		for x in SIZE:
			data[z * SIZE + x] = height.call(float(x - 100) * 0.5, float(z - 100) * 0.5)
	Terrain.track_center = Vector2.INF
	Terrain._pieces.clear()
	Terrain.water = PackedFloat32Array()
	Terrain.data = data
	Terrain.w = SIZE
	Terrain.h = SIZE
	Terrain.cell = 0.5
	Terrain.ox = -50.0
	Terrain.oz = -50.0


func _player() -> Player:
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	p.body.set_process(false)
	p.body.auto_idle = false
	p.body.auto_attention = false
	return p


func _soles(body: CharBody, foot: int) -> PackedVector3Array:
	var mesh := body.skel.get_node("Mesh") as MeshInstance3D
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var mine := PackedVector3Array()
	var low := INF
	for i in vertices.size():
		if bones[i * 4] == foot and weights[i * 4] == 1.0:
			mine.append(vertices[i])
			low = minf(low, vertices[i].y)
	var found := PackedVector3Array()
	for v in mine:
		if v.y < low + 0.006:
			found.append(v)
	return found


func _uneven() -> void:
	var cases := [["side 14", 0.25, 0.0], ["side 24", 0.45, 0.0], ["ahead 14", 0.0, 0.25], ["both", 0.3, -0.25]]
	for c: Array in cases:
		var gx: float = c[1]
		var gz: float = c[2]
		_ground(func(x: float, z: float) -> float: return x * gx + z * gz)
		for aiming: bool in [false, true]:
			var p := _player()
			p.place_at(Vector3.ZERO)
			var body := p.body
			body.set_aim(aiming, true)
			for i in 150:
				body._motion(DT, body.global_position)
				body._animate(DT)
			var normal := Vector3(-gx, 1.0, -gz).normalized()
			var gap := 0.0
			var sink := 0.0
			var skew := 0.0
			var heights: Array[float] = []
			for foot: int in [CharMesh.FOOT_L, CharMesh.FOOT_R]:
				var pose := body.skel.global_transform * body.skel.get_bone_global_pose(foot)
				var skin := pose * body.skel.get_bone_global_rest(foot).affine_inverse()
				for v in _soles(body, foot):
					var at := skin * v
					var clear := at.y - WorldChunk.ground_height(at.x, at.z)
					gap = maxf(gap, clear)
					sink = minf(sink, clear)
				skew = maxf(skew, rad_to_deg(pose.basis.y.normalized().angle_to(normal)))
				heights.append(pose.origin.y)
			var label := "%s%s: gap %.3f sink %.3f skew %.1f deg feet apart %.3f" % [c[0], " aiming" if aiming else "", gap, sink, skew, absf(heights[0] - heights[1])]
			_check(gap < 0.035 and sink > -0.035 and skew < 7.0 and (gx == 0.0 or absf(heights[0] - heights[1]) > 0.03), label)
			p.free()


func _ledge() -> void:
	_ground(func(_x: float, _z: float) -> float: return 0.0)
	for rise: float in [0.5, 1.2, 2.0]:
		var p := _player()
		p.place_at(Vector3.ZERO)
		var body := p.body
		for i in 40:
			body._motion(DT, body.global_position)
			body._animate(DT)
		var normal := Vector3.FORWARD
		var lip := Vector3(0.0, rise, -0.34)
		var to := Vector3(0.0, rise, -0.79)
		p._start_ledge({"to": to, "edge": 0.34, "normal": normal, "lip": lip, "rise": rise,
			"dur": lerpf(VaultProbe.LEDGE_DUR_MIN, VaultProbe.LEDGE_DUR_MAX, clampf((rise - 0.35) / 1.2, 0.0, 1.0))})
		var low := rise < Player.LOW_LEDGE
		var prev := p.global_position
		var speed := Vector3.ZERO
		var jump := 0.0
		var step := 0.0
		var miss := 0.0
		var held := 0
		var through := 0.0
		for i in 90:
			if p._vault_t < 0.0:
				break
			p._step_vault(DT)
			if p._vault_t < 0.0:
				break
			body._motion(DT, body.global_position)
			body._animate(DT)
			var move := (p.global_position - prev) / DT
			jump = maxf(jump, (move - speed).length())
			step = maxf(step, p.global_position.distance_to(prev))
			speed = move
			prev = p.global_position
			var u := body.ledge_u
			if u >= (0.17 if low else 0.2) and u <= (0.52 if low else 0.66):
				held += 1
				var s := body.look.body_scale()
				for sg: float in ([-1.0] if low else [-1.0, 1.0]):
					var want := lip + normal.cross(Vector3.UP) * sg * 0.2 * s + normal * 0.02 + Vector3.UP * 0.045
					var bone := CharMesh.HAND_L if sg < 0.0 else CharMesh.HAND_R
					miss = maxf(miss, (body.skel.global_transform * body.skel.get_bone_global_pose(bone).origin).distance_to(want))
			for foot: int in [CharMesh.FOOT_L, CharMesh.FOOT_R]:
				var at := body.skel.global_transform * body.skel.get_bone_global_pose(foot).origin
				if (at - lip).dot(normal) > 0.04:
					through = maxf(through, lip.y - at.y)
		_check(miss < 0.06 and held > 8, "ledge %.1f m: hand to lip error %.3f m over %d ticks" % [rise, miss, held])
		_check(jump < 1.4 and step < 0.15, "ledge %.1f m: largest speed change %.2f m/s per tick, step %.3f m" % [rise, jump, step])
		_check(through < 0.12, "ledge %.1f m: foot below the top past the edge %.3f m" % [rise, through])
		_check(p._vault_t < 0.0 and body.ledge_u < 0.0, "ledge %.1f m: finished" % rise)
		p.free()


func _points(rb: RigidBody3D) -> Array:
	var cs := rb.get_child(0) as CollisionShape3D
	var xf := rb.global_transform * cs.transform
	var found := []
	if cs.shape is SphereShape3D:
		found.append([xf.origin, (cs.shape as SphereShape3D).radius])
	elif cs.shape is CapsuleShape3D:
		var c := cs.shape as CapsuleShape3D
		for end: float in [-1.0, 1.0]:
			found.append([xf * Vector3(0.0, end * (c.height * 0.5 - c.radius), 0.0), c.radius])
	else:
		var half := (cs.shape as BoxShape3D).size * 0.5
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					found.append([xf * (half * Vector3(x, y, z)), 0.0])
	return found


func _ragdoll() -> void:
	_ground(func(_x: float, _z: float) -> float: return 0.0)
	for kill: bool in [false, true]:
		for push: float in [3.0, 6.0]:
			var body := CharBody.new()
			body.setup(CharLook.hero())
			root.add_child(body)
			body.auto_idle = false
			await physics_frame
			body.ragdoll(Vector3(0, 0, -push), 1.0, 1.0, kill, 30.0)
			var rag := body._rag
			var apart := 0.0
			var seen := 0.0
			var deep := 0.0
			var spin := 0
			var whirl := 0
			var ticks := 0
			var from := rag.pelvis_pos()
			var last := from
			while is_instance_valid(rag) and not rag.done and ticks < 600:
				await physics_frame
				if not is_instance_valid(rag) or rag.done:
					break
				ticks += 1
				var shown := rag.posed()
				for a: Array in rag.anchors:
					seen = maxf(seen, (shown[a[0]] * (a[1] as Vector3)).distance_to(shown[a[2]] * (a[3] as Vector3)))
					apart = maxf(apart, (rag.parts[a[0]].global_transform * (a[1] as Vector3)).distance_to(rag.parts[a[2]].global_transform * (a[3] as Vector3)))
				var fast := false
				for rb in rag.parts:
					fast = fast or rb.angular_velocity.length() > 10.0
					for pt: Array in _points(rb):
						var at: Vector3 = pt[0]
						deep = maxf(deep, WorldChunk.ground_height(at.x, at.z) - (at.y - float(pt[1])))
				whirl = whirl + 1 if fast else 0
				spin = maxi(spin, whirl)
				last = rag.pelvis_pos()
			var thrown := Vector2(last.x - from.x, last.z - from.z).length()
			var label := "ragdoll %s push %.0f: apart drawn %.3f solver %.3f deep %.3f settled %.2f s thrown %.2f m longest whirl %d ticks" % ["killed" if kill else "hurt", push, seen, apart, deep, ticks * DT, thrown, spin]
			_check(seen < 0.03 and apart < 0.05 and deep < 0.04 and ticks * DT <= 4.0 and thrown > 0.3 and thrown < push * 0.9 and spin <= 12, label)
			body.free()


func _folk() -> void:
	_ground(func(x: float, _z: float) -> float: return -1.0 if x >= 1.0 else 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for case: Array in [["walk", 1.5, false], ["run", 5.0, false], ["armed", 1.5, true]]:
		var p := _player()
		p.place_at(Vector3(-3.0, 0.0, 1.6))
		if case[2]:
			p.inventory.give(WeaponDefs.LEVER, 10)
			p.inventory.select(WeaponDefs.LEVER)
		var npc := TrainFolk.make(rng)
		root.add_child(npc)
		npc.stand_at(Vector3(-3.0, 0.0, 0.0), 0.0)
		npc.body.set_process(false)
		await physics_frame
		var closest := INF
		var slowest := 1.0
		var staggered := false
		var speed: float = case[1]
		for i in 90:
			var v := Vector3(0.0, 0.0, -speed * p.folk.slow)
			p.velocity = v
			p.global_position += v * DT
			p.folk.step(p, DT)
			slowest = minf(slowest, p.folk.slow)
			closest = minf(closest, Vector2(p.global_position.x - npc.global_position.x, p.global_position.z - npc.global_position.z).length())
			npc.body._motion(DT, npc.body.global_position)
			npc.body._animate(DT)
			staggered = staggered or npc.body.is_staggering()
		var moved := Vector2(npc.global_position.x + 3.0, npc.global_position.z).length()
		_check(closest > 0.45 and moved > 0.08 and staggered and slowest < 0.8 and p.folk.bumps >= 1,
			"%s into a waiting person: closest %.2f m, moved %.2f m, slowest %.2f" % [case[0], closest, moved, slowest])
		p.velocity = Vector3.ZERO
		for i in 30:
			p.folk.step(p, DT)
		var rest_a := p.global_position
		var rest_b := npc.global_position
		for i in 60:
			p.folk.step(p, DT)
		_check(rest_a.distance_to(p.global_position) + rest_b.distance_to(npc.global_position) < 0.001, "%s: no jitter when both stand" % case[0])
		npc.stand_at(Vector3(0.4, 0.0, 0.0), 0.0)
		p.place_at(Vector3(-0.6, 0.0, 0.0))
		await physics_frame
		for i in 120:
			p.velocity = Vector3(speed, 0.0, 0.0)
			p.global_position.x = minf(p.global_position.x + speed * DT, 0.4)
			p.folk.step(p, DT)
		_check(npc.global_position.x < 0.75, "%s: nobody pushed off the edge (x %.2f)" % [case[0], npc.global_position.x])
		npc.free()
		p.free()


func _rider() -> void:
	var p := _player()
	p.inventory.give(WeaponDefs.LEVER, 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for id: String in ["moto_old", "bicycle"]:
		var bike := VehicleFactory.make(id, rng)
		root.add_child(bike)
		bike.freeze = true
		bike.driver = p
		var rider := BikeRider.make(bike)
		bike.add_child(rider)
		for i in 5:
			await process_frame
		var body := rider.body
		var s := body.look.body_scale()
		var chest := body.skel.get_bone_global_pose(CharMesh.CHEST)
		var hips := body.skel.get_bone_global_pose(CharMesh.HIPS)
		var rifle_at: Vector3 = chest.affine_inverse() * rider.rifle.position if rider.rifle else Vector3.ZERO
		var bag_at: Vector3 = chest * (rider.bag.pouch.position * s) if rider.bag else Vector3.ZERO
		_check(rider.rifle != null and rider.rifle.visible and rifle_at.z > 0.08 and rifle_at.length() < 0.6, "%s rider carries the rifle on the back" % id)
		_check(rider.bag != null and rider.bag.is_visible_in_tree() and bag_at.distance_to(hips.origin) < 0.55, "%s rider carries the bag (%.2f m from hips)" % [id, bag_at.distance_to(hips.origin)])
		rider.free()
		bike.free()
	p.free()


func _run() -> void:
	InputSetup.ensure()
	_uneven()
	_ledge()
	await _rider()
	await _folk()
	await _ragdoll()
	print("Body round failures: ", failures)
	quit(1 if failures else 0)
