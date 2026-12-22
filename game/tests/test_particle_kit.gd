extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failed := PackedStringArray()
	Vehicle.focus = Vector3.ZERO
	var kit := ParticleKit.kit()
	await process_frame
	for shader: String in ["res://shaders/fx_sprite.gdshader", "res://shaders/fx_piece.gdshader"]:
		if (load(shader) as Shader).get_shader_uniform_list().is_empty():
			failed.append("shader " + shader)
	if ParticleKit.PRESETS.size() > 40:
		failed.append("more presets than the shader arrays hold")
	for preset: String in ParticleKit.PRESETS:
		kit.clear()
		var n := ParticleKit.burst(preset, Vector3(0, 1, 0), Vector3.UP, 1.0)
		if n <= 0 or kit.spawned != n:
			failed.append("preset %s spawned %d" % [preset, n])
		var def: Dictionary = ParticleKit.PRESETS[preset]
		for extra: String in def.get("with", {}).keys() + def.get("parts", {}).keys():
			if not ParticleKit.has_preset(extra):
				failed.append("preset %s refers to missing %s" % [preset, extra])
	var names := ParticleKit.PRESETS.keys()
	var capacity := kit.capacity()
	var nodes := kit.get_child_count()
	for i in 200:
		ParticleKit.burst(names[i % names.size()], Vector3(i % 7, 1, i % 5), Vector3.UP, 1.5)
	ParticleKit.burst("explosion", Vector3(0, 1, 0), Vector3.UP, 1.8)
	if kit.capacity() != capacity or kit.get_child_count() != nodes:
		failed.append("pool grew: %d -> %d, nodes %d -> %d" % [capacity, kit.capacity(), nodes, kit.get_child_count()])
	for i in 300:
		ParticleKit.burst("fireball", Vector3(0, 1, 0), Vector3.UP, 2.5)
	if kit.alive() > capacity or kit.alive() > ParticleKit.SPRITE_CAP + 4 * ParticleKit.PIECE_CAP:
		failed.append("cap exceeded %d" % kit.alive())
	kit.clear()
	if ParticleKit.burst("masonry", Vector3(500, 1, 0)) != 0:
		failed.append("far burst not culled")
	for preset: String in ["wet_spray", "dry_dust", "tyre_smoke"]:
		var holder := Node3D.new()
		root.add_child(holder)
		var s := ParticleKit.stream(preset, holder)
		s.set_process(false)
		s.emitting = true
		s.strength = 1.0
		kit.clear()
		kit.record = true
		var x := -30.0
		s.step(1.0 / 60.0)
		holder.position = Vector3(x, 0.2, 0)
		s.step(1.0 / 60.0)
		kit.clear()
		while x < 30.0:
			x += 35.0 / 60.0
			holder.position = Vector3(x, 0.2, 0)
			s.step(1.0 / 60.0)
		var xs := PackedFloat32Array()
		for p in kit.last_positions:
			xs.append(p.x)
		xs.sort()
		var gap := 0.0
		for i in range(1, xs.size()):
			gap = maxf(gap, xs[i] - xs[i - 1])
		print(preset, " trail particles ", xs.size(), " largest gap ", gap)
		if xs.size() < 60 or gap >= 0.6 or xs[0] > -29.0:
			failed.append("%s trail gap %.2f from %d" % [preset, gap, xs.size()])
		kit.record = false
		holder.free()
	kit.clear()
	var at := Time.get_ticks_usec()
	for i in 100:
		ParticleKit.burst("metal_sparks", Vector3(0, 1, 0))
	print("burst cost us ", (Time.get_ticks_usec() - at) / 100.0)
	for f in failed:
		print("FAIL ", f)
	print("test_particle_kit ", "PASS" if failed.is_empty() else "FAIL")
	kit.free()
	quit(0 if failed.is_empty() else 1)
