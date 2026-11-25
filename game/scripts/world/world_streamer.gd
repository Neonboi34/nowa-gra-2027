class_name WorldStreamer
extends Node3D

signal region_loaded

@export var load_radius := 330.0
@export var unload_radius := 480.0

var region: Dictionary = {}
var region_dir := ""
var chunk_size := 256.0
var bounds := Rect2()
var roads: Dictionary = {}

var _available: Dictionary = {}
var _loaded: Dictionary = {}
var _pending: Dictionary = {}
var _ready_queue: Array = []
var _mutex := Mutex.new()
var _road_grid: Dictionary = {}
const ROAD_CELL := 64.0


func load_region(dir: String) -> bool:
	region_dir = dir
	var txt := FileAccess.get_file_as_string(dir.path_join("region.json"))
	if txt.is_empty():
		push_error("Region not found: " + dir)
		return false
	region = JSON.parse_string(txt)
	chunk_size = region["chunk_size"]
	var bb: Array = region["bounds"]
	bounds = Rect2(bb[0], bb[1], bb[2] - bb[0], bb[3] - bb[1])
	for c in region["chunks"]:
		_available[Vector2i(int(c[0]), int(c[1]))] = true
	var rtxt := FileAccess.get_file_as_string(dir.path_join("roads.json"))
	roads = JSON.parse_string(rtxt) if not rtxt.is_empty() else {"nodes": [], "edges": []}
	_index_roads()
	_make_base()
	_make_borders()
	region_loaded.emit()
	return true


func _make_base() -> void:
	var pm := PlaneMesh.new()
	pm.size = bounds.size + Vector2(400, 400)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = Mats.ground("base")
	mi.position = Vector3(bounds.get_center().x, Mats.LAYER_HEIGHT["base"], bounds.get_center().y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_borders() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var c := bounds.get_center()
	var sx := bounds.size.x
	var sz := bounds.size.y
	var walls := [
		[Vector3(c.x, 2, bounds.position.y - 1), Vector3(sx + 4, 4, 2)],
		[Vector3(c.x, 2, bounds.end.y + 1), Vector3(sx + 4, 4, 2)],
		[Vector3(bounds.position.x - 1, 2, c.y), Vector3(2, 4, sz + 4)],
		[Vector3(bounds.end.x + 1, 2, c.y), Vector3(2, 4, sz + 4)],
	]
	for w in walls:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = w[1]
		cs.shape = shape
		cs.position = w[0]
		body.add_child(cs)


func update_focus(pos: Vector3) -> void:
	var p := Vector2(pos.x, pos.z)
	var r := int(ceil(load_radius / chunk_size)) + 1
	var cc := Vector2i(int(floor(p.x / chunk_size)), int(floor(p.y / chunk_size)))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var k := cc + Vector2i(dx, dz)
			if not _available.has(k) or _loaded.has(k) or _pending.has(k):
				continue
			if _chunk_dist(k, p) < load_radius:
				_request(k)
	for k in _loaded.keys():
		if _chunk_dist(k, p) > unload_radius:
			_loaded[k].queue_free()
			_loaded.erase(k)


func _chunk_dist(k: Vector2i, p: Vector2) -> float:
	var r := Rect2(k.x * chunk_size, k.y * chunk_size, chunk_size, chunk_size)
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return q.distance_to(p)


func _request(k: Vector2i) -> void:
	var path := region_dir.path_join("chunks/c_%d_%d.json" % [k.x, k.y])
	_pending[k] = WorkerThreadPool.add_task(_build_task.bind(k, path), false, "chunk")


func _build_task(k: Vector2i, path: String) -> void:
	var txt := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(txt)
	var built := {}
	if data is Dictionary:
		built = ChunkBuilder.build(data)
		built["origin"] = data["origin"]
	_mutex.lock()
	_ready_queue.append([k, built])
	_mutex.unlock()


func _process(_delta: float) -> void:
	_mutex.lock()
	var item: Array = _ready_queue.pop_front() if not _ready_queue.is_empty() else []
	_mutex.unlock()
	if item.is_empty():
		return
	var k: Vector2i = item[0]
	var built: Dictionary = item[1]
	if _pending.has(k):
		WorkerThreadPool.wait_for_task_completion(_pending[k])
		_pending.erase(k)
	if built.is_empty():
		return
	var chunk := WorldChunk.new()
	chunk.key = k
	chunk.name = "Chunk_%d_%d" % [k.x, k.y]
	chunk.position = Vector3(built["origin"][0], 0, built["origin"][1])
	add_child(chunk)
	chunk.apply(built)
	_loaded[k] = chunk


func is_area_loaded(pos: Vector3) -> bool:
	var k := Vector2i(int(floor(pos.x / chunk_size)), int(floor(pos.z / chunk_size)))
	return _loaded.has(k) or not _available.has(k)


func _index_roads() -> void:
	var edges: Array = roads["edges"]
	for i in edges.size():
		var pts: Array = edges[i]["pts"]
		var seen := {}
		for p in pts:
			var ck := Vector2i(int(floor(p[0] / ROAD_CELL)), int(floor(p[1] / ROAD_CELL)))
			if not seen.has(ck):
				seen[ck] = true
				if not _road_grid.has(ck):
					_road_grid[ck] = []
				_road_grid[ck].append(i)


func nearest_road(pos: Vector3, max_dist := 40.0) -> Dictionary:
	var p := Vector2(pos.x, pos.z)
	var ck := Vector2i(int(floor(p.x / ROAD_CELL)), int(floor(p.y / ROAD_CELL)))
	var best := {}
	var best_d := max_dist
	var edges: Array = roads["edges"]
	var checked := {}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in _road_grid.get(ck + Vector2i(dx, dz), []):
				if checked.has(i):
					continue
				checked[i] = true
				var pts: Array = edges[i]["pts"]
				for j in pts.size() - 1:
					var a := Vector2(pts[j][0], pts[j][1])
					var b := Vector2(pts[j + 1][0], pts[j + 1][1])
					var q := Geometry2D.get_closest_point_to_segment(p, a, b)
					var d := q.distance_to(p)
					if d < best_d:
						best_d = d
						best = {"edge": edges[i], "point": q, "dir": (b - a).normalized(), "dist": d}
	return best


func nearest_place(pos: Vector3) -> Dictionary:
	var p := Vector2(pos.x, pos.z)
	var best := {}
	var best_score := INF
	var weight := {"city": 0.25, "town": 0.4, "suburb": 0.7, "quarter": 0.8, "neighbourhood": 0.9, "village": 0.8, "hamlet": 1.0}
	for pl in region.get("places", []):
		var d := p.distance_to(Vector2(pl["pos"][0], pl["pos"][1]))
		var sc: float = d * weight.get(pl["type"], 1.0)
		if sc < best_score:
			best_score = sc
			best = pl
	return best
