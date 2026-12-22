class_name LookPool
extends RefCounted

enum Mode { RANDOM, UNIFORM, TINTED }

const TARGETS := [6, 4, 2]

static var _mutex := Mutex.new()
static var _ready: Dictionary = {}
static var _busy: Dictionary = {}
static var _tasks: Array[int] = []


static func spec_key(mode: int, jacket: Color, cap: Color) -> String:
	return "%d_%s_%s" % [mode, jacket.to_html(true), cap.to_html(true)]


static func take(mode: int, jacket := Color.WHITE, cap := Color.WHITE) -> CharLook:
	var key := spec_key(mode, jacket, cap)
	var got: Array = []
	_mutex.lock()
	var list: Array = _ready.get(key, [])
	if not list.is_empty():
		got = list.pop_back()
	_mutex.unlock()
	_refill(key, mode, jacket, cap)
	if got.is_empty():
		return null
	var l: CharLook = got[0]
	CharMesh.store(l, got[1])
	return l


static func available(mode: int, jacket := Color.WHITE, cap := Color.WHITE) -> bool:
	_mutex.lock()
	var n := (_ready.get(spec_key(mode, jacket, cap), []) as Array).size()
	_mutex.unlock()
	return n > 0


static func prime(mode: int, jacket := Color.WHITE, cap := Color.WHITE) -> void:
	_refill(spec_key(mode, jacket, cap), mode, jacket, cap)


static func _refill(key: String, mode: int, jacket: Color, cap: Color) -> void:
	_mutex.lock()
	var have: int = (_ready.get(key, []) as Array).size() + int(_busy.get(key, 0))
	var want: int = TARGETS[mode] - have
	if want > 0:
		_busy[key] = int(_busy.get(key, 0)) + want
	_mutex.unlock()
	_reap()
	for i in maxi(want, 0):
		if DisplayServer.get_name() == "headless":
			_make.call_deferred(key, mode, jacket, cap)
		else:
			_tasks.append(WorkerThreadPool.add_task(_make.bind(key, mode, jacket, cap), false, "look"))


static func _reap() -> void:
	var i := _tasks.size() - 1
	while i >= 0:
		if WorkerThreadPool.is_task_completed(_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_tasks[i])
			_tasks.remove_at(i)
		i -= 1


static func _make(key: String, mode: int, jacket: Color, cap: Color) -> void:
	var t0 := Prof.t()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var l: CharLook
	if mode == Mode.UNIFORM:
		l = CharLook.uniform(jacket, cap, rng)
	else:
		l = CharLook.random(rng)
		if mode == Mode.TINTED:
			l.jacket = jacket
	var m := CharMesh.build_mesh(l)
	_mutex.lock()
	var list: Array = _ready.get(key, [])
	list.append([l, m])
	_ready[key] = list
	_busy[key] = int(_busy.get(key, 1)) - 1
	_mutex.unlock()
	Prof.add_async(&"look_build", t0)
