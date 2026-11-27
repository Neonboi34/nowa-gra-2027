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
var _edge_box: Array = []
var _base_tiles: Dictionary = {}
var _base_rect := Rect2()
const ROAD_CELL := 64.0
const BASE_TILE := 512.0
const BASE_STEP := 16.0
const BASE_LOAD := 900.0
const BASE_UNLOAD := 1400.0


func load_region(dir: String) -> bool:
	region_dir = dir
	var txt := FileAccess.get_file_as_string(dir.path_join("region.json"))
	if txt.is_empty():
		push_error("Region not found: " + dir)
		return false
	region = JSON.parse_string(txt)
	Terrain.load_region(dir, region.get("terrain", {}))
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
	_base_rect = bounds.grow(200.0)
	if Terrain.loaded():
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = bounds.size + Vector2(400, 400)
	mi.mesh = pm
	mi.material_override = Mats.ground("base")
	mi.position = Vector3(bounds.get_center().x, Mats.LAYER_HEIGHT["base"], bounds.get_center().y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _update_base(p: Vector2) -> void:
	var r := int(ceil(BASE_LOAD / BASE_TILE)) + 1
	var cc := Vector2i(int(floor(p.x / BASE_TILE)), int(floor(p.y / BASE_TILE)))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var k := cc + Vector2i(dx, dz)
			if _base_tiles.has(k):
				continue
			var rect := Rect2(Vector2(k) * BASE_TILE, Vector2(BASE_TILE, BASE_TILE)).intersection(_base_rect)
			if rect.size.x < 1.0 or rect.size.y < 1.0:
				continue
			if _rect_dist(rect, p) > BASE_LOAD:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = _base_grid(rect, BASE_STEP)
			mi.material_override = Mats.ground_terrain()
			mi.position.y = -0.6
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_base_tiles[k] = mi
			return
	for k in _base_tiles.keys():
		var rect := Rect2(Vector2(k) * BASE_TILE, Vector2(BASE_TILE, BASE_TILE))
		if _rect_dist(rect, p) > BASE_UNLOAD:
			_base_tiles[k].queue_free()
			_base_tiles.erase(k)


func _rect_dist(r: Rect2, p: Vector2) -> float:
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return q.distance_to(p)


func _base_grid(r: Rect2, step: float) -> ArrayMesh:
	var nx := int(ceil(r.size.x / step))
	var nz := int(ceil(r.size.y / step))
	var row := nx + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in nz + 1:
		for i in row:
			var x := r.position.x + float(i) * step
			var z := r.position.y + float(j) * step
			verts.append(Vector3(x, Terrain.height(x, z), z))
			normals.append(Terrain.normal(x, z, step))
			uv.append(Vector2.ZERO)
	for j in nz:
		for i in nx:
			var a := j * row + i
			idx.append_array(PackedInt32Array([a, a + 1, a + row, a + 1, a + row + 1, a + row]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _make_borders() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var b: Array = region.get("boundary", [])
	var n := b.size() / 2
	for i in n - 1:
		var a := Vector3(b[i * 2], 0, b[i * 2 + 1])
		var c := Vector3(b[(i + 1) * 2], 0, b[(i + 1) * 2 + 1])
		var d := c - a
		var ln := d.length()
		if ln < 0.5:
			continue
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(ln + 1.0, 200.0, 1.0)
		cs.shape = shape
		var mid := (a + c) * 0.5
		cs.transform = Transform3D(Basis(Vector3.UP, -atan2(d.z, d.x)), mid)
		body.add_child(cs)


func chunk_at(pos: Vector3) -> WorldChunk:
	var k := Vector2i(int(floor(pos.x / chunk_size)), int(floor(pos.z / chunk_size)))
	return _loaded.get(k, null)


func surface_at(pos: Vector3) -> Dictionary:
	var rd := nearest_road(pos, 14.0)
	if not rd.is_empty():
		var half: float = float(rd["edge"]["w"]) * 0.5
		if rd["dist"] <= half + 0.3:
			return {"name": "asphalt", "grip": 1.0, "roll": 1.0}
		if rd["dist"] <= half + 2.6:
			return {"name": "asphalt", "grip": 0.95, "roll": 1.3}
	var ch := chunk_at(pos)
	if ch == null:
		return {"name": "grass", "grip": 0.7, "roll": 4.0}
	var c := ch.surface_at_local(pos.x - ch.position.x, pos.z - ch.position.z)
	if c.b > 0.5:
		return {"name": "yard", "grip": 0.85, "roll": 2.0}
	if c.g > 0.5:
		return {"name": "forest", "grip": 0.62, "roll": 6.0}
	if c.r > 0.5:
		return {"name": "field", "grip": 0.58, "roll": 7.0}
	return {"name": "grass", "grip": 0.68, "roll": 4.5}


func update_focus(pos: Vector3) -> void:
	var t0 := Prof.t()
	_update_focus_step(pos)
	Prof.add(&"stream_focus", t0)


func _update_focus_step(pos: Vector3) -> void:
	var p := Vector2(pos.x, pos.z)
	if Terrain.loaded():
		_update_base(p)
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
			Prof.event("unload chunk %d,%d" % [k.x, k.y])


func _chunk_dist(k: Vector2i, p: Vector2) -> float:
	var r := Rect2(k.x * chunk_size, k.y * chunk_size, chunk_size, chunk_size)
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return q.distance_to(p)


func _request(k: Vector2i) -> void:
	var path := region_dir.path_join("chunks/c_%d_%d.json.gz" % [k.x, k.y])
	if not FileAccess.file_exists(path):
		path = path.trim_suffix(".gz")
	_pending[k] = WorkerThreadPool.add_task(_build_task.bind(k, path), false, "chunk")


func _build_task(k: Vector2i, path: String) -> void:
	var t0 := Prof.t()
	var txt := ""
	if path.ends_with(".gz"):
		txt = FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	else:
		txt = FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(txt)
	var built := {}
	if data is Dictionary:
		built = ChunkBuilder.build(data)
		built["origin"] = data["origin"]
		WorldChunk.prepare(built)
	Prof.add_async(&"chunk_build", t0)
	_mutex.lock()
	_ready_queue.append([k, built])
	_mutex.unlock()


func _process(_delta: float) -> void:
	var t0 := Prof.t()
	_apply_step(_delta)
	Prof.add(&"chunk_apply", t0)


func _apply_step(_delta: float) -> void:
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
	var ta := Prof.t()
	add_child(chunk)
	chunk.apply(built)
	_loaded[k] = chunk
	if Prof.on:
		Prof.event("apply chunk %d,%d %.1f ms" % [k.x, k.y, float(Time.get_ticks_usec() - ta) / 1000.0])


func loaded_count() -> int:
	return _loaded.size()


func pending_count() -> int:
	return _pending.size()


func ready_count() -> int:
	_mutex.lock()
	var n := _ready_queue.size()
	_mutex.unlock()
	return n


func is_area_loaded(pos: Vector3) -> bool:
	var k := Vector2i(int(floor(pos.x / chunk_size)), int(floor(pos.z / chunk_size)))
	return _loaded.has(k) or not _available.has(k)


func _index_roads() -> void:
	var edges: Array = roads["edges"]
	for i in edges.size():
		var pts: Array = edges[i]["pts"]
		var bb := Rect2(Vector2(pts[0][0], pts[0][1]), Vector2.ZERO)
		for p in pts:
			bb = bb.expand(Vector2(p[0], p[1]))
		_edge_box.append(bb)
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
	var best := {}
	var best_d := max_dist
	var edges: Array = roads["edges"]
	var checked := {}
	var c0 := Vector2i(int(floor((p.x - max_dist) / ROAD_CELL)), int(floor((p.y - max_dist) / ROAD_CELL)))
	var c1 := Vector2i(int(floor((p.x + max_dist) / ROAD_CELL)), int(floor((p.y + max_dist) / ROAD_CELL)))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for i in _road_grid.get(Vector2i(cx, cz), []):
				if checked.has(i):
					continue
				checked[i] = true
				if not (_edge_box[i] as Rect2).grow(best_d).has_point(p):
					continue
				var pts: Array = edges[i]["pts"]
				for j in pts.size() - 1:
					var a := Vector2(pts[j][0], pts[j][1])
					var b := Vector2(pts[j + 1][0], pts[j + 1][1])
					var q := Geometry2D.get_closest_point_to_segment(p, a, b)
					var d := q.distance_to(p)
					if d < best_d:
						best_d = d
						best = {"edge": edges[i], "index": i, "point": q, "dir": (b - a).normalized(), "dist": d}
	return best


func edges_near(p: Vector2, radius: float) -> Array:
	var out := []
	var seen := {}
	var r := int(ceil(radius / ROAD_CELL))
	var ck := Vector2i(int(floor(p.x / ROAD_CELL)), int(floor(p.y / ROAD_CELL)))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for i in _road_grid.get(ck + Vector2i(dx, dz), []):
				if not seen.has(i):
					seen[i] = true
					out.append(i)
	return out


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
