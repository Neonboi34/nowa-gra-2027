extends SceneTree

const DT := 1.0 / 60.0
const SLOPE := 0.2


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var passed := _check_drift(CharLook.random(rng))
	passed = _check_drift(CharLook.hero(), 4.2) and passed
	passed = _check_slope(CharLook.random(rng), 1.4, 1.0) and passed
	passed = _check_slope(CharLook.random(rng), 1.4, -1.0) and passed
	passed = _check_slope(CharLook.hero(), 4.2, 1.0) and passed
	passed = _check_stop(CharLook.random(rng), 1.4) and passed
	passed = _check_stop(CharLook.hero(), 4.2) and passed
	passed = _check_sprint(rng) and passed
	passed = _check_hidden() and passed
	print("Anim feet ", "OK" if passed else "FAILED")
	quit(0 if passed else 1)


func _make(look: CharLook) -> CharBody:
	var body := CharBody.new()
	body.setup(look)
	root.add_child(body)
	body.set_process(false)
	body.auto_idle = false
	body._phase = 0.0
	return body


func _shoe_vertices(body: CharBody, foot: int) -> PackedVector3Array:
	var mesh := body.skel.get_node("Mesh") as MeshInstance3D
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var found := PackedVector3Array()
	for i in vertices.size():
		if bones[i * 4] == foot and weights[i * 4] == 1.0:
			found.append(vertices[i])
	return found


func _clearance(body: CharBody, foot: int, shoe: PackedVector3Array) -> float:
	var skinning := body.skel.global_transform * body.skel.get_bone_global_pose(foot) * body.skel.get_bone_global_rest(foot).affine_inverse()
	var lowest := INF
	for v in shoe:
		var p := skinning * v
		lowest = minf(lowest, p.y - WorldChunk.ground_height(p.x, p.z))
	return lowest


func _ankle(body: CharBody, foot: int) -> Vector3:
	return body.skel.global_transform * body.skel.get_bone_global_pose(foot).origin


func _stance_progress(body: CharBody, side: int) -> float:
	var stance := lerpf(0.61, 0.35, body._run)
	var phase := fposmod(body._phase / TAU + side * 0.5, 1.0)
	return phase / stance if phase < stance else -1.0


func _check_drift(look: CharLook, speed := 1.4) -> bool:
	var body := _make(look)
	var segment_start := [Vector3.INF, Vector3.INF]
	var worst := 0.0
	var segments := 0
	for frame in 300:
		body.position += Vector3.FORWARD * speed * DT
		body._motion(DT, body.global_position)
		body._animate(DT)
		if frame < 90:
			continue
		for side in 2:
			var foot := CharMesh.FOOT_L if side == 0 else CharMesh.FOOT_R
			var progress := _stance_progress(body, side)
			if progress >= 0.15 and progress <= 0.7:
				var at := _ankle(body, foot)
				if segment_start[side] == Vector3.INF:
					segment_start[side] = at
				else:
					var start: Vector3 = segment_start[side]
					worst = maxf(worst, Vector2(at.x - start.x, at.z - start.z).length())
			elif segment_start[side] != Vector3.INF:
				segment_start[side] = Vector3.INF
				segments += 1
	var passed := segments >= 4 and worst < 0.04
	print("Stance foot drift at %.1f m/s: %s (%d stances, max drift %.3f m)" % [speed, "OK" if passed else "FAILED", segments, worst])
	body.free()
	return passed


func _with_slope(action: Callable) -> bool:
	var original := {"origin": Vector2(Terrain.ox, Terrain.oz), "cell": Terrain.cell,
		"w": Terrain.w, "h": Terrain.h, "data": Terrain.data, "water": Terrain.water,
		"min": Terrain.min_h, "max": Terrain.max_h}
	var rise := 64.0 * SLOPE
	Terrain._set_grid({"origin": Vector2(-32.0, -32.0), "cell": 64.0, "w": 2, "h": 2,
		"data": PackedFloat32Array([-32.0 * SLOPE, rise - 32.0 * SLOPE, -32.0 * SLOPE, rise - 32.0 * SLOPE]),
		"water": PackedFloat32Array(), "min": -rise, "max": rise})
	var result: bool = action.call()
	Terrain._set_grid(original)
	return result


func _check_slope(look: CharLook, speed: float, direction: float) -> bool:
	return _with_slope(func() -> bool:
		var body := _make(look)
		body.rotation.y = -PI * 0.5 * direction
		body.position = Vector3(0.0, Terrain.height(0.0, 0.0), 0.0)
		var shoes := [_shoe_vertices(body, CharMesh.FOOT_L), _shoe_vertices(body, CharMesh.FOOT_R)]
		var worst := 0.0
		var samples := 0
		for frame in 300:
			body.position.x += direction * speed * DT
			body.position.y = Terrain.height(body.position.x, body.position.z)
			body._motion(DT, body.global_position)
			body._animate(DT)
			if frame < 90:
				continue
			for side in 2:
				var progress := _stance_progress(body, side)
				if progress >= 0.3 and progress <= 0.5 and frame % 3 == 0:
					var foot := CharMesh.FOOT_L if side == 0 else CharMesh.FOOT_R
					worst = maxf(worst, absf(_clearance(body, foot, shoes[side])))
					samples += 1
		var passed := samples >= 6 and worst <= 0.03
		print("Soles on a %d%% slope at %.1f m/s %s: %s (%d samples, max sole error %.3f m)"
			% [int(SLOPE * 100.0), speed, "uphill" if direction > 0.0 else "downhill", "OK" if passed else "FAILED", samples, worst])
		body.free()
		return passed)


func _check_stop(look: CharLook, speed: float) -> bool:
	var passed := true
	var worst_height := 0.0
	var worst_rate := 0.0
	var trials := 0
	for offset in 12:
		var body := _make(look)
		var shoes := [_shoe_vertices(body, CharMesh.FOOT_L), _shoe_vertices(body, CharMesh.FOOT_R)]
		for frame in 120 + offset * 3:
			body.position += Vector3.FORWARD * speed * DT
			body._motion(DT, body.global_position)
			body._animate(DT)
		var previous := [0.0, 0.0]
		for frame in 31:
			body._motion(DT, body.global_position)
			body._animate(DT)
			if frame >= 29:
				for side in 2:
					var foot := CharMesh.FOOT_L if side == 0 else CharMesh.FOOT_R
					var height := _clearance(body, foot, shoes[side])
					if frame == 30:
						worst_height = maxf(worst_height, absf(height))
						worst_rate = maxf(worst_rate, absf(height - float(previous[side])) / DT)
					previous[side] = height
		trials += 1
		body.free()
	passed = worst_height <= 0.02 and worst_rate <= 0.06
	print("Planted 0.5 s after stopping from %.1f m/s: %s (%d stop phases, max sole height %.3f m, max vertical speed %.3f m/s)"
		% [speed, "OK" if passed else "FAILED", trials, worst_height, worst_rate])
	return passed


func _chest_lean(look: CharLook, speed: float) -> float:
	var body := _make(look)
	var total := 0.0
	for frame in 240:
		body.position += Vector3.FORWARD * speed * DT
		body._motion(DT, body.global_position)
		body._animate(DT)
		if frame >= 180:
			total += -body.skel.get_bone_global_pose(CharMesh.CHEST).basis.y.z
	body.free()
	return total / 60.0


func _check_sprint(rng: RandomNumberGenerator) -> bool:
	var look := CharLook.random(rng)
	var run := _chest_lean(look, 5.0)
	var sprint := _chest_lean(look, 7.5)
	var passed := sprint > run + 0.02
	print("Chest lean at run %.3f, at sprint %.3f: %s" % [run, sprint, "OK" if passed else "FAILED"])
	return passed


func _check_hidden() -> bool:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.global_position = Vector3(1000.0, 50.0, 1000.0)
	camera.make_current()
	var body := _make(CharLook.hero())
	body.set_process(false)
	for frame in 30:
		body.position += Vector3.FORWARD * 1.4 * DT
		body._motion(DT, body.global_position)
		body._animate(DT)
	body._pose_snap = false
	CharBody._view_frame = -1
	body._body_step(DT)
	var passed := body._pose_snap
	print("Pose re-armed while off screen: ", "OK" if passed else "FAILED")
	body.free()
	camera.free()
	return passed
