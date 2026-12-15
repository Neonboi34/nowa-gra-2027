class_name GroundClear
extends RefCounted

const WORLD_MASK := 1
const STUCK_FRACTION := 0.2

static var _query := PhysicsRayQueryParameters3D.new()


static func free_at(p: Vector2, radius: float) -> bool:
	return Sight.clear_at(p, radius)


static func blocked_ray(space: PhysicsDirectSpaceState3D, a: Vector2, b: Vector2, y: float) -> Dictionary:
	if space == null:
		return {}
	_query.from = Vector3(a.x, y, a.y)
	_query.to = Vector3(b.x, y, b.y)
	_query.collision_mask = WORLD_MASK
	return space.intersect_ray(_query)


static func line_free(space: PhysicsDirectSpaceState3D, a: Vector2, b: Vector2, y: float, radius: float) -> bool:
	if Sight.inside_building(b):
		return false
	var dir := (b - a).normalized()
	return blocked_ray(space, a, b + dir * radius, y).is_empty()


static func step(space: PhysicsDirectSpaceState3D, from: Vector2, move: Vector2, y: float, radius: float) -> Vector2:
	if move.length_squared() < 0.00000001:
		return move
	var dir := move.normalized()
	var to := from + move
	var hit := blocked_ray(space, from, to + dir * radius, y)
	var inside := Sight.inside_building(to)
	if hit.is_empty() and not inside:
		return move
	var n := Vector2.ZERO
	if not hit.is_empty():
		var hn: Vector3 = hit["normal"]
		n = Vector2(hn.x, hn.z)
	if n.length_squared() < 0.0001:
		n = -dir
	n = n.normalized()
	if n.dot(move) > 0.0:
		n = -n
	var slide := move - n * move.dot(n)
	if slide.length_squared() < 0.00000001:
		return Vector2.ZERO
	var slide_to := from + slide
	if Sight.inside_building(slide_to):
		return Vector2.ZERO
	if not blocked_ray(space, from, slide_to + slide.normalized() * radius, y).is_empty():
		return Vector2.ZERO
	return slide


static func settle(p: Vector2, margin := 0.5) -> Vector2:
	var q := p
	for i in 3:
		if not Sight.inside_building(q):
			return q
		q = Sight.eject(q, margin)
	return q
