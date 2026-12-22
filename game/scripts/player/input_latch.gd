class_name InputLatch
extends RefCounted

const HARD_TURN := 0.65
const STICK_NOISE := 0.025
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
	# A fresh key combination uses the screen axes. While steering gradually,
	# let the camera catch up only in proportion to deliberate stick travel.
	var turn := absf(_raw.angle_to(raw)) if _held else 0.0
	if not _held or turn >= HARD_TURN:
		_yaw = view_yaw
		_raw = raw
	elif turn > STICK_NOISE:
		var correction := turn * 0.75
		_yaw += clampf(angle_difference(_yaw, view_yaw), -correction, correction)
		_raw = raw
	_held = true
	return raw.rotated(-_yaw)


func reset() -> void:
	_held = false
	_raw = Vector2.ZERO
