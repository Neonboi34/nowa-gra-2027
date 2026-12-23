class_name Terrain
extends RefCounted

const Track = preload("res://scripts/world/test_track.gd")
static var track_center := Vector2.INF
static var data := PackedFloat32Array()
static var ox := 0.0
static var oz := 0.0
static var cell := 4.0
static var w := 0
static var h := 0
static var min_h := 0.0
static var max_h := 0.0
static var water := PackedFloat32Array()

const NO_WATER := -1000.0
const WATER_CHUNK := 256.0
const WATER_CELL := 32.0
const WATER_CELLS := 8
const WATER_TOL := 0.6

static var water_chunks := {}
static var _pieces: Array[Dictionary] = []
static var _world_water := false
const STEEP_TILE := 16.0
const STEEP_PAD := 10.0
const STEEP_GRADE := 0.8
static var _steep: Dictionary[Vector2i, bool] = {}


static func load_region(dir: String, info: Dictionary) -> bool:
	track_center = Vector2.INF
	_pieces.clear()
	_steep.clear()
	_world_water = false
	data = PackedFloat32Array()
	water = PackedFloat32Array()
	w = 0
	h = 0
	var raster := _read_raster(dir, info)
	if raster.is_empty():
		return false
	_set_grid(raster)
	return true


static func load_pieces(pieces: Array[Dictionary], spawn: Dictionary) -> void:
	load_region(spawn["dir"], spawn["info"].get("terrain", {}))
	var primary := {"origin": Vector2(ox, oz), "cell": cell, "w": w, "h": h,
		"data": data, "water": water, "min": min_h, "max": max_h}
	for piece in pieces:
		var raster := primary if piece == spawn else _read_raster(piece["dir"], piece["info"].get("terrain", {}))
		_pieces.append({"own": piece["own"], "raster": raster})
		if raster.is_empty():
			continue
		if w < 2 and int(raster["w"]) >= 2:
			_set_grid(raster)
		_world_water = _world_water or not (raster["water"] as PackedFloat32Array).is_empty()


static func _read_raster(dir: String, info: Dictionary) -> Dictionary:
	if info.is_empty():
		return {}
	var nw := int(info["w"])
	var nh := int(info["h"])
	var bytes := FileAccess.get_file_as_bytes(dir.path_join(str(info["file"])))
	if bytes.size() != nw * nh * 4:
		push_error("Terrain file size mismatch: %d" % bytes.size())
		return {}
	var o: Array = info["origin"]
	var levels := PackedFloat32Array()
	var winfo: Dictionary = info.get("water", {})
	if not winfo.is_empty():
		var wb := FileAccess.get_file_as_bytes(dir.path_join(str(winfo["file"])))
		if wb.size() == nw * nh * 4:
			levels = wb.to_float32_array()
		else:
			push_error("Water level file size mismatch: %d" % wb.size())
	return {"origin": Vector2(o[0], o[1]), "cell": float(info["cell"]), "w": nw, "h": nh,
		"data": bytes.to_float32_array(), "water": levels, "min": float(info.get("min", 0.0)),
		"max": float(info.get("max", 0.0))}


static func _set_grid(raster: Dictionary) -> void:
	var origin: Vector2 = raster["origin"]
	ox = origin.x
	oz = origin.y
	cell = raster["cell"]
	w = raster["w"]
	h = raster["h"]
	data = raster["data"]
	water = raster["water"]
	min_h = raster["min"]
	max_h = raster["max"]


static func _raster_at(pos: Vector2) -> Dictionary:
	var nearest: Dictionary = {}
	var best := INF
	for piece in _pieces:
		var own: Rect2 = piece["own"]
		if own.has_point(pos):
			return piece["raster"]
		var distance := pos.distance_squared_to(pos.clamp(own.position, own.end))
		if distance < best:
			best = distance
			nearest = piece["raster"]
	return nearest


static func loaded() -> bool:
	return w > 1


static func steep_near(x: float, z: float) -> bool:
	var key := Vector2i(floori(x / STEEP_TILE), floori(z / STEEP_TILE))
	if _steep.has(key):
		return _steep[key]
	var out := _steep_tile(key)
	_steep[key] = out
	return out


static func _steep_tile(key: Vector2i) -> bool:
	if w < 2:
		return false
	var step := cell
	for piece in _pieces:
		if not (piece["raster"] as Dictionary).is_empty():
			step = minf(step, float(piece["raster"]["cell"]))
	var from := Vector2(key) * STEEP_TILE - Vector2.ONE * STEEP_PAD
	var n := ceili((STEEP_TILE + STEEP_PAD * 2.0) / step) + 1
	var rows: Array[PackedFloat32Array] = []
	var ax := ox + floorf((from.x - ox) / step) * step
	var az := oz + floorf((from.y - oz) / step) * step
	for j in n + 1:
		var row := PackedFloat32Array()
		for i in n + 1:
			row.append(base_height(ax + i * step, az + j * step))
		rows.append(row)
	var lim := STEEP_GRADE * step
	for j in n:
		for i in n:
			var h00 := rows[j][i]
			var h10 := rows[j][i + 1]
			var h01 := rows[j + 1][i]
			var h11 := rows[j + 1][i + 1]
			if Vector2(h10 - h00, h01 - h00).length() >= lim or Vector2(h11 - h01, h11 - h10).length() >= lim:
				return true
	return false


static func height(x: float, z: float) -> float:
	var base := 0.0
	if _pieces.is_empty() and w > 1:
		var fx := clampf((x - ox) / cell, 0.0, float(w) - 1.0001)
		var fz := clampf((z - oz) / cell, 0.0, float(h) - 1.0001)
		var ix := int(fx)
		var iz := int(fz)
		var tx := fx - ix
		var tz := fz - iz
		var i := iz * w + ix
		if tx + tz <= 1.0:
			var h00 := data[i]
			base = h00 + (data[i + 1] - h00) * tx + (data[i + w] - h00) * tz
		else:
			var h11 := data[i + w + 1]
			base = h11 + (data[i + w] - h11) * (1.0 - tx) + (data[i + 1] - h11) * (1.0 - tz)
	else:
		base = base_height(x, z)
	if absf(x - track_center.x) > 73.0 or absf(z - track_center.y - 11.5) > 10.5:
		return base
	return base + Track.relief(x - track_center.x, z - track_center.y)


static func base_height(x: float, z: float) -> float:
	if _pieces.is_empty():
		return _sample(Vector2(x - ox, z - oz), cell, w, h, data, false)
	var p := Vector2(x, z)
	var raster := _raster_at(p)
	if raster.is_empty():
		return 0.0
	return _sample(p - raster["origin"], raster["cell"], raster["w"], raster["h"], raster["data"], false)


static func _sample(p: Vector2, step: float, width: int, rows: int, values: PackedFloat32Array, level: bool) -> float:
	if width < 2 or rows < 2 or values.is_empty():
		return NO_WATER if level else 0.0
	var fx := clampf(p.x / step, 0.0, float(width) - 1.0001)
	var fz := clampf(p.y / step, 0.0, float(rows) - 1.0001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i := iz * width + ix
	var h00 := values[i]
	var h10 := values[i + 1]
	var h01 := values[i + width]
	var h11 := values[i + width + 1]
	if level:
		var lim := NO_WATER * 0.5
		if h00 > lim and h10 > lim and h01 > lim and h11 > lim:
			return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
		return maxf(maxf(h00, h10), maxf(h01, h11))
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)


static func at(p: Vector3, lift := 0.0) -> Vector3:
	return Vector3(p.x, height(p.x, p.z) + lift, p.z)


static func at2(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, height(p.x, p.y) + lift, p.y)


static func slope(x: float, z: float, r := 2.0) -> Vector2:
	if w < 2:
		return Vector2.ZERO
	return Vector2(height(x + r, z) - height(x - r, z), height(x, z + r) - height(x, z - r)) / (2.0 * r)


static func normal(x: float, z: float, r := 2.0) -> Vector3:
	var s := slope(x, z, r)
	return Vector3(-s.x, 1.0, -s.y).normalized()


static func align(n: Vector3, yaw := 0.0) -> Basis:
	var b := Basis(Vector3.UP, yaw)
	var ax := Vector3.UP.cross(n)
	if ax.length_squared() > 1e-8:
		b = Basis(ax.normalized(), acos(clampf(n.y, -1.0, 1.0))) * b
	return b


static func place(node: Node3D, p: Vector2, lift := 0.0) -> void:
	node.global_transform = Transform3D(align(normal(p.x, p.y, 1.5)), at2(p, lift))


static func has_water() -> bool:
	if not _pieces.is_empty():
		return _world_water
	return water.size() == w * h and w > 1


static func water_level(x: float, z: float) -> float:
	if _pieces.is_empty():
		return _sample(Vector2(x - ox, z - oz), cell, w, h, water, true)
	var p := Vector2(x, z)
	var raster := _raster_at(p)
	if raster.is_empty():
		return NO_WATER
	return _sample(p - raster["origin"], raster["cell"], raster["w"], raster["h"], raster["water"], true)


static func water_depth(x: float, z: float) -> float:
	var known: Dictionary = water_chunks.get(Vector2i(floori(x / WATER_CHUNK), floori(z / WATER_CHUNK)), {})
	if not known.is_empty() and (known["grid"] as Dictionary).is_empty():
		return 0.0
	var lv := water_level(x, z)
	if lv <= NO_WATER * 0.5:
		return 0.0
	var d := maxf(0.0, lv - height(x, z))
	if d > 0.0 and in_water_polygon(x, z) == 0:
		return 0.0
	return d


static func register_water(key: Vector2i, owner_id: int, org: Vector2, index: Dictionary) -> void:
	if index.is_empty():
		water_chunks[key] = {"owner": owner_id, "org": org, "tris": PackedFloat32Array(), "grid": {}}
		return
	water_chunks[key] = {"owner": owner_id, "org": org, "tris": index["tris"], "grid": index["grid"]}


static func unregister_water(key: Vector2i, owner_id: int) -> void:
	var e: Dictionary = water_chunks.get(key, {})
	if not e.is_empty() and int(e["owner"]) == owner_id:
		water_chunks.erase(key)


static func in_water_polygon(x: float, z: float) -> int:
	var e: Dictionary = water_chunks.get(Vector2i(floori(x / WATER_CHUNK), floori(z / WATER_CHUNK)), {})
	if e.is_empty():
		return -1
	var grid: Dictionary = e["grid"]
	if grid.is_empty():
		return 0
	var org: Vector2 = e["org"]
	return 1 if point_in_index(e, x - org.x, z - org.y) else 0


static func point_in_index(e: Dictionary, lx: float, lz: float) -> bool:
	var grid: Dictionary = e.get("grid", {})
	if grid.is_empty():
		return false
	var cx := clampi(int(lx / WATER_CELL), 0, WATER_CELLS - 1)
	var cz := clampi(int(lz / WATER_CELL), 0, WATER_CELLS - 1)
	var list: PackedInt32Array = grid.get(cz * WATER_CELLS + cx, PackedInt32Array())
	var tris: PackedFloat32Array = e["tris"]
	for ti in list:
		var o := ti * 6
		var ax := tris[o]
		var az := tris[o + 1]
		var bx := tris[o + 2]
		var bz := tris[o + 3]
		var qx := tris[o + 4]
		var qz := tris[o + 5]
		var area := (bx - ax) * (qz - az) - (bz - az) * (qx - ax)
		if absf(area) < 1e-6:
			continue
		var sg := 1.0 if area > 0.0 else -1.0
		if _edge_out(ax, az, bx, bz, lx, lz, sg) or _edge_out(bx, bz, qx, qz, lx, lz, sg) or _edge_out(qx, qz, ax, az, lx, lz, sg):
			continue
		return true
	return false


static func _edge_out(px: float, pz: float, qx: float, qz: float, lx: float, lz: float, sg: float) -> bool:
	var dx := qx - px
	var dz := qz - pz
	var s := sg * (dx * (lz - pz) - dz * (lx - px))
	return s < 0.0 and s * s > WATER_TOL * WATER_TOL * (dx * dx + dz * dz)


static func grid_height(ix: int, iz: int) -> float:
	if not _pieces.is_empty():
		return height(ox + ix * cell, oz + iz * cell)
	if w < 2:
		return 0.0
	return data[clampi(iz, 0, h - 1) * w + clampi(ix, 0, w - 1)]
