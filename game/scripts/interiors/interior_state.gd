class_name InteriorState
extends RefCounted

const LAYER_DROP := 1000.0

static var active := false
static var floor_y := 0.0
static var alarmed := {}
static var stats := {"door_in": 0, "door_out": 0, "res_out": 0, "res_in": 0}


static func reset() -> void:
	active = false
	floor_y = 0.0


static func ground(x: float, z: float) -> float:
	return floor_y if active else Terrain.height(x, z)


static func ground_at(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y, p.z) if active else Terrain.at(p)
