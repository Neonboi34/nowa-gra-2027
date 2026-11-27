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


func load_dir(dir: String) -> bool:
	var txt := ""
	var gz := dir.path_join("walks.json.gz")
	if FileAccess.file_exists(gz):
		txt = FileAccess.get_file_as_bytes(gz).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	elif FileAccess.file_exists(dir.path_join("walks.json")):
		txt = FileAccess.get_file_as_string(dir.path_join("walks.json"))
	if txt.is_empty():
		return false
	var data = JSON.parse_string(txt)
	if not (data is Dictionary):
		return false
	var flat: Array = data["nodes"]
	var n := flat.size() / 2
	nodes.resize(n)
	adj.resize(n)
	for i in n:
		nodes[i] = Vector2(flat[i * 2], flat[i * 2 + 1])
		adj[i] = []
	for rec in data["edges"]:
		var r: Array = rec
		var ei := e_a.size()
		var a := int(r[0])
		var b := int(r[1])
		e_a.append(a)
		e_b.append(b)
		e_kind.append(int(r[2]))
		e_w.append(float(r[3]) * 0.1)
		var src: Array = r[4]
		var pts := PackedVector2Array()
		pts.resize(src.size() / 2)
		for k in pts.size():
			pts[k] = Vector2(src[k * 2], src[k * 2 + 1])
		e_pts.append(pts)
		e_len.append(RoadNetwork.line_length(pts))
		if r.size() >= 8:
			e_road.append(int(r[5]))
			e_rnode.append(int(r[6]))
			e_zebra.append(int(r[7]))
		else:
			e_road.append(-1)
			e_rnode.append(-1)
			e_zebra.append(0)
		(adj[a] as Array).append(ei)
		if b != a:
			(adj[b] as Array).append(ei)
		_index_edge(ei, pts)
	_find_components()
	return not nodes.is_empty()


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


func route(start: int, goal: int, path_mult: float, cross_pen: float, avoid := -1, max_iter := 2600) -> PackedInt32Array:
	var out := PackedInt32Array()
	if start < 0 or goal < 0 or start == goal:
		return out
	var gp := nodes[goal]
	var hk := minf(path_mult, 1.0) * 1.05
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
