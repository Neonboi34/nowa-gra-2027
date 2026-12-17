class_name WaterState
extends RefCounted

enum { DRY, WADE, SWIM }

const WADE_IN := 0.3
const WADE_OUT := 0.25
const SWIM_IN := 1.0
const SWIM_OUT := 0.9
const WADE_K := 0.6
const SWIM_SPEED := 2.0
const SWIM_DROP := 1.05
const CAR_WET := 0.25
const CAR_FLOOD_ABS := 0.9
const CAR_FLOOD_FRAC := 0.55
const CAR_SINK_DROP := 1.6
const CAR_SINK_TIME := 4.0
const CAR_EJECT_DELAY := 1.5
const CAR_FLOOD_DELAY := 3.0
const CAR_FLOOD_RATE_MAX := 2.0
const CAR_DRY_RATE := 0.5
const SKIP_SPEED := 20.0
const SKIP_DEPTH := 0.6
const SKIP_KEEP := 0.76
const SKIP_GRAVITY := 12.0


static func depth_at(x: float, z: float) -> float:
	if not Terrain.has_water():
		return 0.0
	return Terrain.water_depth(x, z)


static func char_state(depth: float, prev: int) -> int:
	if prev == SWIM:
		if depth > SWIM_OUT:
			return SWIM
		return WADE if depth > WADE_OUT else DRY
	if depth > SWIM_IN:
		return SWIM
	if prev == WADE:
		return WADE if depth > WADE_OUT else DRY
	return WADE if depth > WADE_IN else DRY


static func speed_k(state: int, base_speed: float) -> float:
	if state == SWIM:
		return minf(1.0, SWIM_SPEED / maxf(base_speed, 0.01))
	if state == WADE:
		return WADE_K
	return 1.0


static func swim_y(level: float) -> float:
	return level - SWIM_DROP


static func foot_y(p: Vector3, state: int, surface: WorldChunk.SurfaceCache, delta: float, bob := 0.0) -> float:
	if state != SWIM:
		return surface.height(p.x, p.z, delta)
	var target := swim_y(Terrain.water_level(p.x, p.z)) + bob
	if delta == 0.0 or absf(target - p.y) > 0.5:
		return target
	return lerpf(p.y, target, 1.0 - exp(-15.0 * delta))


static func flood_depth(body_height: float) -> float:
	return minf(CAR_FLOOD_ABS, CAR_FLOOD_FRAC * body_height)


static func vehicle_flooded(depth: float, body_height: float) -> bool:
	return depth > flood_depth(body_height)


static func vehicle_drag(depth: float, body_height: float) -> float:
	if depth <= CAR_WET:
		return 0.0
	var span := maxf(flood_depth(body_height) - CAR_WET, 0.05)
	return lerpf(0.3, 1.1, clampf((depth - CAR_WET) / span, 0.0, 1.0))


static func skip_speed(mass: float) -> float:
	return SKIP_SPEED * maxf(1.0, sqrt(mass / 1350.0))


static func skip_lift(speed: float) -> float:
	return clampf(speed * 0.26, 3.0, 8.0)


static func soak_step(soak: float, depth: float, body_height: float, delta: float) -> float:
	if vehicle_flooded(depth, body_height):
		return soak + delta * clampf(depth / flood_depth(body_height), 1.0, CAR_FLOOD_RATE_MAX)
	return maxf(0.0, soak - delta * CAR_DRY_RATE)


static func sink_target(level: float, ground: float, depth: float) -> float:
	var k := smoothstep(CAR_WET, CAR_FLOOD_ABS, depth)
	return minf(0.0, level - CAR_SINK_DROP - ground) * k
