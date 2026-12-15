class_name InputLatch
extends RefCounted

const CHANGE_ANGLE := 0.3
const CHANGE_LENGTH := 0.35
const STALE_MSEC := 250

var _raw := Vector2.ZERO
var _yaw := 0.0
var _held := false
var _last := 0


func map(raw: Vector2, view_yaw: float, now := -1) -> Vector2:
	if now < 0:
		now = Time.get_ticks_msec()
	if now - _last > STALE_MSEC:
		_held = false
	_last = now
	if raw.length() < 0.05:
		_held = false
		_raw = Vector2.ZERO
		_yaw = view_yaw
		return Vector2.ZERO
	if not _held or _changed(raw):
		_yaw = view_yaw
	_held = true
	_raw = raw
	return raw.rotated(-_yaw)


func reset() -> void:
	_held = false
	_raw = Vector2.ZERO


func _changed(raw: Vector2) -> bool:
	if absf(raw.length() - _raw.length()) > CHANGE_LENGTH:
		return true
	return absf(_raw.angle_to(raw)) > CHANGE_ANGLE
