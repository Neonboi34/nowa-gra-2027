class_name RoadNetwork
extends RefCounted

const CLASS_RANK := {
	"motorway": 0, "trunk": 1, "primary": 2, "secondary": 3, "tertiary": 4,
	"residential": 5, "unclassified": 6,
	"motorway_link": 3, "trunk_link": 3, "primary_link": 4, "secondary_link": 5,
}
const CLASS_SPEED := {
	"motorway": 24.0, "trunk": 19.0, "primary": 15.0, "secondary": 14.0, "tertiary": 12.5,
	"residential": 9.5, "unclassified": 10.5,
	"motorway_link": 13.0, "trunk_link": 12.0, "primary_link": 11.0, "secondary_link": 10.0,
}
const GREEN := 14.0
const YELLOW := 3.0
const ALL_RED := 2.0

var nodes := PackedVector2Array()
var jr := PackedFloat32Array()
var edges: Array = []
var edge_pts: Array = []
var out_lanes: Dictionary = {}
var in_lanes: Dictionary = {}
var degree := PackedInt32Array()
var node_rank := PackedInt32Array()
var signal_of := PackedInt32Array()
var signals: Array = []
var approach_signal: Dictionary = {}
var _lane_cache: Dictionary = {}
var dead_picks := 0
var _deficit: Dictionary = {}
var trapped: Dictionary = {}
var cluster_of := PackedInt32Array()
var cluster_members: Dictionary = {}
var _ow: PackedInt32Array
var edge_len := PackedFloat32Array()
var turns: TurnPaths
var _stub: Dictionary = {}


func setup(roads: Dictionary) -> void:
	for p in roads.get("nodes", []):
		nodes.append(Vector2(p[0], p[1]))
	var n := nodes.size()
	jr.resize(n)
	degree.resize(n)
	node_rank.resize(n)
	signal_of.resize(n)
	var jr_src: Array = roads.get("jr", [])
	for i in n:
		jr[i] = float(jr_src[i]) if i < jr_src.size() else 0.0
		node_rank[i] = 99
		signal_of[i] = -1
	edges = roads.get("edges", [])
	_ow.resize(edges.size())
	for ei in edges.size():
		_ow[ei] = int(edges[ei].get("ow", 0))
	_repair_oneways()
	for ei in edges.size():
		var e: Dictionary = edges[ei]
		var pts := PackedVector2Array()
		for p in e["pts"]:
			pts.append(Vector2(p[0], p[1]))
		edge_pts.append(pts)
		edge_len.append(line_length(pts))
		var a: int = e["a"]
		var b: int = e["b"]
		degree[a] += 1
		degree[b] += 1
		var rank := rank_of(ei)
		node_rank[a] = mini(node_rank[a], rank)
		node_rank[b] = mini(node_rank[b], rank)
		for lane in [ei * 2, ei * 2 + 1]:
			if lane_allowed(lane):
				var f := lane_from(lane)
				if not out_lanes.has(f):
					out_lanes[f] = []
				out_lanes[f].append(lane)
				var t := lane_to(lane)
				if not in_lanes.has(t):
					in_lanes[t] = []
				in_lanes[t].append(lane)
	var sigs: Array = roads.get("signals", [])
	for si in sigs.size():
		var members := {}
		for nid in sigs[si]["nodes"]:
			members[int(nid)] = true
			signal_of[int(nid)] = si
		signals.append({"members": members, "pos": Vector2(sigs[si]["pos"][0], sigs[si]["pos"][1]),
			"phase": {}, "offset": fmod(float(si) * 7.31, GREEN * 2.0 + YELLOW * 2.0 + ALL_RED * 2.0),
			"phases_used": [false, false]})
		if sigs[si].has("direction_plate"):
			signals[si]["direction_plate"] = sigs[si]["direction_plate"]
	_build_clusters()
	for si in signals.size():
		_build_phases(si)
	_lane_cache.clear()
	_deficit.clear()
	_stub.clear()
	turns = TurnPaths.new(self)
	_find_traps()


func _build_clusters() -> void:
	cluster_of.resize(nodes.size())
	var parent := PackedInt32Array()
	parent.resize(nodes.size())
	for i in nodes.size():
		parent[i] = i
		cluster_of[i] = -1
	for ei in edges.size():
		var a: int = edges[ei]["a"]
		var b: int = edges[ei]["b"]
		if is_roundabout(ei):
			continue
		if is_junction(a) and is_junction(b) and line_length(edge_pts[ei]) < 18.0:
			var ra := _root(parent, a)
			var rb := _root(parent, b)
			if ra != rb:
				parent[maxi(ra, rb)] = mini(ra, rb)
	for si in signals.size():
		var first := -1
		for nid in signals[si]["members"]:
			if first < 0:
				first = nid
			else:
				var ra := _root(parent, first)
				var rb := _root(parent, nid)
				if ra != rb:
					parent[maxi(ra, rb)] = mini(ra, rb)
	for i in nodes.size():
		if is_junction(i):
			var r := _root(parent, i)
			cluster_of[i] = r
			if not cluster_members.has(r):
				cluster_members[r] = []
			cluster_members[r].append(i)


func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _repair_oneways() -> void:
	var touch := {}
	for ei in edges.size():
		if CLASS_RANK.has(edges[ei]["cls"]):
			for nid in [int(edges[ei]["a"]), int(edges[ei]["b"])]:
				if not touch.has(nid):
					touch[nid] = []
				touch[nid].append(ei)
	for sweep in 6:
		var opened := false
		for nid in touch:
			var t: Array = touch[nid]
			if t.size() != 2 or (_ow[t[0]] == 0) == (_ow[t[1]] == 0):
				continue
			var ei: int = t[0] if _ow[t[0]] != 0 else t[1]
			var e: Dictionary = edges[ei]
			var ends := 0
			for m in [int(e["a"]), int(e["b"])]:
				var u: Array = touch[m]
				if u.size() == 2 and _ow[u[0] if u[1] == ei else u[1]] == 0:
					ends += 1
			if ends == 2:
				_ow[ei] = 0
				opened = true
		if not opened:
			break
	for pass_i in 4:
		var outs := {}
		var ins := {}
		for ei in edges.size():
			if not CLASS_RANK.has(edges[ei]["cls"]):
				continue
			for lane in [ei * 2, ei * 2 + 1]:
				if lane_allowed(lane):
					var f := lane_from(lane)
					var t := lane_to(lane)
					outs[f] = int(outs.get(f, 0)) + 1
					ins[t] = int(ins.get(t, 0)) + 1
		var changed := false
		for ei in edges.size():
			if _ow[ei] == 0 or not CLASS_RANK.has(edges[ei]["cls"]):
				continue
			var lane := ei * 2 if _ow[ei] == 1 else ei * 2 + 1
			var f := lane_from(lane)
			var t := lane_to(lane)
			if int(outs.get(t, 0)) == 0 or int(ins.get(f, 0)) == 0:
				_ow[ei] = 0
				changed = true
		if not changed:
			break


func _raw_dir(lane: int, at_start: bool) -> Vector2:
	var src: PackedVector2Array = edge_pts[lane >> 1]
	var fwd := (lane & 1) == 0
	var n := src.size()
	if at_start:
		var a := src[0] if fwd else src[n - 1]
		var b := src[1] if fwd else src[n - 2]
		return (b - a).normalized()
	var c := src[n - 1] if fwd else src[0]
	var d := src[n - 2] if fwd else src[1]
	return (c - d).normalized()


func continuations(lane: int) -> Array:
	var out := []
	var d_in := _raw_dir(lane, false)
	for nxt in out_lanes.get(lane_to(lane), []):
		if (nxt >> 1) == (lane >> 1):
			continue
		if absf(d_in.angle_to(_raw_dir(nxt, true))) > 2.3:
			continue
		out.append(nxt)
	return out


func _find_traps() -> void:
	var good := {}
	var preds := {}
	var queue := []
	for ei in edges.size():
		for lane in [ei * 2, ei * 2 + 1]:
			if not lane_allowed(lane):
				continue
			var c := continuations(lane)
			good[lane] = c.size()
			for nxt in c:
				if not preds.has(nxt):
					preds[nxt] = []
				preds[nxt].append(lane)
			if c.is_empty():
				queue.append(lane)
	while not queue.is_empty():
		var l: int = queue.pop_back()
		if trapped.has(l):
			continue
		trapped[l] = true
		for p in preds.get(l, []):
			good[p] = int(good[p]) - 1
			if int(good[p]) <= 0 and not trapped.has(p):
				queue.append(p)


func _build_phases(si: int) -> void:
	var s: Dictionary = signals[si]
	var ref := INF
	for nid in s["members"]:
		for lane in _lanes_into(nid):
			if s["members"].has(lane_from(lane)):
				continue
			var h := lane_end_dir(lane).angle()
			if ref == INF:
				ref = h
			var d := fposmod(h - ref, PI)
			var ph := 0 if (d < PI * 0.25 or d > PI * 0.75) else 1
			s["phase"][lane] = ph
			s["phases_used"][ph] = true
			approach_signal[lane] = si


func _lanes_into(nid: int) -> Array:
	return in_lanes.get(nid, [])


func rank_of(ei: int) -> int:
	if is_roundabout(ei):
		return -1
	return CLASS_RANK.get(edges[ei]["cls"], 6)


func is_roundabout(ei: int) -> bool:
	return int(edges[ei].get("rb", 0)) == 1


func speed_of(ei: int) -> float:
	return CLASS_SPEED.get(edges[ei]["cls"], 10.0)


func is_drivable(ei: int) -> bool:
	return CLASS_RANK.has(edges[ei]["cls"])


func lane_allowed(lane: int) -> bool:
	var e: Dictionary = edges[lane >> 1]
	if not CLASS_RANK.has(e["cls"]):
		return false
	var ow: int = _ow[lane >> 1]
	if ow == 0:
		return true
	return ow == (1 if (lane & 1) == 0 else -1)


func lane_from(lane: int) -> int:
	var e: Dictionary = edges[lane >> 1]
	return int(e["a"]) if (lane & 1) == 0 else int(e["b"])


func lane_to(lane: int) -> int:
	var e: Dictionary = edges[lane >> 1]
	return int(e["b"]) if (lane & 1) == 0 else int(e["a"])


func lane_offset(lane: int) -> float:
	var e: Dictionary = edges[lane >> 1]
	if _ow[lane >> 1] != 0:
		return 0.0
	return clampf(float(e["w"]) * 0.25, 1.0, 2.4)


func is_junction(nid: int) -> bool:
	return degree[nid] >= 3 or signal_of[nid] >= 0


func stop_trim(lane: int) -> float:
	var t := lane_to(lane)
	var d := jr[t]
	var cl := cluster_of[t]
	if cl >= 0 and cluster_of[lane_from(lane)] != cl:
		var members: Array = cluster_members.get(cl, [])
		if members.size() > 1:
			var dir := _raw_dir(lane, false)
			for m in members:
				if m != t:
					d = maxf(d, jr[m] - (nodes[m] - nodes[t]).dot(dir))
	if approach_signal.has(lane):
		d += 3.8
	return d


func lane_points(lane: int) -> PackedVector2Array:
	if _lane_cache.has(lane):
		return _lane_cache[lane]
	var src: PackedVector2Array = edge_pts[lane >> 1]
	var pts := PackedVector2Array()
	if (lane & 1) == 0:
		pts = src
	else:
		for i in range(src.size() - 1, -1, -1):
			pts.append(src[i])
	pts = offset_line(pts, lane_offset(lane))
	if turns != null:
		pts = turns.smooth_line(pts, float(edges[lane >> 1]["w"]) * 0.5)
	var total := line_length(pts)
	var t0 := jr[lane_from(lane)]
	var want_t1 := stop_trim(lane)
	var t1 := minf(want_t1, jr[lane_to(lane)] + (7.8 if approach_signal.has(lane) else 4.0))
	if t0 + t1 > total - 1.0:
		var k := maxf(total - 1.0, 0.0) / maxf(t0 + t1, 0.001)
		t0 *= k
		t1 *= k
	var out := sub_line(pts, t0, total - t1)
	_lane_cache[lane] = out
	_deficit[lane] = want_t1 - t1
	var plain := not is_roundabout(lane >> 1) and (degree[lane_from(lane)] == 2 or degree[lane_to(lane)] == 2)
	_stub[lane] = total - t0 - t1 < (10.0 if plain else 3.0)
	return out


func adopt_lane(lane: int, pts: PackedVector2Array, deficit: float, stub: bool) -> void:
	if not _lane_cache.has(lane):
		_lane_cache[lane] = pts
		_deficit[lane] = deficit
		_stub[lane] = stub


func is_stub(lane: int) -> bool:
	lane_points(lane)
	return bool(_stub.get(lane, false))


func stop_deficit(lane: int) -> float:
	lane_points(lane)
	return float(_deficit.get(lane, 0.0))


func lane_start_dir(lane: int) -> Vector2:
	var p := lane_points(lane)
	return _dir_at(p, true)


func lane_end_dir(lane: int) -> Vector2:
	var p := lane_points(lane)
	return _dir_at(p, false)


func _dir_at(p: PackedVector2Array, start: bool) -> Vector2:
	if p.size() < 2:
		return Vector2.RIGHT
	if start:
		for i in range(1, p.size()):
			if p[i].distance_to(p[0]) > 2.0 or i == p.size() - 1:
				return (p[i] - p[0]).normalized()
	else:
		var last := p.size() - 1
		for i in range(last - 1, -1, -1):
			if p[last].distance_to(p[i]) > 2.0 or i == 0:
				return (p[last] - p[i]).normalized()
	return Vector2.RIGHT


func pick_next(lane: int, rng: RandomNumberGenerator) -> int:
	var dir_in := lane_end_dir(lane)
	var opts := []
	var weights := []
	var total := 0.0
	var cands := continuations(lane)
	var free := []
	for nxt in cands:
		if not trapped.has(nxt):
			free.append(nxt)
	if not free.is_empty():
		cands = free
	for nxt in cands:
		var ang := absf(dir_in.angle_to(lane_start_dir(nxt)))
		var w := 0.6 + 2.0 * maxf(cos(ang), 0.0)
		if is_roundabout(lane >> 1):
			w = 1.0 if is_roundabout(nxt >> 1) else 1.6
		elif is_roundabout(nxt >> 1):
			w = 1.5
		elif rank_of(nxt >> 1) <= rank_of(lane >> 1):
			w *= 1.6
		opts.append(nxt)
		weights.append(w)
		total += w
	if opts.is_empty():
		dead_picks += 1
		return -1
	var r := rng.randf() * total
	for i in opts.size():
		r -= weights[i]
		if r <= 0.0:
			return opts[i]
	return opts[opts.size() - 1]


func signal_state(si: int, lane: int, t: float) -> int:
	var s: Dictionary = signals[si]
	if not s["phase"].has(lane):
		return 0
	var ph: int = s["phase"][lane]
	var used: Array = s["phases_used"]
	if not (used[0] and used[1]):
		return 0
	var half := GREEN + YELLOW + ALL_RED
	var tt := fposmod(t + float(s["offset"]), half * 2.0)
	var active := 0 if tt < half else 1
	if active != ph:
		return 2
	var local := fmod(tt, half)
	if local < GREEN:
		return 0
	if local < GREEN + YELLOW:
		return 1
	return 2


func red_left(si: int, lane: int, t: float) -> float:
	var s: Dictionary = signals[si]
	if not s["phase"].has(lane):
		return -1.0
	var used: Array = s["phases_used"]
	if not (used[0] and used[1]):
		return -1.0
	var ph: int = s["phase"][lane]
	var half := GREEN + YELLOW + ALL_RED
	var tt := fposmod(t + float(s["offset"]), half * 2.0)
	var active := 0 if tt < half else 1
	var local := fmod(tt, half)
	if active != ph:
		return half - local
	if local >= GREEN + YELLOW:
		return half - local + half
	return 0.0


func lane_into(ei: int, node: int) -> int:
	var e: Dictionary = edges[ei]
	var lane := ei * 2 if int(e["b"]) == node else ei * 2 + 1
	if lane_to(lane) != node or not lane_allowed(lane):
		return -1
	return lane


func connector(a: Vector2, da: Vector2, b: Vector2, db: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := a.distance_to(b)
	if d < 0.5:
		return out
	var k := d * 0.42
	var c1 := a + da * k
	var c2 := b - db * k
	var n := clampi(int(d / 1.5), 3, 16)
	for i in range(1, n):
		var t := float(i) / float(n)
		var u := 1.0 - t
		out.append(a * u * u * u + c1 * 3.0 * u * u * t + c2 * 3.0 * u * t * t + b * t * t * t)
	return out


static func offset_line(pts: PackedVector2Array, off: float) -> PackedVector2Array:
	if absf(off) < 0.001 or pts.size() < 2:
		return pts
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var d := Vector2.ZERO
		if i > 0:
			d += (pts[i] - pts[i - 1]).normalized()
		if i < n - 1:
			d += (pts[i + 1] - pts[i]).normalized()
		if d.length() < 0.001:
			out.append(pts[i])
			continue
		d = d.normalized()
		out.append(pts[i] + Vector2(-d.y, d.x) * off)
	return out


static func line_length(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in range(1, pts.size()):
		s += pts[i].distance_to(pts[i - 1])
	return s


static func sub_line(pts: PackedVector2Array, d0: float, d1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 2:
		return pts
	var acc := 0.0
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var ln := a.distance_to(b)
		var s0 := acc
		var s1 := acc + ln
		if s1 >= d0 and s0 <= d1 and ln > 0.0001:
			if out.is_empty():
				out.append(a.lerp(b, clampf((d0 - s0) / ln, 0.0, 1.0)))
			if s1 <= d1:
				out.append(b)
			else:
				out.append(a.lerp(b, clampf((d1 - s0) / ln, 0.0, 1.0)))
				break
		acc = s1
	if out.size() < 2:
		out = PackedVector2Array([pts[0], pts[pts.size() - 1]])
	return out


func route(from_lane: int, goal: Vector2, max_iter := 3000) -> Array[int]:
	var out: Array[int] = []
	if nodes[lane_to(from_lane)].distance_to(goal) < 25.0:
		return out
	var heap: Array = []
	var g_cost: Dictionary = {from_lane: 0.0}
	var came: Dictionary = {}
	_heap_push(heap, [nodes[lane_to(from_lane)].distance_to(goal), from_lane])
	var best := -1
	var best_h := INF
	var iter := 0
	while not heap.is_empty() and iter < max_iter:
		iter += 1
		var top: Array = _heap_pop(heap)
		var lane: int = top[1]
		var h := nodes[lane_to(lane)].distance_to(goal)
		if h < best_h and lane != from_lane:
			best_h = h
			best = lane
		if h < 25.0 and lane != from_lane:
			best = lane
			break
		var g: float = g_cost[lane]
		for nxt in continuations(lane):
			if trapped.has(nxt):
				continue
			var ng: float = g + edge_len[nxt >> 1]
			if ng < float(g_cost.get(nxt, INF)):
				g_cost[nxt] = ng
				came[nxt] = lane
				_heap_push(heap, [ng + nodes[lane_to(nxt)].distance_to(goal), nxt])
	if best < 0:
		return out
	var cur := best
	while cur != from_lane and came.has(cur):
		out.push_front(cur)
		cur = came[cur]
	return out


static func _heap_push(h: Array, item: Array) -> void:
	h.append(item)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if float(h[p][0]) <= float(item[0]):
			break
		h[i] = h[p]
		i = p
	h[i] = item


static func _heap_pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.is_empty():
		return top
	var i := 0
	var n := h.size()
	while true:
		var l := i * 2 + 1
		if l >= n:
			break
		var c := l
		if l + 1 < n and float(h[l + 1][0]) < float(h[l][0]):
			c = l + 1
		if float(h[c][0]) >= float(last[0]):
			break
		h[i] = h[c]
		i = c
	h[i] = last
	return top
