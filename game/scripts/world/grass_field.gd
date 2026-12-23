class_name GrassField
extends Node3D

const TRAIL_SIDE := 256
const TRAIL_CELL := 0.625
const TRAIL_PERIOD := 0.05
const MAX_JOBS := 3
const MAX_APPLY := 2
const REFRESH := 0.2
const REACH_RATE := 0.5
const KEEP_MARGIN := 22.0
const STAMP_ACTORS := 12
const STAMP_HOLD := 0.25
const LIFE_WALKER := 2.4
const LIFE_VEHICLE := 14.0

static var fields: Dictionary[Vector2i, Dictionary] = {}

var quality := -1
var reach_scale := 1.0
var near_fraction := GrassBuilder.NEAR_FRACTION
var density_mul := 1.0
var cell_count := 0
var instance_total := 0
var build_us := 0
var built_cells := 0

var _cells: Dictionary[Vector3i, Dictionary] = {}
var _jobs: Dictionary[Vector3i, Dictionary] = {}
var _focus := Vector3.ZERO
var _refresh_t := 0.0
var _clock := 0.0
var _trail_image: Image
var _stamped := PackedVector3Array()
var _lod_key := Vector4.ZERO
var _trail_texture: ImageTexture
var _trail_dirty := false
var _trail_t := 0.0
var _lod_t := 0.0


static func register(key: Vector2i, owner_id: int, field: Dictionary) -> void:
	fields[key] = {"owner": owner_id, "field": field}


static func unregister(key: Vector2i, owner_id: int) -> void:
	if fields.has(key) and int(fields[key]["owner"]) == owner_id:
		fields.erase(key)


func _ready() -> void:
	_trail_image = Image.create_empty(TRAIL_SIDE, TRAIL_SIDE, false, Image.FORMAT_RGBAF)
	_trail_image.fill(Color(-1.0e6, 0.0, 0.0, 0.0))
	_trail_texture = ImageTexture.create_from_image(_trail_image)
	_stamped.resize(STAMP_ACTORS)
	_stamped.fill(Vector3(INF, INF, -INF))
	RenderingServer.global_shader_parameter_set(&"grass_trail", _trail_texture)
	RenderingServer.global_shader_parameter_set(&"grass_focus", Vector4(0.0, 0.0, 0.0, 0.0))
	GrassMeshes.prewarm()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"grass_focus", Vector4(0.0, 0.0, 0.0, 0.0))
	RenderingServer.global_shader_parameter_set(&"grass_trail", null)
	_wait_jobs()


func update(focus: Vector3, bend: PlantBend, delta: float, zoom: float = 1.0) -> void:
	_clock += delta
	_focus = focus
	reach_scale = move_toward(reach_scale, GrassBuilder.reach_scale_for(zoom), delta * REACH_RATE)
	density_mul = move_toward(density_mul, GrassBuilder.density_for(zoom), delta * REACH_RATE)
	near_fraction = move_toward(near_fraction, GrassBuilder.near_fraction_for(zoom), delta * REACH_RATE * 0.5)
	var q := Settings.grass_quality
	if q != quality:
		_reset(q)
	_update_green(zoom)
	var end: float = GrassBuilder.RADIUS[quality]
	RenderingServer.global_shader_parameter_set(&"grass_focus", Vector4(focus.x, focus.z, end * near_fraction, end * reach_scale))
	RenderingServer.global_shader_parameter_set(&"grass_clock", _clock)
	RenderingServer.global_shader_parameter_set(&"grass_density", density_mul)
	if quality <= 0:
		return
	if bend != null:
		stamp_discs(bend, _clock)
	_trail_t -= delta
	if _trail_dirty and _trail_t <= 0.0:
		_trail_t = TRAIL_PERIOD
		_trail_dirty = false
		_trail_texture.update(_trail_image)
	_collect_jobs()
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = REFRESH
		_refresh()
	_lod_t -= delta
	if _lod_t <= 0.0:
		_lod_t = 0.06
		_apply_lod()


func _update_green(zoom: float) -> void:
	var want := GreeneryBuilder.frac_for_zoom(zoom)
	var gap := absf(want - GreeneryBuilder.zoom_frac)
	if gap == 0.0 or (gap < 0.02 and want > GreeneryBuilder.FAR_FRAC and want < 1.0):
		return
	GreeneryBuilder.zoom_frac = want
	for node in get_tree().get_nodes_in_group(&"green_mm"):
		GreeneryBuilder.apply_frac((node as MultiMeshInstance3D).multimesh)


var _stamp_n := 0


func stamp_discs(bend: PlantBend, now: float) -> void:
	_stamp_n += 1
	var n := mini(bend.count, STAMP_ACTORS)
	for i in n:
		var disc := bend.image.get_pixel(i, 0)
		if disc.a < 0.99:
			continue
		if i > 0 and (i + _stamp_n) % 3 != 0:
			continue
		var last := _stamped[i]
		var step := disc.b * 0.22
		if now - last.z < STAMP_HOLD and (disc.r - last.x) * (disc.r - last.x) + (disc.g - last.y) * (disc.g - last.y) < step * step:
			continue
		_stamped[i] = Vector3(disc.r, disc.g, now)
		var vehicle := disc.b > 1.6
		stamp(Vector2(disc.r, disc.g), disc.b * (0.8 if vehicle else 0.6), now, LIFE_VEHICLE if vehicle else LIFE_WALKER)


func stamp(center: Vector2, radius: float, now: float, life: float) -> void:
	var r_tex := radius / TRAIL_CELL
	var tx0 := floori(center.x / TRAIL_CELL - r_tex)
	var tx1 := floori(center.x / TRAIL_CELL + r_tex)
	var tz0 := floori(center.y / TRAIL_CELL - r_tex)
	var tz1 := floori(center.y / TRAIL_CELL + r_tex)
	var inner := radius * 0.45
	for tz in range(tz0, tz1 + 1):
		var dz := (float(tz) + 0.5) * TRAIL_CELL - center.y
		var row := posmod(tz, TRAIL_SIDE)
		for tx in range(tx0, tx1 + 1):
			var dx := (float(tx) + 0.5) * TRAIL_CELL - center.x
			var d := sqrt(dx * dx + dz * dz)
			if d > radius:
				continue
			var strength := 1.0 - smoothstep(inner, radius, d)
			var col := posmod(tx, TRAIL_SIDE)
			var old := _trail_image.get_pixel(col, row)
			if now - old.r < 0.25 and old.a > 0.0 and absf(old.g) + absf(old.b) >= strength:
				continue
			if d > 0.05:
				_trail_image.set_pixel(col, row, Color(now, dx / d * strength, dz / d * strength, life))
			else:
				_trail_image.set_pixel(col, row, Color(now, 0.0, strength, life))
			_trail_dirty = true


func trail_value(p: Vector2, now: float) -> Vector2:
	var texel := _trail_image.get_pixel(posmod(floori(p.x / TRAIL_CELL), TRAIL_SIDE), posmod(floori(p.y / TRAIL_CELL), TRAIL_SIDE))
	var age := now - texel.r
	if age < 0.0 or age >= texel.a:
		return Vector2.ZERO
	return Vector2(texel.g, texel.b)


func _reset(q: int) -> void:
	quality = q
	_wait_jobs()
	for key: Vector3i in _cells:
		var node: MultiMeshInstance3D = _cells[key]["node"]
		if node != null:
			node.queue_free()
	_cells.clear()
	_refresh_t = 0.0
	cell_count = 0
	instance_total = 0


func _wait_jobs() -> void:
	for key: Vector3i in _jobs:
		WorkerThreadPool.wait_for_task_completion(int(_jobs[key]["task"]))
	_jobs.clear()


func _cell_rect(key: Vector3i) -> Rect2:
	var entry: Dictionary = fields.get(Vector2i(key.x, key.y), {})
	if entry.is_empty():
		return Rect2()
	var field: Dictionary = entry["field"]
	var side := GrassBuilder.cells_per_side(field)
	var ci := key.z / side
	var cj := key.z % side
	return Rect2(float(field["ox"]) + float(ci) * GrassBuilder.CELL, float(field["oz"]) + float(cj) * GrassBuilder.CELL, GrassBuilder.CELL, GrassBuilder.CELL)


func _near_dist(rect: Rect2) -> float:
	var dx := maxf(maxf(rect.position.x - _focus.x, _focus.x - rect.end.x), 0.0)
	var dz := maxf(maxf(rect.position.y - _focus.z, _focus.z - rect.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)


func _refresh() -> void:
	var reach: float = GrassBuilder.RADIUS[quality] * reach_scale + KEEP_MARGIN
	var wanted: Array[Vector3i] = []
	var wanted_d: Dictionary[Vector3i, float] = {}
	for ck: Vector2i in fields:
		var field: Dictionary = fields[ck]["field"]
		var holder := instance_from_id(int(fields[ck]["owner"])) as Node3D
		if holder != null and not holder.visible:
			continue
		var ox: float = field["ox"]
		var oz: float = field["oz"]
		var span := float(field["mn"])
		if _focus.x < ox - reach or _focus.x > ox + span + reach or _focus.z < oz - reach or _focus.z > oz + span + reach:
			continue
		var side := GrassBuilder.cells_per_side(field)
		var ci0 := clampi(floori((_focus.x - reach - ox) / GrassBuilder.CELL), 0, side - 1)
		var ci1 := clampi(floori((_focus.x + reach - ox) / GrassBuilder.CELL), 0, side - 1)
		var cj0 := clampi(floori((_focus.z - reach - oz) / GrassBuilder.CELL), 0, side - 1)
		var cj1 := clampi(floori((_focus.z + reach - oz) / GrassBuilder.CELL), 0, side - 1)
		for ci in range(ci0, ci1 + 1):
			for cj in range(cj0, cj1 + 1):
				var key := Vector3i(ck.x, ck.y, ci * side + cj)
				var rect := Rect2(ox + float(ci) * GrassBuilder.CELL, oz + float(cj) * GrassBuilder.CELL, GrassBuilder.CELL, GrassBuilder.CELL)
				var d := _near_dist(rect)
				if d <= reach:
					wanted.append(key)
					wanted_d[key] = d
	var stale: Array[Vector3i] = []
	for key: Vector3i in _cells:
		var cell: Dictionary = _cells[key]
		var entry: Dictionary = fields.get(Vector2i(key.x, key.y), {})
		if entry.is_empty() or int(entry["owner"]) != int(cell["owner"]) or not wanted_d.has(key):
			stale.append(key)
	for key in stale:
		_free_cell(key)
	wanted.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return wanted_d[a] < wanted_d[b])
	for key in wanted:
		if _jobs.size() >= MAX_JOBS:
			break
		if _jobs.has(key):
			continue
		var d: float = wanted_d[key]
		var need := GrassBuilder.tier_for(GrassBuilder.thin_at(maxf(d - 10.0, 0.0), quality, reach_scale, near_fraction, density_mul))
		if d > GrassBuilder.RADIUS[quality] * reach_scale:
			continue
		if _cells.has(key) and int(_cells[key]["tier"]) >= need:
			continue
		_start_job(key, need)


func _start_job(key: Vector3i, tier: int) -> void:
	var entry: Dictionary = fields[Vector2i(key.x, key.y)]
	var field: Dictionary = entry["field"]
	var side := GrassBuilder.cells_per_side(field)
	var job := {"owner": entry["owner"], "tier": tier, "result": {}, "us": 0}
	var q := quality
	var ci := key.z / side
	var cj := key.z % side
	job["task"] = WorkerThreadPool.add_task(func() -> void:
		var t0 := Time.get_ticks_usec()
		job["result"] = GrassBuilder.generate(field, ci, cj, q, tier)
		job["us"] = Time.get_ticks_usec() - t0)
	_jobs[key] = job


func _collect_jobs() -> void:
	var applied := 0
	var done: Array[Vector3i] = []
	for key: Vector3i in _jobs:
		if applied >= MAX_APPLY:
			break
		var job: Dictionary = _jobs[key]
		if not WorkerThreadPool.is_task_completed(int(job["task"])):
			continue
		WorkerThreadPool.wait_for_task_completion(int(job["task"]))
		done.append(key)
		var entry: Dictionary = fields.get(Vector2i(key.x, key.y), {})
		if entry.is_empty() or int(entry["owner"]) != int(job["owner"]):
			continue
		_install(key, job)
		applied += 1
	for key in done:
		_jobs.erase(key)


func _install(key: Vector3i, job: Dictionary) -> void:
	var res: Dictionary = job["result"]
	build_us += int(job["us"])
	built_cells += 1
	if _cells.has(key):
		_free_cell(key)
	var count: int = res["count"]
	if count <= 0:
		_cells[key] = {"node": null, "owner": job["owner"], "tier": job["tier"], "ranks": PackedFloat32Array(), "far": false, "rect": Rect2()}
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.instance_count = count
	mm.buffer = res["buf"]
	mm.mesh = GrassMeshes.near()
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = GrassMeshes.material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 0.8
	var rect := _cell_rect(key)
	mmi.position = Vector3(rect.position.x, 0.0, rect.position.y)
	add_child(mmi)
	_cells[key] = {"node": mmi, "owner": job["owner"], "tier": job["tier"], "ranks": res["ranks"], "far": false, "rect": rect}
	_apply_cell(_cells[key])


func _free_cell(key: Vector3i) -> void:
	var node: MultiMeshInstance3D = _cells[key]["node"]
	if node != null:
		node.queue_free()
	_cells.erase(key)


func _apply_lod() -> void:
	var total := 0
	var n := 0
	var look := Vector4(quality, reach_scale, near_fraction, density_mul)
	var moved := look != _lod_key
	_lod_key = look
	for key: Vector3i in _cells:
		var cell: Dictionary = _cells[key]
		_apply_cell(cell, moved)
		if cell["node"] != null:
			n += 1
			total += (cell["node"] as MultiMeshInstance3D).multimesh.visible_instance_count
	cell_count = n
	instance_total = total


func _apply_cell(cell: Dictionary, moved := true) -> void:
	var node: MultiMeshInstance3D = cell["node"]
	if node == null:
		return
	var rect: Rect2 = cell["rect"]
	var d := _near_dist(rect)
	if not moved and absf(d - float(cell.get("d", INF))) < 0.04:
		return
	cell["d"] = d
	var thin := GrassBuilder.thin_at(d, quality, reach_scale, near_fraction, density_mul)
	var mm := node.multimesh
	var visible_n := GrassBuilder.visible_count(cell["ranks"], thin)
	if mm.visible_instance_count != visible_n:
		mm.visible_instance_count = visible_n
	node.visible = visible_n > 0
	var mid := rect.get_center().distance_to(Vector2(_focus.x, _focus.z))
	var half: float = GrassBuilder.RADIUS[quality] * lerpf(0.5, 0.36, inverse_lerp(1.0, GrassBuilder.MAX_REACH_SCALE, reach_scale)) * reach_scale
	var far: bool = cell["far"]
	if far and mid < half - 6.0:
		far = false
	elif not far and mid > half + 6.0:
		far = true
	if far != cell["far"]:
		cell["far"] = far
		mm.mesh = GrassMeshes.far() if far else GrassMeshes.near()
