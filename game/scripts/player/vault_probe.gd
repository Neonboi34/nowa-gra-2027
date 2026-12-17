class_name VaultProbe
extends RefCounted

const MIN_TOP := 0.3
const MIN_TOP_SWIM := 0.25
const MAX_TOP := 1.6
const MAX_TOP_SWIM := 1.9
const RAY_STEP := 0.08
const RAY_LEN := 1.1
const MAX_SPAN := 3.0
const LAND_STEP := 0.2
const MAX_DROP := 3.0
const CAP_RADIUS := 0.33
const CAP_HEIGHT := 1.7
const WORLD_MASK := 1
const BODY_MASK := 1 | 2
const DUR_MIN := 0.45
const DUR_MAX := 0.7
const DUR_CLIMB := 0.9


static func solid(collider: Object) -> bool:
	return collider is StaticBody3D and not collider is AnimatableBody3D


static func foot_at(x: float, z: float) -> float:
	var state := WaterState.char_state(WaterState.depth_at(x, z), WaterState.DRY)
	if state == WaterState.SWIM:
		return WaterState.swim_y(Terrain.water_level(x, z))
	return WorldChunk.ground_height(x, z)


static func is_free(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = CAP_RADIUS
	cap.height = CAP_HEIGHT
	q.shape = cap
	q.transform = Transform3D(Basis(), p + Vector3(0.0, CAP_HEIGHT * 0.5 + 0.03, 0.0))
	q.collision_mask = BODY_MASK
	return space.intersect_shape(q, 1).is_empty()


static func plan(space: PhysicsDirectSpaceState3D, pos: Vector3, fwd: Vector3, swim: bool) -> Dictionary:
	var ref := pos.y
	if swim:
		var level := Terrain.water_level(pos.x, pos.z)
		ref = level if level > Terrain.NO_WATER * 0.5 else pos.y + WaterState.SWIM_DROP
	var min_top := MIN_TOP_SWIM if swim else MIN_TOP
	var max_top := MAX_TOP_SWIM if swim else MAX_TOP
	var top := 0.0
	var contact := INF
	var h := min_top
	while h <= max_top + RAY_STEP * 1.5:
		var from := Vector3(pos.x, ref + h, pos.z)
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * RAY_LEN, WORLD_MASK)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and solid(hit["collider"]):
			if h > max_top:
				return {}
			top = h + RAY_STEP
			contact = minf(contact, (hit["position"] - from).dot(fwd))
		h += RAY_STEP
	if contact == INF:
		return {}
	var t := contact + 0.3
	while t <= contact + MAX_SPAN:
		var at := pos + fwd * t
		var gy := foot_at(at.x, at.z)
		var land := Vector3(at.x, gy, at.z)
		var wet_ok := WaterState.char_state(WaterState.depth_at(at.x, at.z), WaterState.DRY) != WaterState.SWIM
		var span_ok := gy <= ref + top + 0.05 and gy >= ref - MAX_DROP
		if span_ok and (wet_ok or not swim) and is_free(space, land):
			var dur := DUR_CLIMB if swim else lerpf(DUR_MIN, DUR_MAX, clampf((top - 0.35) / 1.05, 0.0, 1.0))
			return {"to": land, "top": ref + top, "dur": dur, "swim": swim}
		t += LAND_STEP
	return {}
