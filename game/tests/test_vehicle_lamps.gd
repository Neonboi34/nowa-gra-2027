extends SceneTree

const TOL := 0.12

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL ", message)


func _audit(v: Vehicle, id: String, stage: String) -> void:
	var box := v.body_node().mesh.get_aabb()
	var grown := box.grow(TOL)
	for lamp in v.lamp_nodes():
		if not lamp.visible:
			continue
		var p := lamp.position
		var tag := "%s %s lamp %s at %s box %s" % [id, stage, lamp.name, str(p), str(box)]
		_check(grown.has_point(p), tag + " outside body")
		if v.two_wheel and stage == "fresh":
			var top := VehicleModels.surface_top(VehicleModels.spec(id)["blocks"], p.x, p.z, p.y)
			_check(top > -INF and absf(p.y - top) <= 0.04, tag + " not on a surface (top %.3f)" % top)


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for id in VehicleModels.ids():
		var v := VehicleFactory.make(id, rng, "", Color.CORAL, 0)
		v.freeze = true
		root.add_child(v)
		_audit(v, id, "fresh")
		if not v.two_wheel and v.deform != null:
			for i in 6:
				v.deform.dent(Vector3(0.0, 0.5, v.length * 0.5), 12.0, v.body_node())
			_audit(v, id, "rear crash")
			v.repair()
			for i in 6:
				v.deform.dent(Vector3(0.0, 0.5, -v.length * 0.5), 12.0, v.body_node())
			_audit(v, id, "front crash")
		v.queue_free()
	for task in LookPool._tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	LookPool._tasks.clear()
	if failures == 0:
		print("Vehicle lamps OK")
	quit.call_deferred(1 if failures else 0)
