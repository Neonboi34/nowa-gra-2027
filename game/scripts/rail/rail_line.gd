class_name RailLine
extends RefCounted

const LATERAL_ACCEL := 1.25
const MIN_LIMIT := 6.0

var id := ""
var line_name := ""
var length := 0.0
var step := 2.0
var points := PackedVector3Array()
var curve_limit := PackedFloat32Array()
var has_loop := false
var loop_s0 := 0.0
var loop_s1 := 0.0
var loop_ease := 40.0
var loop_offset := 0.0
var loop_side := 1.0
var speed_cap := 22.0


static func smooth(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func setup(d: Dictionary, cap: float) -> void:
	id = String(d.get("id", "line"))
	line_name = String(d.get("name", id))
	speed_cap = cap
	var raw: Array = d["points"]
	points = PackedVector3Array()
	for p: Array in raw:
		points.append(Vector3(p[0], p[1], p[2]))
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	length = total
	step = length / float(points.size() - 1)
	var loop: Dictionary = d.get("loop", {})
	has_loop = not loop.is_empty()
	if has_loop:
		loop_s0 = loop["s0"]
		loop_s1 = loop["s1"]
		loop_ease = loop["ease"]
		loop_offset = loop["offset"]
		loop_side = float(loop["side"])
	_build_limits()


func _build_limits() -> void:
	curve_limit = PackedFloat32Array()
	curve_limit.resize(points.size())
	var span := maxi(2, roundi(14.0 / step))
	for i in points.size():
		var a := points[clampi(i - span, 0, points.size() - 1)]
		var b := points[i]
		var c := points[clampi(i + span, 0, points.size() - 1)]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var bc := Vector2(c.x - b.x, c.z - b.z)
		var turn := absf(ab.angle_to(bc))
		var arc := (ab.length() + bc.length()) * 0.5
		var limit := speed_cap
		if turn > 0.002:
			var radius := arc / turn
			limit = clampf(sqrt(LATERAL_ACCEL * radius), MIN_LIMIT, speed_cap)
		curve_limit[i] = limit
	var smoothed := curve_limit.duplicate()
	for pass_i in 3:
		for i in range(1, points.size() - 1):
			smoothed[i] = minf(smoothed[i], (smoothed[i - 1] + smoothed[i + 1]) * 0.5 + 0.5)
		curve_limit = smoothed.duplicate()


func limit_at(s: float) -> float:
	var f := clampf(s, 0.0, length) / step
	var i := mini(int(f), points.size() - 2)
	return lerpf(curve_limit[i], curve_limit[i + 1], f - i)


func min_limit_between(a: float, b: float) -> float:
	var lo := clampf(minf(a, b), 0.0, length)
	var hi := clampf(maxf(a, b), 0.0, length)
	var best := speed_cap
	var i := int(lo / step)
	var j := mini(int(hi / step) + 1, points.size() - 1)
	for k in range(i, j + 1):
		best = minf(best, curve_limit[k])
	return best


func pos(s: float) -> Vector3:
	var f := clampf(s, 0.0, length) / step
	var i := mini(int(f), points.size() - 2)
	return points[i].lerp(points[i + 1], f - i)


func tangent(s: float) -> Vector3:
	var f := clampf(s, 0.0, length) / step
	var i := mini(int(f), points.size() - 2)
	var a := points[maxi(i - 1, 0)]
	var b := points[mini(i + 2, points.size() - 1)]
	var near := (points[i + 1] - points[i])
	var wide := (b - a)
	var t := (near.normalized() * 0.5 + wide.normalized() * 0.5)
	return t.normalized()


func flat_tangent(s: float) -> Vector3:
	var t := tangent(s)
	t.y = 0.0
	return t.normalized()


func normal(s: float) -> Vector3:
	var t := flat_tangent(s)
	return Vector3(-t.z, 0.0, t.x)


func lane_offset(s: float) -> float:
	if not has_loop:
		return 0.0
	return loop_offset * loop_side * smooth((s - loop_s0) / loop_ease) * smooth((loop_s1 - s) / loop_ease)


func lane_pos(s: float, lane: int) -> Vector3:
	var p := pos(s)
	if lane == 0 or not has_loop:
		return p
	return p + normal(s) * lane_offset(s)


func frame_basis(s: float, lane: int, dir: float) -> Basis:
	var t := tangent(s) * dir
	if lane != 0 and has_loop:
		var ahead := lane_pos(s + 0.5 * dir, lane) - lane_pos(s - 0.5 * dir, lane)
		if ahead.length() > 0.01:
			t = ahead.normalized()
	return Basis.looking_at(t, Vector3.UP)


func nearest(p: Vector3, lane := 0, from_s := 0.0, to_s := -1.0) -> Dictionary:
	var hi := length if to_s < 0.0 else to_s
	var i0 := clampi(int(from_s / step), 0, points.size() - 1)
	var i1 := clampi(ceili(hi / step), 0, points.size() - 1)
	var best_d := INF
	var best_s := 0.0
	var best_lat := 0.0
	for i in range(i0, i1 + 1):
		var s := i * step
		var q := lane_pos(s, lane) if lane != 0 else points[i]
		var dx := p.x - q.x
		var dz := p.z - q.z
		var d := dx * dx + dz * dz
		if d < best_d:
			best_d = d
			best_s = s
	var lo := maxf(best_s - step, 0.0)
	var up := minf(best_s + step, length)
	for k in 8:
		var m1 := lo + (up - lo) / 3.0
		var m2 := up - (up - lo) / 3.0
		var q1 := lane_pos(m1, lane)
		var q2 := lane_pos(m2, lane)
		if Vector2(p.x - q1.x, p.z - q1.z).length_squared() < Vector2(p.x - q2.x, p.z - q2.z).length_squared():
			up = m2
		else:
			lo = m1
	best_s = (lo + up) * 0.5
	var q := lane_pos(best_s, lane)
	var t := flat_tangent(best_s)
	var rel := Vector2(p.x - q.x, p.z - q.z)
	best_lat = rel.dot(Vector2(-t.z, t.x))
	return {"s": best_s, "lateral": best_lat, "dist": rel.length(), "pos": q}
