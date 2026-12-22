class_name WorldStreamer
extends Node3D

signal region_loaded
signal edits_changed

@export var load_radius := 330.0
@export var unload_radius := 480.0

const REVEAL_WAIT_MS := 1500

var region: Dictionary = {}
const Track = preload("res://scripts/world/test_track.gd")
var track_center := Vector2.ZERO
var has_track := false
var region_dir := ""
var chunk_size := 256.0
var bounds := Rect2()
var roads: Dictionary = {}
var roads_base: Dictionary = {}
var edits: MapEdits
var keep_src := false
var world_pieces: WorldPieces

var _patch_ctx: Dictionary = {"empty": true}
var _rerun: Dictionary = {}
var _src: Dictionary = {}
var _yard_anim: Dictionary = {}
var _bld: Dictionary = {}
var _bld_enter: Dictionary = {}
var _available: Dictionary = {}
var _loaded: Dictionary = {}
var _pending: Dictionary = {}
var _ready_queue: Array = []
var _stage_queue: Array = []
var _unrevealed: Array = []
var _mutex := Mutex.new()
var _road_grid: Dictionary = {}
var _carriageway_grid: Dictionary = {}
var _edge_box: Array = []
var _base_tiles: Dictionary = {}
var _base_rect := Rect2()
const ROAD_CELL := 64.0
const CARRIAGEWAY_CELL := 16.0
const BASE_TILE := 512.0
const BASE_STEP := 16.0
const BASE_LOAD := 900.0
const BASE_UNLOAD := 1400.0
const APPLY_BUDGET_US := 4000
const NEAR_BUDGET_US := 10000
const CLEAR_CELL := 16.0
const CLEAR_MAX := 3.2
const CLEAR_KINDS := [0, 1, 2, 5, 16, 17, 18, 21, 23, 24, 28]

var _surfaces: Array = []
var _clear_zones: Dictionary = {}
var _focus := Vector2.ZERO


func load_world(dir: String, fallback_dir := "") -> bool:
	if not FileAccess.file_exists(dir.path_join("world.json")):
		return load_region(fallback_dir if not fallback_dir.is_empty() else dir.path_join("podlasie_south"))
	var world := WorldPieces.new()
	if not world.load_manifest(dir):
		push_error("Invalid world manifest: " + dir)
		return false
	var spawn_dir: String = world.spawn["dir"]
	if world.pieces.size() == 1 and world.spawn["own"] == WorldPieces.rect(world.spawn["info"]["bounds"]):
		return load_region(spawn_dir)
	_prewarm_gfx()
	world.assemble()
	world_pieces = world
	region_dir = spawn_dir
	region = world.region
	bounds = WorldPieces.rect(region["bounds"])
	chunk_size = world.chunk_size
	_available = world.chunk_dirs.duplicate()
	roads_base = world.roads
	Terrain.load_pieces(world.pieces, world.spawn)
	return _finish_load()


func load_region(dir: String) -> bool:
	world_pieces = null
	region_dir = dir
	_prewarm_gfx()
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
		_available[Vector2i(int(c[0]), int(c[1]))] = dir
	var rtxt := FileAccess.get_file_as_string(dir.path_join("roads.json"))
	roads_base = JSON.parse_string(rtxt) if not rtxt.is_empty() else {"nodes": [], "edges": []}
	return _finish_load()


func _finish_load() -> bool:
	var testbed := region_dir.ends_with("/test/testbed")
	has_track = testbed or region_dir.ends_with("/normal/podlasie_south")
	track_center = Track.TEST_CENTER if testbed else Track.CENTER
	Terrain.track_center = track_center if has_track else Vector2.INF
	_surfaces = region.get("surfaces", [])
	edits = MapEdits.load_for(region_dir)
	roads = edits.apply_roads(roads_base)
	_patch_ctx = edits.make_ctx(roads_base, roads)
	for k in _patch_ctx.get("chunks", []):
		if not _available.has(k):
			_available[k] = region_dir
	var sp := edits.spawn_point()
	if sp.size() == 2:
		region["spawn"] = sp
	_index_roads()
	_make_base()
	_make_borders()
	var gates := GateManager.new()
	gates.name = "Gates"
	add_child(gates)
	region_loaded.emit()
	return true


func _prewarm_gfx() -> void:
	for layer in Mats.LAYER_COLORS:
		Mats.ground(layer)
	Mats.walls()
	Mats.roofs()
	Mats.ground_terrain()
	Mats.path()
	for kind in TreeMeshes.COUNT:
		for variant in TreeMeshes.VARIANT_COUNT if TreeMeshes.is_species(kind) else 1:
			TreeMeshes.mesh(kind, variant)
		TreeMeshes.material(kind)
	for kind in PropMeshes.COUNT:
		PropMeshes.mesh(kind)
		PropMeshes.material(kind)
	PropMeshes.mesh(PropMeshes.BLOCK)
	PropMeshes.material(PropMeshes.BLOCK)
	GreenMeshes.prewarm()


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
			verts.append(Vector3(x, Terrain.base_height(x, z), z))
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
	if has_track and Track.GRAVEL.has_point(Vector2(pos.x, pos.z) - track_center):
		return {"name": "gravel", "grip": 0.58, "roll": 2.8}
	if has_track and Track.paved(Vector2(pos.x, pos.z), track_center):
		return {"name": "asphalt", "grip": 1.0, "roll": 1.0}
	var rd := nearest_road(pos, 14.0)
	if not rd.is_empty():
		var half: float = float(rd["edge"]["w"]) * 0.5
		if rd["dist"] <= half + 0.3:
			return {"name": "asphalt", "grip": 1.0, "roll": 1.0}
		if bool(rd["edge"].get("sidewalk", true)) and rd["dist"] <= half + 2.6:
			return {"name": "asphalt", "grip": 0.95, "roll": 1.3}
	for s: Dictionary in _surfaces:
		var r: Array = s["rect"]
		if pos.x >= r[0] and pos.x <= r[2] and pos.z >= r[1] and pos.z <= r[3]:
			return {"name": s["name"], "grip": s["grip"], "roll": s["roll"]}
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
	_focus = p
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
			_src.erase(k)
			_yard_anim.erase(k)
			_bld.erase(k)
			_bld_enter.erase(k)
			Prof.event("unload chunk %d,%d" % [k.x, k.y])


func _chunk_dist(k: Vector2i, p: Vector2) -> float:
	var r := Rect2(k.x * chunk_size, k.y * chunk_size, chunk_size, chunk_size)
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return q.distance_to(p)


func add_clear_zone(c: Vector2, dir: Vector2, hl: float, hw: float) -> void:
	var k := Vector2i(floori(c.x / CLEAR_CELL), floori(c.y / CLEAR_CELL))
	if not _clear_zones.has(k):
		_clear_zones[k] = []
	_clear_zones[k].append([c, dir, hl, hw])


func clear_shift(p: Vector2, r: float) -> Vector2:
	return _clear_shift(p, r, _clear_zones)


static func _clear_shift(p: Vector2, r: float, zones: Dictionary) -> Vector2:
	var q := p
	var k := Vector2i(floori(p.x / CLEAR_CELL), floori(p.y / CLEAR_CELL))
	for sweep in 2:
		var moved := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for z in zones.get(k + Vector2i(dx, dz), []):
					var d: Vector2 = z[1]
					var rel: Vector2 = q - z[0]
					if absf(rel.dot(d)) > float(z[2]) + r:
						continue
					var n := Vector2(-d.y, d.x)
					var lat := rel.dot(n)
					var need := float(z[3]) + r - absf(lat)
					if need > 0.0:
						q += n * (need + 0.02) * (1.0 if lat >= 0.0 else -1.0)
						moved = true
		if not moved:
			break
	return q - p


static func _clear_items(items: Array, origin: Array, zones: Dictionary, r: float, kinds: Array) -> Array:
	var out := []
	var o := Vector2(float(origin[0]), float(origin[1]))
	for it in items:
		if not kinds.is_empty() and not kinds.has(int(it[3])):
			out.append(it)
			continue
		var sh := _clear_shift(Vector2(float(it[0]), float(it[1])) + o, r, zones)
		if sh == Vector2.ZERO:
			out.append(it)
		elif sh.length() < CLEAR_MAX:
			var c: Array = (it as Array).duplicate()
			c[0] = float(c[0]) + sh.x
			c[1] = float(c[1]) + sh.y
			out.append(c)
	return out


func _request(k: Vector2i) -> void:
	var path := chunk_path(k)
	_pending[k] = WorkerThreadPool.add_task(_build_task.bind(k, path, _patch_ctx, keep_src, _clear_zones), false, "chunk")


func chunk_path(k: Vector2i) -> String:
	var dir: String = _available.get(k, region_dir)
	var path := dir.path_join("chunks/c_%d_%d.json.gz" % [k.x, k.y])
	if not FileAccess.file_exists(path):
		path = path.trim_suffix(".gz")
	return path


func _exit_tree() -> void:
	for task in _pending.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_pending.clear()


func _build_task(k: Vector2i, path: String, ctx: Dictionary, with_src: bool, zones: Dictionary) -> void:
	var t0 := Prof.t()
	var txt := ""
	var data = null
	if not FileAccess.file_exists(path):
		data = MapEdits.empty_chunk(k)
	elif path.ends_with(".gz"):
		txt = FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
		data = JSON.parse_string(txt)
	else:
		txt = FileAccess.get_file_as_string(path)
		data = JSON.parse_string(txt)
	var built := {}
	if data is Dictionary:
		var src_data: Dictionary = data
		data = MapEdits.patch_chunk(k, src_data, ctx).duplicate()
		data["size"] = chunk_size
		if not zones.is_empty():
			data["trees"] = _clear_items(data.get("trees", []), data["origin"], zones, 0.35, [])
			data["props"] = _clear_items(data.get("props", []), data["origin"], zones, 0.3, CLEAR_KINDS)
		if has_track:
			Track.patch(data, track_center)
		built = ChunkBuilder.build(data)
		built["origin"] = data["origin"]
		built["yard_anim"] = _yard_anim_points(data)
		built["bld"] = _building_records(data)
		if with_src:
			built["src"] = {"buildings": src_data.get("buildings", []), "props": src_data.get("props", []), "trees": src_data.get("trees", [])}
		if DisplayServer.get_name() != "headless":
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
	var budget := APPLY_BUDGET_US
	if not _stage_queue.is_empty():
		var head: Variant = _stage_queue[0][0]
		if is_instance_valid(head) and _chunk_dist((head as WorldChunk).key, _focus) < chunk_size:
			budget = NEAR_BUDGET_US
	var t_end := Time.get_ticks_usec() + budget
	while true:
		if not _stage_queue.is_empty():
			_run_stage(t_end)
		elif not _begin_next():
			break
		if Time.get_ticks_usec() >= t_end:
			break
	_reveal_step()


func _reveal_step() -> void:
	var now := Time.get_ticks_msec()
	var i := _unrevealed.size() - 1
	while i >= 0:
		var o: Variant = _unrevealed[i]
		if not is_instance_valid(o):
			_unrevealed.remove_at(i)
			i -= 1
			continue
		var c := o as WorldChunk
		if c == null or _loaded.get(c.key) != c:
			_unrevealed.remove_at(i)
		elif c.applied:
			if not c.has_meta("reveal_t"):
				c.set_meta("reveal_t", now)
			if _neighbours_applied(c.key) or now - int(c.get_meta("reveal_t")) > REVEAL_WAIT_MS:
				c.visible = true
				_unrevealed.remove_at(i)
		i -= 1


func _neighbours_applied(k: Vector2i) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				continue
			var nk := k + Vector2i(dx, dz)
			if _pending.has(nk):
				return false
			var o: WorldChunk = _loaded.get(nk, null)
			if o != null and not o.applied:
				return false
	return true


func _take_ready() -> Array:
	var item: Array = []
	_mutex.lock()
	for i in _ready_queue.size():
		var k: Vector2i = _ready_queue[i][0]
		if not _pending.has(k) or WorkerThreadPool.is_task_completed(_pending[k]):
			item = _ready_queue[i]
			_ready_queue.remove_at(i)
			break
	_mutex.unlock()
	return item


func _begin_next() -> bool:
	var item := _take_ready()
	if item.is_empty():
		return false
	var k: Vector2i = item[0]
	var built: Dictionary = item[1]
	if _pending.has(k):
		WorkerThreadPool.wait_for_task_completion(_pending[k])
		_pending.erase(k)
	if _rerun.has(k):
		_rerun.erase(k)
		_request(k)
		return true
	if built.is_empty():
		return true
	if DisplayServer.get_name() == "headless":
		WorldChunk.prepare(built)
	if _loaded.has(k):
		var old: WorldChunk = _loaded[k]
		remove_child(old)
		old.queue_free()
	var chunk := WorldChunk.new()
	chunk.key = k
	chunk.name = "Chunk_%d_%d" % [k.x, k.y]
	chunk.position = Vector3(built["origin"][0], 0, built["origin"][1])
	var ta := Time.get_ticks_usec()
	chunk.visible = false
	add_child(chunk)
	chunk.apply_stage(built, 0)
	_loaded[k] = chunk
	_unrevealed.append(chunk)
	if built.has("src"):
		_src[k] = built["src"]
	_yard_anim[k] = built.get("yard_anim", [])
	var recs: Array = built.get("bld", [])
	_bld[k] = recs
	var ent: Array = []
	for rec: Dictionary in recs:
		if rec["enter"]:
			ent.append(rec)
	if ent.is_empty():
		_bld_enter.erase(k)
	else:
		_bld_enter[k] = ent
	_stage_queue.push_front([chunk, built, 1, Time.get_ticks_usec() - ta])
	return true


func _run_stage(t_end: int) -> void:
	var item: Array = _stage_queue.pop_front()
	var candidate: Variant = item[0]
	if not is_instance_valid(candidate):
		return
	var chunk := candidate as WorldChunk
	if _loaded.get(chunk.key) != chunk:
		return
	var stage: int = item[2]
	var ta := Time.get_ticks_usec()
	var again := chunk.apply_stage(item[1], stage, maxi(t_end - ta, 1))
	var spent: int = int(item[3]) + Time.get_ticks_usec() - ta
	if again:
		_stage_queue.push_front([chunk, item[1], stage, spent])
	elif stage + 1 < WorldChunk.STAGES:
		_stage_queue.push_front([chunk, item[1], stage + 1, spent])
	elif Prof.on:
		Prof.event("apply chunk %d,%d %.1f ms" % [chunk.key.x, chunk.key.y, float(spent) / 1000.0])


func reload_edits() -> void:
	roads = edits.apply_roads(roads_base)
	_patch_ctx = edits.make_ctx(roads_base, roads)
	for k in _patch_ctx.get("chunks", []):
		if not _available.has(k):
			_available[k] = region_dir
	_road_grid.clear()
	_carriageway_grid.clear()
	_edge_box.clear()
	_index_roads()
	edits_changed.emit()


func rebuild_chunks(keys: Array) -> void:
	for key in keys:
		var k: Vector2i = key
		if not _loaded.has(k) and not _pending.has(k):
			continue
		if _pending.has(k):
			_rerun[k] = true
		else:
			_request(k)


func _yard_anim_points(data: Dictionary) -> Array:
	var org: Array = data["origin"]
	var out: Array = []
	for pr: Array in data.get("props", []):
		var kind := int(pr[3])
		if kind == 43 or kind == 11 or kind == 12:
			out.append([float(org[0]) + float(pr[0]), float(org[1]) + float(pr[1]), float(pr[2]), kind])
	return out


static func _building_records(data: Dictionary) -> Array:
	var out: Array = []
	var org: Array = data["origin"]
	var ox := float(org[0])
	var oz := float(org[1])
	for b: Dictionary in data.get("buildings", []):
		var ring: Array = b["r"]
		var n := ring.size() / 2
		if n < 3:
			continue
		var pts := PackedVector2Array()
		for i in n:
			pts.append(Vector2(ox + float(ring[i * 2]), oz + float(ring[i * 2 + 1])))
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in pts:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		var hs := int(b["hs"]) if b.has("hs") else int(float(ring[0]) * 13.0) * 31 + int(float(ring[1]) * 7.0)
		var rec := {"ring": pts, "k": String(b["k"]), "hs": hs, "h": float(b["h"]), "box": Rect2(lo, hi - lo), "door": Vector2.INF, "enter": bool(b.get("enter", false))}
		var door: Array = b.get("door", [])
		if door.size() == 2:
			rec["door"] = Vector2(ox + float(door[0]), oz + float(door[1]))
		out.append(rec)
	return out


func buildings_near(p: Vector2, radius: float) -> Array:
	var out: Array = []
	var c0 := Vector2i(floori((p.x - radius) / chunk_size), floori((p.y - radius) / chunk_size))
	var c1 := Vector2i(floori((p.x + radius) / chunk_size), floori((p.y + radius) / chunk_size))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for rec: Dictionary in _bld.get(Vector2i(cx, cz), []):
				if (rec["box"] as Rect2).grow(radius).has_point(p):
					out.append(rec)
	return out


func chunk_at_loaded(pos: Vector3) -> bool:
	return chunk_at(pos) != null


func buildings_count_near(p: Vector2, radius: float) -> int:
	return buildings_near(p, radius).size()


func enterable_near(p: Vector2, radius: float) -> Array:
	var out: Array = []
	if _bld_enter.is_empty():
		return out
	var c0 := Vector2i(floori((p.x - radius) / chunk_size), floori((p.y - radius) / chunk_size))
	var c1 := Vector2i(floori((p.x + radius) / chunk_size), floori((p.y + radius) / chunk_size))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for rec: Dictionary in _bld_enter.get(Vector2i(cx, cz), []):
				if (rec["box"] as Rect2).grow(radius).has_point(p):
					out.append(rec)
	return out


func yard_anim_chunk(k: Vector2i) -> Array:
	return _yard_anim.get(k, [])


func chunk_source(k: Vector2i) -> Dictionary:
	return _src.get(k, {})


func loaded_keys() -> Array:
	return _loaded.keys()


func overlay_polylines() -> Array:
	var out: Array = []
	for e in roads["edges"]:
		if e.get("ov", false):
			out.append(MapEdits._pack(e["pts"]))
	return out


func loaded_count() -> int:
	return _loaded.size()


func road_edits() -> Dictionary:
	if edits == null:
		return {}
	var r: Dictionary = edits.d["roads"]
	if (r["del"] as Array).is_empty() and (r["add"] as Array).is_empty():
		return {}
	return {"del_roads": _patch_ctx.get("del_roads", []), "keep_roads": _patch_ctx.get("keep_roads", []),
		"base": roads_base, "merged": roads}


func ready_at(p: Vector2) -> bool:
	var k := Vector2i(floori(p.x / chunk_size), floori(p.y / chunk_size))
	return _loaded.has(k) and (_loaded[k] as WorldChunk).applied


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
	RoadDetail.set_roads(roads)
	var edges: Array = roads["edges"]
	for i in edges.size():
		var pts: Array = edges[i]["pts"]
		var half := float(edges[i]["w"]) * 0.5
		var bb := Rect2(Vector2(pts[0][0], pts[0][1]), Vector2.ZERO)
		for p in pts:
			bb = bb.expand(Vector2(p[0], p[1]))
		_edge_box.append(bb)
		var seen := {}
		for j in pts.size() - 1:
			var a := MapEdits.v2(pts[j])
			var b := MapEdits.v2(pts[j + 1])
			if a != b:
				_index_carriageway(i, a, b, half)
			var low := (a.min(b) / ROAD_CELL).floor()
			var high := (a.max(b) / ROAD_CELL).floor()
			for x in range(int(low.x), int(high.x) + 1):
				for z in range(int(low.y), int(high.y) + 1):
					var cell := Vector2i(x, z)
					if seen.has(cell):
						continue
					seen[cell] = true
					if not _road_grid.has(cell):
						_road_grid[cell] = []
					_road_grid[cell].append(i)


func _index_carriageway(i: int, a: Vector2, b: Vector2, half: float) -> void:
	var pad := Vector2.ONE * half
	var low := ((a.min(b) - pad) / CARRIAGEWAY_CELL).floor()
	var high := ((a.max(b) + pad) / CARRIAGEWAY_CELL).floor()
	var segment := [i, a, b, half * half]
	for x in range(int(low.x), int(high.x) + 1):
		for z in range(int(low.y), int(high.y) + 1):
			var cell := Vector2i(x, z)
			if not _carriageway_grid.has(cell):
				_carriageway_grid[cell] = []
			(_carriageway_grid[cell] as Array).append(segment)


func on_carriageway(p: Vector2) -> bool:
	for segment: Array in _carriageway_grid.get(Vector2i((p / CARRIAGEWAY_CELL).floor()), []):
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, segment[1], segment[2])) <= float(segment[3]):
			return true
	return false


func carriageway_at(p: Vector2) -> Dictionary:
	var cell := Vector2i((p / CARRIAGEWAY_CELL).floor())
	var best: Array = []
	var point := Vector2.ZERO
	var best_d2 := INF
	for segment: Array in _carriageway_grid.get(cell, []):
		var q := Geometry2D.get_closest_point_to_segment(p, segment[1], segment[2])
		var d2 := p.distance_squared_to(q)
		if d2 <= float(segment[3]) and d2 < best_d2:
			best = segment
			point = q
			best_d2 = d2
	if best.is_empty():
		return {}
	var index: int = best[0]
	var a: Vector2 = best[1]
	var b: Vector2 = best[2]
	return {"edge": roads["edges"][index], "index": index, "point": point, "dir": a.direction_to(b), "dist": sqrt(best_d2)}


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
