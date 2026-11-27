class_name CharEvents
extends RefCounted

enum Kind { GUNSHOT, EXPLOSION, CRASH, HORN, SCREAM, FIGHT, HIT }

const PRIORITY := {Kind.GUNSHOT: 2.2, Kind.EXPLOSION: 3.0, Kind.CRASH: 1.6, Kind.HORN: 1.0, Kind.SCREAM: 1.7, Kind.FIGHT: 1.4, Kind.HIT: 1.2}
const FEAR := {Kind.GUNSHOT: 0.8, Kind.EXPLOSION: 1.0, Kind.CRASH: 0.35, Kind.HORN: 0.1, Kind.SCREAM: 0.45, Kind.FIGHT: 0.3, Kind.HIT: 0.25}
const LIFE := 3.0
const MAX_EVENTS := 48

static var events: Array = []


static func emit(pos: Vector3, radius: float, kind: int, strength := 1.0) -> void:
	var now := Time.get_ticks_msec() * 0.001
	while not events.is_empty() and now - float(events[0][3]) > LIFE:
		events.pop_front()
	if events.size() >= MAX_EVENTS:
		events.pop_front()
	events.append([pos, radius, kind, now, strength])


static func strongest_near(p: Vector3) -> Array:
	var now := Time.get_ticks_msec() * 0.001
	var best: Array = []
	var best_s := 0.0
	for e in events:
		var age := now - float(e[3])
		if age > LIFE:
			continue
		var d := Vector2(p.x - (e[0] as Vector3).x, p.z - (e[0] as Vector3).z).length()
		var r: float = e[1]
		if d > r:
			continue
		var sc := float(PRIORITY.get(e[2], 1.0)) * float(e[4]) * (1.0 - d / r * 0.6) * (1.0 - age / LIFE)
		if sc > best_s:
			best_s = sc
			best = [e[0], e[2], sc, d]
	return best
