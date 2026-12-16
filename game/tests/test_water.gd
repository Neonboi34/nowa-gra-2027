extends SceneTree

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _foot(x: float, z: float) -> float:
	var state := WaterState.char_state(WaterState.depth_at(x, z), WaterState.DRY)
	return WaterState.foot_y(Vector3(x, 0.0, z), state, WorldChunk.SurfaceCache.new(), 0.0)


func _init() -> void:
	var saved_data := Terrain.data
	var saved_water := Terrain.water
	Terrain.w = 6
	Terrain.h = 6
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = 4.0
	Terrain.data = PackedFloat32Array()
	Terrain.water = PackedFloat32Array()
	Terrain.data.resize(36)
	Terrain.water.resize(36)
	Terrain.water.fill(Terrain.NO_WATER)
	_check(WaterState.depth_at(5.0, 5.0) == 0.0, "no water data gives zero depth")
	_check(_foot(5.0, 5.0) == 0.0, "foot_y dry")
	for iz in 6:
		for ix in 6:
			Terrain.data[iz * 6 + ix] = 10.0 - (1.8 if ix >= 2 and ix <= 4 else 0.0) - (0.6 if ix == 1 or ix == 5 else 0.0)
			if ix >= 1 and ix <= 5:
				Terrain.water[iz * 6 + ix] = 10.0
	_check(Terrain.has_water(), "has_water with matching grid")
	_check(is_equal_approx(WaterState.depth_at(12.0, 8.0), 1.8), "mid river depth 1.8")
	_check(is_equal_approx(WaterState.depth_at(4.0, 8.0), 0.6), "bank depth 0.6")
	_check(WaterState.depth_at(0.0, 8.0) == 0.0, "dry bank zero depth")
	_check(WaterState.depth_at(6.0, 8.0) > 0.6 and WaterState.depth_at(6.0, 8.0) < 1.8, "depth interpolates on slope")
	_check(is_equal_approx(_foot(12.0, 8.0), 10.0 - WaterState.SWIM_DROP), "foot_y swims at deep point")
	_check(is_equal_approx(_foot(4.0, 8.0), 9.4), "foot_y follows ground when wading")

	var D := WaterState.DRY
	var W := WaterState.WADE
	var S := WaterState.SWIM
	_check(WaterState.char_state(0.1, D) == D, "dry below wade threshold")
	_check(WaterState.char_state(0.35, D) == W, "wade above 0.3")
	_check(WaterState.char_state(0.28, W) == W, "wade hysteresis holds")
	_check(WaterState.char_state(0.2, W) == D, "wade exits below 0.25")
	_check(WaterState.char_state(1.05, W) == S, "swim above 1.0")
	_check(WaterState.char_state(0.95, S) == S, "swim hysteresis holds")
	_check(WaterState.char_state(0.8, S) == W, "swim exits to wade below 0.9")
	_check(WaterState.char_state(1.5, D) == S, "teleport into deep water swims")
	_check(is_equal_approx(WaterState.speed_k(W, 4.2), 0.6), "wade speed factor")
	_check(is_equal_approx(WaterState.speed_k(S, 4.2) * 4.2, 2.0), "swim speed 2 m/s")
	_check(WaterState.speed_k(S, 1.0) == 1.0, "swim never speeds up slow walkers")
	_check(WaterState.speed_k(D, 4.2) == 1.0, "dry speed factor")

	_check(not WaterState.vehicle_flooded(0.5, 1.45), "car not flooded at 0.5")
	_check(not WaterState.vehicle_flooded(0.75, 1.45), "car not flooded at 0.75")
	_check(WaterState.vehicle_flooded(0.85, 1.45), "car flooded above 55 percent of height")
	_check(WaterState.vehicle_flooded(0.7, 1.0), "short body floods at lower depth")
	_check(is_equal_approx(WaterState.flood_depth(3.5), 0.9), "tall body capped at 0.9")
	_check(WaterState.vehicle_drag(0.2, 1.45) == 0.0, "no drag in puddles")
	_check(WaterState.vehicle_drag(0.5, 1.45) > 0.3, "ford drag")
	_check(WaterState.vehicle_drag(0.7, 1.45) > WaterState.vehicle_drag(0.4, 1.45), "drag grows with depth")
	_check(is_equal_approx(WaterState.sink_target(10.0, 9.0, 1.0), 10.0 - 1.6 - 9.0), "sink target below bed")
	_check(WaterState.sink_target(10.0, 5.0, 5.0) == 0.0, "very deep bed needs no extra sink")
	_check(WaterState.sink_target(10.0, 12.0, 0.0) == 0.0, "no sink on dry land above the water level")
	var soak := 0.0
	for i in 10:
		soak = WaterState.soak_step(soak, 0.85, 1.45, 0.1)
	_check(soak < WaterState.CAR_FLOOD_DELAY, "one second in deep water does not flood")
	for i in 30:
		soak = WaterState.soak_step(soak, 0.85, 1.45, 0.1)
	_check(soak >= WaterState.CAR_FLOOD_DELAY, "four seconds in deep water flood")
	_check(WaterState.soak_step(1.0, 0.0, 1.45, 0.1) < 1.0, "engine dries on land")

	Terrain.data = saved_data
	Terrain.water = saved_water
	Terrain.w = 0
	Terrain.h = 0
	_check(not Terrain.has_water(), "no water after reset")
	_check(WaterState.depth_at(1.0, 1.0) == 0.0, "reset depth zero")
	if _fails > 0:
		print("FAILED: ", _fails)
	else:
		print("ALL OK")
	quit(1 if _fails > 0 else 0)
