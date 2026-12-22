extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: Node = load("res://scenes/testmap.tscn").instantiate()
	root.add_child(scene)
	for i in 30:
		await process_frame
	scene.get("traffic").enabled = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var sums := PackedFloat64Array([0, 0, 0, 0])
	var rows: Array = []
	for id: String in VehicleModels.ids():
		var row := [id]
		for k in 6:
			var t0 := Time.get_ticks_usec()
			var v := VehicleFactory.make(id, rng, "")
			var t1 := Time.get_ticks_usec()
			scene.add_child(v)
			var t2 := Time.get_ticks_usec()
			row.append((t1 - t0) / 1000.0)
			row.append((t2 - t1) / 1000.0)
			if t2 - t0 > 5000:
				print("  slow %s #%d opt %d style %.2f make %.1f add %.1f" % [id, k, v.variant, v.wear.w * 0.01, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
			sums[mini(k, 1) * 2] += (t1 - t0) / 1000.0 / (1.0 if k == 0 else 5.0)
			sums[mini(k, 1) * 2 + 1] += (t2 - t1) / 1000.0 / (1.0 if k == 0 else 5.0)
			v.queue_free()
			await process_frame
		rows.append(row)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	var n := float(rows.size())
	print("RESULT models %d first make %.2f add %.2f second make %.2f add %.2f ms" % [rows.size(), sums[0] / n, sums[1] / n, sums[2] / n, sums[3] / n])
	quit(0)
