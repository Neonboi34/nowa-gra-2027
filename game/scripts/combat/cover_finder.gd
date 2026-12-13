class_name CoverFinder
extends RefCounted

const MASK := 1 | 2
const RAY_BUDGET := 32
const DIRECTIONS := 16
const RINGS: Array[float] = [2.4, 4.8, 8.0, 12.8]
const EYE := Vector3(0, 1.3, 0)

static var _frame := -1
static var _remaining := 0

var cover := Vector3.INF
var peek := Vector3.INF
var threat := Vector3.INF
var searching := false
var origin := Vector3.ZERO
var _candidate := 0
var _score := INF
var _best := Vector3.INF
var _best_peek := Vector3.INF
var _query := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	_query.collision_mask = MASK
	_query.hit_from_inside = true


static func _reserve(count: int) -> bool:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_remaining = RAY_BUDGET
	if _remaining < count:
		return false
	_remaining -= count
	return true


func clear() -> void:
	cover = Vector3.INF
	peek = Vector3.INF
	searching = false


func start(from: Vector3, target: Vector3, ignore: RID = RID(), ignore_target: RID = RID()) -> void:
	clear()
	origin = from
	threat = target
	_candidate = 0
	_score = INF
	_best = Vector3.INF
	_best_peek = Vector3.INF
	_query.exclude = [ignore] if ignore.is_valid() else []
	if ignore_target.is_valid():
		var excluded := _query.exclude
		excluded.append(ignore_target)
		_query.exclude = excluded
	searching = true


func _blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	_query.from = from
	_query.to = to
	return not space.intersect_ray(_query).is_empty()


func step(space: PhysicsDirectSpaceState3D) -> void:
	for i in 8:
		if not searching or not _reserve(6):
			return
		var radius := RINGS[_candidate / DIRECTIONS]
		var angle := TAU * float(_candidate % DIRECTIONS) / DIRECTIONS
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * radius
		var point := origin + offset
		point.y += Terrain.height(point.x, point.z) - Terrain.height(origin.x, origin.z)
		var score := radius + point.distance_to(threat) * 0.15
		if score < _score and _blocked(space, point + EYE, threat + EYE):
			var side := Vector3(-offset.z, 0.0, offset.x).normalized() * 0.4
			var feet := Vector3.UP * 0.35
			if not (_blocked(space, origin + feet, point + feet)
					or _blocked(space, origin + feet + side, point + feet + side)
					or _blocked(space, origin + feet - side, point + feet - side)
					or _blocked(space, origin + EYE, point + EYE)):
				var edge := point.move_toward(origin, 2.4)
				_best = point
				_best_peek = origin if _blocked(space, edge + EYE, threat + EYE) else edge
				_score = score
		_candidate += 1
		if _candidate >= DIRECTIONS * RINGS.size() or (_best.is_finite() and _candidate % DIRECTIONS == 0):
			cover = _best
			peek = _best_peek
			searching = false


func recheck(space: PhysicsDirectSpaceState3D, target: Vector3) -> void:
	if not _reserve(2):
		return
	threat = target
	if not _blocked(space, cover + EYE, target + EYE) or _blocked(space, peek + EYE, target + EYE):
		clear()
