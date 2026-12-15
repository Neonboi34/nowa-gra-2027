class_name PedNetwork
extends RefCounted

const SIDEWALK := 0
const PATH := 1
const CROSSING := 2
const CELL := 32.0

var nodes := PackedVector2Array()
var adj: Array = []
var e_a := PackedInt32Array()
var e_b := PackedInt32Array()
var e_kind := PackedInt32Array()
var e_w := PackedFloat32Array()
var e_len := PackedFloat32Array()
var e_pts: Array[PackedVector2Array] = []
var e_road := PackedInt32Array()
var e_rnode := PackedInt32Array()
var e_zebra := PackedByteArray()
var comp := PackedInt32Array()
var _grid: Dictionary = {}


func load_dir(dir: String, edit: Dictionary = {}) -> bool:
	return load_data(read_walks(dir), edit)


static func read_walks(dir: String) -> Dictionary:
	var txt := ""
	var gz := dir.path_join("walks.json.gz")
	if FileAccess.file_exists(gz):
		txt = FileAccess.get_file_as_bytes(gz).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	elif FileAccess.file_exists(dir.path_join("walks.json")):
		txt = FileAccess.get_file_as_string(dir.path_join("walks.json"))
	if txt.is_empty():
		return {}
	var data: Variant = JSON.parse_string(txt)
	return data if data is Dictionary else {}


func load_data(data: Dictionary, edit: Dictionary = {}) -> bool:
	if data.is_empty():
		return false
	var flat: Array = data["nodes"]
	var n := flat.size() / 2
	for i in n:
		_add_node(Vector2(flat[i * 2], flat[i * 2 + 1]))
	var dels: Array = edit.get("del_roads", [])
	var keeps: Array = edit.get("keep_roads", [])
	var remap := _road_remap(edit) if not edit.is_empty() else {}
	for rec in data["edges"]:
		var r: Array = rec
		var src: Array = r[4]
		var pts := PackedVector2Array()
		pts.resize(src.size() / 2)
		for k in pts.size():
			pts[k] = Vector2(src[k * 2], src[k * 2 + 1])
		var road := -1
		var rnode := -1
		var zebra := 0
		if r.size() >= 8:
			road = int(r[5])
			rnode = int(r[6])
			zebra = int(r[7])
		if not dels.is_empty() and _along(pts, dels) and not _along(pts, keeps):
			continue
		if road >= 0 and not remap.is_empty():
			road = _remap_road(road, rnode, remap)
		_add_edge(int(r[0]), int(r[1]), int(r[2]), float(r[3]) * 0.1, pts, road, rnode, zebra)
	if not edit.is_empty():
		_add_overlay_walks(edit)
	_find_components()
	return not nodes.is_empty()


func _add_node(p: Vector2) -> int:
	nodes.append(p)
	adj.append([])
	return nodes.size() - 1


func _add_edge(a: int, b: int, kind: int, w: float, pts: PackedVector2Array, road: int, rnode: int, zebra: int) -> int:
	var ei := e_a.size()
	e_a.append(a)
	e_b.append(b)
	e_kind.append(kind)
	e_w.append(w)
	e_pts.append(pts)
	e_len.append(RoadNetwork.line_length(pts))
	e_road.append(road)
	e_rnode.append(rnode)
	e_zebra.append(zebra)
	(adj[a] as Array).append(ei)
	if b != a:
		(adj[b] as Array).append(ei)
	_index_edge(ei, pts)
	return ei


static func _along(pts: PackedVector2Array, roads: Array) -> bool:
	if roads.is_empty() or pts.is_empty():
		return false
	var m := (pts[(pts.size() - 1) / 2] + pts[pts.size() / 2]) * 0.5
	return MapEdits._near_any(m, roads)


static func _road_remap(edit: Dictionary) -> Dictionary:
	var base: Array = (edit["base"] as Dictionary).get("edges", [])
	var merged: Array = (edit["merged"] as Dictionary).get("edges", [])
	var by_key := {}
	for j in merged.size():
		var e: Dictionary = merged[j]
		if e.get("ov", false):
			continue
		var k: String = e.get("src_key", MapEdits.edge_key(e["pts"]))
		if not by_key.has(k):
			by_key[k] = []
		(by_key[k] as Array).append(j)
	return {"base": base, "merged": merged, "by_key": by_key}


static func _remap_road(re: int, rn: int, remap: Dictionary) -> int:
	var base: Array = remap["base"]
	if re >= base.size():
		return -1
	var cands: Array = (remap["by_key"] as Dictionary).get(MapEdits.edge_key(base[re]["pts"]), [])
	if cands.is_empty():
		return -1
	var merged: Array = remap["merged"]
	for j in cands:
		var e: Dictionary = merged[j]
		if int(e.get("a", -1)) == rn or int(e.get("b", -1)) == rn:
			return j
	return cands[0]


static func _trim(pts: PackedVector2Array, t: float) -> PackedVector2Array:
	var total := RoadNetwork.line_length(pts)
	t = minf(t, maxf(0.0, (total - 4.0) * 0.5))
	if t <= 0.0:
		return pts
	var out := PackedVector2Array()
	var acc := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var ln := a.distance_to(b)
		var s0 := acc
		var s1 := acc + ln
		acc = s1
		if s1 <= t or s0 >= total - t or ln < 0.0001:
			continue
		if out.is_empty():
			out.append(a.lerp(b, maxf(0.0, (t - s0) / ln)))
		if s1 >= total - t:
			out.append(a.lerp(b, minf(1.0, (total - t - s0) / ln)))
			break
		out.append(b)
	return out


func _link_node(p: Vector2, radius: float, max_edge: int) -> int:
	var best := -1
	var best_d := radius
	var best_at := 0.0
	for ei in edges_near(p, radius):
		if ei >= max_edge or e_kind[ei] == CROSSING:
			continue
		var pts := e_pts[ei]
		var acc := 0.0
		for j in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1])
			var d := q.distance_to(p)
			if d < best_d:
				best_d = d
				best = ei
				best_at = acc + pts[j].distance_to(q)
			acc += pts[j].distance_to(pts[j + 1])
	if best < 0:
		return -1
	if best_at < 1.0:
		return e_a[best]
	if best_at > e_len[best] - 1.0:
		return e_b[best]
	return _split_edge(best, best_at)


func _split_edge(ei: int, at: float) -> int:
	var pts := e_pts[ei]
	var first := PackedVector2Array([pts[0]])
	var second := PackedVector2Array()
	var acc := 0.0
	var q := pts[pts.size() - 1]
	for j in pts.size() - 1:
		var ln := pts[j].distance_to(pts[j + 1])
		if second.is_empty() and acc + ln >= at:
			q = pts[j].lerp(pts[j + 1], (at - acc) / ln if ln > 0.0001 else 0.0)
			first.append(q)
			second.append(q)
		elif second.is_empty():
			first.append(pts[j + 1])
		if not second.is_empty():
			second.append(pts[j + 1])
		acc += ln
	var nid := _add_node(q)
	var a := e_a[ei]
	var b := e_b[ei]
	e_b[ei] = nid
	e_pts[ei] = first
	e_len[ei] = RoadNetwork.line_length(first)
	if b != a:
		(adj[b] as Array).erase(ei)
	(adj[nid] as Array).append(ei)
	_add_edge(nid, b, e_kind[ei], e_w[ei], second, e_road[ei], e_rnode[ei], e_zebra[ei])
	return nid


func _add_overlay_walks(edit: Dictionary) -> void:
	var merged: Array = (edit["merged"] as Dictionary).get("edges", [])
	var orig_edges := e_a.size()
	var walk_w := MapEdits.SIDEWALK_W - MapEdits.CURB_W
	for j in merged.size():
		var e: Dictionary = merged[j]
		if not e.get("ov", false) or not (String(e["cls"]) in MapEdits.URBAN):
			continue
		var pts := _trim(MapEdits._pack(e["pts"]), MapEdits.NEW_JR)
		if pts.size() < 2:
			continue
		var res := MapEdits._resample(pts)
		var rp: PackedVector2Array = res[0]
		var rn: PackedVector2Array = res[1]
		if rp.size() < 2:
			continue
		var off := float(e["w"]) * 0.5 + MapEdits.CURB_W + walk_w * 0.5
		var ends: Array = []
		for side in [1.0, -1.0]:
			var line := PackedVector2Array()
			for i in rp.size():
				line.append(rp[i] + rn[i] * off * side)
			var a := _add_node(line[0])
			var b := _add_node(line[line.size() - 1])
			_add_edge(a, b, SIDEWALK, walk_w, line, -1, -1, 0)
			ends.append([a, b])
		var rnodes := [int(e.get("a", -1)), int(e.get("b", -1))]
		for k in 2:
			var na: int = ends[0][k]
			var nb: int = ends[1][k]
			_add_edge(na, nb, CROSSING, 2.5, PackedVector2Array([nodes[na], nodes[nb]]), j, rnodes[k], 0)
		for pair in ends:
			for nid in pair:
				var o := _link_node(nodes[nid], 12.0, orig_edges)
				if o >= 0:
					_add_edge(nid, o, SIDEWALK, walk_w, PackedVector2Array([nodes[nid], nodes[o]]), -1, -1, 0)


func _find_components() -> void:
	comp.resize(nodes.size())
	comp.fill(-1)
	var stack := PackedInt32Array()
	for start in nodes.size():
		if comp[start] >= 0:
			continue
		comp[start] = start
		stack.append(start)
		while not stack.is_empty():
			var n := stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			for ei in adj[n]:
				var o := e_b[ei] if e_a[ei] == n else e_a[ei]
				if comp[o] < 0:
					comp[o] = start
					stack.append(o)


func exclude_edges(excluded: PackedInt32Array) -> void:
	if excluded.is_empty():
		return
	var blocked := {}
	for ei in excluded:
		blocked[ei] = true
		(adj[e_a[ei]] as Array).erase(ei)
		(adj[e_b[ei]] as Array).erase(ei)
	for cell: Vector2i in _grid:
		var edges: Array = _grid[cell]
		_grid[cell] = edges.filter(func(ei: int) -> bool: return not blocked.has(ei))
	_find_components()


func _index_edge(ei: int, pts: PackedVector2Array) -> void:
	var seen := {}
	for i in pts.size():
		var steps := 1
		if i + 1 < pts.size():
			steps = maxi(1, int(ceil(pts[i].distance_to(pts[i + 1]) / 8.0)))
		for s in steps:
			var p := pts[i] if i + 1 >= pts.size() else pts[i].lerp(pts[i + 1], float(s) / float(steps))
			var k := Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL)))
			if seen.has(k):
				continue
			seen[k] = true
			if not _grid.has(k):
				_grid[k] = []
			(_grid[k] as Array).append(ei)


func edges_near(p: Vector2, radius: float) -> Array:
	var out := []
	var seen := {}
	var c0 := Vector2i(int(floor((p.x - radius) / CELL)), int(floor((p.y - radius) / CELL)))
	var c1 := Vector2i(int(floor((p.x + radius) / CELL)), int(floor((p.y + radius) / CELL)))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for ei in _grid.get(Vector2i(cx, cz), []):
				if not seen.has(ei):
					seen[ei] = true
					out.append(ei)
	return out


func nearest(p: Vector2, radius: float, skip := -1) -> Array:
	var best: Array = []
	var best_d := radius
	for ei in edges_near(p, radius):
		if e_kind[ei] == CROSSING or ei == skip:
			continue
		var pts := e_pts[ei]
		var acc := 0.0
		for j in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1])
			var d := q.distance_to(p)
			if d < best_d:
				best_d = d
				best = [ei, acc + pts[j].distance_to(q), q]
			acc += pts[j].distance_to(pts[j + 1])
	return best


func step_from(step: int) -> int:
	var ei := step >> 1
	return e_a[ei] if (step & 1) == 0 else e_b[ei]


func step_to(step: int) -> int:
	var ei := step >> 1
	return e_b[ei] if (step & 1) == 0 else e_a[ei]


func step_points(step: int) -> PackedVector2Array:
	var src := e_pts[step >> 1]
	if (step & 1) == 0:
		return src
	var out := PackedVector2Array()
	out.resize(src.size())
	var n := src.size()
	for i in n:
		out[i] = src[n - 1 - i]
	return out


func random_goal(from_node: int, rmin: float, rmax: float, rng: RandomNumberGenerator, prefer_path: bool) -> int:
	var fallback := -1
	var from := nodes[from_node]
	var c := comp[from_node]
	for attempt in 18:
		var p := from + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(rmin, rmax)
		var cell: Array = _grid.get(Vector2i(int(floor(p.x / CELL)), int(floor(p.y / CELL))), [])
		if cell.is_empty():
			continue
		var ei: int = cell[rng.randi() % cell.size()]
		if e_kind[ei] == CROSSING:
			continue
		var nid := e_a[ei] if rng.randf() < 0.5 else e_b[ei]
		if comp[nid] != c or nodes[nid].distance_to(from) < rmin * 0.6:
			continue
		if not prefer_path or e_kind[ei] == PATH:
			return nid
		if fallback < 0:
			fallback = nid
	return fallback


static func edge_noise(ei: int, salt: int) -> float:
	var h := (ei * 73856093) ^ (salt * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


func route(start: int, goal: int, path_mult: float, cross_pen: float, avoid := -1, max_iter := 2600, noise := 0.0, salt := 0) -> PackedInt32Array:
	var out := PackedInt32Array()
	if start < 0 or goal < 0 or start == goal:
		return out
	var gp := nodes[goal]
	var hk := minf(path_mult, 1.0) * 1.05 * (1.0 - clampf(noise, 0.0, 0.6))
	var heap: Array = []
	var g_cost: Dictionary = {start: 0.0}
	var came: Dictionary = {}
	var closed: Dictionary = {}
	RoadNetwork._heap_push(heap, [nodes[start].distance_to(gp) * hk, start])
	var iter := 0
	var found := false
	while not heap.is_empty() and iter < max_iter:
		iter += 1
		var top: Array = RoadNetwork._heap_pop(heap)
		var n: int = top[1]
		if n == goal:
			found = true
			break
		if closed.has(n):
			continue
		closed[n] = true
		var g: float = g_cost[n]
		for ei in adj[n]:
			if ei == avoid:
				continue
			var fwd := e_a[ei] == n
			var other := e_b[ei] if fwd else e_a[ei]
			if other == n or closed.has(other):
				continue
			var k := e_kind[ei]
			var c := e_len[ei]
			if k == PATH:
				c *= path_mult
			elif k == CROSSING:
				c += cross_pen
			if noise > 0.0:
				c *= 1.0 + noise * (edge_noise(ei, salt) * 2.0 - 1.0)
			var ng := g + c
			if ng < float(g_cost.get(other, INF)):
				g_cost[other] = ng
				came[other] = ei * 2 + (0 if fwd else 1)
				RoadNetwork._heap_push(heap, [ng + nodes[other].distance_to(gp) * hk, other])
	if not found:
		return out
	var cur := goal
	var guard := 0
	while cur != start and guard < 4000:
		guard += 1
		var st: int = came[cur]
		out.append(st)
		cur = step_from(st)
	out.reverse()
	return out
