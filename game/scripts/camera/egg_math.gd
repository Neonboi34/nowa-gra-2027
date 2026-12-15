class_name EggMath
extends RefCounted

const MIN_HEIGHT := 1.2
const MIN_HEIGHT_STEEP := 2.6
const SIDE_MARGIN := -0.25
const SIDE_MARGIN_STEEP := -3.0
const RADIUS_STEEP := 0.5
const STEEP_FROM := 50.0
const STEEP_TO := 88.0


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
