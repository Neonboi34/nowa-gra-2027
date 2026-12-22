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
const LEDGE_STEP := 0.35
const LEDGE_MAX := 2.2
const LEDGE_KEEP := 0.34
const LEDGE_SENSE := 0.6
const LEDGE_REACH := 0.8
const LEDGE_LAND := 0.45
const LEDGE_DUR_MIN := 0.82
const LEDGE_DUR_MAX := 0.95
const PATH_BAND := 0.5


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


static func _height(p: Vector2) -> float:
	return WorldChunk.ground_height(p.x, p.y)


static func stepped(a: Vector2, b: Vector2) -> bool:
	var count := maxi(1, ceili(a.distance_to(b) / 0.08))
	var last := _height(a)
	for i in range(1, count + 1):
		var h := _height(a.lerp(b, float(i) / count))
		if h - last > 0.2:
			return true
		last = h
	return false


static func high_side(p: Vector2, feet: float, radius: float) -> Vector2:
	var sum := Vector2.ZERO
	for i in 16:
		var d := Vector2.from_angle(TAU * i / 16.0)
		var q := p + d * radius
		if _height(q) - feet > LEDGE_STEP and stepped(p, q):
			sum += d
	return sum.normalized()


static func hold(before: Vector3, after: Vector3) -> Vector3:
	var from := Vector2(before.x, before.z)
	var to := Vector2(after.x, after.z)
	if from.is_equal_approx(to):
		return after
	var feet := _height(from)
	for i in 2:
		var n := high_side(to, feet, LEDGE_KEEP)
		var into := (to - from).dot(n)
		if into <= 0.0:
			break
		to -= n * into
	if _height(to) - feet > LEDGE_STEP and stepped(from, to):
		to = from
	return Vector3(to.x, after.y, to.y)


static func _edge_at(from: Vector2, dir: Vector2, feet: float) -> float:
	var t := 0.04
	while t <= LEDGE_REACH:
		if _height(from + dir * t) - feet > LEDGE_STEP:
			return t if stepped(from + dir * maxf(t - 0.08, 0.0), from + dir * t) else -1.0
		t += 0.04
	return -1.0


static func path_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, above: float) -> bool:
	var run := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var length := run.length()
	if length < 0.01:
		return true
	var box := BoxShape3D.new()
	box.size = Vector3(CAP_RADIUS * 1.6, PATH_BAND, length)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	var mid := from + run * 0.5
	mid.y = above + 0.05 + PATH_BAND * 0.5
	q.transform = Transform3D(Basis.looking_at(run / length), mid)
	q.collision_mask = WORLD_MASK
	for hit: Dictionary in space.intersect_shape(q, 8):
		if solid(hit["collider"]):
			return false
	return true


static func ledge(space: PhysicsDirectSpaceState3D, pos: Vector3, want: Vector2) -> Dictionary:
	var from := Vector2(pos.x, pos.z)
	var feet := _height(from)
	if absf(pos.y - feet) > 0.3:
		return {}
	var n := high_side(from, feet, LEDGE_SENSE)
	if n == Vector2.ZERO or want.normalized().dot(n) < 0.55:
		return {}
	var side := n.orthogonal() * 0.2
	var a := _edge_at(from + side, n, feet)
	var b := _edge_at(from - side, n, feet)
	if a >= 0.0 and b >= 0.0:
		var along := (side * 2.0 + n * (a - b)).normalized()
		var exact := along.orthogonal()
		if exact.dot(n) < 0.0:
			exact = -exact
		if exact.dot(n) > 0.7:
			n = exact
	var edge := _edge_at(from, n, feet)
	if edge < 0.0:
		return {}
	var at := from + n * (edge + LEDGE_LAND)
	var top := _height(at)
	var rise := top - feet
	if rise <= LEDGE_STEP or rise > LEDGE_MAX:
		return {}
	var land := Vector3(at.x, top, at.y)
	if not is_free(space, land) or not path_clear(space, pos, land, top):
		return {}
	var lip := from + n * edge
	return {"to": land, "edge": edge, "normal": Vector3(n.x, 0.0, n.y), "lip": Vector3(lip.x, top, lip.y), "rise": rise,
		"dur": lerpf(LEDGE_DUR_MIN, LEDGE_DUR_MAX, clampf((rise - LEDGE_STEP) / 1.2, 0.0, 1.0))}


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
			if not path_clear(space, pos, land, ref + max_top):
				return {}
			var dur := DUR_CLIMB if swim else lerpf(DUR_MIN, DUR_MAX, clampf((top - 0.35) / 1.05, 0.0, 1.0))
			return {"to": land, "top": ref + top, "dur": dur, "swim": swim}
		t += LAND_STEP
	return {}
