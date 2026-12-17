extends SceneTree

const TOWN := Vector2(400.0, 400.0)
const PHYSICS_HZ := 60
const COUNTS := [15, 0, 15, 30, 60]

var tm: TrafficManager
var peds: PedestrianManager
var stat_only := false


func _initialize() -> void:
	_run.call_deferred()


func _hold(count: int, seconds: float) -> void:
	for i in int(seconds * PHYSICS_HZ):
		tm._target = count
		peds._target = 0
		await physics_frame


func _clear() -> void:
	tm.enabled = false
	for v in Vehicle.all.duplicate():
		if v.driver is TrafficDriver:
			if v.driver:
				tm.release_all(v.driver)
			v.queue_free()
	tm.cars.clear()
	await physics_frame
	await physics_frame


func _run() -> void:
	var scene := (load("res://scenes/testmap.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	tm = scene.get("traffic")
	peds = scene.get("pedestrians")
	peds.max_peds = 0
	for c in scene.get_children():
		if c is PerfTracker:
			c.queue_free()
	scene.call("_debug_teleport", TOWN)
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			only = int(a.substr(4))
	for count: int in COUNTS:
		if only >= 0 and count != only:
			continue
		if count == 0:
			await _clear()
			await _hold(0, 3.0)
		else:
			tm.enabled = true
			tm.max_cars = count
			tm.spawn_max = 260.0
			tm.despawn_dist = 400.0
			await _hold(count, 25.0)
		Prof.on = true
		Prof.take_frame()
		var walls: Array[float] = []
		var veh := 0
		var frames := 15 * PHYSICS_HZ
		var last := Time.get_ticks_usec()
		for i in frames:
			if count > 0:
				tm._target = count
			peds._target = 0
			await physics_frame
			var now := Time.get_ticks_usec()
			walls.append(float(now - last) / 1e6)
			last = now
			veh += Vehicle.all.size()
		var data := Prof.take_frame()
		Prof.on = false
		var avg := float(veh) / frames
		print("target %d  vehicles %.1f  frame median %.2f ms  mean %.2f ms" % [count, avg, _median(walls) * 1000.0, _mean(walls) * 1000.0])
		var acc: Dictionary = data[0]
		var calls: Dictionary = data[1]
		var keys := acc.keys()
		keys.sort_custom(func(a, b): return acc[a] > acc[b])
		for k in keys.slice(0, 8):
			print("   %s %.2f ms/frame  %.1f us/call" % [k, float(acc[k]) / frames / 1000.0, float(acc[k]) / maxf(float(calls[k]), 1.0)])
	quit(0)


func _median(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func _mean(values: Array[float]) -> float:
	var sum := 0.0
	for v in values:
		sum += v
	return sum / values.size()
