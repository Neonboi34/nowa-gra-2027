class_name EggMath
extends RefCounted

const MIN_HEIGHT := 1.2
const MIN_HEIGHT_STEEP := 2.6
const SIDE_MARGIN := -0.4
const SIDE_MARGIN_STEEP := -3.0
const RADIUS_STEEP := 0.5
const STEEP_FROM := 50.0
const STEEP_TO := 88.0
const RADIUS_BASE := 1.6
const RADIUS_ZOOM := 0.55
const RADIUS_EXTENT := 0.7
const RADIUS_EXTENT_PAD := 1.0
const CROWN_SHRINK := 0.85
const BLOCK_POINTS := 2
const RISE_TIME := 0.12
const FALL_TIME := 0.3
const HOLD_TIME := 0.25


static func radius_for(zoom: float, extent: float) -> float:
	var base := RADIUS_BASE + RADIUS_ZOOM * zoom
	if extent <= 0.0:
		return base
	return maxf(base, extent * RADIUS_EXTENT + RADIUS_EXTENT_PAD)


static func step_strength(cur: float, blocked: bool, hold: float, delta: float) -> float:
	if blocked or hold > 0.0:
		return move_toward(cur, 1.0, delta / RISE_TIME)
	return move_toward(cur, 0.0, delta / FALL_TIME)


static func segment_hits_crown(a: Vector3, b: Vector3, center: Vector3, rh: float, rv: float) -> bool:
	var k := rh / maxf(rv, 0.05)
	var sa := Vector3(a.x, a.y * k, a.z)
	var sb := Vector3(b.x, b.y * k, b.z)
	var sc := Vector3(center.x, center.y * k, center.z)
	var d := sb - sa
	var len2 := d.length_squared()
	if len2 < 0.0001:
		return false
	var t := clampf((sc - sa).dot(d) / len2, 0.0, 1.0)
	var r := rh * CROWN_SHRINK
	return (sa + d * t).distance_squared_to(sc) < r * r


static func blocked_points(points: Array[Vector3], cam_pos: Vector3, crowns: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(points.size())
	if points.is_empty():
		return out
	var anchor := Vector3.ZERO
	for p in points:
		anchor += p
	anchor /= float(points.size())
	var spread := 0.0
	for p in points:
		spread = maxf(spread, p.distance_to(anchor))
	for i in range(0, crowns.size(), 5):
		var center := Vector3(crowns[i], crowns[i + 2], crowns[i + 1])
		var rh := crowns[i + 3]
		var rv := crowns[i + 4]
		if not segment_hits_crown(cam_pos, anchor, center, rh + spread, rv + spread):
			continue
		for j in points.size():
			if out[j] == 0 and segment_hits_crown(cam_pos, points[j], center, rh, rv):
				out[j] = 1
	return out


static func steepness(pitch_deg: float) -> float:
	return smoothstep(STEEP_FROM, STEEP_TO, absf(pitch_deg))


static func cut_weight(wp: Vector3, cam_pos: Vector3, right: Vector3, up: Vector3, fwd: Vector3,
		fh: Vector3, chest: Vector3, foot: float, radius: float, steep: float) -> float:
	var min_h := lerpf(MIN_HEIGHT, MIN_HEIGHT_STEEP, steep)
	var hgt := wp.y - foot
	var hf := smoothstep(min_h, min_h + 0.7, hgt)
	if hf <= 0.0:
		return 0.0
	var rel := wp - cam_pos
	var depth := rel.dot(fwd)
	if depth < 0.1:
		return 0.0
	var prel := chest - cam_pos
	var pz := maxf(prel.dot(fwd), 1.0)
	var s := Vector2(rel.dot(right), rel.dot(up)) / depth
	var d := (s - Vector2(prel.dot(right), prel.dot(up)) / pz) * pz
	var rad := radius * lerpf(1.0, RADIUS_STEEP, steep)
	var e := Vector2(d.x / (rad * 1.3), d.y / (rad * 0.95)).length()
	if e >= 1.0:
		return 0.0
	var edge := 1.0 - smoothstep(0.62, 1.0, e)
	var hd := prel.dot(fh) - rel.dot(fh)
	var margin := lerpf(SIDE_MARGIN, SIDE_MARGIN_STEEP, steep)
	var side := smoothstep(margin, margin + 0.55, hd)
	return edge * side * hf
