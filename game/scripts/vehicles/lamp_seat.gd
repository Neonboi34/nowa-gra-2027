class_name LampSeat
extends RefCounted

const LIFT := 0.012
const REACH := 0.3
const STEP := 0.02
const MAX_SHIFT := 0.5

static var _cache: Dictionary = {}
static var _res: Dictionary = {}


static func _tops(mesh: Mesh) -> PackedVector3Array:
	var key := mesh.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	var out := PackedVector3Array()
	var am := mesh as ArrayMesh
	if am != null and am.get_surface_count() > 0:
		var verts: PackedVector3Array = am.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for t in range(0, verts.size() - 2, 3):
			var a := verts[t]
			var n := (verts[t + 2] - a).cross(verts[t + 1] - a)
			if n.y > 0.3 * n.length() and n.length_squared() > 1e-10:
				out.append(a)
				out.append(verts[t + 1])
				out.append(verts[t + 2])
	_cache[key] = out
	return out


static func top_at(tops: PackedVector3Array, x: float, z: float, y_ref: float) -> float:
	var best := -INF
	var gap := INF
	for t in range(0, tops.size() - 2, 3):
		var a := tops[t]
		var b := tops[t + 1]
		var c := tops[t + 2]
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-9:
			continue
		var l1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var l2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		var l3 := 1.0 - l1 - l2
		if l1 < -0.002 or l2 < -0.002 or l3 < -0.002:
			continue
		var y := l1 * a.y + l2 * b.y + l3 * c.y
		var g := absf(y - y_ref)
		if g < gap and g < REACH:
			gap = g
			best = y
	return best


static func seat(mesh: Mesh, pos: Vector3, half: Vector2) -> Vector3:
	var key := "%d|%.3f|%.3f|%.3f|%.3f|%.3f" % [mesh.get_instance_id(), pos.x, pos.y, pos.z, half.x, half.y]
	if _res.has(key):
		return _res[key]
	var out := _seat(mesh, pos, half)
	_res[key] = out
	return out


static func _seat(mesh: Mesh, pos: Vector3, half: Vector2) -> Vector3:
	var tops := _tops(mesh)
	if tops.is_empty():
		return pos
	var toward := -signf(pos.z) if absf(pos.z) > 0.01 else 0.0
	var shift := 0.0
	while shift <= MAX_SHIFT:
		var z := pos.z + toward * shift
		var top := -INF
		var ok := true
		for dx in [-1.0, 0.0, 1.0]:
			for dz in [-1.0, 0.0, 1.0]:
				var y := top_at(tops, pos.x + dx * half.x, z + dz * half.y, pos.y - LIFT)
				if y == -INF:
					ok = false
				else:
					top = maxf(top, y)
		if ok:
			var out := Vector3(pos.x, top + LIFT, z)
			if out.distance_to(pos) < 0.015:
				return pos
			return out
		shift += STEP
	return pos
