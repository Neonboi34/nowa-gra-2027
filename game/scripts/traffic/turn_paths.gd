class_name TurnPaths
extends RefCounted

const R_MIN: Array[float] = [2.9, 4.5, 5.8, 7.8, 6.8]
const HALF_W: Array[float] = [0.4, 0.95, 1.02, 1.28, 1.28]
const FRONT: Array[float] = [1.7, 3.7, 5.0, 7.4, 8.8]
const BUS := 4
const CUTS: Array[float] = [0.0, 1.5, 3.0, 5.0, 7.5, 10.5, 14.0]
const GOOD := 0.02
const MERGE_MAX := 18.0
const ROAD_TRIES := 10

# RoadNetwork owns its turn cache, including on the background copy.
var _network: WeakRef
var net: RoadNetwork:
	get:
		return _network.get_ref() as RoadNetwork
var _cache: Dictionary = {}
var _adj: Dictionary = {}
var _probe: PhysicsShapeQueryParameters3D
var _probe_box: BoxShape3D
var _shadow: RoadNetwork
var _task := -1
var _fresh: Array = []
var _warmed: Dictionary = {}
var _queue: Array = []
var _ready: Dictionary = {}
var _batch: Array = []


func _init(n: RoadNetwork) -> void:
	_network = weakref(n)
	for ei in net.edges.size():
		for nid in [int(net.edges[ei]["a"]), int(net.edges[ei]["b"])]:
			if not _adj.has(nid):
				_adj[nid] = []
			_adj[nid].append(ei)


func start_warm(roads: Dictionary) -> void:
	_task = WorkerThreadPool.add_task(func() -> void:
		var n := RoadNetwork.new()
		n.setup(roads)
		_shadow = n, false, "turn net")


func request_warm(ids: Array) -> void:
	for ei in ids:
		if not _warmed.has(ei):
			_warmed[ei] = true
			_queue.append(ei)


func ready(ei: int) -> bool:
	return _ready.has(ei)


func step_warm() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if not _fresh.is_empty():
		for i in mini(_fresh.size(), 160):
			var f: Array = _fresh.pop_back()
			if f[0] is String:
				if not _cache.has(f[0]):
					_cache[f[0]] = f[1]
			else:
				net.adopt_lane(f[0], f[1], f[2], f[3])
		return
	for ei in _batch:
		_ready[ei] = true
	_batch = []
	if _queue.is_empty() or _shadow == null:
		return
	var part := _queue.slice(0, 12)
	_queue = _queue.slice(12)
	_batch = part
	_task = WorkerThreadPool.add_task(_warm_task.bind(part), false, "turns")


func stop_warm() -> void:
	_queue.clear()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _warm_task(ids: Array) -> void:
	var n := _shadow
	var out := []
	for ei in ids:
		for lane in [ei * 2, ei * 2 + 1]:
			if not n.lane_allowed(lane) or n.trapped.has(lane):
				continue
			out.append([lane, n.lane_points(lane), n.stop_deficit(lane), n.is_stub(lane)])
			for ch in n.turns.chains(lane):
				var to: int = ch[ch.size() - 1]
				var via: Array = ch.slice(0, -1)
				for cls in 4:
					var r := n.turns.turn(lane, via, to, cls)
					out.append(["%d,%s,%d,%d" % [lane, str(via), to, cls], r.duplicate()])
	_fresh = out


func chains(lane: int) -> Array:
	var out := []
	var open := []
	for nx in net.continuations(lane):
		if not net.trapped.has(nx):
			open.append([nx])
	while not open.is_empty() and out.size() < 24:
		var ch: Array = open.pop_back()
		var last: int = ch[ch.size() - 1]
		var merged := 0.0
		for l in ch:
			merged += net.edge_len[l >> 1]
		if not net.is_stub(last) or ch.size() > 4 or (merged > MERGE_MAX and ch.size() > 1):
			out.append(ch)
			continue
		for nx in net.continuations(last):
			if not net.trapped.has(nx) and not ch.has(nx):
				open.append(ch + [nx])
	return out


static func class_of(v: Vehicle) -> int:
	var r := (v.cg_to_front + v.cg_to_rear) / tan(v.steer_max)
	if v.two_wheel:
		return 0
	if r <= 4.35:
		return 1
	return 2 if r <= 5.45 else 3


func turn(from: int, via: Array, to: int, cls: int, max_a := INF, max_b := INF) -> Dictionary:
	var key := ""
	if max_a == INF and max_b == INF:
		key = "%d,%s,%d,%d" % [from, str(via), to, cls]
		if _cache.has(key):
			return _cache[key]
	var pa := net.lane_points(from)
	var pb := net.lane_points(to)
	var la := RoadNetwork.line_length(pa)
	var lb := RoadNetwork.line_length(pb)
	var mids: Array = []
	for lane in via:
		var mp := net.lane_points(lane)
		mids.append([(mp[0] + mp[mp.size() - 1]) * 0.5, net.lane_end_dir(lane)])
	var out := solve(pa, pb, minf(la * 0.45, max_a), minf(lb * 0.45, max_b), mids, cls, _segments(from, via, to), _axes(from, to))
	if key != "":
		_cache[key] = out
	return out


func _segments(from: int, via: Array, to: int) -> Array:
	var ids := {from >> 1: true, to >> 1: true}
	var nids := {net.lane_to(from): true, net.lane_from(to): true}
	for lane in via:
		nids[net.lane_from(lane)] = true
		nids[net.lane_to(lane)] = true
	for nid in nids.keys():
		var cl := net.cluster_of[nid]
		if cl >= 0:
			for m in net.cluster_members.get(cl, []):
				nids[m] = true
	for nid in nids:
		for ei in _adj.get(nid, []):
			ids[ei] = true
	var c := net.nodes[net.lane_to(from)]
	var c2 := net.nodes[net.lane_from(to)]
	var segs := []
	for ei in ids:
		var pts: PackedVector2Array = net.edge_pts[ei]
		var hw := float(net.edges[ei]["w"]) * 0.5
		for i in pts.size() - 1:
			if Geometry2D.get_closest_point_to_segment(c, pts[i], pts[i + 1]).distance_to(c) < 32.0 or Geometry2D.get_closest_point_to_segment(c2, pts[i], pts[i + 1]).distance_to(c2) < 32.0:
				segs.append([pts[i], pts[i + 1], hw])
	return segs


func _axes(from: int, to: int) -> Array:
	var out := []
	for lane in [from, to]:
		if net.lane_offset(lane) <= 0.0:
			continue
		var src: PackedVector2Array = net.edge_pts[lane >> 1]
		var pts := src.duplicate()
		if (lane & 1) == 1:
			pts.reverse()
		var ln := RoadNetwork.line_length(pts)
		var lo := net.jr[net.lane_from(lane)] + 1.0
		var hi := ln - net.jr[net.lane_to(lane)] - 1.0
		lo = maxf(lo, ln - 16.0) if lane == from else lo
		hi = minf(hi, 16.0) if lane == to else hi
		if hi - lo < 1.0:
			continue
		pts = RoadNetwork.sub_line(pts, lo, hi)
		for i in pts.size() - 1:
			out.append([pts[i], pts[i + 1]])
	return out


func solve(pa: PackedVector2Array, pb: PackedVector2Array, max_a: float, max_b: float, mids: Array, cls: int, segs: Array, axes: Array = []) -> Dictionary:
	var la := RoadNetwork.line_length(pa)
	var lb := RoadNetwork.line_length(pb)
	var cand := []
	var ends := []
	var starts := []
	var tried := {}
	for c in CUTS:
		if c == 0.0 or c <= max_a:
			ends.append([c, _pose(pa, la - c)])
		if c == 0.0 or c <= max_b:
			starts.append([c, _pose(pb, c)])
	for variant in (2 if not mids.is_empty() else 1):
		for ea in ends:
			for eb in starts:
				for hk: float in [1.0, 1.35]:
					var knots := [ea[1]]
					if variant == 1:
						knots.append_array(mids)
					knots.append(eb[1])
					var pts := _curve(knots, hk)
					var bend := _bend_cost(pts, R_MIN[cls], ea[1][1], eb[1][1])
					if bend < GOOD and absf(float(ea[0]) - float(eb[0])) < 2.6 and tried.size() < 5:
						var rc := _road_cost(pts, cls, segs, axes)
						tried[cand.size()] = rc
						if bend + rc < GOOD:
							return {"pts": pts, "a": ea[0], "b": eb[0], "bend": bend, "cost": bend + rc}
					cand.append([bend + 0.004 * (float(ea[0]) + float(eb[0])), cand.size(), pts, ea[0], eb[0], bend])
	cand.sort()
	var best: Array = cand[0]
	var best_cost := INF
	for i in mini(cand.size(), ROAD_TRIES * (2 if not mids.is_empty() else 1)):
		var c: Array = cand[i]
		var cost := float(c[0]) + (float(tried[c[1]]) if tried.has(c[1]) else _road_cost(c[2], cls, segs, axes))
		if cost < best_cost:
			best_cost = cost
			best = c
		if cost < GOOD:
			break
	return {"pts": best[2], "a": best[3], "b": best[4], "bend": best[5], "cost": best_cost}


func _pose(pts: PackedVector2Array, d: float) -> Array:
	var p := _at(pts, d)
	var q0 := _at(pts, d - 1.0)
	var q1 := _at(pts, d + 1.0)
	return [p, (q1 - q0).normalized() if q1.distance_to(q0) > 0.01 else Vector2.RIGHT]


func _at(pts: PackedVector2Array, d: float) -> Vector2:
	if d <= 0.0:
		return pts[0]
	for i in pts.size() - 1:
		var s := pts[i].distance_to(pts[i + 1])
		if d <= s:
			return pts[i].lerp(pts[i + 1], d / maxf(s, 0.0001))
		d -= s
	return pts[pts.size() - 1]


func _curve(knots: Array, hk: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in knots.size() - 1:
		var a: Vector2 = knots[i][0]
		var da: Vector2 = knots[i][1]
		var b: Vector2 = knots[i + 1][0]
		var db: Vector2 = knots[i + 1][1]
		var th := clampf(absf(da.angle_to(db)), 0.05, 2.6)
		var chord := a.distance_to(b)
		var k := chord * (4.0 / 3.0) * tan(th * 0.25) / (2.0 * sin(th * 0.5)) * hk
		var c1 := a + da * k
		var c2 := b - db * k
		var n := clampi(int(chord / 0.9), 5, 28)
		for j in n + (1 if i == knots.size() - 2 else 0):
			var t := float(j) / float(n)
			var u := 1.0 - t
			out.append(a * u * u * u + c1 * 3.0 * u * u * t + c2 * 3.0 * u * t * t + b * t * t * t)
	return out


static func _bend_cost(pts: PackedVector2Array, r_min: float, da: Vector2, db: Vector2) -> float:
	var cost := 0.0
	var last := pts.size() - 1
	for i in pts.size():
		var u := pts[i] - pts[i - 1] if i > 0 else da
		var w := pts[i + 1] - pts[i] if i < last else db
		var s := (u.length() + w.length()) * 0.5
		if s < 0.02:
			continue
		var over := absf(u.angle_to(w)) / s * r_min - 1.0
		if over > 0.0:
			cost += minf(over * over, 9.0) * s
	return cost


func _near_segments(c: Vector2, near: Callable) -> Array:
	var out := []
	for ei in near.call(c, 34.0):
		if not net.is_drivable(ei):
			continue
		var pts: PackedVector2Array = net.edge_pts[ei]
		for i in pts.size() - 1:
			if Geometry2D.get_closest_point_to_segment(c, pts[i], pts[i + 1]).distance_to(c) < 28.0:
				out.append([pts[i], pts[i + 1], float(net.edges[ei]["w"]) * 0.5])
	return out


func _road_cost(pts: PackedVector2Array, cls: int, segs: Array, axes: Array) -> float:
	var hw := HALF_W[cls]
	var cost := 0.0
	var i := 0
	while i < pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var n := Vector2(-d.y, d.x) * hw
		for q: Vector2 in [pts[i] + n, pts[i] - n, pts[i] + d * FRONT[cls] + n, pts[i] + d * FRONT[cls] - n]:
			var out := INF
			for s in segs:
				out = minf(out, Geometry2D.get_closest_point_to_segment(q, s[0], s[1]).distance_to(q) - float(s[2]))
				if out <= 0.0:
					break
			if out > 0.15 and out < INF:
				cost += (out - 0.15) * (out - 0.15)
		for ax in axes:
			var a: Vector2 = ax[0]
			var ab: Vector2 = (ax[1] as Vector2) - a
			var q2 := pts[i] + d * FRONT[cls] - n
			var t := (q2 - a).dot(ab) / maxf(ab.length_squared(), 0.0001)
			if t >= 0.0 and t <= 1.0:
				var left := -ab.normalized().cross(q2 - a)
				if left > 0.1 and left < 3.0:
					cost += 0.6 * (left - 0.1) * (left - 0.1)
		i += 2
	return cost


func clear_of(tr: Dictionary, cls: int, space: PhysicsDirectSpaceState3D) -> bool:
	if tr.has("clear"):
		return tr["clear"]
	if _probe == null:
		_probe = PhysicsShapeQueryParameters3D.new()
		_probe_box = BoxShape3D.new()
		_probe.shape = _probe_box
		_probe.collision_mask = 1
	_probe_box.size = Vector3(HALF_W[cls] * 2.0 + 0.1, 0.8, FRONT[cls] + 0.9)
	var pts: PackedVector2Array = tr["pts"]
	var ok := true
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var c := pts[i] + d * (FRONT[cls] - 0.9) * 0.5
		_probe.transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Terrain.at2(c, 0.9))
		if not space.intersect_shape(_probe, 1).is_empty():
			ok = false
			break
	tr["clear"] = ok
	return ok


func smooth_line(pts: PackedVector2Array, hw: float, cls := 1, near := Callable()) -> PackedVector2Array:
	var ln := RoadNetwork.line_length(pts)
	if ln < 8.0:
		return pts
	var segs := []
	if not near.is_valid():
		for i in pts.size() - 1:
			segs.append([pts[i], pts[i + 1], hw])
	var d := 2.0
	var guard := 0
	while d < ln - 2.0 and guard < 12000:
		guard += 1
		var a := _at(pts, d - 2.0)
		var b := _at(pts, d)
		var c := _at(pts, d + 2.0)
		var ang := absf((b - a).angle_to(c - b))
		if ang < 2.0 / R_MIN[cls]:
			d += 1.0
			continue
		var pk := d
		var pa := ang
		for k in 3:
			var dd := d + 0.7 * float(k + 1)
			var b2 := _at(pts, dd)
			var an2 := absf((b2 - _at(pts, dd - 2.0)).angle_to(_at(pts, dd + 2.0) - b2))
			if an2 > pa:
				pa = an2
				pk = dd
		if near.is_valid():
			segs = _near_segments(_at(pts, pk), near)
		var head := RoadNetwork.sub_line(pts, maxf(pk - 20.0, 0.0), pk)
		var tail := RoadNetwork.sub_line(pts, pk, minf(pk + 20.0, ln))
		var r := solve(head, tail, pk - 0.5, ln - pk - 0.5, [], cls, segs)
		if float(r["a"]) <= 0.0 and float(r["b"]) <= 0.0:
			d = pk + 2.0
			continue
		var out := PackedVector2Array([pts[0]])
		out.append_array(RoadNetwork.sub_line(pts, 0.0, pk - float(r["a"])).slice(1))
		out.append_array(r["pts"])
		var keep := RoadNetwork.sub_line(pts, pk + float(r["b"]), ln)
		out.append_array(keep)
		pts = out
		ln = RoadNetwork.line_length(pts)
		d = ln - RoadNetwork.line_length(keep) + 0.5
	return pts
