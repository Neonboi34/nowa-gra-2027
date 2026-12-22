extends SceneTree

const BOOT_FRAMES := 300
const ENVELOPE := 1.6
const ROOF := 3.0
const STEP := 1.0 / 60.0
const SPEEDS := {"walk": 2.0, "run": 6.0, "drive": 14.0}

var failures := 0
var worst_jump := 0.0
var worst_pitch := 0.0
var frames := 0
var inside := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _buildings() -> Array:
	var out: Array = []
	for chunk: Dictionary in Sight.chunks.values():
		var rings: Array = chunk["rings"]
		for i in rings.size():
			out.append([rings[i], float(chunk["hts"][i])])
	return out


func _inside_envelope(eye: Vector3, blds: Array) -> bool:
	var p := Vector2(eye.x, eye.z)
	for b: Array in blds:
		var ring: PackedVector2Array = b[0]
		if ring[0].distance_squared_to(p) > 10000.0:
			continue
		if eye.y >= Terrain.height(ring[0].x, ring[0].y) + float(b[1]) + ROOF:
			continue
		if Geometry2D.is_point_in_polygon(p, ring):
			return true
		for i in ring.size():
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, ring[i - 1], ring[i])) < ENVELOPE:
				return true
	return false


func _fronts(blds: Array, near: Vector2) -> Array:
	var sorted := blds.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool:
		return (a[0] as PackedVector2Array)[0].distance_squared_to(near) < (b[0] as PackedVector2Array)[0].distance_squared_to(near))
	var out: Array = []
	for b: Array in sorted.slice(0, 14):
		var ring: PackedVector2Array = b[0]
		var best := 0
		for i in ring.size():
			if ring[i].distance_to(ring[(i + 1) % ring.size()]) > ring[best].distance_to(ring[(best + 1) % ring.size()]):
				best = i
		var a := ring[best]
		var c := ring[(best + 1) % ring.size()]
		var along := (c - a).normalized()
		var normal := Vector2(along.y, -along.x)
		if Geometry2D.is_point_in_polygon((a + c) * 0.5 + normal, ring):
			normal = -normal
		out.append([a + normal * 1.0 - along * 6.0, c + normal * 1.0 + along * 6.0])
	return out


func _run() -> void:
	var main: Node = (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	main.set("start_at_track", false)
	root.add_child(main)
	for i in BOOT_FRAMES:
		await process_frame
	var player: Player = main.get("player")
	var cam: TopDownCamera = main.get("cam")
	cam.set_process(false)
	player.set_physics_process(false)
	player.set_process(false)
	var blds := _buildings()
	_check(blds.size() > 20, "buildings are registered (%d)" % blds.size())
	var fronts := _fronts(blds, Vector2(player.global_position.x, player.global_position.z))
	var modes := [Settings.CamMode.ISO, Settings.CamMode.CHASE, Settings.CamMode.TOP]
	var time := 0.0
	var index := 0
	while time < 90.0:
		var front: Array = fronts[index % fronts.size()]
		var from: Vector2 = front[0]
		var to: Vector2 = front[1]
		var speed: float = SPEEDS.values()[index % 3]
		player.global_position = Vector3(from.x, Terrain.height(from.x, from.y), from.y)
		player.reset_physics_interpolation()
		cam.set_mode(modes[index % 3], true)
		cam.zoom = [cam.zoom_min, 1.0, cam.zoom_max][index / 3 % 3]
		cam._zoom_s = cam.zoom
		cam._height = cam.base_height
		cam.snap()
		var length := from.distance_to(to)
		var travel := 0.0
		var t := 0.0
		var last := cam._roof_lift
		var last_pitch := cam._clearance_pitch
		while t < 5.0:
			travel = minf(travel + speed * STEP, length)
			var q := from.move_toward(to, travel)
			player.global_position = Vector3(q.x, Terrain.height(q.x, q.y), q.y)
			player.reset_physics_interpolation()
			if fmod(t, 1.3) < STEP:
				if not cam.rotate_view(1):
					cam._turn(70.0 if index % 2 == 0 else -70.0)
			if fmod(t, 2.0) < STEP:
				cam.zoom = [cam.zoom_min, 1.0, cam.zoom_max, 0.7][int(t / 2.0 + index) % 4]
			if absf(t - 2.5) < STEP * 0.5:
				cam.adjust_tilt(0.5 if index % 2 == 0 else -0.5)
			cam._camera_step(STEP)
			frames += 1
			if _inside_envelope(cam.global_position, blds):
				inside += 1
			if t > STEP * 2.0:
				if cam._roof_lift - last > 1.5:
					print("step %.1f seg %d t %.2f zoom %.2f %.2f yawp %.2f lift %.1f mode %d tilt %.2f" % [cam._roof_lift - last, index, t, cam.zoom, cam._zoom_s, cam._yaw_p, cam._roof_lift, cam.mode(), cam.tilt()])
				worst_jump = maxf(worst_jump, absf(cam._roof_lift - last))
				worst_pitch = maxf(worst_pitch, absf(cam._clearance_pitch - last_pitch))
			last = cam._roof_lift
			last_pitch = cam._clearance_pitch
			t += STEP
		time += t
		index += 1
	_check(frames >= 3600, "simulated at least 60 s (%d frames)" % frames)
	_check(inside == 0, "eye never inside a building envelope (%d frames)" % inside)
	_check(worst_jump < 1.5, "roof lift has no sudden steps (worst %.2f m per frame)" % worst_jump)
	print("clearance pitch worst step %.1f deg" % worst_pitch)
	print("PASS camera clear" if failures == 0 else "FAIL camera clear (%d)" % failures)
	quit(0 if failures == 0 else 1)
