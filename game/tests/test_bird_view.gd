extends SceneTree

var fails := 0


func check(name: String, cond: bool, note := "") -> void:
	print("%s %s %s" % ["PASS" if cond else "FAIL", name, note])
	if not cond:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4)
	var who := Node3D.new()
	root.add_child(who)
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.add_child(cam)
	var birds := BirdManager.new()
	root.add_child(birds)
	birds.setup(who, null, null, cam)
	birds.set_process(false)
	await process_frame
	birds._rng.seed = 4
	birds._spawn_t = INF
	for i in 5:
		birds._spawn_flock(Vector2(-30.0 + i * 15.0, 12.0 * (i % 3)), i % 3 == 0, 7)
	var lead: BirdManager.Flock = birds._flocks[0]
	var hidden := 0
	var in_view := 0
	var skipped := 0
	var flying := 0
	for i in 1500:
		var at: Vector3 = lead.birds[0].pos + Vector3(45.0 * sin(i * 0.01), 0.0, 7.0)
		who.global_position = Vector3(at.x, 0.0, at.z)
		cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(at.x, 45.0, at.z))
		if i % 240 == 0 and i < 1100:
			birds.flush_all(lead.center + Vector2.from_angle(i) * 4.0)
		birds._process(1.0 / 60.0)
		for f in birds._flocks:
			if f.flying:
				flying += 1
				if not f.drawn:
					skipped += 1
			for b in f.birds:
				if birds._visible(b.pos):
					in_view += 1
					if not f.drawn:
						hidden += 1
	check("flocks came into view", in_view > 300, str(in_view))
	check("some flocks flew out of view", skipped > 300, "%d of %d" % [skipped, flying])
	check("no bird in view is left undrawn", hidden == 0, str(hidden))
	var up := 0
	for f in birds._flocks:
		if f.flying:
			up += 1
	check("all flocks landed", up == 0, str(up))
	print("FAILURES %d" % fails)
	quit(1 if fails > 0 else 0)
