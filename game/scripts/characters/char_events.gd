class_name CharEvents
extends RefCounted

enum Kind { GUNSHOT, EXPLOSION, CRASH, HORN, SCREAM, FIGHT, HIT, BODY }

const PRIORITY := {Kind.GUNSHOT: 2.2, Kind.EXPLOSION: 3.0, Kind.CRASH: 1.6, Kind.HORN: 1.0, Kind.SCREAM: 1.7, Kind.FIGHT: 1.4, Kind.HIT: 1.2}
const FEAR := {Kind.GUNSHOT: 0.8, Kind.EXPLOSION: 1.0, Kind.CRASH: 0.35, Kind.HORN: 0.1, Kind.SCREAM: 0.45, Kind.FIGHT: 0.3, Kind.HIT: 0.25}
const LIFE := 3.0
const MAX_EVENTS := 48

static var incidents: Array[Incident] = []
static var serial := 0

class Incident:
	var centre: Vector2
	var kind: int
	var expires: float
	var slots := 0
	var visitors: Array[int] = []
	var closed := false


static func incident(pos: Vector3, kind: int) -> void:
	var now := Time.get_ticks_msec() * 0.001
	var centre := Vector2(pos.x, pos.z)
	prune(now)
	for item in incidents:
		if item.centre.distance_squared_to(centre) < 64.0:
			return
	var item := Incident.new()
	item.centre = centre
	item.kind = kind
	item.expires = now + 25.0
	if incidents.size() >= MAX_EVENTS:
		incidents.pop_front()
	incidents.append(item)


static func prune(now: float) -> void:
	for i in range(incidents.size() - 1, -1, -1):
		if incidents[i].expires <= now:
			incidents.remove_at(i)


static var events: Array = []


static func emit(pos: Vector3, radius: float, kind: int, strength := 1.0) -> void:
	var now := Time.get_ticks_msec() * 0.001
	while not events.is_empty() and now - float(events[0][3]) > LIFE:
		events.pop_front()
	if events.size() >= MAX_EVENTS:
		events.pop_front()
	serial += 1
	events.append([pos, radius, kind, now, strength, serial])
	if kind == Kind.CRASH or kind == Kind.FIGHT:
		incident(pos, kind)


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
