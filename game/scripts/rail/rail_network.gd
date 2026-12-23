class_name RailNetwork
extends RefCounted

const EDGE := 1.72
const RAMP := 7.5
const REAR_RAMP := 7.0
const REAR_HALF := 1.6
const REAR_AT := 0.12
const PED_STOP := 4.6
const FLOOR := TrainMeshes.FLOOR
const STOP_MARGIN := 3.2
const COMMIT := 4.4
const OPEN := 0
const WARN := 1
const LOWERING := 2
const CLOSED := 3
const RAISING := 4
const WARN_TIME := 3.0
const LOWER_TIME := 4.0
const RAISE_TIME := 3.0

static var inst: RailNetwork

var line: RailLine
var speed_cap := 22.0
var stations: Array[Dictionary] = []
var crossings: Array[Dictionary] = []
var signals: Array[Dictionary] = []
var platforms: Array[Dictionary] = []
var slabs: Array[StaticBody3D] = []


static func from_region(region: Dictionary) -> RailNetwork:
	var d: Dictionary = region.get("rail", {})
	if d.is_empty():
		return null
	var n := RailNetwork.new()
	n._load(d)
	return n


func _load(d: Dictionary) -> void:
	speed_cap = float(d.get("speed_limit", 22.0))
	line = RailLine.new()
	line.setup((d["lines"] as Array)[0], speed_cap)
	for sd: Dictionary in d["stations"]:
		var st := sd.duplicate()
		st["s0"] = float(sd["s"]) - float(sd["length"]) * 0.5
		st["s1"] = float(sd["s"]) + float(sd["length"]) * 0.5
		st["platforms"] = []
		stations.append(st)
	for cd: Dictionary in d["crossings"]:
		var c := cd.duplicate()
		var p := line.pos(float(cd["s"]))
		c["pos"] = p
		var t := line.flat_tangent(float(cd["s"]))
		c["tangent"] = t
		c["road_dir"] = Vector2(-t.z, t.x)
		c["state"] = OPEN
		c["t"] = 0.0
		c["arm"] = 0.0
		crossings.append(c)
	for gd: Dictionary in d["signals"]:
		var g := gd.duplicate()
		g["state"] = 0
		signals.append(g)
	_build_platforms()
	inst = self


func _ground(p: Vector3) -> float:
	return Terrain.height(p.x, p.z) if Terrain.loaded() else 0.0


func _build_platforms() -> void:
	platforms.clear()
	for i in stations.size():
		var st := stations[i]
		var s0: float = st["s0"]
		var len: float = st["length"]
		var width: float = st["width"]
		var side := float(st["side"])
		var base := line.pos(s0)
		var t3 := line.flat_tangent(s0 + len * 0.5)
		var t := Vector2(t3.x, t3.z)
		var n := Vector2(-t.y, t.x)
		var foot := line.pos(float(st["s"])).y - _ground(line.pos(float(st["s"])))
		var halves: Array[Dictionary] = []
		if bool(st["island"]):
			var half := width * 0.5
			var o := n * float(line.loop_side)
			halves.append({"o": o, "l0": EDGE, "l1": EDGE + half, "lane": 0, "mirror": false,
				"ramp_end": -1 if line.loop_side > 0.0 else 1})
			halves.append({"o": o, "l0": EDGE + half, "l1": EDGE + width, "lane": 1, "mirror": true,
				"ramp_end": 1 if line.loop_side > 0.0 else -1})
		else:
			halves.append({"o": n * side, "l0": EDGE, "l1": EDGE + width, "lane": 0, "mirror": false,
				"ramp_end": -1 if side > 0.0 else 1})
		for h in halves:
			var o2: Vector2 = h["o"]
			var origin := Vector2(base.x, base.z)
			var rect := Rect2(origin, Vector2.ZERO)
			for a in [-RAMP, len + RAMP]:
				for l: float in [h["l0"], h["l1"]]:
					rect = rect.expand(origin + t * a + o2 * l)
			var rec := {"origin": origin, "t": t, "o": o2, "len": len, "l0": h["l0"], "l1": h["l1"],
				"lane": h["lane"], "mirror": h["mirror"], "ramp_end": h["ramp_end"], "foot": foot,
				"y": base.y, "box": rect.grow(0.5), "station": i, "s0": s0}
			var rear := not bool(st["island"])
			rec["rear"] = rear
			rec["rear_a"] = len * REAR_AT
			if rear:
				var ra: float = rec["rear_a"]
				for sx: float in [-REAR_HALF, REAR_HALF]:
					rect = rect.expand(origin + t * (ra + sx) + o2 * (float(h["l1"]) + REAR_RAMP))
				rec["box"] = rect.grow(0.5)
			platforms.append(rec)
			(st["platforms"] as Array).append(rec)


static func deck_at(p: Vector3, lift := 0.0) -> Vector3:
	return Terrain.at(p, surface_offset(p.x, p.z) + lift)


static func surface_offset(x: float, z: float) -> float:
	var net := inst
	if net == null:
		return 0.0
	var p := Vector2(x, z)
	for pf: Dictionary in net.platforms:
		if not (pf["box"] as Rect2).has_point(p):
			continue
		var rel := p - (pf["origin"] as Vector2)
		var a := rel.dot(pf["t"] as Vector2)
		var l := rel.dot(pf["o"] as Vector2)
		if bool(pf["rear"]):
			var back: float = pf["l1"]
			var ra: float = pf["rear_a"]
			if l >= back and l <= back + REAR_RAMP and absf(a - ra) <= REAR_HALF:
				return (float(pf["foot"]) + FLOOR) * (1.0 - (l - back) / REAR_RAMP)
		var lip := 0.45
		var lo: float = float(pf["l0"]) - (0.0 if bool(pf["mirror"]) else lip)
		var hi: float = float(pf["l1"]) + (lip if bool(pf["mirror"]) else 0.0)
		if l < lo or l > hi:
			continue
		var foot: float = pf["foot"]
		var len: float = pf["len"]
		if a >= 0.0 and a <= len:
			return foot + FLOOR
		var ramp_end: int = pf["ramp_end"]
		if ramp_end > 0 and a > len and a < len + RAMP:
			return foot + FLOOR * (1.0 - (a - len) / RAMP)
		if ramp_end < 0 and a < 0.0 and a > -RAMP:
			return foot + FLOOR * (1.0 + a / RAMP)
	return 0.0


func platform_edge_point(st_i: int, lane: int, a: float) -> Vector3:
	for pf: Dictionary in stations[st_i]["platforms"]:
		if int(pf["lane"]) != lane:
			continue
		var o: Vector2 = pf["o"]
		var p: Vector2 = (pf["origin"] as Vector2) + (pf["t"] as Vector2) * a + o * (float(pf["l0"]) if not bool(pf["mirror"]) else float(pf["l1"])) \
			+ o * (0.3 if not bool(pf["mirror"]) else -0.3)
		return Vector3(p.x, float(pf["y"]) + FLOOR, p.y)
	return Vector3.INF


func platform_for(st_i: int, lane: int) -> Dictionary:
	for pf: Dictionary in stations[st_i]["platforms"]:
		if int(pf["lane"]) == lane:
			return pf
	return {}


func head_stop(st_i: int, dir: float, train_len: float) -> float:
	var st := stations[st_i]
	var mid: float = st["s"]
	var term: String = st["terminus"]
	if term == "start" and dir < 0.0:
		return STOP_MARGIN
	if term == "end" and dir > 0.0:
		return line.length - STOP_MARGIN
	return mid + dir * train_len * 0.5


func lane_for(st_i: int, dir: float) -> int:
	var st := stations[st_i]
	if bool(st["island"]) and dir < 0.0:
		return 1
	return 0


func station_index_at(s: float, margin := 6.0) -> int:
	for i in stations.size():
		var st := stations[i]
		if s >= float(st["s0"]) - margin and s <= float(st["s1"]) + margin:
			return i
	return -1


func closest_station(p: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in stations.size():
		var q := line.pos(float(stations[i]["s"]))
		var d := Vector2(p.x - q.x, p.z - q.z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best


func crossing_closed(c: Dictionary) -> bool:
	return int(c["state"]) != OPEN


static func ped_limit(pos: Vector2, dir: Vector2) -> float:
	var net := inst
	if net == null:
		return INF
	var best := INF
	for c: Dictionary in net.crossings:
		if int(c["state"]) == OPEN:
			continue
		var cp: Vector3 = c["pos"]
		var tg: Vector3 = c["tangent"]
		var along_dir := Vector2(tg.x, tg.z)
		var across_dir := Vector2(-along_dir.y, along_dir.x)
		var rel := pos - Vector2(cp.x, cp.z)
		if absf(rel.dot(along_dir)) > float(c["w"]) * 0.5 + 6.0:
			continue
		var across := rel.dot(across_dir)
		var toward := -signf(across) * dir.dot(across_dir)
		if toward < 0.2 or absf(across) < PED_STOP:
			continue
		var room := absf(across) - PED_STOP
		if room > 6.0:
			continue
		best = minf(best, sqrt(2.0 * 3.0 * maxf(room, 0.0)))
	return best


static func hold_limit(front: Vector2, fwd: Vector2, spd: float) -> float:
	var net := inst
	if net == null or net.crossings.is_empty():
		return INF
	var best := INF
	for c: Dictionary in net.crossings:
		if int(c["state"]) == OPEN:
			continue
		var cp: Vector3 = c["pos"]
		var rel := Vector2(cp.x, cp.z) - front
		var ahead := rel.dot(fwd)
		if ahead < COMMIT or ahead > 70.0:
			continue
		var track_dir: Vector3 = c["tangent"]
		var lateral := absf(rel.dot(Vector2(-fwd.y, fwd.x)))
		var along_track := absf(rel.dot(Vector2(track_dir.x, track_dir.z)))
		if lateral > 9.0 + float(c["w"]) * 0.5 and along_track > 9.0:
			continue
		if absf(fwd.dot(Vector2(track_dir.x, track_dir.z))) > 0.8:
			continue
		var room := ahead - 6.5
		var allowed := 0.0 if room < 0.3 else sqrt(2.0 * 3.0 * room)
		best = minf(best, allowed)
	return best
