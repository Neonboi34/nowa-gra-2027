class_name Prof
extends RefCounted

static var on := false
static var acc: Dictionary = {}
static var calls: Dictionary = {}
static var events: PackedStringArray = PackedStringArray()
static var _async_acc: Dictionary = {}
static var _async_calls: Dictionary = {}
static var _async_max: Dictionary = {}
static var _mutex := Mutex.new()


static func t() -> int:
	return Time.get_ticks_usec() if on else 0


static func add(key: StringName, t0: int) -> void:
	if not on:
		return
	var dt := Time.get_ticks_usec() - t0
	acc[key] = int(acc.get(key, 0)) + dt
	calls[key] = int(calls.get(key, 0)) + 1


static func add_async(key: StringName, t0: int) -> void:
	if not on:
		return
	var dt := Time.get_ticks_usec() - t0
	_mutex.lock()
	_async_acc[key] = int(_async_acc.get(key, 0)) + dt
	_async_calls[key] = int(_async_calls.get(key, 0)) + 1
	_async_max[key] = maxi(int(_async_max.get(key, 0)), dt)
	_mutex.unlock()


static func event(text: String) -> void:
	if on:
		events.append(text)


static func take_frame() -> Array:
	var out := [acc, calls, events]
	acc = {}
	calls = {}
	events = PackedStringArray()
	return out


static func take_async() -> Array:
	_mutex.lock()
	var out := [_async_acc, _async_calls, _async_max]
	_async_acc = {}
	_async_calls = {}
	_async_max = {}
	_mutex.unlock()
	return out
