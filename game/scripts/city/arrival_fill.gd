class_name ArrivalFill
extends RefCounted

const JUMP := 45.0
const TIME := 4.0

var left := TIME

var _last := Vector2.INF


func step(p: Vector2, delta: float, loaded: bool) -> bool:
	if _last != Vector2.INF and _last.distance_to(p) > JUMP:
		left = TIME
	_last = p
	if left <= 0.0 or not loaded:
		return false
	left -= delta
	return true
