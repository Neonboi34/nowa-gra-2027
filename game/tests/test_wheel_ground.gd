extends SceneTree

const SLOPE := Vector2(1348.0, 230.0)
const LIMIT := 0.02
const PHYSICS_HZ := 60

var failures := 0
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _worst_sink(v: Vehicle) -> float:
	var worst := 0.0
	for p: Dictionary in v.parts.parts:
		if p["kind"] != CarParts.WHEEL or not p.has("node"):
			continue
		var node := p["node"] as Node3D
		var hub := node.global_position
		var axis := node.global_transform.basis.y.normalized()
		var side := axis.cross(Vector3.UP)
		if side.length() < 0.2:
			continue
		var fwd := side.normalized().cross(axis).normalized()
		var down := axis.cross(fwd).normalized()
		if down.y > 0.0:
			down = -down
		for k in 9:
			var a := (float(k) / 8.0 - 0.5) * 1.4
			var q := hub + (down * cos(a) + fwd * sin(a)) * float(p["r"])
			worst = maxf(worst, Terrain.height(q.x, q.z) - q.y)
	return worst


func _dump(v: Vehicle) -> String:
	var out := ""
	for p: Dictionary in v.parts.parts:
		if p["kind"] != CarParts.WHEEL or not p.has("node"):
			continue
		var node := p["node"] as Node3D
		var h := node.global_position
		var w: Vector3 = v._tilt.global_transform * Vector3(node.position.x, 0.0, node.position.z)
		out += " {w.y-gnd %.3f dxz %.3f lod %d}" % [w.y - Terrain.height(w.x, w.z), Vector2(w.x - h.x, w.z - h.z).length(), v.lod()]
		out += " [i%d r%.2f hub-gnd %.3f axis.y %.2f]" % [int(p["index"]), float(p["r"]), h.y - Terrain.height(h.x, h.z), node.global_transform.basis.y.y]
	return out


func _drive(scene: Node, id: String, start: Vector2, yaw: float) -> void:
	var v := VehicleFactory.make(id, rng)
	scene.add_child(v)
	v.global_transform = Transform3D(Basis(Vector3.UP, yaw), Terrain.at2(start))
	var drv := Node.new()
	scene.add_child(drv)
	v.driver = drv
	v.freeze = false
	var worst := 0.0
	var worst_info := ""
	var moved := 0.0
	var travel_min := 0.0
	var travel_max := 0.0
	var origin := v.global_position
	for i in 24 * PHYSICS_HZ:
		var t := float(i) / PHYSICS_HZ
		Vehicle.focus = v.global_position
		if i % 30 == 0:
			scene.call("_debug_teleport", Vector2(v.global_position.x + 10.0, v.global_position.z))
			v.set_sight_hidden(false)
		v.set_controls(0.55, 0.0, sin(t * 0.9) * 0.8, false)
		await physics_frame
		await process_frame
		if i > PHYSICS_HZ:
			var sink := _worst_sink(v)
			if sink > worst:
				worst = sink
				worst_info = "t=%.1f up.y=%.2f kmh=%.0f pos=(%.0f,%.0f) wd=%d tr=%s by=%.2f gy=%.2f" % [t, v.global_basis.y.y, v.speed() * 3.6, v.global_position.x, v.global_position.z, v.roll.wheels_down, str(v.parts.travel), v.global_position.y, Terrain.height(v.global_position.x, v.global_position.z)] + _dump(v)
			for k in 4:
				travel_min = minf(travel_min, v.parts.travel[k])
				travel_max = maxf(travel_max, v.parts.travel[k])
		moved = maxf(moved, v.global_position.distance_to(origin))
	print("%s slope drive: worst wheel sink %.3f m, travel %.3f..%.3f, moved %.1f m  at %s" % [id, worst, travel_min, travel_max, moved, worst_info])
	_check(moved > 30.0, id + " drives across the slope zone")
	_check(worst <= LIMIT, id + " wheels stay within 2 cm of the terrain")
	_check(travel_max - travel_min > 0.01, id + " suspension travels on the slope")
	v.queue_free()
	drv.queue_free()


func _run() -> void:
	InputSetup.ensure()
	rng.seed = 3
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	var tm: TrafficManager = scene.get("traffic")
	tm.enabled = false
	(scene.get("pedestrians") as PedestrianManager).max_peds = 0
	scene.call("_debug_teleport", SLOPE)
	for i in 4 * PHYSICS_HZ:
		await physics_frame
	await _drive(scene, "sedan", SLOPE + Vector2(-60.0, 0.0), PI * 1.5)
	await _drive(scene, "van_small", SLOPE + Vector2(0.0, -70.0), PI)
	print("Wheel ground: %d failures" % failures)
	quit(1 if failures else 0)
