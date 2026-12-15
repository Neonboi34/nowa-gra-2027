extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bodies: Array[CharBody] = []
	for i in 40:
		var body := CharBody.new()
		body.setup(CharLook.random(rng))
		root.add_child(body)
		body.set_process(false)
		body.auto_idle = false
		bodies.append(body)
	var speeds := [0.0, 1.3, 4.2, 7.5]
	var dt := 1.0 / 60.0
	for round in 2:
		var start := Time.get_ticks_usec()
		var calls := 0
		for frame in 600:
			for i in bodies.size():
				var body := bodies[i]
				body.position += Vector3.FORWARD * float(speeds[i % 4]) * dt
				body._motion(dt, body.global_position)
				body._animate(dt)
				calls += 1
		var elapsed := float(Time.get_ticks_usec() - start)
		print("Animation update: %.2f us per character per frame (%d calls)" % [elapsed / calls, calls])
	quit(0)
