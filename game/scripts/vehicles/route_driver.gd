class_name RouteDriver
extends Node

@export var cruise_speed := 12.0
@export var stop_wait := 5.0
@export var lane_offset := 2.6

var vehicle: Vehicle
var route_name := ""
var path := PackedVector2Array()
var cum := PackedFloat32Array()
var total_len := 0.0
var stops: Array = []
var progress := 0.0
var next_stop := 0
var waiting := 0.0
var current_stop_name := ""
var enabled := true


func setup(v: Vehicle, route: Dictionary) -> void:
	vehicle = v
	route_name = route.get("name", "")
	var raw := PackedVector2Array()
	for p in route["pts"]:
		raw.append(Vector2(p[0], p[1]))
	path = _offset_path(raw, lane_offset)
	cum.resize(path.size())
	cum[0] = 0.0
	for i in range(1, path.size()):
		cum[i] = cum[i - 1] + path[i].distance_to(path[i - 1])
	total_len = cum[cum.size() - 1]
	var base_len := 0.0
	for i in range(1, raw.size()):
		base_len += raw[i].distance_to(raw[i - 1])
	var ratio := total_len / maxf(base_len, 1.0)
	for s in route.get("stops", []):
		stops.append({"d": float(s["d"]) * ratio, "name": s["name"]})
	stops.sort_custom(func(a, b): return a["d"] < b["d"])


func start_position() -> Transform3D:
	var p := point_at(0.0)
	var q := point_at(4.0)
	var d := (q - p).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(p.x, 0, p.y))


func _offset_path(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var d := Vector2.ZERO
		if i > 0:
			d += (pts[i] - pts[i - 1]).normalized()
		if i < n - 1:
			d += (pts[i + 1] - pts[i]).normalized()
		if d.length() < 0.001:
			out.append(pts[i])
			continue
		d = d.normalized()
		var right := Vector2(-d.y, d.x)
		out.append(pts[i] + right * off)
	return out


func point_at(dist: float) -> Vector2:
	if total_len <= 0.0:
		return path[0]
	dist = fposmod(dist, total_len)
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= dist:
			lo = mid
		else:
			hi = mid
	var seg := cum[hi] - cum[lo]
	var t := 0.0 if seg <= 0.0 else (dist - cum[lo]) / seg
	return path[lo].lerp(path[hi], t)


func _project(pos: Vector2, around: float) -> float:
	var best := around
	var best_d := INF
	var d := around - 10.0
	while d <= around + 40.0:
		var q := point_at(d)
		var dd := q.distance_squared_to(pos)
		if dd < best_d:
			best_d = dd
			best = d
		d += 1.0
	return best


func _physics_process(delta: float) -> void:
	if vehicle == null or not enabled or vehicle.driver != self:
		return
	var pos := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	progress = _project(pos, progress)
	var spd := vehicle.speed()
	var look := 7.0 + absf(spd) * 0.7
	var target := point_at(progress + look)
	var fwd3 := vehicle.forward()
	var fwd := Vector2(fwd3.x, fwd3.z).normalized()
	var to_t := (target - pos).normalized()
	var ang := fwd.angle_to(to_t)
	var steer_cmd := clampf(ang / 0.5, -1.0, 1.0)

	var curve := 0.0
	for k in [12.0, 24.0, 36.0]:
		var a := point_at(progress + k - 6.0)
		var b := point_at(progress + k)
		var c := point_at(progress + k + 6.0)
		curve = maxf(curve, absf((b - a).angle_to(c - b)))
	var want := cruise_speed * clampf(1.0 - curve * 1.6, 0.35, 1.0)

	if next_stop < stops.size():
		var sd: float = stops[next_stop]["d"]
		var dist_to_stop := sd - progress
		if dist_to_stop < -20.0:
			next_stop += 1
		elif dist_to_stop < 30.0:
			want = minf(want, maxf(0.0, dist_to_stop) * 0.45 + 0.6)
			if dist_to_stop < 2.0:
				want = 0.0
				if absf(spd) < 0.4:
					if waiting <= 0.0:
						waiting = stop_wait
						current_stop_name = stops[next_stop]["name"]
					else:
						waiting -= delta
						if waiting <= 0.0:
							waiting = 0.0
							next_stop += 1
	if progress >= total_len:
		progress -= total_len
		next_stop = 0
	if waiting > 0.0:
		want = 0.0

	if _blocked_ahead(fwd3, spd):
		want = 0.0

	var t := 0.0
	var b := 0.0
	if spd < want - 0.3:
		t = clampf((want - spd) * 0.4, 0.15, 1.0)
	elif spd > want + 0.5:
		b = clampf((spd - want) * 0.3, 0.1, 1.0)
	if want == 0.0 and absf(spd) < 0.6:
		b = 0.0
		t = 0.0
	vehicle.set_controls(t, b, steer_cmd, false)


func _blocked_ahead(fwd3: Vector3, spd: float) -> bool:
	var space := vehicle.get_world_3d().direct_space_state
	var from := vehicle.global_position + Vector3(0, 0.8, 0) + fwd3 * (vehicle.length * 0.5 + 0.3)
	var to := from + fwd3 * (6.0 + maxf(spd, 0.0) * 1.2)
	var q := PhysicsRayQueryParameters3D.create(from, to, 2 | 4)
	q.exclude = [vehicle.get_rid()]
	var hit := space.intersect_ray(q)
	return not hit.is_empty()
