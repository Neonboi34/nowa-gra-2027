class_name ChunkBuilder
extends RefCounted

const DOOR_STUB := 3.0
const DOOR_GATE_REACH := 30.0
const GROUND_LAYERS := ["shore", "marsh", "rail", "road", "parking_asphalt", "parking_concrete", "gravel", "flower", "plaza", "sidewalk", "curb", "marks"]
const GROUND_GRID_DIVISIONS := 32
const SUBMERGE_LAYERS := ["marsh", "parking_asphalt", "parking_concrete", "gravel", "flower", "plaza"]
const SUBMERGE_TRAFFIC := ["road", "sidewalk", "curb", "marks", "rail"]
const SUNK := 0.3
const CUT_REACH := 4.5
const CUT_DEPTH := 0.3
const SUB_LEN := 4.0
const DRAPE_TOL := 0.35
const WINDOW_POOL_LIMIT := 192
const BUILDING_WINDOW_POOL_LIMIT := 24
const WINDOW_POOL_VERTICES := 8

const RES_COLORS := [
	Color(0.62, 0.6, 0.56), Color(0.7, 0.69, 0.66), Color(0.55, 0.56, 0.57), Color(0.78, 0.76, 0.7),
	Color(0.66, 0.65, 0.62), Color(0.58, 0.64, 0.68), Color(0.72, 0.6, 0.55), Color(0.62, 0.6, 0.56),
	Color(0.86, 0.78, 0.5), Color(0.9, 0.72, 0.58), Color(0.66, 0.78, 0.6), Color(0.62, 0.74, 0.84),
	Color(0.84, 0.84, 0.8), Color(0.76, 0.7, 0.5),
]
const KAM_COLORS := [
	Color(0.72, 0.58, 0.36), Color(0.74, 0.5, 0.42), Color(0.8, 0.74, 0.58), Color(0.58, 0.56, 0.52),
	Color(0.66, 0.6, 0.46), Color(0.88, 0.82, 0.62), Color(0.82, 0.64, 0.56), Color(0.66, 0.74, 0.66),
	Color(0.62, 0.68, 0.76), Color(0.84, 0.78, 0.7), Color(0.5, 0.36, 0.3), Color(0.76, 0.78, 0.72),
]
const SHOP_COLORS := [
	Color(0.72, 0.68, 0.58), Color(0.62, 0.6, 0.56), Color(0.7, 0.62, 0.5), Color(0.55, 0.36, 0.28),
	Color(0.84, 0.8, 0.68), Color(0.78, 0.5, 0.4), Color(0.6, 0.7, 0.64), Color(0.86, 0.85, 0.8),
	Color(0.5, 0.56, 0.64),
]
const HOUSE_COLORS := [
	Color(0.86, 0.8, 0.64), Color(0.9, 0.89, 0.84), Color(0.8, 0.7, 0.54), Color(0.8, 0.62, 0.3),
	Color(0.86, 0.62, 0.52), Color(0.66, 0.8, 0.68), Color(0.64, 0.7, 0.76), Color(0.66, 0.65, 0.62),
	Color(0.52, 0.28, 0.2), Color(0.3, 0.2, 0.14), Color(0.88, 0.8, 0.5), Color(0.78, 0.78, 0.75),
	Color(0.74, 0.6, 0.52), Color(0.86, 0.8, 0.64), Color(0.9, 0.89, 0.84), Color(0.6, 0.55, 0.42),
]
const BARN_COLORS := [
	Color(0.36, 0.26, 0.18), Color(0.3, 0.22, 0.17), Color(0.42, 0.2, 0.15), Color(0.45, 0.42, 0.38),
]
const ROOF_BARN := [
	Color(0.3, 0.3, 0.32), Color(0.34, 0.26, 0.2), Color(0.4, 0.22, 0.17), Color(0.5, 0.5, 0.49),
	Color(0.2, 0.32, 0.24), Color(0.22, 0.23, 0.25),
]
const IND_COLORS := [
	Color(0.55, 0.56, 0.55), Color(0.62, 0.64, 0.62), Color(0.36, 0.45, 0.38),
	Color(0.38, 0.4, 0.43), Color(0.55, 0.4, 0.3), Color(0.42, 0.5, 0.62), Color(0.8, 0.78, 0.68),
	Color(0.5, 0.3, 0.26), Color(0.7, 0.72, 0.66),
]
const ROOF_FLAT := [
	Color(0.34, 0.34, 0.35), Color(0.42, 0.4, 0.37), Color(0.28, 0.29, 0.31), Color(0.22, 0.22, 0.24),
	Color(0.5, 0.49, 0.46), Color(0.38, 0.42, 0.38), Color(0.46, 0.32, 0.26), Color(0.58, 0.58, 0.56),
]
const ACCENT_COLS := [
	Color(0.7, 0.45, 0.25), Color(0.35, 0.5, 0.55), Color(0.55, 0.22, 0.2), Color(0.8, 0.65, 0.25),
	Color(0.3, 0.42, 0.3), Color(0.28, 0.38, 0.55), Color(0.9, 0.86, 0.78), Color(0.76, 0.4, 0.32),
]
const SIGN_COLS := [
	Color(0.55, 0.2, 0.18), Color(0.2, 0.35, 0.5), Color(0.25, 0.42, 0.3), Color(0.72, 0.58, 0.2), Color(0.3, 0.3, 0.32),
	Color(0.85, 0.82, 0.74), Color(0.6, 0.3, 0.12), Color(0.14, 0.14, 0.16),
]
const AWNING_COLS := [
	Color(0.62, 0.16, 0.14), Color(0.16, 0.38, 0.24), Color(0.18, 0.3, 0.55), Color(0.82, 0.62, 0.14),
	Color(0.8, 0.4, 0.14), Color(0.4, 0.14, 0.2), Color(0.2, 0.5, 0.5),
]
const AWNING_LIGHT := Color(0.93, 0.92, 0.87)
const DOOR_COLS := [
	Color(0.32, 0.2, 0.12), Color(0.2, 0.32, 0.24), Color(0.88, 0.87, 0.82), Color(0.24, 0.25, 0.28),
	Color(0.5, 0.2, 0.16), Color(0.2, 0.3, 0.46),
]
const DOCK_COLS := [Color(0.25, 0.27, 0.3), Color(0.4, 0.15, 0.13), Color(0.18, 0.3, 0.22), Color(0.2, 0.3, 0.45), Color(0.5, 0.52, 0.5)]
const HALL_BANDS := [Color(0.24, 0.36, 0.55), Color(0.55, 0.2, 0.18), Color(0.25, 0.45, 0.3), Color(0.8, 0.6, 0.18), Color(0.3, 0.3, 0.32)]
const GF_COLS := [
	Color(0.4, 0.14, 0.14), Color(0.16, 0.3, 0.22), Color(0.26, 0.27, 0.3), Color(0.38, 0.26, 0.17),
	Color(0.88, 0.85, 0.74), Color(0.3, 0.4, 0.5),
]
const BALC_GLASS := [Color(0.42, 0.62, 0.68), Color(0.5, 0.66, 0.5), Color(0.72, 0.74, 0.76), Color(0.4, 0.5, 0.68)]
const IRON_COL := Color(0.2, 0.21, 0.23)
const SOLAR_COL := Color(0.07, 0.1, 0.17)
const SOLAR_FRAME := Color(0.66, 0.68, 0.7)
const AC_COL := Color(0.86, 0.87, 0.86)
const DISH_COLS := [Color(0.82, 0.83, 0.84), Color(0.55, 0.56, 0.58), Color(0.7, 0.3, 0.24)]
const GUTTER_COLS := [Color(0.9, 0.9, 0.88), Color(0.32, 0.22, 0.16), Color(0.45, 0.46, 0.48)]
const SKY_COL := Color(0.64, 0.74, 0.8)
const CAP_COL := Color(0.5, 0.49, 0.46)
const LM_IDS := {"heritage": 0, "palace": 1, "townhall": 2, "church": 3, "station": 4, "culture": 5, "university": 6, "hospital": 7}
const LM_PASTELS := [Color(0.88, 0.8, 0.75), Color(0.75, 0.85, 0.8), Color(0.9, 0.85, 0.6), Color(0.8, 0.78, 0.88), Color(0.9, 0.75, 0.7)]
const LM_TRIM := Color(0.92, 0.9, 0.84)
const TH_TRIM := Color(0.97, 0.96, 0.92)
const TH_CUPOLA := Color(0.24, 0.33, 0.31)
const RYNEK_COLORS := [
	Color(0.93, 0.88, 0.72), Color(0.95, 0.88, 0.6), Color(0.94, 0.74, 0.52), Color(0.92, 0.65, 0.58),
	Color(0.72, 0.84, 0.7), Color(0.94, 0.93, 0.9), Color(0.82, 0.66, 0.34),
]
const RYNEK_ROOFS := [Color(0.62, 0.26, 0.17), Color(0.68, 0.3, 0.18), Color(0.58, 0.24, 0.17)]
const RYNEK_TRIM := Color(0.96, 0.95, 0.9)
const VIL_WALLS := [
	Color(0.361, 0.322, 0.239), Color(0.494, 0.431, 0.255), Color(0.639, 0.514, 0.325), Color(0.663, 0.494, 0.337),
	Color(0.447, 0.357, 0.239), Color(0.796, 0.729, 0.471), Color(0.796, 0.729, 0.659), Color(0.494, 0.431, 0.255),
	Color(0.33, 0.5, 0.68), Color(0.4, 0.55, 0.4), Color(0.639, 0.514, 0.325), Color(0.447, 0.357, 0.239),
]
const VIL_BARNS := [
	Color(0.361, 0.322, 0.239), Color(0.447, 0.357, 0.239), Color(0.494, 0.431, 0.255), Color(0.42, 0.38, 0.33),
	Color(0.361, 0.322, 0.239), Color(0.58, 0.46, 0.3),
]
const VIL_ROOFS := [
	Color(0.55, 0.2, 0.16), Color(0.55, 0.2, 0.16), Color(0.55, 0.2, 0.16), Color(0.2, 0.35, 0.6), Color(0.25, 0.45, 0.3),
	Color(0.25, 0.45, 0.3), Color(0.5, 0.5, 0.48), Color(0.5, 0.5, 0.48), Color(0.4, 0.28, 0.2),
]
const VIL_BARN_ROOFS := [Color(0.5, 0.5, 0.48), Color(0.42, 0.42, 0.42), Color(0.4, 0.28, 0.2), Color(0.55, 0.2, 0.16), Color(0.5, 0.5, 0.48)]
const PICKET_COLS := [Color(0.42, 0.27, 0.16), Color(0.62, 0.17, 0.13), Color(0.2, 0.42, 0.22), Color(0.2, 0.35, 0.7)]
const BRICK_COLS := [Color(0.36, 0.2, 0.16), Color(0.42, 0.24, 0.18), Color(0.3, 0.2, 0.17)]
const BUSH_COLS := [Color(0.18, 0.28, 0.13), Color(0.22, 0.33, 0.14), Color(0.16, 0.25, 0.13), Color(0.26, 0.34, 0.16)]
const FLOWER_COLS := [Color(0.78, 0.2, 0.2), Color(0.85, 0.7, 0.2), Color(0.75, 0.42, 0.65), Color(0.85, 0.84, 0.8), Color(0.5, 0.4, 0.78), Color(0.88, 0.5, 0.2)]
const GRAF_COLS := [Color(0.88, 0.2, 0.55), Color(0.2, 0.7, 0.85), Color(0.95, 0.82, 0.15), Color(0.35, 0.8, 0.3), Color(0.9, 0.9, 0.9), Color(0.55, 0.25, 0.8), Color(0.95, 0.45, 0.12)]
const WILD_COLS := [Color(0.85, 0.84, 0.78), Color(0.85, 0.75, 0.2), Color(0.42, 0.5, 0.82), Color(0.78, 0.28, 0.26), Color(0.7, 0.5, 0.78)]
const ROOF_HOUSE := [
	Color(0.5, 0.24, 0.17), Color(0.58, 0.27, 0.18), Color(0.36, 0.24, 0.18), Color(0.24, 0.25, 0.27),
	Color(0.15, 0.15, 0.17), Color(0.2, 0.32, 0.24), Color(0.5, 0.5, 0.49), Color(0.6, 0.38, 0.32),
	Color(0.46, 0.38, 0.32), Color(0.42, 0.2, 0.16), Color(0.3, 0.31, 0.34), Color(0.5, 0.24, 0.17),
	Color(0.24, 0.25, 0.27), Color(0.58, 0.27, 0.18),
]


static func build(data: Dictionary, build_contact := true) -> Dictionary:
	var size := float(data.get("size", 256.0))
	var out := {"size": size}
	var layers: Dictionary = data.get("layers", {})
	var origin: Array = data["origin"]
	var water_ix := _water_index(layers.get("water", []) if layers.has("water") else data.get("water", []))
	if Terrain.loaded():
		out["terrain"] = _terrain_arrays(origin, size, layers.get("bridges", []) if layers.has("bridges") else data.get("bridges", []), water_ix)
	var b := _building_arrays(data.get("buildings", []), origin, data.has("hk"))
	var path_recs := PathBuilder.parse(data.get("paths", []))
	path_recs.append_array(PathBuilder.door_records(b[4], data.get("props", []), path_recs))
	var path_data := PathBuilder.build(path_recs, origin, water_ix)
	var site := SiteChunk.build(data, origin)
	var block := PackedFloat32Array()
	if path_data.has("block"):
		block.append_array(path_data["block"])
	if site.has("pads"):
		block.append_array(site["pads"])
	var gdata := data
	if not block.is_empty():
		gdata = data.duplicate()
		var glayers: Dictionary = layers.duplicate()
		var base: Array = glayers.get("gravel", []) if layers.has("gravel") else data.get("gravel", [])
		glayers["gravel"] = base + Array(block)
		gdata["layers"] = glayers
	var ground := {}
	var lane_ctx := RoadDetail.chunk_ctx(origin, float(data.get("size", 256.0)))
	var contact: Dictionary = {}
	for layer: String in GROUND_LAYERS:
		if layer == "shore":
			continue
		var flat: Array = layers.get(layer, []) if layers.has(layer) else data.get(layer, [])
		if layer == "curb" and layers.has("sidewalk_end"):
			flat = flat + layers["sidewalk_end"]
		if flat.is_empty():
			continue
		var uv_rot := float(data.get("plaza_axis", 0.0)) if layer == "plaza" else 0.0
		var fine: bool = layer == "flower" or layer == "gravel"
		var layer_height: float = Mats.LAYER_HEIGHT[layer] + (0.03 if fine else 0.0)
		ground[layer] = _ground_arrays(flat, layer_height, Mats.LAYER_UV[layer], origin, uv_rot, 2.0 if fine else SUB_LEN, lane_ctx if RoadDetail.LANE_LAYERS.has(layer) else {}, layer, water_ix)
		if build_contact and layer != "shore" and layer != "marsh":
			contact[layer] = [flat, layer_height]
	out["ground"] = ground
	if path_data.has("arrays"):
		out["paths"] = path_data["arrays"]
		if build_contact and path_data.has("block"):
			var pb: PackedFloat32Array = path_data["block"]
			contact["path"] = [Array(pb), Mats.LAYER_HEIGHT["gravel"] + 0.03]
	out["road_detail"] = RoadDetail.build(data, lane_ctx)
	var shade := ContactShade.build(data, origin)
	if shade != null:
		out["contact_shade"] = shade
	if not contact.is_empty():
		out["ground_contact"] = _index_ground(contact, size)
	if data.has("splat"):
		var img := Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(data["splat"])) == OK:
			out["splat"] = img
	var green := {}
	var green_task := -1
	if out.has("splat") and GreeneryBuilder.active():
		green_task = WorkerThreadPool.add_task(GreeneryBuilder.build_into.bind(gdata, out["splat"], origin, green))
	out["walls"] = b[0]
	out["roofs"] = b[1]
	out["window_pools"] = b[3]
	var faces: PackedVector3Array = b[2]
	var extra: Array = []
	var crops := CropBuilder.build(data, origin)
	out["crop_rows"] = crops["rows"]
	var water := WaterBuilder.build(data, origin)
	var rail_faces: PackedVector3Array = water["faces"]
	extra.append_array(water["meshes"])
	extra.append_array(crops.get("meshes", []))
	faces.append_array(crops.get("faces", PackedVector3Array()))
	out["faces"] = faces
	out["extra"] = extra
	var hk := _hash_keys(data.get("hk", []))
	out["trees"] = Breakables.build_trees(_clear_pole_trees(data).slice(0, MAX_TREES), origin, hk, _tree_transforms)
	var props := Breakables.build_props(_fit_yard_props(data.get("props", [])), origin, hk, _prop_buffers)
	var benches := PackedFloat64Array()
	for pr: Array in data.get("props", []):
		if int(pr[3]) == PropMeshes.BENCH:
			benches.append_array([float(origin[0]) + float(pr[0]), float(origin[1]) + float(pr[1]), float(pr[2])])
	out["benches"] = benches
	var tc: PackedVector3Array = out["trees"]["cols"]
	tc.append_array(props["cols"])
	out["trees"]["cols"] = tc
	props.erase("cols")
	var all_faces: PackedVector3Array = out["faces"]
	all_faces.append_array(props["box_faces"])
	if data.has("power"):
		var power := PowerBuilder.build(data["power"], origin)
		all_faces.append_array(power["box_faces"])
		out["power_instances"] = power["instances"]
		out["power_cables"] = power["cables"]
	out["faces"] = all_faces
	props.erase("box_faces")
	rail_faces.append_array(props["rail_faces"])
	out["rail_faces"] = rail_faces
	props.erase("rail_faces")
	var sight_buildings: Array = data.get("buildings", [])
	if not site.is_empty():
		out["commercial_sites"] = site
		sight_buildings = sight_buildings + site["occluders"]
	out["sight"] = Sight.build_index(sight_buildings, origin)
	out["water_index"] = water_ix
	out["props"] = props
	if green_task >= 0:
		WorkerThreadPool.wait_for_task_completion(green_task)
		out["greenery"] = green
	return out


static func _water_index(flat: Array) -> Dictionary:
	var count := flat.size() / 6
	if count == 0:
		return {}
	var tris := PackedFloat32Array()
	tris.resize(count * 6)
	var grid := {}
	var tol := Terrain.WATER_TOL
	var cells := Terrain.WATER_CELLS
	for t in count:
		var xs := [float(flat[t * 6]), float(flat[t * 6 + 2]), float(flat[t * 6 + 4])]
		var zs := [float(flat[t * 6 + 1]), float(flat[t * 6 + 3]), float(flat[t * 6 + 5])]
		for k in 3:
			tris[t * 6 + k * 2] = xs[k]
			tris[t * 6 + k * 2 + 1] = zs[k]
		var c0 := clampi(int((minf(xs[0], minf(xs[1], xs[2])) - tol) / Terrain.WATER_CELL), 0, cells - 1)
		var c1 := clampi(int((maxf(xs[0], maxf(xs[1], xs[2])) + tol) / Terrain.WATER_CELL), 0, cells - 1)
		var r0 := clampi(int((minf(zs[0], minf(zs[1], zs[2])) - tol) / Terrain.WATER_CELL), 0, cells - 1)
		var r1 := clampi(int((maxf(zs[0], maxf(zs[1], zs[2])) + tol) / Terrain.WATER_CELL), 0, cells - 1)
		for r in range(r0, r1 + 1):
			for c in range(c0, c1 + 1):
				var id := r * cells + c
				var list: PackedInt32Array = grid.get(id, PackedInt32Array())
				list.append(t)
				grid[id] = list
	return {"tris": tris, "grid": grid}


class BoxRuns:
	extends RefCounted

	var faces := PackedVector3Array()
	var rail_faces := PackedVector3Array()
	var _kind := -1
	var _yaw := 0.0
	var _a := Vector2.ZERO
	var _b := Vector2.ZERO
	var _thick := 0.0
	var _h := 0.0
	var _origin: Array = []

	func _init(origin: Array) -> void:
		_origin = origin

	func add(kind: int, x: float, z: float, yaw: float, half: float, thick: float, h: float) -> void:
		var dir := Vector2(cos(yaw), -sin(yaw))
		var c := Vector2(x, z)
		var s := c - dir * half
		var e := c + dir * half
		if _kind == kind and absf(angle_difference(_yaw, yaw)) < 0.06 and s.distance_to(_b) < 0.5 and _a.distance_to(e) < 14.0:
			_b = e
			return
		flush()
		_kind = kind
		_yaw = yaw
		_a = s
		_b = e
		_thick = thick
		_h = h

	func flush() -> void:
		if _kind < 0:
			return
		_emit(_a, _b, 0)
		_kind = -1

	func _extent(p: Vector2) -> Vector2:
		var ez := Vector2(sin(_yaw), cos(_yaw))
		var g := ChunkBuilder._ground_y(p.x, p.y, _origin)
		var lo := g
		var hi := g
		if _thick > 1.0:
			for sg in [-0.5, 0.5]:
				var q: Vector2 = p + ez * (_thick * float(sg))
				var gq := ChunkBuilder._ground_y(q.x, q.y, _origin)
				lo = minf(lo, gq)
				hi = maxf(hi, gq)
		return Vector2(lo, hi)

	func _emit(a: Vector2, b: Vector2, depth: int) -> void:
		var span := a.distance_to(b)
		var ea := _extent(a)
		var eb := _extent(b)
		if span > 2.6 and depth < 4:
			var n := maxi(2, ceili(span / 2.0))
			var worst := 0.0
			var worst_t := 0.5
			for k in range(1, n):
				var t := float(k) / float(n)
				var e := _extent(a.lerp(b, t))
				var dev := maxf(absf(e.x - lerpf(ea.x, eb.x, t)), absf(e.y - lerpf(ea.y, eb.y, t)))
				if dev > worst:
					worst = dev
					worst_t = t
			if worst > 0.3:
				var m := a.lerp(b, worst_t)
				_emit(a, m, depth + 1)
				_emit(m, b, depth + 1)
				return
		var dir := Vector2(cos(_yaw), -sin(_yaw))
		var ez := Vector2(sin(_yaw), cos(_yaw))
		var ext := dir * 0.05
		var s0 := a - ext
		var s1 := b + ext
		var hz := _thick * 0.5
		var bot := [ea.x - 0.3, eb.x - 0.3]
		var top := [ea.y + _h, eb.y + _h]
		var p: Array[Vector3] = []
		for level in 2:
			for sx in 2:
				var pt: Vector2 = s0 if sx == 0 else s1
				var yy: float = (bot[sx] if level == 0 else top[sx])
				for sz in [-1.0, 1.0]:
					var q: Vector2 = pt + ez * (hz * float(sz))
					p.append(Vector3(q.x, yy, q.y))
		var target := rail_faces if _kind == 69 else faces
		for q in [[4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
			target.append_array(PackedVector3Array([p[q[0]], p[q[1]], p[q[2]], p[q[0]], p[q[2]], p[q[3]]]))


static func _bridge_cuts(bridges: Array, origin: Array) -> Array:
	var cuts: Array = []
	for b in bridges:
		if b is Array and b.size() >= 7 and int(b[6]) == 1:
			cuts.append([Vector2(float(b[0]) + float(origin[0]), float(b[1]) + float(origin[1])), Vector2(float(b[2]) + float(origin[0]), float(b[3]) + float(origin[1])), float(b[4]) * 0.5, float(b[7]) if b.size() >= 8 else CUT_REACH])
	return cuts


static func _cut_height(x: float, z: float, h: float, cuts: Array, water_ix: Dictionary, origin: Array) -> float:
	var lim := Terrain.NO_WATER * 0.5
	var p := Vector2(x, z)
	for cut: Array in cuts:
		var a: Vector2 = cut[0]
		var ab: Vector2 = (cut[1] as Vector2) - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0) if l2 > 1e-6 else 0.0
		if p.distance_to(a + ab * t) > float(cut[2]) + float(cut[3]):
			continue
		var lv := Terrain.water_level(x, z)
		if lv > lim and h > lv + 0.2 and Terrain.point_in_index(water_ix, x - float(origin[0]), z - float(origin[1])):
			return lv - CUT_DEPTH
	return h


static func _terrain_arrays(origin: Array, size: float, bridges: Array = [], water_ix: Dictionary = {}) -> Array:
	var cuts := _bridge_cuts(bridges, origin)
	var c := Terrain.cell
	var n := int(round(size / c))
	var gx0 := int(round((float(origin[0]) - Terrain.ox) / c))
	var gz0 := int(round((float(origin[1]) - Terrain.oz) / c))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var row := n + 1
	verts.resize(row * row)
	normals.resize(row * row)
	uv.resize(row * row)
	for j in row:
		for i in row:
			var gx := gx0 + i
			var gz := gz0 + j
			var k := j * row + i
			var gy := Terrain.grid_height(gx, gz)
			if not cuts.is_empty():
				gy = _cut_height(float(origin[0]) + float(i) * c, float(origin[1]) + float(j) * c, gy, cuts, water_ix, origin)
			verts[k] = Vector3(float(i) * c, gy, float(j) * c)
			var dx := Terrain.grid_height(gx + 1, gz) - Terrain.grid_height(gx - 1, gz)
			var dz := Terrain.grid_height(gx, gz + 1) - Terrain.grid_height(gx, gz - 1)
			normals[k] = Vector3(-dx, 2.0 * c, -dz).normalized()
			uv[k] = Vector2(float(i) * c / size, float(j) * c / size)
	idx.resize(n * n * 6)
	var q := 0
	for j in n:
		for i in n:
			var a := j * row + i
			idx[q] = a
			idx[q + 1] = a + 1
			idx[q + 2] = a + row
			idx[q + 3] = a + 1
			idx[q + 4] = a + row + 1
			idx[q + 5] = a + row
			q += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


static func _index_ground(source: Dictionary, size_m: float) -> Array:
	var vertices := PackedVector2Array()
	var offsets := PackedFloat64Array()
	var cells: Array[PackedInt32Array] = []
	if source.is_empty():
		return [vertices, offsets, cells]
	var buckets: Array[Array] = []
	buckets.resize(GROUND_GRID_DIVISIONS * GROUND_GRID_DIVISIONS)
	for cell in buckets.size():
		buckets[cell] = []
	var cells_per_metre := GROUND_GRID_DIVISIONS / size_m
	for layer: Array in source.values():
		var points: Array = layer[0]
		var triangle := offsets.size()
		var layer_offsets := PackedFloat64Array()
		layer_offsets.resize(points.size() / 6)
		layer_offsets.fill(layer[1])
		offsets.append_array(layer_offsets)
		for i in range(0, points.size(), 6):
			var a := Vector2(points[i], points[i + 1])
			var b := Vector2(points[i + 2], points[i + 3])
			var c := Vector2(points[i + 4], points[i + 5])
			vertices.append(a)
			vertices.append(b)
			vertices.append(c)
			var low := Vector2i((a.min(b).min(c) * cells_per_metre).floor())
			var high := Vector2i((a.max(b).max(c) * cells_per_metre).floor())
			if low == high and low.x >= 0 and low.y >= 0 and low.x < GROUND_GRID_DIVISIONS and low.y < GROUND_GRID_DIVISIONS:
				buckets[low.y * GROUND_GRID_DIVISIONS + low.x].append(triangle)
			else:
				for z in range(maxi(0, low.y), mini(GROUND_GRID_DIVISIONS, high.y + 1)):
					var row := z * GROUND_GRID_DIVISIONS
					for cell in range(row + maxi(0, low.x), row + mini(GROUND_GRID_DIVISIONS, high.x + 1)):
						buckets[cell].append(triangle)
			triangle += 1
	for bucket: Array in buckets:
		cells.append(PackedInt32Array(bucket))
	return [vertices, offsets, cells]


static func _ground_arrays(flat: Array, lh: float, uvs: float, origin: Array, uv_rot: float = 0.0, sub_len: float = SUB_LEN, lane: Dictionary = {}, layer: String = "", water_ix: Dictionary = {}) -> Array:
	var cols := PackedColorArray()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var ox: float = origin[0]
	var oz: float = origin[1]
	var terrain := Terrain.loaded()
	var lim2 := sub_len * sub_len
	var tol := lh * DRAPE_TOL
	var st := PackedVector2Array()
	var cache := {}
	var ys := {}
	var sink_deep := 0.0
	if SUBMERGE_LAYERS.has(layer):
		sink_deep = 0.04
	elif SUBMERGE_TRAFFIC.has(layer):
		sink_deep = 0.5
	var raster := Terrain.has_water()
	var wlim := Terrain.NO_WATER * 0.5
	var rc := cos(uv_rot)
	var rs := sin(uv_rot)
	var tris := flat.size() / 6
	for t in tris:
		if not lane.is_empty() and t > 0:
			RoadDetail.lane_paint(lane, cols, verts, flat, t - 1)
		var a := Vector2(flat[t * 6], flat[t * 6 + 1])
		var b := Vector2(flat[t * 6 + 2], flat[t * 6 + 3])
		var c := Vector2(flat[t * 6 + 4], flat[t * 6 + 5])
		if not terrain:
			for p: Vector2 in [a, b, c]:
				verts.append(Vector3(p.x, lh, p.y))
				normals.append(Vector3.UP)
				var ux: float = p.x + ox
				var uz: float = p.y + oz
				uv.append(Vector2(ux * rc + uz * rs, uz * rc - ux * rs) * uvs)
			continue
		st.append(a)
		st.append(b)
		st.append(c)
		while not st.is_empty():
			var m := st.size()
			a = st[m - 3]
			b = st[m - 2]
			c = st[m - 1]
			st.resize(m - 3)
			var ab := a.distance_squared_to(b)
			var bc := b.distance_squared_to(c)
			var ca := c.distance_squared_to(a)
			var mx := maxf(ab, maxf(bc, ca))
			if mx > lim2:
				if mx == ab:
					var mid := (a + b) * 0.5
					st.append_array(PackedVector2Array([a, mid, c, mid, b, c]))
				elif mx == bc:
					var mid := (b + c) * 0.5
					st.append_array(PackedVector2Array([a, b, mid, a, mid, c]))
				else:
					var mid := (c + a) * 0.5
					st.append_array(PackedVector2Array([a, b, mid, mid, b, c]))
				continue
			var out := PackedVector2Array([a, b, c])
			if _pierced(a, b, c, ox, oz, tol):
				out = _fold_split(out, ox, oz)
			for p in out:
				var wx: float = p.x + ox
				var wz: float = p.y + oz
				var g: Vector4 = cache.get(p, Vector4.INF)
				if g.x == INF:
					var nr := Terrain.normal(wx, wz, 2.0)
					g = Vector4(Terrain.height(wx, wz), nr.x, nr.y, nr.z)
					cache[p] = g
					var yy := g.x + lh
					if sink_deep > 0.0:
						var lv := Terrain.water_level(wx, wz) if raster else Terrain.NO_WATER
						if lv > wlim:
							if lv - g.x > sink_deep:
								yy = g.x - SUNK
						elif not water_ix.is_empty() and sink_deep < 0.1 and Terrain.point_in_index(water_ix, p.x, p.y):
							yy = g.x - SUNK
					ys[p] = yy
				verts.append(Vector3(p.x, ys[p], p.y))
				normals.append(Vector3(g.y, g.z, g.w))
				uv.append(Vector2(wx * rc + wz * rs, wz * rc - wx * rs) * uvs)
	if not lane.is_empty() and tris > 0:
		RoadDetail.lane_paint(lane, cols, verts, flat, tris - 1)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
	if not lane.is_empty():
		arr[Mesh.ARRAY_COLOR] = cols
	return arr


static func _pierced(a: Vector2, b: Vector2, c: Vector2, ox: float, oz: float, tol: float) -> bool:
	var ha := Terrain.height(a.x + ox, a.y + oz)
	var hb := Terrain.height(b.x + ox, b.y + oz)
	var hc := Terrain.height(c.x + ox, c.y + oz)
	if Terrain.height((a.x + b.x) * 0.5 + ox, (a.y + b.y) * 0.5 + oz) - (ha + hb) * 0.5 > tol:
		return true
	if Terrain.height((b.x + c.x) * 0.5 + ox, (b.y + c.y) * 0.5 + oz) - (hb + hc) * 0.5 > tol:
		return true
	if Terrain.height((c.x + a.x) * 0.5 + ox, (c.y + a.y) * 0.5 + oz) - (hc + ha) * 0.5 > tol:
		return true
	return Terrain.height((a.x + b.x + c.x) / 3.0 + ox, (a.y + b.y + c.y) / 3.0 + oz) - (ha + hb + hc) / 3.0 > tol


static func _fold_split(tri: PackedVector2Array, ox: float, oz: float) -> PackedVector2Array:
	var off := Vector2(ox - Terrain.ox, oz - Terrain.oz)
	var polys: Array[PackedVector2Array] = [tri]
	for axis: Vector2 in [Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0)]:
		var base := off.dot(axis)
		var lo := INF
		var hi := -INF
		for p in tri:
			var v := (p.dot(axis) + base) / Terrain.cell
			lo = minf(lo, v)
			hi = maxf(hi, v)
		for k in range(floori(lo + 0.001) + 1, ceili(hi - 0.001)):
			var lim := float(k) * Terrain.cell - base
			var next: Array[PackedVector2Array] = []
			for poly in polys:
				_cut(poly, axis, lim, next)
			polys = next
	var out := PackedVector2Array()
	for poly in polys:
		for i in range(1, poly.size() - 1):
			out.append(poly[0])
			out.append(poly[i])
			out.append(poly[i + 1])
	return out


static func _cut(poly: PackedVector2Array, axis: Vector2, lim: float, into: Array[PackedVector2Array]) -> void:
	var lo := PackedVector2Array()
	var hi := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		var dp := p.dot(axis) - lim
		var dq := q.dot(axis) - lim
		if dp <= 0.0:
			lo.append(p)
		if dp >= 0.0:
			hi.append(p)
		if dp * dq < 0.0:
			var m := p.lerp(q, dp / (dp - dq))
			lo.append(m)
			hi.append(m)
	if lo.size() >= 3:
		into.append(lo)
	if hi.size() >= 3:
		into.append(hi)


static func _pick(list: Array, seed_v: int) -> Color:
	return list[absi(seed_v) % list.size()]


class BldAcc:
	extends RefCounted

	var wv := PackedVector3Array()
	var wn := PackedVector3Array()
	var wu := PackedVector2Array()
	var wu2 := PackedVector2Array()
	var wc := PackedColorArray()
	var pool_verts := PackedVector3Array()
	var pool_uv := PackedVector2Array()
	var pool_info := PackedVector2Array()
	var pool_colors := PackedColorArray()
	var pool_indices := PackedInt32Array()
	var building_pool_start := 0
	var origin := Vector2.ZERO
	var rv := PackedVector3Array()
	var rn := PackedVector3Array()
	var ru := PackedVector2Array()
	var rc := PackedColorArray()
	var faces := PackedVector3Array()
	var kind_id := 0.0
	var style := 0.0
	var lo := 0.0
	var fh := 3.0
	var doors: Array = []
	var pinned := false
	var wear := 0.0
	var gable_flag := 0.0
	var rects: Array[Rect2] = []
	var self_index := -1

	func w_vert(p: Vector3, n: Vector3, u: float, col: Color, nowin: bool) -> void:
		wv.append(p)
		wn.append(n)
		wu.append(Vector2(u, (p.y - lo) / fh))
		wu2.append(Vector2(kind_id + (8.0 if nowin else 0.0) + wear * 32.0 + gable_flag, style))
		wc.append(Color(col.r, col.g, col.b, minf((roundf(col.a * 255.0) + 0.25) / 255.0, 1.0)))

	func w_quad(p0: Vector2, p1: Vector2, y0: float, y1: float, n: Vector3, u0: float, u1: float, c0: Color, c1: Color, nowin: bool, collide: bool) -> void:
		var a := Vector3(p0.x, y0, p0.y)
		var b := Vector3(p1.x, y0, p1.y)
		var c := Vector3(p1.x, y1, p1.y)
		var d := Vector3(p0.x, y1, p0.y)
		w_vert(a, n, u0, c0, nowin)
		w_vert(b, n, u1, c0, nowin)
		w_vert(c, n, u1, c1, nowin)
		w_vert(a, n, u0, c0, nowin)
		w_vert(c, n, u1, c1, nowin)
		w_vert(d, n, u0, c1, nowin)
		if collide:
			faces.append(a)
			faces.append(b)
			faces.append(c)
			faces.append(a)
			faces.append(c)
			faces.append(d)

	func w_tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: float, ub: float, uc: float, col: Color, collide: bool = true) -> void:
		gable_flag = 16.0
		w_vert(a, n, ua, col, true)
		w_vert(b, n, ub, col, true)
		w_vert(c, n, uc, col, true)
		gable_flag = 0.0
		if collide:
			faces.append(a)
			faces.append(b)
			faces.append(c)

	func window_pools(p0: Vector2, p1: Vector2, u0: float, u1: float, outward: Vector2, top: float, tint: Color) -> void:
		if int(kind_id) == 6 or is_equal_approx(u0, u1) or top < lo + fh * 0.55:
			return
		var seed := roundi(tint.a * 255.0)
		var kind := int(kind_id)
		var rynek := kind != 7 and fposmod(style, 10.0) >= 1.95
		for cell in range(ceili(minf(u0, u1) - 0.5), ceili(maxf(u0, u1) - 0.5)):
			if (pool_verts.size() >= WINDOW_POOL_LIMIT * WINDOW_POOL_VERTICES
					or pool_verts.size() - building_pool_start >= BUILDING_WINDOW_POOL_LIMIT * WINDOW_POOL_VERTICES):
				return
			var shop := kind == 3 or ((kind == 2 or (rynek and kind == 1)) and ChunkBuilder._window_random(cell, 5, seed) < 70)
			if ChunkBuilder._window_random(cell, 0, seed) < (35 if shop else 55):
				continue
			var center := p0.lerp(p1, (float(cell) + 0.5 - u0) / (u1 - u0))
			var side := Vector2(-outward.y, outward.x) * 1.8
			var end := center + outward * 4.2
			var sample := center + origin + outward * 1.6
			var height := Terrain.height(sample.x, sample.y) + Mats.LAYER_HEIGHT["sidewalk"]
			var cool := ChunkBuilder._window_random(0, cell, 3) >= 86
			var first := pool_verts.size()
			for y: float in [height - 1.8, height + 1.6]:
				for p: Vector2 in [center + side, center - side, end - side, end + side]:
					pool_verts.append(Vector3(p.x, y, p.y))
					pool_uv.append(center)
					pool_info.append(Vector2(outward.angle(), height))
					pool_colors.append(Color(1.0 if cool else 0.0, 0.0, 0.0))
			pool_indices.append_array(PackedInt32Array([first, first + 2, first + 1, first, first + 3, first + 2,
				first + 4, first + 5, first + 6, first + 4, first + 6, first + 7]))
			for i in 4:
				var a := first + i
				var b := first + (i + 1) % 4
				pool_indices.append_array(PackedInt32Array([a, b, b + 4, a, b + 4, a + 4]))

	func r_vert(p: Vector3, n: Vector3, uv: Vector2, col: Color) -> void:
		rv.append(p)
		rn.append(n)
		ru.append(uv)
		rc.append(col)

	func r_flat_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, y: float, col: Color) -> void:
		for p in [a, b, c, a, c, d]:
			var q: Vector2 = p
			r_vert(Vector3(q.x, y, q.y), Vector3.UP, q * 0.12, col)

	func r_side(a: Vector2, b: Vector2, y0: float, y1: float, n: Vector3, col: Color) -> void:
		var pa := Vector3(a.x, y0, a.y)
		var pb := Vector3(b.x, y0, b.y)
		var pc := Vector3(b.x, y1, b.y)
		var pd := Vector3(a.x, y1, a.y)
		for p in [pa, pb, pc, pa, pc, pd]:
			var q: Vector3 = p
			r_vert(q, n, Vector2(q.x + q.z, q.y) * 0.3, col)

	func r_pitch_tri(a: Vector3, b: Vector3, c: Vector3, col: Color, ax: Vector2, az: Vector2) -> void:
		var n := (b - a).cross(c - a)
		if n.length() < 0.001:
			return
		n = n.normalized()
		if n.y < 0.0:
			n = -n
		for p in [a, b, c]:
			var q: Vector3 = p
			r_vert(q, n, Vector2(q.x * ax.x + q.z * ax.y, q.x * az.x + q.z * az.y) / 2.8, col)

	func r_box(c: Vector2, ax: Vector2, hx: float, hz: float, y0: float, y1: float, side: Color, top: Color) -> void:
		var az := Vector2(-ax.y, ax.x)
		var k: Array[Vector2] = [c - ax * hx - az * hz, c + ax * hx - az * hz, c + ax * hx + az * hz, c - ax * hx + az * hz]
		for i in 4:
			var a := k[i]
			var b := k[(i + 1) % 4]
			var m := ((a + b) * 0.5 - c).normalized()
			r_side(a, b, y0, y1, Vector3(m.x, 0.0, m.y), side)
		r_flat_quad(k[0], k[1], k[2], k[3], y1, top)

	func r_box_solid(c: Vector2, ax: Vector2, hx: float, hz: float, y0: float, y1: float, side: Color, top: Color) -> void:
		r_box(c, ax, hx, hz, y0, y1, side, top)
		var az := Vector2(-ax.y, ax.x)
		var k: Array[Vector2] = [c - ax * hx - az * hz, c + ax * hx - az * hz, c + ax * hx + az * hz, c - ax * hx + az * hz]
		for i in 4:
			var a := k[i]
			var b := k[(i + 1) % 4]
			var pa := Vector3(a.x, y0, a.y)
			var pb := Vector3(b.x, y0, b.y)
			var pc := Vector3(b.x, y1, b.y)
			var pd := Vector3(a.x, y1, a.y)
			faces.append_array(PackedVector3Array([pa, pb, pc, pa, pc, pd]))
		var t0 := Vector3(k[0].x, y1, k[0].y)
		var t1 := Vector3(k[1].x, y1, k[1].y)
		var t2 := Vector3(k[2].x, y1, k[2].y)
		var t3 := Vector3(k[3].x, y1, k[3].y)
		faces.append_array(PackedVector3Array([t0, t1, t2, t0, t2, t3]))

	func ground(p: Vector2) -> float:
		return Terrain.height(p.x + origin.x, p.y + origin.y)

	func finish() -> Array:
		var walls := []
		walls.resize(Mesh.ARRAY_MAX)
		walls[Mesh.ARRAY_VERTEX] = wv
		walls[Mesh.ARRAY_NORMAL] = wn
		walls[Mesh.ARRAY_TEX_UV] = wu
		walls[Mesh.ARRAY_TEX_UV2] = wu2
		walls[Mesh.ARRAY_COLOR] = wc
		var roofs := []
		roofs.resize(Mesh.ARRAY_MAX)
		roofs[Mesh.ARRAY_VERTEX] = rv
		roofs[Mesh.ARRAY_NORMAL] = rn
		roofs[Mesh.ARRAY_TEX_UV] = ru
		roofs[Mesh.ARRAY_COLOR] = rc
		var pools: Array = []
		if not pool_verts.is_empty():
			pools.resize(Mesh.ARRAY_MAX)
			pools[Mesh.ARRAY_VERTEX] = pool_verts
			pools[Mesh.ARRAY_TEX_UV] = pool_uv
			pools[Mesh.ARRAY_TEX_UV2] = pool_info
			pools[Mesh.ARRAY_COLOR] = pool_colors
			pools[Mesh.ARRAY_INDEX] = pool_indices
		return [walls if wv.size() > 0 else [], roofs if rv.size() > 0 else [], faces, pools, doors]


class BldCtx:
	extends RefCounted

	var hs := 0
	var kid := 0
	var rect := false
	var rynek := false
	var pitched := 0
	var lo := 0.0
	var fh := 3.0
	var nf := 1
	var base_y := 0.0
	var wall_top := 0.0
	var seed_a := 0.0
	var wall_col := Color.WHITE
	var roof_col := Color.WHITE
	var accent_col := Color.WHITE
	var trim_col := Color.WHITE
	var par_col := Color.WHITE
	var par_mode := 0
	var pat := -1
	var balc := -1
	var bstep := 2
	var main_i := 0
	var door_i := -1
	var door_pos := Vector2.ZERO
	var enter := false
	var short_i := 0
	var budget := 0
	var i := 0
	var p0 := Vector2.ZERO
	var p1 := Vector2.ZERO
	var dir := Vector2.RIGHT
	var ln := 0.0
	var nrm2 := Vector2.UP
	var nrm := Vector3.FORWARD
	var shade := 1.0
	var cells := 1
	var u0 := 0.0
	var sign_col := Color.WHITE
	var slab_col := Color.WHITE
	var n := 4
	var roof_items: Array[Rect2] = []
	var roof_center := Vector2.ZERO
	var roof_x := Vector2.RIGHT
	var roof_z := Vector2.DOWN
	var rise := 0.0
	var roof_hw := 1.0
	var eave_ax := Vector2.RIGHT
	var pipes := 0
	var fresh := false
	var vil := false
	var wt := -1
	var door_out := Vector2.ZERO
	var ext_done := false
	var roof_mat := 0
	var mixb := false

	func reserve_roof(center: Vector2, half_size: Vector2, clearance: float = 0.12) -> bool:
		var offset := center - roof_center
		var local := Vector2(offset.dot(roof_x), offset.dot(roof_z))
		var footprint := Rect2(local - half_size, half_size * 2.0)
		for item: Rect2 in roof_items:
			if item.intersects(footprint.grow(clearance)):
				return false
		roof_items.append(footprint)
		return true


static func _bh(hs: int, k: int) -> float:
	var v := sin(float(hs % 100003) * 12.9898 + float(k) * 78.233) * 43758.5453
	return v - floorf(v)


static func _shade(c: Color, k: float, a: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, a)


static func _v3(v: Vector2, y: float) -> Vector3:
	return Vector3(v.x, y, v.y)


static func _window_random(x: int, y: int, seed: int) -> int:
	const MASK := 0xffffffff
	var n := ((x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)) & MASK
	n = (((n >> 16) ^ n) * 73244475) & MASK
	n = (((n >> 16) ^ n) * 73244475) & MASK
	return ((n >> 16) ^ n) % 100


static func _building_arrays(blds: Array, origin: Array, pin_chunk: bool = false) -> Array:
	var ox: float = origin[0]
	var oz: float = origin[1]
	var terrain := Terrain.loaded()
	var acc := BldAcc.new()
	acc.origin = Vector2(ox, oz)
	for b: Dictionary in blds:
		var rr: Array = b["r"]
		var lo_p := Vector2(float(rr[0]), float(rr[1]))
		var hi_p := lo_p
		for ri in range(0, rr.size() - 1, 2):
			lo_p = Vector2(minf(lo_p.x, float(rr[ri])), minf(lo_p.y, float(rr[ri + 1])))
			hi_p = Vector2(maxf(hi_p.x, float(rr[ri])), maxf(hi_p.y, float(rr[ri + 1])))
		acc.rects.append(Rect2(lo_p, hi_p - lo_p))
	var bi := -1
	for b in blds:
		bi += 1
		acc.self_index = bi
		acc.pinned = pin_chunk and b.has("hs")
		var ring: Array = b["r"]
		var tris: Array = b["t"]
		var h: float = b["h"]
		var kind: String = b["k"]
		var n := ring.size() / 2
		if n < 3:
			continue
		var hs := int(b["hs"]) if b.has("hs") else int(float(ring[0]) * 13.0) * 31 + int(float(ring[1]) * 7.0)
		var pts := PackedVector2Array()
		for i in n:
			pts.append(Vector2(float(ring[i * 2]), float(ring[i * 2 + 1])))
		var area := 0.0
		for i in n:
			var j := (i + 1) % n
			area += pts[i].x * pts[j].y - pts[j].x * pts[i].y
		var fl := 0.0
		var gl := 0.0
		if terrain:
			var stats := GroundFit.footprint(pts, ox, oz)
			gl = float(stats["lo"])
			fl = GroundFit.floor_level(stats, GroundFit.plinth_for(kind, area * 0.5))
		acc.building_pool_start = acc.pool_verts.size()
		_add_building(acc, pts, tris, h, kind, hs, fl, fl, 1.0 if area >= 0.0 else -1.0, b, gl)
	return acc.finish()


static func _lm_look(lk: String, rel: String, hs: int) -> Array:
	var id: int = LM_IDS.get(lk, 0)
	var r := _bh(hs, 40)
	var r2 := _bh(hs, 41)
	var vk := 0.94 + 0.1 * _bh(hs, 42)
	var wall: Color
	var roof: Color
	var trim := LM_TRIM
	match id:
		1:
			wall = Color(0.93, 0.82, 0.52)
			roof = Color(0.4, 0.54, 0.47) if r2 < 0.5 else Color(0.27, 0.29, 0.33)
		2:
			wall = Color(0.95, 0.92, 0.82)
			roof = Color(0.66, 0.27, 0.18)
			trim = TH_TRIM
		3:
			if rel == "orthodox":
				wall = Color(0.9, 0.89, 0.84)
				roof = Color(0.27, 0.5, 0.34) if r2 < 0.5 else Color(0.26, 0.4, 0.62)
			else:
				wall = Color(0.5, 0.27, 0.21) if r < 0.5 else Color(0.9, 0.88, 0.82)
				roof = Color(0.28, 0.29, 0.32) if r2 < 0.5 else Color(0.38, 0.52, 0.46)
		4:
			wall = Color(0.55, 0.31, 0.25) if r < 0.5 else Color(0.88, 0.84, 0.7)
			roof = Color(0.3, 0.3, 0.32)
		6, 7:
			wall = Color(0.86, 0.84, 0.78)
			roof = Color(0.4, 0.4, 0.43)
		_:
			wall = LM_PASTELS[int(r * float(LM_PASTELS.size())) % LM_PASTELS.size()]
			roof = Color(0.45, 0.3, 0.26) if r2 < 0.5 else Color(0.38, 0.38, 0.4)
	return [_shade(wall, vk, 1.0), roof, trim, id]


static func _lm_runs(pts: PackedVector2Array, cw: float) -> Array:
	var n := pts.size()
	var u0s := PackedFloat32Array()
	var u1s := PackedFloat32Array()
	var nws := PackedFloat32Array()
	u0s.resize(n)
	u1s.resize(n)
	nws.resize(n)
	var dirs := PackedVector2Array()
	var lens := PackedFloat32Array()
	dirs.resize(n)
	lens.resize(n)
	for i in n:
		var e := pts[(i + 1) % n] - pts[i]
		var l := e.length()
		lens[i] = l
		dirs[i] = e / l if l > 0.001 else Vector2.ZERO
	var start := 0
	for i in n:
		if dirs[i].dot(dirs[(i + n - 1) % n]) < 0.866:
			start = i
			break
	var uacc := 0.0
	var m := 0
	while m < n:
		var run_len := lens[(start + m) % n]
		var cnt := 1
		while m + cnt < n:
			var nx := (start + m + cnt) % n
			var pv := (start + m + cnt - 1) % n
			if dirs[nx].dot(dirs[pv]) < 0.866:
				break
			run_len += lens[nx]
			cnt += 1
		var cells := maxi(1, roundi(run_len / cw))
		var tiny := 1.0 if run_len < 1.5 else 0.0
		var cum := 0.0
		for k in cnt:
			var si := (start + m + k) % n
			u0s[si] = uacc + float(cells) * cum / maxf(run_len, 0.001)
			cum += lens[si]
			u1s[si] = uacc + float(cells) * cum / maxf(run_len, 0.001)
			nws[si] = tiny
		uacc += float(cells)
		m += cnt
	return [u0s, u1s, nws]


static func _area2(p: PackedVector2Array) -> float:
	var a := 0.0
	var n := p.size()
	for i in n:
		var j := (i + 1) % n
		a += p[i].x * p[j].y - p[j].x * p[i].y
	return a


static func _inset_plan(pts: PackedVector2Array, big: bool) -> Dictionary:
	var ds: Array = [6.0, 4.5, 3.5, 2.5, 2.0, 1.5, 1.1, 0.8] if big else [2.5, 2.0, 1.5, 1.1, 0.8]
	for d: float in ds:
		var res := _inset_try(pts, d)
		if not res.is_empty():
			res["rise"] = minf(d * 0.75, 5.0)
			return res
	return {}


static func _inset_try(pts: PackedVector2Array, d: float) -> Dictionary:
	var n := pts.size()
	var polys := Geometry2D.offset_polygon(pts, -d, Geometry2D.JOIN_MITER)
	if polys.is_empty():
		return {}
	var osgn := _area2(pts)
	var rsgn := 0.0
	for p in polys:
		var a := _area2(p)
		if absf(a) > absf(rsgn):
			rsgn = a
	var cum := PackedFloat32Array()
	cum.resize(n)
	var per := 0.0
	for i in n:
		cum[i] = per
		per += pts[i].distance_to(pts[(i + 1) % n])
	if per < 1.0:
		return {}
	var band := PackedVector3Array()
	var cap := PackedVector3Array()
	for p in polys:
		var a := _area2(p)
		if p.size() < 3 or absf(a) < 2.0 or a * rsgn < 0.0:
			return {}
		var q := p
		if a * osgn < 0.0:
			q = p.duplicate()
			q.reverse()
		var cidx := Geometry2D.triangulate_polygon(q)
		if cidx.is_empty():
			return {}
		for ci in cidx:
			cap.append(Vector3(q[ci].x, 1.0, q[ci].y))
		var m := q.size()
		var feet := PackedVector2Array()
		var fpar := PackedFloat32Array()
		var fedge := PackedInt32Array()
		for v in q:
			var bd := INF
			var bf := Vector2.ZERO
			var bp := 0.0
			var be := 0
			for i in n:
				var a0 := pts[i]
				var a1 := pts[(i + 1) % n]
				var cp := Geometry2D.get_closest_point_to_segment(v, a0, a1)
				var dd := cp.distance_to(v)
				if dd < bd - 0.0001:
					bd = dd
					bf = cp
					bp = cum[i] + a0.distance_to(cp)
					be = i
			if bd < d * 0.9 or bd > d * 1.6:
				return {}
			feet.append(bf)
			fpar.append(bp)
			fedge.append(be)
		for j in m:
			var j1 := (j + 1) % m
			var qa := q[j]
			var qb := q[j1]
			var el := qa.distance_to(qb)
			if el < 0.01:
				continue
			var gap := fposmod(fpar[j1] - fpar[j], per)
			if gap > el + 6.0 * d + 2.0:
				return {}
			var mids: Array[Vector2] = []
			for s in range(1, n + 1):
				var vi := (fedge[j] + s) % n
				var off := fposmod(cum[vi] - fpar[j], per)
				if off > gap - 0.0001:
					break
				if off > 0.0001:
					mids.append(pts[vi])
			var poly := PackedVector2Array([qa, qb, feet[j1]])
			var ks: Array[float] = [1.0, 1.0, 0.0]
			for k in range(mids.size() - 1, -1, -1):
				poly.append(mids[k])
				ks.append(0.0)
			poly.append(feet[j])
			ks.append(0.0)
			var cl := PackedVector2Array()
			var ck: Array[float] = []
			for k in poly.size():
				if not cl.is_empty() and cl[cl.size() - 1].distance_to(poly[k]) < 0.002:
					continue
				cl.append(poly[k])
				ck.append(ks[k])
			while cl.size() > 1 and cl[0].distance_to(cl[cl.size() - 1]) < 0.002:
				cl.remove_at(cl.size() - 1)
				ck.remove_at(ck.size() - 1)
			if cl.size() < 3 or absf(_area2(cl)) < 0.02:
				continue
			var bidx := Geometry2D.triangulate_polygon(cl)
			if bidx.is_empty():
				return {}
			for bi in bidx:
				band.append(Vector3(cl[bi].x, ck[bi], cl[bi].y))
	if band.is_empty() or cap.is_empty():
		return {}
	var covered := _tri_area_xz(band) + _tri_area_xz(cap)
	var foot := absf(_area2(pts)) * 0.5
	if absf(covered - foot) > foot * 0.05:
		return {}
	return {"band": band, "cap": cap}


static func _tri_area_xz(tris: PackedVector3Array) -> float:
	var a := 0.0
	for i in range(0, tris.size() - 2, 3):
		var u := tris[i + 1] - tris[i]
		var v := tris[i + 2] - tris[i]
		a += absf(u.x * v.z - u.z * v.x) * 0.5
	return a


static func _emit_inset(acc: BldAcc, plan: Dictionary, wall_top: float, col: Color) -> void:
	var rise: float = plan["rise"]
	var band: PackedVector3Array = plan["band"]
	var cap: PackedVector3Array = plan["cap"]
	for i in range(0, band.size(), 3):
		var tri: Array[Vector3] = []
		for k in 3:
			var v := band[i + k]
			tri.append(Vector3(v.x, wall_top + v.y * rise, v.z))
		acc.r_pitch_tri(tri[0], tri[1], tri[2], col, Vector2(1, 0), Vector2(0, 1))
	var capc := col.lightened(0.04)
	for v in cap:
		acc.r_vert(Vector3(v.x, wall_top + rise, v.z), Vector3.UP, Vector2(v.x, v.z) * 0.12, capc)


static func _add_tower(acc: BldAcc, pts: PackedVector2Array, info: Dictionary, h: float, lo: float, hi: float, orthodox: bool, roof_col: Color, wall_col: Color, trim: Color, seed_a: float, townhall: bool = false, hs: int = 0, gl: float = NAN) -> void:
	if is_nan(gl):
		gl = lo
	var tw: Array = info["tw"]
	if tw.size() < 3:
		return
	var c := Vector2(float(tw[0]), float(tw[1]))
	var side := maxf(float(tw[2]), 2.0) + 0.4
	var hs2 := side * 0.5
	var n := pts.size()
	var best := INF
	var ux := Vector2.RIGHT
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		if a.distance_squared_to(b) < 0.25:
			continue
		var dd := Geometry2D.get_closest_point_to_segment(c, a, b).distance_squared_to(c)
		if dd < best:
			best = dd
			ux = (b - a).normalized()
	var uz := Vector2(-ux.y, ux.x)
	var hxv: float = float(info.get("hx", 0.0))
	var top := hi + (maxf(h + 2.5, hxv - side * 2.0) if hxv > h + 1.0 else h * 1.8)
	var base_y := gl - 0.8
	var bel := clampf(side * 0.8, 3.0, 6.0)
	if top - lo < 9.0:
		bel = 0.0
	var shaft_top := top - bel
	var k: Array[Vector2] = [c - ux * hs2 - uz * hs2, c + ux * hs2 - uz * hs2, c + ux * hs2 + uz * hs2, c - ux * hs2 + uz * hs2]
	var sun_dir := Vector3(0.6, 0, -0.8)
	var nt := maxi(1, roundi((shaft_top - lo) / 5.0))
	var cells := maxi(1, roundi(side / 4.0))
	acc.kind_id = 7.0
	acc.style = 8.5
	acc.lo = lo
	acc.fh = (shaft_top - lo) / float(nt)
	for i in 4:
		var p0 := k[i]
		var p1 := k[(i + 1) % 4]
		var m := ((p0 + p1) * 0.5 - c).normalized()
		var nrm := Vector3(m.x, 0.0, m.y)
		var sh := 0.9 + 0.1 * nrm.dot(sun_dir)
		acc.w_quad(p0, p1, base_y, shaft_top, nrm, 0.0, float(cells), _shade(wall_col, sh, seed_a), _shade(wall_col, sh * 0.93, seed_a), false, true)
		var tc := _shade(trim, sh, seed_a)
		acc.w_quad(p0 + m * 0.2, p1 + m * 0.2, shaft_top - 0.5, shaft_top, nrm, 0.0, 1.0, tc, tc, true, false)
		acc.r_flat_quad(p0 + m * 0.2, p1 + m * 0.2, p1, p0, shaft_top, trim)
	if bel > 0.0:
		acc.style = 9.5
		acc.lo = shaft_top
		acc.fh = bel
		for i in 4:
			var p0 := k[i]
			var p1 := k[(i + 1) % 4]
			var m := ((p0 + p1) * 0.5 - c).normalized()
			var nrm := Vector3(m.x, 0.0, m.y)
			var sh := 0.9 + 0.1 * nrm.dot(sun_dir)
			acc.w_quad(p0, p1, shaft_top, top, nrm, 0.0, 1.0, _shade(wall_col, sh, seed_a), _shade(wall_col, sh * 0.93, seed_a), false, true)
			var tc := _shade(trim, sh, seed_a)
			acc.w_quad(p0 + m * 0.25, p1 + m * 0.25, top - 0.5, top, nrm, 0.0, 1.0, tc, tc, true, false)
			acc.r_flat_quad(p0 + m * 0.25, p1 + m * 0.25, p1, p0, top, trim)
	var ko: Array[Vector2] = []
	for i in 4:
		ko.append(k[i] + (k[i] - c).normalized() * 0.3)
	if townhall:
		var cl_r := clampf(side * 0.28, 0.5, 1.4)
		var cl_y := (shaft_top + top) * 0.5 if bel > 0.0 else top - 0.5 - cl_r * 1.3
		if bel > 0.0:
			cl_r = minf(cl_r, bel * 0.32)
		for i in 4:
			var mid := (k[i] + k[(i + 1) % 4]) * 0.5
			var mo := (mid - c).normalized()
			_clock(acc, Vector3(mid.x, cl_y, mid.y), Vector3(mo.x, 0.0, mo.y), cl_r, hs + i)
		acc.r_flat_quad(ko[0], ko[1], ko[2], ko[3], top, TH_CUPOLA)
		_townhall_cupola(acc, c, ux, uz, top, hs2, TH_CUPOLA, trim)
		return
	acc.r_flat_quad(ko[0], ko[1], ko[2], ko[3], top, roof_col)
	if not orthodox:
		var apex := _v3(c, top + side * 2.4)
		for i in 4:
			acc.r_pitch_tri(_v3(ko[i], top), _v3(ko[(i + 1) % 4], top), apex, roof_col, ux, uz)
		return
	var rr := hs2 * 0.95
	var drum := rr * 0.5
	var gold := Color(0.85, 0.68, 0.25)
	for i in 8:
		var a0 := TAU * float(i) / 8.0
		var a1 := TAU * float(i + 1) / 8.0
		var d0 := ux * cos(a0) + uz * sin(a0)
		var d1 := ux * cos(a1) + uz * sin(a1)
		var dm := (d0 + d1).normalized()
		var dc := _shade(trim, 0.9, seed_a)
		acc.w_quad(c + d0 * rr * 0.85, c + d1 * rr * 0.85, top, top + drum, Vector3(dm.x, 0.0, dm.y), 0.0, 1.0, dc, dc, true, false)
	var prof: Array[Vector2] = [Vector2(0.9, 0.0), Vector2(1.0, 0.22), Vector2(0.92, 0.5), Vector2(0.62, 0.8), Vector2(0.3, 1.05), Vector2(0.1, 1.25)]
	var yd := top + drum
	for j in prof.size():
		var pa := prof[j]
		var colj := roof_col if j < 4 else gold
		var apex_y := yd + 1.45 * rr
		for i in 8:
			var a0 := TAU * float(i) / 8.0
			var a1 := TAU * float(i + 1) / 8.0
			var d0 := ux * cos(a0) + uz * sin(a0)
			var d1 := ux * cos(a1) + uz * sin(a1)
			var v0 := _v3(c + d0 * pa.x * rr, yd + pa.y * rr)
			var v1 := _v3(c + d1 * pa.x * rr, yd + pa.y * rr)
			if j + 1 < prof.size():
				var pb := prof[j + 1]
				var w0 := _v3(c + d0 * pb.x * rr, yd + pb.y * rr)
				var w1 := _v3(c + d1 * pb.x * rr, yd + pb.y * rr)
				acc.r_pitch_tri(v0, v1, w1, colj, ux, uz)
				acc.r_pitch_tri(v0, w1, w0, colj, ux, uz)
			else:
				acc.r_pitch_tri(v0, v1, _v3(c, apex_y), gold, ux, uz)
		if j == prof.size() - 1:
			acc.r_box(c, ux, 0.05, 0.05, apex_y, apex_y + rr * 0.9, gold, gold)
			acc.r_box(c, ux, 0.3, 0.05, apex_y + rr * 0.5, apex_y + rr * 0.58, gold, gold)


static func _tier_tint(c: Color, tier: int) -> Color:
	match tier:
		0:
			return c.lerp(Color(0.52, 0.5, 0.47), 0.2).darkened(0.07)
		1:
			return c.lerp(Color(0.52, 0.5, 0.47), 0.08)
		3:
			return c.lerp(Color.WHITE, 0.04)
		4:
			return c.lerp(Color.WHITE, 0.08).lightened(0.03)
	return c


static func visual_height(h: float, kind: String) -> float:
	match kind:
		"house", "farm":
			return maxf(h * 1.4, 7.4)
		"barn":
			return maxf(h * 1.25, 6.0)
		"shop":
			return maxf(h * 1.4, 5.6)
		"kamienica":
			return h * 1.3
		"blok":
			return h * 1.25
		"hall", "industrial":
			return maxf(h * 1.3, 8.5)
	return h


static func _add_building(acc: BldAcc, pts: PackedVector2Array, tris: Array, h: float, kind: String, hs: int, lo: float, hi: float, osign: float, info: Dictionary = {}, gl: float = NAN) -> void:
	if is_nan(gl):
		gl = lo
	if not acc.pinned and String(info.get("st", "")) != "rynek":
		h = visual_height(h, kind)
	var n := pts.size()
	var kid := 1
	var wall_col: Color
	var roof_col: Color
	var par_h := 0.0
	var par_off := 0.0
	var pitched := 0
	var barn := false
	var hall := false
	var lm_id := 0
	var lm_orth := false
	var trim_col := LM_TRIM
	match kind:
		"house", "farm", "barn":
			kid = 0
			barn = kind == "barn" or (kind == "farm" and _bh(hs, 2) < 0.4)
			wall_col = _pick(BARN_COLORS if barn else HOUSE_COLORS, hs)
			roof_col = _pick(ROOF_BARN if barn else ROOF_HOUSE, hs >> 3)
			pitched = 1 if (barn or _bh(hs, 3) < 0.65) else 2
			if barn:
				kid = 6
		"shop":
			kid = 3
			wall_col = _pick(SHOP_COLORS, hs)
			roof_col = _pick(ROOF_FLAT, hs >> 3)
			par_h = 0.5
		"kamienica":
			kid = 2
			wall_col = _pick(KAM_COLORS, hs)
			roof_col = _pick(ROOF_FLAT, hs >> 3)
			par_h = 0.7
			par_off = 0.22
		"hall", "industrial":
			kid = 4
			hall = true
			wall_col = _pick(IND_COLORS, hs)
			roof_col = _pick(ROOF_FLAT, hs >> 3)
			if _bh(hs, 4) < 0.25:
				pitched = 1
			else:
				par_h = 0.35
		"landmark":
			kid = 7
			var rel := String(info.get("rel", ""))
			var look := _lm_look(String(info.get("lk", "heritage")), rel, hs)
			wall_col = look[0]
			roof_col = look[1]
			trim_col = look[2]
			lm_id = look[3]
			lm_orth = lm_id == 3 and rel == "orthodox"
			par_h = 0.5
		_:
			wall_col = _pick(RES_COLORS, hs)
			roof_col = _pick(ROOF_FLAT, hs >> 3)
			par_h = 0.6
	var rf := int(info.get("rf", 0)) == 1
	var rynek := String(info.get("st", "")) == "rynek" and kid != 7
	if String(info.get("st", "")) == "vil" and (kid == 0 or kid == 6):
		wall_col = _pick(VIL_BARNS if barn else VIL_WALLS, hs)
		roof_col = _pick(VIL_BARN_ROOFS if barn else VIL_ROOFS, hs >> 3)
	if rynek:
		wall_col = _pick(RYNEK_COLORS, hs)
		trim_col = RYNEK_TRIM
		if rf:
			roof_col = _pick(RYNEK_ROOFS, hs >> 3)
	if kid != 7:
		roof_col = _jit(roof_col, hs, 63, 0.08)
		if not rynek:
			wall_col = _jit(wall_col, hs, 61, 0.04)
	if info.has("wt") and kid == 0 and not barn:
		wall_col = _tier_tint(wall_col, int(info["wt"]))
		roof_col = _tier_tint(roof_col, int(info["wt"]))
	var nv := not acc.pinned and not rynek
	var vil := String(info.get("st", "")) == "vil"
	var wt := int(info.get("wt", -1))
	var fin_style := 0.0
	var wear_bits := 0
	var roof_mat := 0
	if nv and (kid == 0 or kid == 1 or kid == 6):
		var lk := BuildingVariety.look(hs, kid, vil, wt, wall_col)
		fin_style = 10.0 * float(int(lk[0]) + 10 * int(lk[1]))
		wear_bits = int(lk[2])
		var new_col: Color = lk[3]
		if new_col != wall_col:
			wall_col = _jit(new_col, hs, 61, 0.04)
	if nv and (kid == 0 or kid == 6):
		var rl := BuildingVariety.roof_look(hs, barn, vil, roof_col)
		roof_mat = int(rl[0])
		roof_col = rl[1]
	var q: Array[Vector2] = []
	var rect := false
	var ux := Vector2.RIGHT
	var wx := Vector2.DOWN
	var hl := 0.0
	var hw := 0.0
	var cen := Vector2.ZERO
	if n == 4:
		var e0 := pts[1] - pts[0]
		var e1 := pts[2] - pts[1]
		var l0 := e0.length()
		var l1 := e1.length()
		if l0 > 1.0 and l1 > 1.0 and absf(e0.dot(e1)) / (l0 * l1) < 0.2 and (pts[0] + pts[2] - pts[1] - pts[3]).length() < 0.5:
			rect = true
			if l1 > l0:
				q = [pts[1], pts[2], pts[3], pts[0]]
			else:
				q = [pts[0], pts[1], pts[2], pts[3]]
			cen = (q[0] + q[1] + q[2] + q[3]) * 0.25
			ux = (q[1] - q[0] + q[2] - q[3]).normalized()
			wx = (q[3] - q[0] + q[2] - q[1]).normalized()
			hl = ((q[1] - q[0]).length() + (q[2] - q[3]).length()) * 0.25
			hw = ((q[3] - q[0]).length() + (q[2] - q[1]).length()) * 0.25
	if not rect and pitched > 0:
		pitched = 0
		if hall:
			par_h = 0.35
	if rf and kid != 7 and rect and not barn:
		pitched = 2
	var rvar := 0
	var gablet := false
	if kid == 0 and rect and not barn:
		var rv := _bh(hs, 40)
		var rw := _bh(hs, 41)
		if hl * hw * 4.0 < 40.0 and rv < 0.55:
			rvar = 5
			pitched = 1
		elif rw < 0.12:
			rvar = 4
			pitched = 2
		elif rw < 0.3 and hl >= hw * 1.3:
			rvar = 3
			pitched = 1
		else:
			gablet = hw >= 3.0 and hl >= hw + 1.8 and _bh(hs, 42) < 0.2
		if nv and not rf and rvar == 0 and not gablet:
			var form := BuildingVariety.house_form(hs, hl, hw, vil)
			if form == 4:
				rvar = 4
				pitched = 2
			elif form >= 6:
				rvar = form
				pitched = 1 if form < 8 else (2 if form == 8 else 0)
	elif kid == 6 and rect and nv and pitched > 0 and hw >= 2.2 and _bh(hs, 602) < 0.3:
		rvar = 7
	var wk := 0.78 if rf else 0.62
	var wall_top := hi + h
	var ridge := wall_top
	if pitched > 0:
		if hall:
			var rise := clampf(hw * (0.12 + 0.1 * _bh(hs, 56)), 0.7, 1.9)
			wall_top = hi + h - rise
			ridge = hi + h
		elif barn:
			wall_top = maxf(lo + 0.5 * h, hi + 2.2)
			ridge = minf(hi + h + 0.8, wall_top + hw * (0.75 + 0.4 * _bh(hs, 56)))
		elif rvar == 4:
			var rise := clampf(hw * 0.3, 0.9, 1.5)
			wall_top = maxf(hi + h - rise, hi + 2.8)
			ridge = wall_top + rise
		elif rvar == 5:
			var rise := clampf(hw * 0.32, 0.5, 1.1)
			wall_top = maxf(hi + h - rise * 0.6, hi + 2.4)
			ridge = wall_top + rise
		elif rvar == 6:
			var rise := clampf(hw * 0.6, 1.6, 2.6)
			wall_top = maxf(hi + h - rise * 0.8, hi + 2.8)
			ridge = wall_top + rise
		elif rvar == 7:
			wall_top = maxf(lo + 0.5 * h, hi + 2.4)
			ridge = wall_top + clampf(hw * 0.85, 1.8, 3.2)
		elif rvar == 8:
			wall_top = hi + 6.0 + 0.4 * _bh(hs, 605)
			ridge = wall_top + clampf(hw * 0.3, 0.8, 1.3)
		else:
			wall_top = maxf(lo + wk * h, hi + 2.5)
			ridge = minf(maxf(hi + h, wall_top + 1.3), wall_top + hw * 0.95)
	if rvar == 9:
		wall_top = hi + 6.2 + 0.5 * _bh(hs, 605)
		ridge = wall_top
		par_h = 0.3
	elif rvar == 10:
		wall_top = hi + clampf(h, 3.4, 7.0)
		ridge = wall_top
		par_h = 0.45
	var plan := {}
	if pitched == 0 and (kid == 7 or ((kid == 0 or kid == 6 or rf) and not rect)):
		plan = _inset_plan(pts, kid == 7)
		if not plan.is_empty():
			par_h = 0.0
			if rf:
				plan["rise"] = float(plan["rise"]) * 1.35
			if kid != 7:
				wall_top = maxf(lo + wk * h, hi + 2.5)
	var wallh := wall_top - lo
	var cw := 2.8 + 0.6 * _bh(hs, 6)
	var floor_h := 2.8 + 0.6 * _bh(hs, 5)
	if not acc.pinned and not rynek and kid != 7:
		floor_h += 0.35
	if kid == 7:
		if lm_id == 3:
			cw = 6.5
			floor_h = 6.5
		elif lm_id == 4 or lm_id == 7:
			cw = 3.4
			floor_h = 3.6
		else:
			cw = 4.2
			floor_h = 4.6
	var nf := maxi(1, roundi(wallh / floor_h))
	acc.kind_id = float(kid)
	acc.style = float(lm_id) + 0.9 * _bh(hs, 1) if kid == 7 else _bh(hs, 1) + (2.0 if rynek else 0.0) + fin_style
	acc.wear = float(wear_bits)
	acc.lo = lo
	acc.fh = wallh / float(nf)
	var fh := acc.fh
	var base_y := gl - 0.8
	var seed_a := fposmod(float(hs) * 0.61803, 1.0)
	var lm_u0 := PackedFloat32Array()
	var lm_u1 := PackedFloat32Array()
	var lm_nw := PackedFloat32Array()
	if kid == 7:
		var runs := _lm_runs(pts, cw)
		lm_u0 = runs[0]
		lm_u1 = runs[1]
		lm_nw = runs[2]
	var cx := BldCtx.new()
	cx.hs = hs
	cx.kid = kid
	cx.rect = rect
	cx.rynek = rynek
	cx.pitched = pitched
	cx.lo = lo
	cx.fh = fh
	cx.nf = nf
	cx.base_y = base_y
	cx.wall_top = wall_top
	cx.seed_a = seed_a
	cx.wall_col = wall_col
	cx.roof_col = roof_col
	cx.trim_col = trim_col
	cx.accent_col = _pick(ACCENT_COLS, hs >> 5)
	cx.sign_col = _pick(SIGN_COLS, hs >> 4)
	cx.slab_col = wall_col.lerp(CAP_COL, 0.5)
	cx.n = n
	cx.budget = 4
	cx.fresh = nv and kid != 7
	cx.vil = vil
	cx.wt = wt
	cx.roof_mat = roof_mat
	if rect and pitched > 0:
		cx.rise = ridge - wall_top
		cx.roof_hw = hw
		cx.eave_ax = ux
	var best := 0.0
	var short := INF
	for i in n:
		var l := pts[i].distance_to(pts[(i + 1) % n])
		if l > best:
			best = l
			cx.main_i = i
		if l < short:
			short = l
			cx.short_i = i
	var door: Array = info.get("door", [])
	cx.enter = bool(info.get("enter", false))
	if (kid == 0 or cx.enter) and door.size() == 2:
		cx.door_pos = Vector2(float(door[0]), float(door[1]))
		for i in n:
			var on_wall := Geometry2D.get_closest_point_to_segment(cx.door_pos, pts[i], pts[(i + 1) % n])
			if on_wall.distance_squared_to(cx.door_pos) < 0.0001:
				cx.door_i = i
				break
	if kid == 0 and rect:
		var dwall := cx.door_i if cx.door_i >= 0 else cx.main_i
		var de := pts[(dwall + 1) % n] - pts[dwall]
		cx.door_out = Vector2(de.y, -de.x).normalized() * osign
	if kid == 1:
		if _bh(hs, 7) < 0.3 or _bh(hs, 47) < 0.2:
			var pr := _bh(hs, 46)
			cx.pat = 0 if pr < 0.35 else (1 if pr < 0.6 else (2 if pr < 0.8 else 3))
		if rect and _bh(hs, 8) < 0.5:
			var bs := _bh(hs, 48)
			cx.balc = 0 if bs < 0.35 else (1 if bs < 0.6 else (2 if bs < 0.8 else 3))
			cx.bstep = 2 if _bh(hs, 49) < 0.65 else 3
		elif nv and rect and _bh(hs, 690) < 0.25:
			cx.balc = 1 if _bh(hs, 692) < 0.5 else 2
			cx.bstep = 3
		cx.mixb = nv and rect and _bh(hs, 691) < 0.4
		var pm := _bh(hs, 50)
		if pm >= 0.5:
			cx.par_mode = 1 if pm < 0.75 else (2 if pm < 0.9 else 3)
			cx.par_col = Color(0.3, 0.3, 0.32) if cx.par_mode == 1 else (cx.accent_col if cx.par_mode == 2 else Color(0.84, 0.83, 0.8))
	elif kid == 2 and rect and _bh(hs, 53) < 0.3:
		cx.balc = 1
	var sun_dir := Vector3(0.6, 0, -0.8)
	var u0 := 0.0
	for i in n:
		var j := (i + 1) % n
		var p0 := pts[i]
		var p1 := pts[j]
		var e := p1 - p0
		var ln := e.length()
		if ln < 0.01:
			continue
		var dir := e / ln
		var nrm2 := Vector2(e.y, -e.x) / ln * osign
		var nrm := Vector3(nrm2.x, 0.0, nrm2.y)
		var cells := maxi(1, roundi(ln / cw))
		var u1 := u0 + float(cells)
		var shade := 0.9 + 0.1 * nrm.dot(sun_dir)
		var c_lo := _shade(wall_col, shade, seed_a)
		var c_hi := _shade(wall_col, shade * 0.93, seed_a)
		if kid == 7:
			acc.w_quad(p0, p1, base_y, wall_top, nrm, lm_u0[i], lm_u1[i], c_lo, c_hi, lm_nw[i] > 0.5, true)
			if lm_nw[i] <= 0.5:
				acc.window_pools(p0, p1, lm_u0[i], lm_u1[i], nrm2, wall_top, c_lo)
			var co := nrm2 * 0.2
			var tcol := _shade(trim_col, shade, seed_a)
			acc.w_quad(p0 + co, p1 + co, wall_top - 0.6, wall_top, nrm, u0, u1, tcol, tcol, true, false)
			acc.r_flat_quad(p0 + co, p1 + co, p1, p0, wall_top, trim_col)
		else:
			acc.w_quad(p0, p1, base_y, wall_top, nrm, u0, u1, c_lo, c_hi, false, true)
			acc.window_pools(p0, p1, u0, u1, nrm2, wall_top, c_lo)
			if rynek:
				var rco := nrm2 * 0.18
				var rtc := _shade(trim_col, shade, seed_a)
				acc.w_quad(p0 + rco, p1 + rco, wall_top - 0.5, wall_top, nrm, u0, u1, rtc, rtc, true, false)
				acc.r_flat_quad(p0 + rco, p1 + rco, p1, p0, wall_top, trim_col)
		if pitched == 0 and par_h > 0.0:
			var pc := _shade(wall_col, shade * 0.86, seed_a) if cx.par_mode == 0 else _shade(cx.par_col, shade, seed_a)
			var outer := nrm2 * par_off
			if par_off > 0.0:
				acc.w_quad(p0 + outer, p1 + outer, wall_top - 0.45, wall_top + par_h, nrm, u0, u1, pc, pc, true, true)
			else:
				acc.w_quad(p0, p1, wall_top, wall_top + par_h, nrm, u0, u1, pc, pc, true, true)
			var inner := -nrm2 * 0.28
			acc.r_flat_quad(p0 + outer, p1 + outer, p1 + inner, p0 + inner, wall_top + par_h, CAP_COL)
		if kid != 7:
			cx.i = i
			cx.p0 = p0
			cx.p1 = p1
			cx.dir = dir
			cx.ln = ln
			cx.nrm2 = nrm2
			cx.nrm = nrm
			cx.shade = shade
			cx.cells = cells
			cx.u0 = u0
			_wall_deco(acc, cx)
		u0 = fmod(u1, 64.0)
	if kid == 7 and info.has("tw"):
		_add_tower(acc, pts, info, h, lo, hi, lm_orth, roof_col, wall_col, trim_col, seed_a, lm_id == 2, hs, gl)
	var solar := kid == 0 and _bh(hs, 65) < 0.17
	var roof_start := acc.rv.size()
	if not plan.is_empty():
		_emit_inset(acc, plan, wall_top, roof_col)
		if solar:
			_solar_on_roof(acc, cx, roof_start, acc.rv.size(), false)
		return
	cx.roof_center = cen
	cx.roof_x = ux
	cx.roof_z = wx
	if pitched > 0:
		var ov := 0.15 if hall else (0.5 if (barn or rvar == 4) else 0.4)
		if rvar == 6:
			BuildingVariety.broken_roof(acc, q, wall_top, ridge, 0.3, roof_col, wall_col, seed_a, 0.62, 0.85)
		elif rvar == 7:
			BuildingVariety.broken_roof(acc, q, wall_top, ridge, ov, roof_col, wall_col, seed_a, 0.5, 0.72)
		elif rvar == 5:
			_roof_shed(acc, q, wall_top, ridge, hs, roof_col, wall_col, seed_a)
		elif rvar == 3:
			_roof_halfhip(acc, q, wall_top, ridge, ov, roof_col, wall_col, seed_a)
		else:
			_roof_pitched(acc, q, wall_top, ridge, pitched == 2, ov, roof_col, wall_col, seed_a)
		var roof_end := acc.rv.size()
		BuildingVariety.tag_roof(acc, roof_start, roof_end, roof_mat)
		if gablet:
			_gablet(acc, cx, cen, ux, wx, hl, hw, wall_top, ridge)
		if kid == 0 and rvar != 5:
			var r := _bh(hs, 9)
			var cnt := 0 if r < 0.15 else (1 if r < 0.65 else 2)
			var half_r := maxf(hl - hw, 0.0) if pitched == 2 else hl
			var slope := (ridge - wall_top) / hw
			var brick: Color = _pick(BRICK_COLS, hs >> 2)
			for ci in cnt:
				var sgn := 1.0 if ci == 0 else -1.0
				var along := sgn * minf(hl * 0.3 * (0.5 + 0.5 * _bh(hs, 10 + ci)), half_r * 0.8)
				var wo := hw * 0.25 * (1.0 if _bh(hs, 12 + ci) < 0.5 else -1.0)
				var c := cen + ux * along + wx * wo
				if not cx.reserve_roof(c, Vector2(0.28, 0.28)):
					continue
				var y_roof := ridge - absf(wo) * slope
				if cx.fresh:
					BuildingVariety.chimney(acc, cx, c, ux, y_roof - 0.3, ridge + 0.8, brick, ci)
				else:
					acc.r_box(c, ux, 0.28, 0.28, y_roof - 0.3, ridge + 0.8, brick, brick * 0.7)
		if rvar == 6 and cx.fresh:
			BuildingVariety.mansard_dormers(acc, cx, cen, ux, wx, hl, hw, wall_top, ridge, 0.62, 0.85)
		if kid == 0 and rect and not barn:
			_house_roof_extras(acc, cx, cen, ux, wx, hl, hw, ridge, rvar, gablet, ov)
			BuildingVariety.house_roof_extras(acc, cx, cen, ux, wx, hl, hw, ridge, rvar, gablet)
			BuildingVariety.extension(acc, cx, cen, ux, wx, hl, hw)
		if kid == 6 and rect:
			BuildingVariety.barn_extra(acc, cx, cen, ux, wx, hl, hw)
		if solar:
			_solar_on_roof(acc, cx, roof_start, roof_end, false)
		if rf and kid >= 1 and kid <= 3:
			_add_dormers(acc, cx, cen, ux, wx, hl, hw, wall_top, ridge)
		return
	if kid == 0 and (rvar == 9 or rvar == 10):
		roof_col = _pick(BuildingVariety.ROOF_TAR, hs >> 4)
	for k in range(0, tris.size(), 2):
		var pr := Vector3(tris[k], wall_top, tris[k + 1])
		acc.r_vert(pr, Vector3.UP, Vector2(pr.x, pr.z) * 0.12, roof_col)
	if nv and kid != 7 and _bh(hs, 640) < 0.6:
		BuildingVariety.tag_roof(acc, roof_start, acc.rv.size(), 4)
	if solar:
		_solar_on_roof(acc, cx, roof_start, acc.rv.size(), true)
	if rect and kid == 1:
		var cnt := 1 + (1 if _bh(hs, 20) > 0.5 else 0)
		for bi in cnt:
			var sgn := 1.0 if bi == 0 else -1.0
			var bx := minf(1.4 + 0.6 * _bh(hs, 21 + bi), hl * 0.3)
			var bz := minf(1.2 + 0.4 * _bh(hs, 23 + bi), hw * 0.4)
			var c := cen + ux * (sgn * hl * 0.45 * (0.6 + 0.4 * _bh(hs, 25 + bi))) + wx * (hw * 0.3 * (_bh(hs, 27 + bi) - 0.5) * 2.0)
			var bh := 2.3 + 0.5 * _bh(hs, 29 + bi)
			if cx.reserve_roof(c, Vector2(bx, bz)):
				acc.r_box(c, ux, bx, bz, wall_top - 0.1, wall_top + bh, _shade(wall_col, 0.82, 1.0), CAP_COL)
		_blok_roof(acc, cx, cen, ux, wx, hl, hw)
	elif rect and hall:
		if _bh(hs, 31) < 0.55:
			var c := cen + ux * (hl * 0.3 * (_bh(hs, 32) - 0.5) * 2.0)
			if cx.reserve_roof(c, Vector2(0.9, 0.9)):
				acc.r_box(c, ux, 0.9, 0.9, wall_top - 0.1, wall_top + 1.0, _shade(wall_col, 0.8, 1.0), CAP_COL)
		_hall_roof(acc, cx, cen, ux, wx, hl, hw)
	elif rect and kid == 3:
		_shop_roof(acc, cx, cen, ux, wx, hl, hw)
	elif rect and kid == 0:
		BuildingVariety.extension(acc, cx, cen, ux, wx, hl, hw)


static func _jit(c: Color, hs: int, k: int, amt: float) -> Color:
	var v := 1.0 + amt * (_bh(hs, k) * 2.0 - 1.0)
	var t := (_bh(hs, k + 1) - 0.5) * amt * 0.5
	return Color(clampf(c.r * v + t, 0.0, 1.0), clampf(c.g * v, 0.0, 1.0), clampf(c.b * v - t, 0.0, 1.0))


static func _pt(c: Vector2, ux: Vector2, wx: Vector2, x: float, z: float, y: float) -> Vector3:
	var p := c + ux * x + wx * z
	return Vector3(p.x, y, p.y)


static func _wp(cx: BldCtx, t: float) -> Vector2:
	return cx.p0 + cx.dir * (cx.ln * t / float(cx.cells))


static func _wall_deco(acc: BldAcc, cx: BldCtx) -> void:
	match cx.kid:
		0:
			if cx.rect:
				_deco_house(acc, cx)
		1:
			if not cx.rynek:
				_deco_blok(acc, cx)
		2:
			if not cx.rynek:
				_deco_kam(acc, cx)
		3:
			_deco_shop(acc, cx)
		4:
			_deco_hall(acc, cx)
		6:
			_deco_barn(acc, cx)


static func _deco_blok(acc: BldAcc, cx: BldCtx) -> void:
	var hs := cx.hs
	var cells := cx.cells
	var lo := cx.lo
	var fh := cx.fh
	var off := cx.nrm2 * 0.05
	var ac := _shade(cx.accent_col, cx.shade, cx.seed_a)
	var ac2 := _shade(cx.accent_col, cx.shade * 0.93, cx.seed_a)
	if _bh(hs, 306) < 0.8 and cx.ln >= 2.0:
		var pcol := _plinth_col(cx)
		var poff := cx.nrm2 * 0.02
		acc.w_quad(cx.p0 + poff, cx.p1 + poff, cx.base_y, lo + 0.25, cx.nrm, cx.u0, cx.u0 + float(cells), pcol, pcol, true, false)
	if cx.i != cx.main_i and cx.ln >= 7.0 and cx.ln < 16.0 and _bh(hs, 307 + cx.i) < 0.12:
		var gw := minf(cx.ln - 2.4, 2.4 + 1.2 * _bh(hs, 340))
		var gs := 1.2 + (cx.ln - 2.4 - gw) * _bh(hs, 341 + cx.i)
		_scribble(acc, cx, gs, gs + gw, lo + 0.12, lo + minf(0.34 * fh - 0.08, 0.95), 350 + cx.i * 12)
	match cx.pat:
		0:
			if cells >= 4 and cx.ln >= 12.0:
				var bi := cells / 2
				acc.w_quad(_wp(cx, float(bi)) + off, _wp(cx, float(bi + 1)) + off, cx.base_y, cx.wall_top, cx.nrm, cx.u0 + float(bi), cx.u0 + float(bi + 1), ac, ac2, false, false)
		1:
			if cx.ln >= 8.0:
				for k in cx.nf:
					var y0 := lo + (float(k) + 0.8) * fh
					var y1 := minf(lo + float(k + 1) * fh, cx.wall_top)
					acc.w_quad(cx.p0 + off, cx.p1 + off, y0, y1, cx.nrm, cx.u0, cx.u0 + float(cells), ac, ac, true, false)
		2:
			if cells >= 4:
				acc.w_quad(cx.p0 + off, _wp(cx, 1.0) + off, cx.base_y, cx.wall_top, cx.nrm, cx.u0, cx.u0 + 1.0, ac, ac2, false, false)
				acc.w_quad(_wp(cx, float(cells - 1)) + off, cx.p1 + off, cx.base_y, cx.wall_top, cx.nrm, cx.u0 + float(cells - 1), cx.u0 + float(cells), ac, ac2, false, false)
		3:
			if cells >= 3 and cx.ln >= 9.0:
				var bi := 1 if cells < 7 else cells / 2
				acc.w_quad(_wp(cx, float(bi) + 0.25) + off, _wp(cx, float(bi) + 0.75) + off, cx.base_y, cx.wall_top, cx.nrm, 0.0, 1.0, ac, ac2, true, false)
	if cx.enter:
		if cx.i == cx.door_i:
			_enter_door(acc, cx, cx.door_pos)
	elif cx.budget > 0 and cells >= 4 and cx.ln >= 10.0 and (cx.i == cx.main_i or cx.ln >= 16.0):
		var cnt := mini(mini(cells / 4, 2), cx.budget)
		for k in cnt:
			var ci := (cells * (2 * k + 1)) / (2 * cnt)
			var mid := _wp(cx, float(ci) + 0.5)
			var dcol := _shade(_pick(DOOR_COLS, hs >> (3 + k)), cx.shade, 1.0)
			var doff := cx.nrm2 * 0.07
			acc.w_quad(mid - cx.dir * 0.7 + doff, mid + cx.dir * 0.7 + doff, lo, lo + 2.2, cx.nrm, 0.0, 1.0, dcol, dcol, true, false)
			_door_steps(acc, cx, mid, 0.9)
			var cc := _shade(cx.slab_col, 0.85, 1.0)
			acc.r_box(mid + cx.nrm2 * 0.6, cx.dir, 1.2, 0.6, lo + 2.45, lo + 2.62, cc, CAP_COL)
			cx.budget -= 1
	if cx.balc >= 0 and cx.ln >= 12.0:
		var slab := _shade(cx.slab_col, cx.shade, 1.0)
		var front := slab
		if cx.balc == 1:
			front = IRON_COL
		elif cx.balc == 2:
			front = _shade(_pick(BALC_GLASS, hs >> 4), cx.shade, 1.0)
		elif cx.balc == 3:
			front = _shade(cx.accent_col, cx.shade, 1.0)
		var bi := 1
		while bi < cells - 1:
			var mid := _wp(cx, float(bi) + 0.5)
			for k in range(1, cx.nf):
				var bst := cx.balc
				var bfront := front
				if cx.mixb:
					var mr := _bh(hs, 700 + bi * 7 + k)
					if mr < 0.35:
						bst = 1
						bfront = IRON_COL
					elif mr < 0.55:
						bst = 2
						bfront = _shade(_pick(BALC_GLASS, hs >> (4 + k)), cx.shade, 1.0)
					elif mr < 0.72:
						bst = 5
						bfront = _shade(_pick(BALC_GLASS, hs >> (5 + k)), cx.shade, 1.0)
					elif mr < 0.88:
						bst = 4
						bfront = _shade(Color(0.9, 0.9, 0.88), cx.shade, 1.0)
				_balcony(acc, mid, cx.dir, cx.nrm2, lo + float(k) * fh, 0.95, 1.1, bst, slab, bfront)
			bi += cx.bstep
	if cx.i == cx.main_i and cells >= 3 and cx.nf >= 2:
		if _bh(hs, 75) < 0.45:
			var cnt := 2 + int(_bh(hs, 84) * 4.0)
			for k in cnt:
				var ci := 1 + int(_bh(hs, 90 + k) * float(cells - 2))
				var fl := 1 + int(_bh(hs, 100 + k) * float(cx.nf - 1))
				_ac_unit(acc, _wp(cx, float(ci) + 0.5), cx.dir, cx.nrm2, lo + float(fl) * fh + 0.38)
		if _bh(hs, 77) < 0.4:
			var cnt := 1 + int(_bh(hs, 85) * 3.0)
			for k in cnt:
				var ci := 1 + int(_bh(hs, 110 + k) * float(cells - 2))
				var fl := 1 + int(_bh(hs, 114 + k) * float(cx.nf - 1))
				_dish(acc, _wp(cx, float(ci) + 0.5) + cx.dir * 0.9, cx.nrm2, lo + float(fl) * fh + 1.8, _pick(DISH_COLS, hs >> (2 + k)))
	BuildingVariety.blok_walls(acc, cx)


static func _deco_house(acc: BldAcc, cx: BldCtx) -> void:
	var hs := cx.hs
	var door_wall := cx.door_i if cx.door_i >= 0 else cx.main_i
	if _bh(hs, 302) < 0.85 and cx.ln >= 2.0:
		var pcol := _plinth_col(cx)
		var poff := cx.nrm2 * 0.02
		acc.w_quad(cx.p0 + poff, cx.p1 + poff, cx.base_y, cx.lo + 0.2, cx.nrm, cx.u0, cx.u0 + float(cx.cells), pcol, pcol, true, false)
	if cx.pitched > 0 and cx.ln >= 2.0 and _bh(hs, 303) < 0.6:
		var woff := cx.nrm2 * 0.02
		var wc0 := _shade(cx.wall_col, cx.shade * 0.97, cx.seed_a)
		var wc1 := _shade(cx.wall_col, cx.shade * 0.78, cx.seed_a)
		acc.w_quad(cx.p0 + woff, cx.p1 + woff, cx.wall_top - 0.25, cx.wall_top, cx.nrm, cx.u0, cx.u0 + float(cx.cells), wc0, wc1, true, false)
	if cx.i != door_wall and cx.ln >= 3.0 and _bh(hs, 304) < 0.22:
		_flower_boxes(acc, cx, 0, 0.3, -1.0, -1.0, 320 + cx.i * 6)
	if cx.i == door_wall and cx.ln >= 5.0:
		var t_door := 0.5 + (-1.0 if _bh(hs, 83) < 0.5 else 1.0) * (0.2 + 0.1 * _bh(hs, 86))
		var mid := cx.door_pos if cx.door_i >= 0 else cx.p0 + cx.dir * (cx.ln * t_door)
		if cx.door_i >= 0 or _bh(hs, 87) < 0.85:
			if cx.enter:
				_enter_door(acc, cx, mid)
			else:
				var dcol := _shade(_pick(DOOR_COLS, hs >> 6), cx.shade, 1.0)
				var doff := cx.nrm2 * 0.04
				acc.w_quad(mid - cx.dir * 0.5 + doff, mid + cx.dir * 0.5 + doff, cx.lo, cx.lo + 2.1, cx.nrm, 0.0, 1.0, dcol, dcol, true, false)
				_door_steps(acc, cx, mid, 0.85)
			if cx.door_i < 0:
				acc.doors.append([mid, cx.nrm2])
			var pside := 1.0 if _bh(hs, 305) < 0.5 else -1.0
			for tries in 2:
				var ps := (mid - cx.p0).dot(cx.dir) + 0.78 * pside
				if ps > 0.3 and ps < cx.ln - 0.3 and _window_clear(cx, ps, 0.14):
					var pm := mid + cx.dir * (0.78 * pside) + cx.nrm2 * 0.05
					var plate := Color(0.1, 0.3, 0.62, cx.seed_a)
					var plate_in := Color(0.82, 0.85, 0.9, cx.seed_a)
					acc.w_quad(pm - cx.dir * 0.14, pm + cx.dir * 0.14, cx.lo + 1.5, cx.lo + 1.7, cx.nrm, 0.0, 1.0, plate, plate, true, false)
					var pm2 := pm + cx.nrm2 * 0.01
					for bi in 3:
						var bo := cx.dir * (float(bi - 1) * 0.08)
						acc.w_quad(pm2 + bo - cx.dir * 0.02, pm2 + bo + cx.dir * 0.02, cx.lo + 1.54, cx.lo + 1.66, cx.nrm, 0.0, 1.0, plate_in, plate_in, true, false)
					break
				pside = -pside
			if _bh(hs, 45) < 0.55:
				_porch(acc, cx, mid)
			elif cx.fresh:
				BuildingVariety.entrance(acc, cx, mid)
		if cx.ln >= 7.5 and cx.nf >= 2 and _bh(hs, 68) < 0.3:
			var mb := cx.p0 + cx.dir * (cx.ln * (1.0 - t_door))
			var rail: Color = IRON_COL if _bh(hs, 88) < 0.6 else Color(0.36, 0.24, 0.16)
			_balcony(acc, mb, cx.dir, cx.nrm2, cx.lo + cx.fh, 1.1, 1.0, 1, _shade(cx.slab_col, cx.shade, 1.0), rail)
	if cx.i == (cx.main_i + 2) % cx.n and cx.ln >= 3.0 and _bh(hs, 67) < 0.2:
		var dmid := cx.p0 + cx.dir * (cx.ln * (0.3 + 0.4 * _bh(hs, 89)))
		_dish(acc, dmid, cx.nrm2, cx.wall_top - 0.8, _pick(DISH_COLS, hs >> 5))
	BuildingVariety.house_walls(acc, cx)


static func _deco_kam(acc: BldAcc, cx: BldCtx) -> void:
	var hs := cx.hs
	var lo := cx.lo
	var fh := cx.fh
	var tc := _shade(cx.trim_col, cx.shade, cx.seed_a)
	var off := cx.nrm2 * 0.1
	if cx.nf >= 2:
		acc.w_quad(cx.p0 + off, cx.p1 + off, lo + fh - 0.12, lo + fh + 0.12, cx.nrm, cx.u0, cx.u0 + float(cx.cells), tc, tc, true, false)
	if cx.pitched == 0:
		var o34 := cx.nrm2 * 0.34
		var o22 := cx.nrm2 * 0.22
		acc.w_quad(cx.p0 + o34, cx.p1 + o34, cx.wall_top + 0.3, cx.wall_top + 0.64, cx.nrm, cx.u0, cx.u0 + float(cx.cells), tc, tc, true, false)
		acc.r_flat_quad(cx.p0 + o34, cx.p1 + o34, cx.p1 + o22, cx.p0 + o22, cx.wall_top + 0.64, cx.trim_col)
	else:
		var o25 := cx.nrm2 * 0.25
		acc.w_quad(cx.p0 + o25, cx.p1 + o25, cx.wall_top - 0.35, cx.wall_top, cx.nrm, cx.u0, cx.u0 + float(cx.cells), tc, tc, true, false)
		acc.r_flat_quad(cx.p0 + o25, cx.p1 + o25, cx.p1, cx.p0, cx.wall_top, cx.trim_col)
	if _bh(hs, 54) < 0.55 and cx.ln >= 2.0:
		var gc := _shade(_pick(GF_COLS, hs >> 7), cx.shade, cx.seed_a)
		var goff := cx.nrm2 * 0.04
		acc.w_quad(cx.p0 + goff, cx.p1 + goff, cx.base_y, lo + cx.fh * 0.97, cx.nrm, cx.u0, cx.u0 + float(cx.cells), gc, gc, false, false)
	if cx.balc >= 0 and cx.i == cx.main_i and cx.cells >= 3 and cx.nf >= 3:
		var slab := _shade(cx.slab_col, cx.shade, 1.0)
		var ci := cx.cells / 2
		_balcony(acc, _wp(cx, float(ci) + 0.5), cx.dir, cx.nrm2, lo + fh, 0.9, 0.7, 1, slab, IRON_COL)
		if cx.cells >= 6 and _bh(hs, 82) < 0.5:
			_balcony(acc, _wp(cx, float(ci) + 2.5), cx.dir, cx.nrm2, lo + fh, 0.9, 0.7, 1, slab, IRON_COL)
	if cx.nf >= 2 and cx.ln >= 4.0 and _bh(hs, 308) < 0.2:
		var av0 := -1.0
		var av1 := -1.0
		if cx.balc >= 0 and cx.i == cx.main_i:
			av0 = cx.ln * (float(cx.cells / 2) + 0.5) / float(cx.cells)
			av1 = av0 + cx.ln * 2.0 / float(cx.cells)
		_flower_boxes(acc, cx, 1, 0.26, av0, av1, 380 + cx.i * 6)
	if cx.rise > 0.5 and cx.ln >= 3.0 and _bh(hs, 309) < 0.6 and (cx.pitched == 2 or absf(cx.dir.dot(cx.eave_ax)) > 0.9):
		var gcol := _shade(_pick(GUTTER_COLS, hs >> 11), cx.shade, 1.0)
		var ext := 0.4 if cx.pitched == 2 else 0.0
		var yo := cx.wall_top - 0.4 * cx.rise / cx.roof_hw
		acc.r_box((cx.p0 + cx.p1) * 0.5 + cx.nrm2 * 0.43, cx.dir, cx.ln * 0.5 + ext, 0.045, yo - 0.12, yo + 0.03, gcol, gcol)
		if cx.pipes < 2 and cx.ln >= 5.0 and _bh(hs, 312 + cx.i) < 0.5:
			cx.pipes += 1
			var sgn := 1.0 if _bh(hs, 316 + cx.i) < 0.5 else -1.0
			_downpipe(acc, (cx.p0 + cx.p1) * 0.5 + cx.dir * sgn * (cx.ln * 0.5 - 0.2), cx.nrm2, lo, yo, 0.43, gcol)
	BuildingVariety.shop_shutter(acc, cx)


static func _deco_shop(acc: BldAcc, cx: BldCtx) -> void:
	if cx.i != cx.main_i:
		return
	var hs := cx.hs
	var lo := cx.lo
	var fh := cx.fh
	var sc := _shade(cx.sign_col, cx.shade, cx.seed_a)
	var m0 := 0.3 + cx.ln * 0.2 * _bh(hs, 52)
	var m1 := 0.3 + cx.ln * 0.2 * _bh(hs, 82)
	var y0 := lo + fh * (0.72 + 0.08 * _bh(hs, 51))
	var y1 := y0 + fh * (0.18 + 0.09 * _bh(hs, 91))
	var off := cx.nrm2 * 0.1
	var a := cx.p0 + cx.dir * m0 + off
	var b := cx.p1 - cx.dir * m1 + off
	acc.w_quad(a, b, y0, y1, cx.nrm, cx.u0, cx.u0 + float(cx.cells), sc, sc, true, false)
	if a.distance_to(b) > 2.0:
		var lc := Color(0.15, 0.15, 0.16) if cx.sign_col.v > 0.6 else Color(0.92, 0.9, 0.84)
		lc = _shade(lc, cx.shade, 1.0)
		var loff := cx.nrm2 * 0.12
		var pad := (y1 - y0) * 0.24
		acc.w_quad(a + cx.dir * 0.35 + loff, b - cx.dir * 0.35 + loff, y0 + pad, y1 - pad, cx.nrm, cx.u0, cx.u0 + float(cx.cells), lc, lc, true, false)
	var span := minf(cx.ln - 1.2, 9.0)
	if span >= 2.4 and _bh(hs, 71) < 0.65:
		var cnt := clampi(roundi(span), 2, 9)
		var step := span / float(cnt)
		var start := cx.ln * 0.5 - span * 0.5
		var c1: Color = _pick(AWNING_COLS, hs >> 8)
		var c2 := AWNING_LIGHT if _bh(hs, 73) < 0.55 else c1
		var yt := lo + fh * 0.7
		var yb := lo + fh * 0.52
		for k in cnt:
			var col := _shade(c1 if k % 2 == 0 else c2, cx.shade, 1.0)
			var a0 := cx.p0 + cx.dir * (start + float(k) * step)
			var a1 := cx.p0 + cx.dir * (start + float(k + 1) * step)
			var f0 := a0 + cx.nrm2
			var f1 := a1 + cx.nrm2
			acc.r_pitch_tri(_v3(a0, yt), _v3(a1, yt), _v3(f1, yb), col, cx.dir, cx.nrm2)
			acc.r_pitch_tri(_v3(a0, yt), _v3(f1, yb), _v3(f0, yb), col, cx.dir, cx.nrm2)
			acc.r_side(f0, f1, yb - 0.22, yb, cx.nrm, col)
	BuildingVariety.shop_shutter(acc, cx)


static func _deco_hall(acc: BldAcc, cx: BldCtx) -> void:
	var hs := cx.hs
	var off := cx.nrm2 * 0.05
	if cx.i != cx.main_i and cx.ln >= 10.0 and _bh(hs, 310 + cx.i) < 0.16:
		var gw := minf(cx.ln - 2.4, 3.0 + 2.0 * _bh(hs, 342))
		var gs := 1.2 + (cx.ln - 2.4 - gw) * _bh(hs, 343 + cx.i)
		_scribble(acc, cx, gs, gs + gw, cx.lo + 0.15, cx.lo + cx.fh * 0.5, 480 + cx.i * 12)
	if _bh(hs, 79) < 0.4:
		var bc := _shade(_pick(HALL_BANDS, hs >> 9), cx.shade, cx.seed_a)
		var by := cx.wall_top - 0.3
		acc.w_quad(cx.p0 + off, cx.p1 + off, by - 0.9, by, cx.nrm, cx.u0, cx.u0 + float(cx.cells), bc, bc, true, false)
	if cx.i == cx.main_i and cx.ln >= 9.0 and _bh(hs, 78) < 0.6:
		var cnt := clampi(int(cx.ln / 7.0), 1, 4)
		var dc := _shade(_pick(DOCK_COLS, hs >> 10), cx.shade, 1.0)
		var half := minf(1.6, cx.ln / float(cnt) * 0.3)
		var top := minf(cx.lo + 3.2, cx.wall_top - 0.5)
		var doff := cx.nrm2 * 0.06
		for k in cnt:
			var mid := cx.p0 + cx.dir * (cx.ln * (float(k) + 0.5) / float(cnt))
			acc.w_quad(mid - cx.dir * half + doff, mid + cx.dir * half + doff, cx.lo, top, cx.nrm, 0.0, 1.0, dc, dc, true, false)


static func _deco_barn(acc: BldAcc, cx: BldCtx) -> void:
	if cx.i != cx.short_i or cx.ln < 4.0 or _bh(cx.hs, 80) > 0.75:
		return
	var half := minf(1.6, cx.ln * 0.3)
	var top := minf(cx.lo + 3.3, cx.wall_top - 0.5)
	var mid := (cx.p0 + cx.p1) * 0.5
	var gc := _shade(Color(0.2, 0.14, 0.1) if _bh(cx.hs, 81) < 0.7 else Color(0.34, 0.12, 0.09), cx.shade, 1.0)
	var off := cx.nrm2 * 0.05
	if cx.fresh:
		BuildingVariety.panel(acc, mid - cx.dir * half + off, mid + cx.dir * half + off, cx.lo, top, cx.nrm, gc.lightened(0.15), 4)
	else:
		acc.w_quad(mid - cx.dir * half + off, mid + cx.dir * half + off, cx.lo, top, cx.nrm, 0.0, 1.0, gc, gc, true, false)


static func _downpipe(acc: BldAcc, wall_pt: Vector2, out: Vector2, y0: float, yo: float, gout: float, col: Color) -> void:
	var perp := Vector2(-out.y, out.x)
	acc.r_box(wall_pt + out * 0.07, perp, 0.04, 0.04, y0 + 0.18, yo - 0.08, col, col)
	acc.r_box(wall_pt + out * (gout * 0.5), out, gout * 0.5, 0.035, yo - 0.16, yo - 0.08, col, col)
	acc.r_box(wall_pt + out * 0.15, out, 0.1, 0.04, y0, y0 + 0.2, col, col)


static func _plinth_col(cx: BldCtx) -> Color:
	var base := cx.wall_col
	if _bh(cx.hs, 313) < 0.5:
		base = base.lerp(Color(0.4, 0.39, 0.38), 0.55)
	return _shade(base, cx.shade * 0.66, cx.seed_a)


static func _window_clear(cx: BldCtx, s: float, half: float) -> bool:
	var cell := cx.ln / float(cx.cells)
	var c := (floorf(s / cell) + 0.5) * cell
	return absf(s - c) - half > cell * 0.28


static func _flower_boxes(acc: BldAcc, cx: BldCtx, floor_min: int, sill: float, av0: float, av1: float, salt: int) -> void:
	var cnt := mini(2, cx.cells)
	var prev_c := -1
	var prev_f := -1
	var cw := cx.ln / float(cx.cells)
	for k in cnt:
		var ci := clampi(int(_bh(cx.hs, salt + k) * float(cx.cells)), 0, cx.cells - 1)
		var fl := mini(floor_min + int(_bh(cx.hs, salt + 2 + k) * float(cx.nf - floor_min)), cx.nf - 1)
		if ci == prev_c and fl == prev_f:
			continue
		prev_c = ci
		prev_f = fl
		var along := cw * (float(ci) + 0.5)
		if av0 >= 0.0 and along > av0 - 1.2 and along < av1 + 1.2:
			continue
		var mid := cx.p0 + cx.dir * along
		var hx := minf(cw * 0.2, 0.62)
		var ys := cx.lo + (float(fl) + sill) * cx.fh
		var col := _shade(Color(0.36, 0.23, 0.15) if _bh(cx.hs, salt + 4) < 0.6 else Color(0.86, 0.85, 0.8), cx.shade, 1.0)
		var green := Color(0.2, 0.34, 0.15)
		acc.r_box(mid + cx.nrm2 * 0.14, cx.dir, hx, 0.13, ys - 0.2, ys + 0.06, col, green)
		for j in 3:
			var fc: Color = _pick(FLOWER_COLS, cx.hs >> (3 + j + k))
			var fp := mid + cx.nrm2 * 0.14 + cx.dir * ((float(j) - 1.0) * hx * 0.62)
			var fa := cx.dir * 0.09
			var fb := cx.nrm2 * 0.09
			acc.r_flat_quad(fp - fa - fb, fp + fa - fb, fp + fa + fb, fp - fa + fb, ys + 0.09, fc)


static func _scribble(acc: BldAcc, cx: BldCtx, s0: float, s1: float, y0: float, y1: float, salt: int) -> void:
	var base: Color = _pick(GRAF_COLS, cx.hs >> 5)
	var alt: Color = _pick(GRAF_COLS, cx.hs >> 8)
	var segs := 5
	var prev := Vector2(s0, lerpf(y0, y1, _bh(cx.hs, salt)))
	for j in segs:
		var nx := Vector2(lerpf(s0, s1, float(j + 1) / float(segs)), lerpf(y0, y1, _bh(cx.hs, salt + 1 + j)))
		for pass_i in 2:
			var col: Color = base if pass_i == 0 else alt
			var th := 0.075 if pass_i == 0 else 0.03
			var off := cx.nrm2 * (0.06 + 0.01 * float(pass_i))
			var a := cx.p0 + cx.dir * prev.x + off
			var b := cx.p0 + cx.dir * nx.x + off
			var c4 := Color(col.r * cx.shade, col.g * cx.shade, col.b * cx.shade, cx.seed_a)
			var va := Vector3(a.x, prev.y - th, a.y)
			var vb := Vector3(b.x, nx.y - th, b.y)
			var vc := Vector3(b.x, nx.y + th, b.y)
			var vd := Vector3(a.x, prev.y + th, a.y)
			var ua := cx.u0 + prev.x * float(cx.cells) / cx.ln
			var ub := cx.u0 + nx.x * float(cx.cells) / cx.ln
			acc.w_vert(va, cx.nrm, ua, c4, true)
			acc.w_vert(vb, cx.nrm, ub, c4, true)
			acc.w_vert(vc, cx.nrm, ub, c4, true)
			acc.w_vert(va, cx.nrm, ua, c4, true)
			acc.w_vert(vc, cx.nrm, ub, c4, true)
			acc.w_vert(vd, cx.nrm, ua, c4, true)
		prev = nx


static func _balcony(acc: BldAcc, mid: Vector2, dir: Vector2, out: Vector2, y: float, half_w: float, depth: float, style: int, slab: Color, front: Color) -> void:
	var nrm := Vector3(out.x, 0.0, out.y)
	var nl := Vector3(-dir.x, 0.0, -dir.y)
	var nr := Vector3(dir.x, 0.0, dir.y)
	var a0 := mid - dir * half_w
	var a1 := mid + dir * half_w
	var f2 := a0 + out * depth
	var f3 := a1 + out * depth
	acc.r_flat_quad(a0, a1, f3, f2, y, slab)
	acc.r_side(f2, f3, y - 0.14, y + 0.04, nrm, slab)
	match style:
		1:
			acc.r_side(f2, f3, y + 0.88, y + 0.98, nrm, front)
			acc.r_side(f2, f3, y + 0.38, y + 0.44, nrm, front)
			acc.r_side(a0, f2, y + 0.88, y + 0.98, nl, front)
			acc.r_side(a1, f3, y + 0.88, y + 0.98, nr, front)
		2, 3:
			acc.r_side(f2, f3, y + 0.04, y + 0.95, nrm, front)
			acc.r_side(a0, f2, y + 0.04, y + 0.95, nl, front)
			acc.r_side(a1, f3, y + 0.04, y + 0.95, nr, front)
		4:
			acc.r_side(f2, f3, y + 0.9, y + 0.98, nrm, front)
			acc.r_side(a0, f2, y + 0.9, y + 0.98, nl, front)
			acc.r_side(a1, f3, y + 0.9, y + 0.98, nr, front)
			acc.r_side(f2, f3, y + 0.08, y + 0.14, nrm, front)
			acc.r_side(f2, f3, y + 0.46, y + 0.5, nrm, front)
		5:
			acc.r_side(f2, f3, y + 0.04, y + 1.95, nrm, front)
			acc.r_side(a0, f2, y + 0.04, y + 1.95, nl, front)
			acc.r_side(a1, f3, y + 0.04, y + 1.95, nr, front)
		_:
			acc.r_side(f2, f3, y + 0.04, y + 0.85, nrm, front)


static func _enter_door(acc: BldAcc, cx: BldCtx, mid: Vector2) -> void:
	var dark := _shade(Color(0.1, 0.09, 0.09), cx.shade, 1.0)
	var doff := cx.nrm2 * 0.03
	acc.w_quad(mid - cx.dir * 0.5 + doff, mid + cx.dir * 0.5 + doff, cx.lo, cx.lo + 2.1, cx.nrm, 0.0, 1.0, dark, dark, true, false)
	_door_steps(acc, cx, mid, 0.85)


static func _door_steps(acc: BldAcc, cx: BldCtx, mid: Vector2, half: float) -> void:
	var fl := cx.lo
	var out := cx.nrm2
	if fl - acc.ground(mid + out * 0.5) <= GroundFit.STEP_MIN:
		return
	var side := Color(0.56, 0.55, 0.53)
	var top := Color(0.66, 0.65, 0.62)
	var dist := 0.0
	for i in 26:
		var depth := 0.55 if i == 0 else 0.3
		var c := mid + out * (dist + depth * 0.5)
		var tip := mid + out * (dist + depth)
		var perp := cx.dir * half
		var y_top := fl - float(i) * GroundFit.STEP_RISE
		var g_mid := acc.ground(c)
		if y_top <= g_mid + 0.05:
			break
		var g_low := minf(g_mid, minf(acc.ground(tip + perp), acc.ground(tip - perp)))
		acc.r_box_solid(c, cx.dir, half, depth * 0.5, g_low - 0.15, y_top, side, top)
		dist += depth


static func _porch(acc: BldAcc, cx: BldCtx, mid: Vector2) -> void:
	var dir := cx.dir
	var out := cx.nrm2
	var lo := cx.lo
	var post := Color(0.88, 0.87, 0.84)
	var pb := minf(lo - 0.3, minf(acc.ground(mid + out * 0.9 + dir * 0.8), acc.ground(mid + out * 0.9 - dir * 0.8)) - 0.1)
	acc.r_box(mid + out * 0.45, dir, 0.8, 0.45, pb, lo + 0.22, _shade(CAP_COL, 0.9, 1.0), CAP_COL)
	if _bh(cx.hs, 57) < 0.5:
		acc.r_box(mid + out * 0.6, dir, 1.1, 0.6, lo + 2.45, lo + 2.6, _shade(cx.roof_col, 0.85, 1.0), cx.roof_col)
	else:
		var w0 := mid - dir * 1.1
		var w1 := mid + dir * 1.1
		var f0 := w0 + out * 1.15
		var f1 := w1 + out * 1.15
		var rfp := mid + out * 1.15
		var ey := lo + 2.4
		var ry := lo + 3.0
		acc.r_pitch_tri(_v3(w0, ey), _v3(f0, ey), _v3(rfp, ry), cx.roof_col, dir, out)
		acc.r_pitch_tri(_v3(w0, ey), _v3(rfp, ry), _v3(mid, ry), cx.roof_col, dir, out)
		acc.r_pitch_tri(_v3(w1, ey), _v3(f1, ey), _v3(rfp, ry), cx.roof_col, dir, out)
		acc.r_pitch_tri(_v3(w1, ey), _v3(rfp, ry), _v3(mid, ry), cx.roof_col, dir, out)
		acc.r_pitch_tri(_v3(f0, ey), _v3(f1, ey), _v3(rfp, ry), post, dir, out)
	for si in 2:
		var sg := 1.0 if si == 0 else -1.0
		acc.r_box(mid + dir * (0.98 * sg) + out * 1.0, dir, 0.06, 0.06, lo, lo + 2.45, post, post)


static func _ac_unit(acc: BldAcc, p: Vector2, dir: Vector2, out: Vector2, y: float) -> void:
	acc.r_box(p + out * 0.2, dir, 0.4, 0.2, y, y + 0.5, AC_COL.darkened(0.08), AC_COL)


static func _dish(acc: BldAcc, p: Vector2, out: Vector2, y: float, col: Color) -> void:
	var nrm := Vector3(out.x, 0.45, out.y).normalized()
	var ax := Vector3(-out.y, 0.0, out.x)
	var up := nrm.cross(ax).normalized()
	var ctr := _v3(p + out * 0.32, y)
	var tip := ctr - nrm * 0.1
	var uv := Vector2(0.5, 0.5)
	for k in 8:
		var t0 := float(k) * TAU / 8.0
		var t1 := float(k + 1) * TAU / 8.0
		acc.r_vert(tip, nrm, uv, col)
		acc.r_vert(ctr + (ax * cos(t0) + up * sin(t0)) * 0.32, nrm, uv, col)
		acc.r_vert(ctr + (ax * cos(t1) + up * sin(t1)) * 0.32, nrm, uv, col)
	acc.r_box(p + out * 0.16, out, 0.16, 0.03, y - 0.04, y + 0.04, IRON_COL, IRON_COL)


static func _antenna(acc: BldAcc, c: Vector2, ax: Vector2, y: float, hh: float, col: Color) -> void:
	acc.r_box(c, ax, 0.03, 0.03, y, y + hh, col, col)
	if hh < 5.0:
		for k in 2:
			var by := y + hh - 0.3 - float(k) * 0.5
			acc.r_box(c, ax, 0.6 - 0.15 * float(k), 0.015, by, by + 0.03, col, col)


static func _blok_roof(acc: BldAcc, cx: BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	var hs := cx.hs
	if _bh(hs, 76) < 0.5:
		var cnt := 1 + (1 if _bh(hs, 88) < 0.3 else 0)
		for k in cnt:
			var c := cen + ux * (hl * 0.6 * (_bh(hs, 120 + k) * 2.0 - 1.0)) + wx * (hw * 0.5 * (_bh(hs, 122 + k) * 2.0 - 1.0))
			var tall := _bh(hs, 124 + k) > 0.75
			if cx.reserve_roof(c, Vector2(0.03 if tall else 0.6, 0.03)):
				_antenna(acc, c, ux, cx.wall_top, 5.5 if tall else 2.6, IRON_COL if tall else Color(0.62, 0.64, 0.66))
	_roof_telecom(acc, cx, cen, ux, wx, hl, hw)
	BuildingVariety.blok_roof(acc, cx, cen, ux, wx, hl, hw)


static func _roof_telecom(acc: BldAcc, cx: BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	var hs := cx.hs
	if hl < 4.0 or hw < 3.0 or _bh(hs, 141) >= 0.3:
		return
	var c := cen + ux * (hl * 0.5 * (_bh(hs, 142) * 2.0 - 1.0)) + wx * (hw * 0.3 * (_bh(hs, 143) * 2.0 - 1.0))
	if not cx.reserve_roof(c, Vector2(1.3, 1.3)):
		return
	var y := cx.wall_top
	var count := 3 + int(_bh(hs, 144) * 4.0)
	var turn := _bh(hs, 145) * TAU
	var panel_col := Color(0.86, 0.88, 0.88)
	acc.r_box(c, ux, 0.7, 0.7, y, y + 0.12, CAP_COL, CAP_COL)
	acc.r_box(c, ux, 0.05, 0.05, y + 0.12, y + 3.4, IRON_COL, IRON_COL)
	for k in count:
		var d := ux.rotated(turn + TAU * float(k) / float(count))
		var tangent := d.orthogonal()
		acc.r_box(c + d * 0.25, d, 0.22, 0.015, y + 2.9, y + 2.94, IRON_COL, IRON_COL)
		acc.r_box(c + d * 0.5, tangent, 0.15, 0.03, y + 1.7, y + 3.1, panel_col, panel_col)
	var dd := ux.rotated(turn + PI / float(count))
	acc.r_box(c + dd * 0.5, dd.orthogonal(), 0.3, 0.04, y + 0.7, y + 1.3, panel_col, panel_col)
	acc.r_box(c + dd * 0.25, dd, 0.25, 0.015, y + 1.0, y + 1.04, IRON_COL, IRON_COL)


static func _shop_roof(acc: BldAcc, cx: BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	var hs := cx.hs
	if hl < 3.0 or hw < 2.0 or _bh(hs, 74) >= 0.35:
		return
	var cnt := 1 + (1 if _bh(hs, 126) < 0.4 else 0)
	for k in cnt:
		var c := cen + ux * (hl * 0.5 * (_bh(hs, 127 + k) * 2.0 - 1.0)) + wx * (hw * 0.4 * (_bh(hs, 129 + k) * 2.0 - 1.0))
		if cx.reserve_roof(c, Vector2(0.6, 0.45)):
			acc.r_box(c, ux, 0.6, 0.45, cx.wall_top, cx.wall_top + 0.8, AC_COL.darkened(0.08), AC_COL.darkened(0.3))


static func _hall_roof(acc: BldAcc, cx: BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	var hs := cx.hs
	if hl >= 5.0 and hw >= 3.0 and _bh(hs, 55) < 0.5:
		var cnt := clampi(int(hl * 0.4), 2, 5)
		var pitch := hl * 1.4 / float(cnt)
		var side := _shade(Color(0.84, 0.85, 0.84), 1.0, 1.0)
		for k in cnt:
			var c := cen + ux * (-hl * 0.7 + (float(k) + 0.5) * pitch)
			var half_size := Vector2(minf(1.1, pitch * 0.35), minf(0.9, hw * 0.25))
			if cx.reserve_roof(c, half_size):
				acc.r_box(c, ux, half_size.x, half_size.y, cx.wall_top, cx.wall_top + 0.25, side, SKY_COL)
	var vc := int(_bh(hs, 92) * 3.0)
	for k in vc:
		var c := cen + ux * (hl * 0.7 * (_bh(hs, 131 + k) * 2.0 - 1.0)) + wx * (hw * 0.6 * (_bh(hs, 134 + k) * 2.0 - 1.0))
		if cx.reserve_roof(c, Vector2(0.22, 0.22)):
			acc.r_box(c, ux, 0.22, 0.22, cx.wall_top, cx.wall_top + 0.6 + 0.5 * _bh(hs, 137 + k), Color(0.6, 0.62, 0.64), Color(0.45, 0.46, 0.48))


static func _house_roof_extras(acc: BldAcc, cx: BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float, ridge: float, rvar: int, gablet: bool, ov: float) -> void:
	var hs := cx.hs
	var eaves := cx.wall_top
	if rvar == 5 or ridge - eaves < 0.8:
		return
	var gable_like := cx.pitched == 1 and rvar == 0
	if not gablet and rvar == 0 and hw >= 3.4 and ridge - eaves >= 1.6 and _bh(hs, 44) < 0.25:
		var hl2 := hw + hl * 0.7 if gable_like else hl
		_add_dormers(acc, cx, cen, ux, wx, hl2, hw, eaves, ridge)
	if gable_like or rvar == 3:
		if _bh(hs, 69) < 0.6:
			var gc: Color = _pick(GUTTER_COLS, hs >> 11)
			var slope := (ridge - eaves) / hw
			var yo := eaves - ov * slope
			for si in 2:
				var sg := 1.0 if si == 0 else -1.0
				acc.r_box(cen + wx * sg * (hw + ov + 0.03), ux, hl + ov, 0.045, yo - 0.12, yo + 0.03, gc, gc)
			var sx := 1.0 if _bh(hs, 300) < 0.5 else -1.0
			var pcnt := 1 + (1 if _bh(hs, 301) < 0.5 else 0)
			for pi in pcnt:
				var sg := 1.0 if pi == 0 else -1.0
				_downpipe(acc, cen + wx * sg * hw + ux * sx * sg * (hl - 0.15), wx * sg, cx.lo, yo, ov + 0.03, gc)


static func _solar_on_roof(acc: BldAcc, cx: BldCtx, start: int, end: int, flat: bool) -> void:
	var faces: Array[int] = []
	for i in range(start, end, 3):
		var normal := acc.rn[i]
		if normal.y <= 0.01:
			continue
		var facing := Vector2(normal.x, normal.z).normalized()
		if not flat and facing.y < 0.5:
			continue
		faces.append(i)
	var tried: Array[Vector4] = []
	var souths: Array[float] = []
	for i in faces:
		var n := acc.rn[i]
		var plane := Vector4(n.x, n.y, n.z, n.dot(acc.rv[i]))
		var seen := false
		for old: Vector4 in tried:
			if old.is_equal_approx(plane):
				seen = true
				break
		if seen:
			continue
		tried.append(plane)
		souths.append(1.0 if flat else Vector2(n.x, n.z).normalized().y)
	var order: Array[int] = []
	for k in tried.size():
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool:
		if absf(souths[a] - souths[b]) > 0.000001:
			return souths[a] > souths[b]
		return a < b)
	for k in order:
		if _solar_on_plane(acc, cx, faces, tried[k], flat):
			return


static func _solar_on_plane(acc: BldAcc, cx: BldCtx, faces: Array[int], plane: Vector4, flat: bool) -> bool:
	var n := Vector3(plane.x, plane.y, plane.z)
	var down := Vector2.DOWN if flat else Vector2(n.x, n.z).normalized()
	var across := Vector2(down.y, -down.x)
	var tiles: Array[PackedVector2Array] = []
	var bounds := Rect2()
	for i in faces:
		if not acc.rn[i].is_equal_approx(n) or absf(n.dot(acc.rv[i]) - plane.w) > 0.001:
			continue
		var tri := PackedVector2Array()
		for k in 3:
			var v := acc.rv[i + k]
			var p := Vector2(v.x, v.z) - cx.roof_center
			var local := Vector2(p.dot(across), p.dot(down))
			bounds = Rect2(local, Vector2.ZERO) if tiles.is_empty() and k == 0 else bounds.expand(local)
			tri.append(local)
		tiles.append(tri)
	var inner := bounds.grow(-0.55)
	if inner.size.x < 1.12 or inner.size.y < 0.82:
		return false
	var slope := tan(deg_to_rad(30.0)) if flat else Vector2(n.x, n.z).length() / n.y
	var desired := minf(inner.size.x * 0.5 - 0.06, 1.2 + 1.4 * _bh(cx.hs, 66))
	for half: float in [desired, 0.5]:
		var depth := minf(0.85, inner.size.y * 0.5 - 0.06)
		var frame := Vector2(half + 0.06, depth + 0.06)
		var room := Rect2(inner.position + frame, inner.size - frame * 2.0)
		for fy: float in [0.65, 0.9, 0.35, 0.0, 1.0]:
			for fx: float in [0.5, 0.25, 0.75, 0.0, 1.0]:
				var p := room.position + room.size * Vector2(fx, fy)
				var a := p - frame
				var b := p + frame
				var outline := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
				var covered := 0.0
				for tile: PackedVector2Array in tiles:
					for clipped: PackedVector2Array in Geometry2D.intersect_polygons(outline, tile):
						covered += absf(_area2(clipped)) * 0.5
				if covered < (b.x - a.x) * (b.y - a.y) - 0.0001:
					continue
				var world := cx.roof_center + across * p.x + down * p.y
				var reserved := Vector2(
					absf(across.dot(cx.roof_x)) * frame.x + absf(down.dot(cx.roof_x)) * frame.y,
					absf(across.dot(cx.roof_z)) * frame.x + absf(down.dot(cx.roof_z)) * frame.y)
				if not cx.reserve_roof(world, reserved, 0.4):
					continue
				var y := (plane.w - n.x * world.x - n.z * world.y) / n.y
				_emit_solar(acc, world, across, down, 1.0, slope, y + (depth * slope if flat else 0.0), 0.0, half, -depth, depth)
				if flat:
					for side: float in [-1.0, 1.0]:
						var foot := world + across * (side * half * 0.8) - down * (depth * 0.8)
						acc.r_box(foot, across, 0.035, 0.035, y, y + 1.8 * depth * slope + 0.05, IRON_COL, IRON_COL)
				return true
	return false


static func _emit_solar(acc: BldAcc, cen: Vector2, ux: Vector2, wx: Vector2, sg: float, slope: float, ridge: float, xo: float, half: float, z0: float, z1: float) -> void:
	_slope_quad(acc, cen, ux, wx, sg, slope, ridge, xo - half - 0.06, xo + half + 0.06, z0 - 0.06, z1 + 0.06, 0.05, SOLAR_FRAME)
	var mods := clampi(roundi(half * 2.0 / 1.15), 1, 4)
	var mw := half * 2.0 / float(mods)
	for k in mods:
		var xa := xo - half + float(k) * mw + 0.04
		_slope_quad(acc, cen, ux, wx, sg, slope, ridge, xa, xa + mw - 0.08, z0, z1, 0.08, SOLAR_COL)


static func _slope_quad(acc: BldAcc, cen: Vector2, ux: Vector2, wx: Vector2, sg: float, slope: float, ridge: float, x0: float, x1: float, z0: float, z1: float, lift: float, col: Color) -> void:
	var a := _pt(cen, ux, wx, x0, sg * z0, ridge - z0 * slope + lift)
	var b := _pt(cen, ux, wx, x1, sg * z0, ridge - z0 * slope + lift)
	var c := _pt(cen, ux, wx, x1, sg * z1, ridge - z1 * slope + lift)
	var d := _pt(cen, ux, wx, x0, sg * z1, ridge - z1 * slope + lift)
	acc.r_pitch_tri(a, b, c, col, ux, wx)
	acc.r_pitch_tri(a, c, d, col, ux, wx)


static func _gablet(acc: BldAcc, cx: BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float, eaves: float, ridge: float) -> void:
	var hs := cx.hs
	var s := 1.0 if _bh(hs, 58) < 0.5 else -1.0
	var bw := minf(1.3 + 0.5 * _bh(hs, 59), (hl - 0.8) * 0.8)
	var offx := (hl - bw - 0.6) * (_bh(hs, 60) - 0.5) * 1.4
	var ry := ridge - 0.45
	if ry - eaves < 0.8:
		return
	var slope := (ridge - eaves) / hw
	var z_in := (ridge - ry) / slope
	var zo := hw + 1.0
	if not cx.reserve_roof(cen + ux * offx + wx * (s * (z_in + zo) * 0.5), Vector2(bw, (zo - z_in) * 0.5)):
		return
	var wc := _shade(cx.wall_col, 0.95, cx.seed_a)
	var out := wx * s
	var out3 := Vector3(out.x, 0.0, out.y)
	var fa := cen + ux * (offx - bw) + out * zo
	var fb := cen + ux * (offx + bw) + out * zo
	var uh := bw / 3.0
	acc.w_quad(fa, fb, cx.base_y, eaves, out3, 0.5 - uh, 0.5 + uh, wc, wc, false, true)
	for ti in 2:
		var t := 1.0 if ti == 0 else -1.0
		var pa := cen + ux * (offx + t * bw) + out * hw
		var pb := cen + ux * (offx + t * bw) + out * zo
		acc.w_quad(pa, pb, cx.base_y, eaves, Vector3(ux.x, 0.0, ux.y) * t, 0.0, 1.0, wc, wc, true, true)
		var e0 := _pt(cen, ux, wx, offx + t * bw, s * z_in, eaves)
		var e1 := _pt(cen, ux, wx, offx + t * bw, s * zo, eaves)
		var r1 := _pt(cen, ux, wx, offx, s * zo, ry)
		var r0 := _pt(cen, ux, wx, offx, s * z_in, ry)
		acc.r_pitch_tri(e0, e1, r1, cx.roof_col, ux, wx)
		acc.r_pitch_tri(e0, r1, r0, cx.roof_col, ux, wx)
	acc.w_tri(_v3(fa, eaves), _v3(fb, eaves), _pt(cen, ux, wx, offx, s * zo, ry), out3, 0.0, 1.0, 0.5, wc, false)


static func _roof_shed(acc: BldAcc, q: Array[Vector2], eaves: float, ridge: float, hs: int, roof_col: Color, wall_col: Color, seed_a: float) -> void:
	var c := (q[0] + q[1] + q[2] + q[3]) * 0.25
	var ux := (q[1] - q[0] + q[2] - q[3]).normalized()
	var wx := (q[3] - q[0] + q[2] - q[1]).normalized()
	var hl := ((q[1] - q[0]).length() + (q[2] - q[3]).length()) * 0.25
	var hw := ((q[3] - q[0]).length() + (q[2] - q[1]).length()) * 0.25
	var s := 1.0 if _bh(hs, 43) < 0.5 else -1.0
	var ov := 0.35
	var slope := (ridge - eaves) / (2.0 * hw)
	var yl := eaves - ov * slope
	var yh := ridge + ov * slope
	var a := _pt(c, ux, wx, -hl - ov, -s * (hw + ov), yl)
	var b := _pt(c, ux, wx, hl + ov, -s * (hw + ov), yl)
	var d := _pt(c, ux, wx, hl + ov, s * (hw + ov), yh)
	var e := _pt(c, ux, wx, -hl - ov, s * (hw + ov), yh)
	acc.r_pitch_tri(a, b, d, roof_col, ux, wx)
	acc.r_pitch_tri(a, d, e, roof_col, ux, wx)
	var out := wx * s
	var cg := _shade(wall_col, 0.92, seed_a)
	acc.w_quad(c - ux * hl + out * hw, c + ux * hl + out * hw, eaves, ridge, Vector3(out.x, 0.0, out.y), 0.0, 1.0, cg, cg, true, false)
	var nx := Vector3(ux.x, 0.0, ux.y)
	for si in 2:
		var sg := 1.0 if si == 0 else -1.0
		var ec := c + ux * (hl * sg)
		acc.w_tri(_v3(ec - out * hw, eaves), _v3(ec + out * hw, eaves), _v3(ec + out * hw, ridge), nx * sg, 0.0, 1.0, 1.0, cg, false)


static func _roof_halfhip(acc: BldAcc, q: Array[Vector2], eaves: float, ridge: float, ov: float, roof_col: Color, wall_col: Color, seed_a: float) -> void:
	var c := (q[0] + q[1] + q[2] + q[3]) * 0.25
	var ux := (q[1] - q[0] + q[2] - q[3]).normalized()
	var wx := (q[3] - q[0] + q[2] - q[1]).normalized()
	var hl := ((q[1] - q[0]).length() + (q[2] - q[3]).length()) * 0.25
	var hw := ((q[3] - q[0]).length() + (q[2] - q[1]).length()) * 0.25
	var slope := (ridge - eaves) / hw
	var yo := eaves - ov * slope
	var yk := eaves + (ridge - eaves) * 0.6
	var zk := hw * 0.4
	var d := hw * 0.55
	var zo := hw + ov
	for si in 2:
		var s := 1.0 if si == 0 else -1.0
		var a0 := _pt(c, ux, wx, -hl, s * zo, yo)
		var a1 := _pt(c, ux, wx, hl, s * zo, yo)
		var p1 := _pt(c, ux, wx, hl, s * zk, yk)
		var r1 := _pt(c, ux, wx, hl - d, 0.0, ridge)
		var r0 := _pt(c, ux, wx, -hl + d, 0.0, ridge)
		var p0 := _pt(c, ux, wx, -hl, s * zk, yk)
		acc.r_pitch_tri(a0, a1, p1, roof_col, ux, wx)
		acc.r_pitch_tri(a0, p1, r1, roof_col, ux, wx)
		acc.r_pitch_tri(a0, r1, r0, roof_col, ux, wx)
		acc.r_pitch_tri(a0, r0, p0, roof_col, ux, wx)
	var nx := Vector3(ux.x, 0.0, ux.y)
	for ei in 2:
		var e := 1.0 if ei == 0 else -1.0
		var pa := _pt(c, ux, wx, e * hl, -zk, yk)
		var pb := _pt(c, ux, wx, e * hl, zk, yk)
		var rr := _pt(c, ux, wx, e * (hl - d), 0.0, ridge)
		acc.r_pitch_tri(pa, pb, rr, roof_col, wx, ux)
		var cb0 := _pt(c, ux, wx, e * hl, -hw, eaves)
		var cb1 := _pt(c, ux, wx, e * hl, hw, eaves)
		var cg := _shade(wall_col, 0.9 + 0.1 * e * nx.dot(Vector3(0.6, 0, -0.8)), seed_a)
		acc.w_tri(cb0, cb1, pb, nx * e, 0.0, 1.0, 1.0, cg, false)
		acc.w_tri(cb0, pb, pa, nx * e, 0.0, 1.0, 0.0, cg, false)


static func _cface(acc: BldAcc, a: Vector3, b: Vector3, c: Vector3, col: Color, out: Vector3) -> void:
	if (b - a).cross(c - a).dot(out) < 0.0:
		var t := b
		b = c
		c = t
	for p in [a, b, c]:
		var q: Vector3 = p
		acc.r_vert(q, out, Vector2(0.5, 0.5), col)


static func _clock(acc: BldAcc, c: Vector3, out: Vector3, r: float, hs: int) -> void:
	var tg := Vector3(-out.z, 0.0, out.x)
	var rim := Color(0.2, 0.2, 0.22)
	var face := Color(0.97, 0.96, 0.9)
	var segs := 14
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := tg * cos(a0) + Vector3.UP * sin(a0)
		var d1 := tg * cos(a1) + Vector3.UP * sin(a1)
		var cr := c + out * 0.06
		_cface(acc, cr, cr + d0 * r * 1.14, cr + d1 * r * 1.14, rim, out)
		var cf := c + out * 0.1
		_cface(acc, cf, cf + d0 * r, cf + d1 * r, face, out)
	var hands: Array = [[_bh(hs, 50) * TAU, 0.5, 0.09], [_bh(hs, 51) * TAU, 0.82, 0.06]]
	for hd: Array in hands:
		var ang: float = hd[0]
		var dir := tg * cos(ang) + Vector3.UP * sin(ang)
		var side := tg * sin(ang) - Vector3.UP * cos(ang)
		var base := c + out * 0.14
		var tip := base + dir * r * float(hd[1])
		var w: float = float(hd[2]) * r
		_cface(acc, base - side * w, base + side * w, tip, rim, out)
		_cface(acc, base - side * w, tip, base - dir * r * 0.12 + side * w, rim, out)


static func _townhall_cupola(acc: BldAcc, c: Vector2, ux: Vector2, uz: Vector2, top: float, hs2: float, dark: Color, trim: Color) -> void:
	var rr := hs2 * 0.95
	var gold := Color(0.85, 0.68, 0.25)
	var drum := rr * 0.35
	for i in 8:
		var a0 := TAU * float(i) / 8.0
		var a1 := TAU * float(i + 1) / 8.0
		var d0 := ux * cos(a0) + uz * sin(a0)
		var d1 := ux * cos(a1) + uz * sin(a1)
		var dm := (d0 + d1).normalized()
		var dc := _shade(trim, 0.92, 1.0)
		acc.w_quad(c + d0 * rr * 0.85, c + d1 * rr * 0.85, top, top + drum, Vector3(dm.x, 0.0, dm.y), 0.0, 1.0, dc, dc, true, false)
	var prof: Array[Vector2] = [Vector2(0.95, 0.0), Vector2(1.08, 0.1), Vector2(0.85, 0.3), Vector2(0.55, 0.45), Vector2(0.42, 0.6)]
	var yd := top + drum
	for j in prof.size() - 1:
		var pa := prof[j]
		var pb := prof[j + 1]
		for i in 8:
			var a0 := TAU * float(i) / 8.0
			var a1 := TAU * float(i + 1) / 8.0
			var d0 := ux * cos(a0) + uz * sin(a0)
			var d1 := ux * cos(a1) + uz * sin(a1)
			var v0 := _v3(c + d0 * pa.x * rr, yd + pa.y * rr)
			var v1 := _v3(c + d1 * pa.x * rr, yd + pa.y * rr)
			var w0 := _v3(c + d0 * pb.x * rr, yd + pb.y * rr)
			var w1 := _v3(c + d1 * pb.x * rr, yd + pb.y * rr)
			acc.r_pitch_tri(v0, v1, w1, dark, ux, uz)
			acc.r_pitch_tri(v0, w1, w0, dark, ux, uz)
	var yl := yd + 0.6 * rr
	var yl2 := yl + 0.5 * rr
	var lr := 0.34 * rr
	for i in 8:
		var a0 := TAU * float(i) / 8.0
		var a1 := TAU * float(i + 1) / 8.0
		var d0 := ux * cos(a0) + uz * sin(a0)
		var d1 := ux * cos(a1) + uz * sin(a1)
		var dm := (d0 + d1).normalized()
		var lc := _shade(trim, 0.95, 1.0) if i % 2 == 0 else Color(0.2, 0.25, 0.27)
		acc.w_quad(c + d0 * lr, c + d1 * lr, yl, yl2, Vector3(dm.x, 0.0, dm.y), 0.0, 1.0, lc, lc, true, false)
		acc.r_flat_quad(c + d0 * lr, c + d1 * lr, c + d1 * rr * 0.42, c + d0 * rr * 0.42, yl, dark)
		acc.r_flat_quad(c + d0 * lr, c + d1 * lr, c + d1 * rr * 0.42, c + d0 * rr * 0.42, yl2, dark)
		var apex := _v3(c, yl2 + 0.55 * rr)
		acc.r_pitch_tri(_v3(c + d0 * rr * 0.42, yl2), _v3(c + d1 * rr * 0.42, yl2), apex, dark, ux, uz)
	acc.r_box(c, ux, 0.05, 0.05, yl2 + 0.5 * rr, yl2 + 1.25 * rr, gold, gold)
	acc.r_box(c, ux, 0.3, 0.04, yl2 + 0.9 * rr, yl2 + 0.96 * rr, gold, gold)


static func _add_dormers(acc: BldAcc, cx: BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float, eaves: float, ridge: float) -> void:
	var half_r := hl - hw
	if half_r < 2.0 or ridge - eaves < 1.6:
		return
	var slope := (ridge - eaves) / hw
	var cnt := int(half_r * 2.0 / 4.5)
	if cnt < 1:
		return
	var step := half_r * 2.0 / float(cnt)
	var wo := hw * 0.55
	var glass := Color(0.14, 0.17, 0.21)
	var wall := cx.wall_col.lightened(0.05)
	for si in 2:
		var sg := 1.0 if si == 0 else -1.0
		var out := wx * sg
		var out3 := Vector3(out.x, 0.0, out.y)
		for k in cnt:
			var along := -half_r + (float(k) + 0.5) * step
			var c := cen + ux * along + out * wo
			if not cx.reserve_roof(c, Vector2(0.58, 0.58)):
				continue
			var yb := ridge - wo * slope - 0.6 * slope - 0.1
			acc.r_box(c, ux, 0.5, 0.5, yb, yb + 1.3, wall, cx.roof_col)
			var fc := c + out * 0.52
			acc.r_side(fc - ux * 0.25, fc + ux * 0.25, yb + 0.25, yb + 1.0, out3, glass)
			var apex := _v3(c, yb + 1.9)
			var k0 := c - ux * 0.58 - out * 0.58
			var k1 := c + ux * 0.58 - out * 0.58
			var k2 := c + ux * 0.58 + out * 0.58
			var k3 := c - ux * 0.58 + out * 0.58
			var ks: Array[Vector2] = [k0, k1, k2, k3]
			for i in 4:
				acc.r_pitch_tri(_v3(ks[i], yb + 1.3), _v3(ks[(i + 1) % 4], yb + 1.3), apex, cx.roof_col, ux, wx)


static func _roof_pitched(acc: BldAcc, q: Array[Vector2], eaves: float, ridge: float, hip: bool, ov: float, roof_col: Color, wall_col: Color, seed_a: float) -> void:
	var c := (q[0] + q[1] + q[2] + q[3]) * 0.25
	var ux := (q[1] - q[0] + q[2] - q[3]).normalized()
	var wx := (q[3] - q[0] + q[2] - q[1]).normalized()
	var hl := ((q[1] - q[0]).length() + (q[2] - q[3]).length()) * 0.25
	var hw := ((q[3] - q[0]).length() + (q[2] - q[1]).length()) * 0.25
	var yo := eaves - ov * (ridge - eaves) / hw
	var qo: Array[Vector2] = []
	for i in 4:
		var d := q[i] - c
		qo.append(q[i] + ux * signf(d.dot(ux)) * ov + wx * signf(d.dot(wx)) * ov)
	var r0: Vector2
	var r1: Vector2
	if hip:
		var inset := minf(hw, hl * 0.98)
		r0 = (q[3] + q[0]) * 0.5 + ux * inset
		r1 = (q[1] + q[2]) * 0.5 - ux * inset
	else:
		r0 = (qo[3] + qo[0]) * 0.5
		r1 = (qo[1] + qo[2]) * 0.5
	var a0 := _v3(qo[0], yo)
	var a1 := _v3(qo[1], yo)
	var a2 := _v3(qo[2], yo)
	var a3 := _v3(qo[3], yo)
	var b0 := _v3(r0, ridge)
	var b1 := _v3(r1, ridge)
	acc.r_pitch_tri(a0, a1, b1, roof_col, ux, wx)
	acc.r_pitch_tri(a0, b1, b0, roof_col, ux, wx)
	acc.r_pitch_tri(a2, a3, b0, roof_col, ux, wx)
	acc.r_pitch_tri(a2, b0, b1, roof_col, ux, wx)
	if hip:
		acc.r_pitch_tri(a1, a2, b1, roof_col, wx, ux)
		acc.r_pitch_tri(a3, a0, b0, roof_col, wx, ux)
		return
	var nx := Vector3(ux.x, 0.0, ux.y)
	var cg := _shade(wall_col, 0.9 + 0.1 * nx.dot(Vector3(0.6, 0, -0.8)), seed_a)
	var cg2 := _shade(wall_col, 0.9 - 0.1 * nx.dot(Vector3(0.6, 0, -0.8)), seed_a)
	var m0 := (q[0] + q[3]) * 0.5
	var m1 := (q[1] + q[2]) * 0.5
	acc.w_tri(_v3(q[0], eaves), _v3(q[3], eaves), _v3(m0, ridge), -nx, q[0].dot(wx) / 3.0, q[3].dot(wx) / 3.0, m0.dot(wx) / 3.0, cg2)
	acc.w_tri(_v3(q[1], eaves), _v3(q[2], eaves), _v3(m1, ridge), nx, q[1].dot(wx) / 3.0, q[2].dot(wx) / 3.0, m1.dot(wx) / 3.0, cg)


static func _h(x: float, z: float, k: float) -> float:
	var v := sin(x * 12.9898 + z * 78.233 + k * 37.719) * 43758.5453
	return v - floorf(v)


static func _lamp_tint(pos: Vector3, origin: Array, sodium: bool) -> Color:
	var seed := minf(_h(fposmod(pos.x + float(origin[0]), 1000.0), fposmod(pos.z + float(origin[1]), 1000.0), 61.0), 0.99)
	return Color(seed, 1.0 if sodium else 0.0, 1.0)


static func _xf(yaw: float, sx: float, sy: float, pos: Vector3, col: Color, lean: float = 0.0) -> PackedFloat32Array:
	var c := cos(yaw)
	var s := sin(yaw)
	return PackedFloat32Array([
		c * sx, c * sy * lean, s * sx, pos.x,
		0.0, sy, 0.0, pos.y,
		-s * sx, -s * sy * lean, c * sx, pos.z,
		col.r, col.g, col.b, 1.0])


static func _xf_n(yaw: float, sx: float, sy: float, pos: Vector3, col: Color, n: Vector3) -> PackedFloat32Array:
	var b := Terrain.align(n, yaw) * Basis.from_scale(Vector3(sx, sy, sx))
	return PackedFloat32Array([
		b.x.x, b.y.x, b.z.x, pos.x,
		b.x.y, b.y.y, b.z.y, pos.y,
		b.x.z, b.y.z, b.z.z, pos.z,
		col.r, col.g, col.b, 1.0])


static func _ground_y(x: float, z: float, origin: Array) -> float:
	return Terrain.height(x + float(origin[0]), z + float(origin[1]))


static func _ground_max(x: float, z: float, r: float, origin: Array) -> float:
	var g := _ground_y(x, z, origin)
	g = maxf(g, _ground_y(x + r, z, origin))
	g = maxf(g, _ground_y(x - r, z, origin))
	g = maxf(g, _ground_y(x, z + r, origin))
	return maxf(g, _ground_y(x, z - r, origin))


const POST_RADIUS := {1: 0.1, 2: 0.08, 5: 0.3, 17: 0.15, 18: 0.45, 23: 0.15, 24: 0.06, 28: 0.45, 32: 0.12, 33: 0.2, 38: 0.3, 45: 0.42,
	60: 0.12, 64: 0.12, 65: 0.12, 66: 0.12, 67: 0.12, 68: 0.12}
const FOOT_HALF := {0: Vector2(0.8, 0.25), 16: Vector2(0.7, 0.7), 22: Vector2(1.0, 0.55), 25: Vector2(0.65, 0.5), 29: Vector2(0.5, 0.5),
	31: Vector2(0.7, 0.3), 34: Vector2(0.8, 0.2), 43: Vector2(0.55, 0.55), 44: Vector2(1.0, 1.0), 46: Vector2(0.65, 0.65)}
const BLOCK_DROP := 0.35
const CONCRETE := Color(1.0, 1.0, 1.0)


static func _xf_box(yaw: float, hx: float, h: float, hz: float, pos: Vector3, col: Color) -> PackedFloat32Array:
	var c := cos(yaw)
	var s := sin(yaw)
	return PackedFloat32Array([
		c * hx, 0.0, s * hz, pos.x,
		0.0, h, 0.0, pos.y,
		-s * hx, 0.0, c * hz, pos.z,
		col.r, col.g, col.b, 1.0])


static func _foot_half(kind: int) -> Vector2:
	if FOOT_HALF.has(kind):
		return FOOT_HALF[kind]
	if kind >= 54 and kind <= 70 and kind != 61 and kind != 69 and not POST_RADIUS.has(kind):
		var hx := 0.0
		var hz := 0.0
		for dims: Vector4 in Breakables.STREET_BOXES.get(kind, []):
			hx = maxf(hx, absf(dims.x) + dims.y)
			hz = maxf(hz, dims.z * 0.5)
		if hx > 0.0:
			return Vector2(hx, hz)
	return Vector2.ZERO


static func _seat_prop(ex: Dictionary, kind: int, pos: Vector3, yaw: float, origin: Array) -> float:
	var ox: float = origin[0]
	var oz: float = origin[1]
	var post: float = POST_RADIUS.get(kind, -1.0)
	if post > 0.0:
		return pos.y - GroundFit.sink(post, GroundFit.slope_mag(pos.x + ox, pos.z + oz))
	var half := _foot_half(kind)
	if half.x <= 0.0:
		return pos.y
	var rg := GroundFit.rect_range(pos.x, pos.z, yaw, half.x, half.y, ox, oz)
	if rg.y - rg.x > BLOCK_DROP:
		var top := rg.y - 0.05
		_push(ex, PropMeshes.BLOCK, _xf_box(yaw, half.x, top - (rg.x - 0.1), half.y, Vector3(pos.x, rg.x - 0.1, pos.z), CONCRETE))
		return top
	return rg.x


static func _seat_big(ex: Dictionary, kind: int, pos: Vector3, yaw: float, origin: Array, lift: float) -> float:
	var half: Vector2 = YARD_HALF_SIZES[kind]
	var rg := GroundFit.rect_range(pos.x, pos.z, yaw, half.x, half.y, float(origin[0]), float(origin[1]))
	var base := rg.y + lift
	if rg.y - rg.x > 0.15:
		_push(ex, PropMeshes.BLOCK, _xf_box(yaw, half.x, base + 0.05 - (rg.x - 0.1), half.y, Vector3(pos.x, rg.x - 0.1, pos.z), CONCRETE))
	return base


static func _fence_run(runs: BoxRuns, kind: int, x: float, z: float, yaw: float, hp: Vector2) -> void:
	var hc := _h(floorf(hp.x / 14.0), floorf(hp.y / 14.0), 21.0)
	match kind:
		12:
			runs.add(12, x, z, yaw, 1.25, 0.2, 1.8)
		36:
			runs.add(36, x, z, yaw, 1.25, 0.15, 1.5)
		37:
			runs.add(37, x, z, yaw, 1.25, 0.15, 1.4)
		13:
			runs.add(13 if hc < 0.6 else 113, x, z, yaw, 1.25, 0.4, 1.8 if hc < 0.6 else 1.95)
		_:
			runs.add(26, x, z, yaw, 1.0, 0.7, 1.4)


static func _culvert_run(runs: BoxRuns, x: float, z: float, yaw: float, width: float) -> void:
	var w := clampf(width, 1.2, 12.0)
	var c := cos(yaw)
	var s := sin(yaw)
	runs.add(35, x, z, yaw, w * 0.5, 0.35, 0.7)
	var wy := yaw - PI * 0.5
	for sx in [-1.0, 1.0]:
		var lx: float = sx * (w * 0.5 - 0.15)
		var wx := x + lx * c + 0.62 * s
		var wz := z - lx * s + 0.62 * c
		runs.add(135, wx, wz, wy, 0.45, 0.3, 0.6)


static func _ground_n(x: float, z: float, origin: Array) -> Vector3:
	return Terrain.normal(x + float(origin[0]), z + float(origin[1]), 1.5)


static func _hash_keys(list: Array) -> Dictionary:
	var out := {}
	for e in list:
		out[_hk_key(float(e[0]), float(e[1]))] = Vector2(float(e[2]), float(e[3]))
	return out


static func _hk_key(x: float, z: float) -> Vector2i:
	return Vector2i(roundi(x * 100.0), roundi(z * 100.0))


static func _hash_pos(hk: Dictionary, x: float, z: float) -> Vector2:
	if hk.is_empty():
		return Vector2(x, z)
	return hk.get(_hk_key(x, z), Vector2(x, z))


const MAX_TREES := 32768


static func _tree_transforms(trees: Array, origin: Array, hk: Dictionary = {}) -> Dictionary:
	var trunk := PackedFloat32Array()
	var cols := PackedVector3Array()
	var blob := PackedFloat32Array()
	var conifer := PackedFloat32Array()
	var species := {}
	var crowns := PackedFloat32Array()
	for i in mini(trees.size(), MAX_TREES):
		var t: Array = trees[i]
		var x: float = t[0]
		var z: float = t[1]
		var s: float = t[2]
		var v: int = t[3]
		var gy := _ground_y(x, z, origin)
		var tslope := GroundFit.slope_mag(x + float(origin[0]), z + float(origin[1]))
		var hp := _hash_pos(hk, x, z)
		var h1 := _h(hp.x, hp.y, 1.0)
		var h2 := _h(hp.x, hp.y, 2.0)
		var h3 := _h(hp.x, hp.y, 3.0)
		var yaw := h1 * TAU
		if TreeMeshes.is_species(v):
			var width := s * lerpf(0.82, 1.17, h2)
			var height := s * lerpf(0.90, 1.12, h3)
			var shade := Color(0.86, 0.94, 0.91).lerp(Color(1.13, 1.06, 0.97), h3)
			var tsink := GroundFit.sink(width * float(TreeMeshes.TRUNK_RADII[v]), tslope)
			var xf := _xf(yaw, width, height, Vector3(x, gy - 0.15 - tsink, z), shade, (h2 - 0.5) * 0.16)
			var batch := TreeMeshes.batch_key(v, x, z, origin, not hk.is_empty())
			var instances: PackedFloat32Array = species.get(batch, PackedFloat32Array())
			instances.append_array(xf)
			species[batch] = instances
			cols.append(Vector3(x, z, width * float(TreeMeshes.TRUNK_RADII[v])))
			var csize: Vector2 = TreeMeshes.CROWN_SIZES.get(v, Vector2(1.0, 3.0))
			var cy0 := float(TreeMeshes.TRUNK_HEIGHTS.get(v, 2.0)) * height
			var cy1 := csize.y * height
			crowns.append_array([x, z, gy - 0.15 + (cy0 + cy1) * 0.5, csize.x * width, maxf((cy1 - cy0) * 0.5, 0.3)])
			continue
		var lean := (h3 - 0.5) * 0.08
		var rake := Vector3(cos(yaw), 0.0, -sin(yaw)) * lean
		var is_conifer := h2 < (0.72 if v == 0 else 0.06)
		if is_conifer:
			var r := s * 0.82
			var height := 4.0 + s * 3.1 * (0.85 + 0.3 * h3)
			var col := Color(0.09, 0.18, 0.11).lerp(Color(0.14, 0.25, 0.13), h3)
			conifer.append_array(_xf(yaw, r, height - 1.1, Vector3(x, gy + 1.1, z) + rake * 1.3, col, lean))
			trunk.append_array(_xf(yaw, 0.09 + s * 0.04, 1.6, Vector3(x, gy - 0.2 - GroundFit.sink(0.09 + s * 0.04, tslope), z), Color(0.27, 0.19, 0.13), lean))
			cols.append(Vector3(x, z, 0.09 + s * 0.04))
			crowns.append_array([x, z, gy + 1.1 + (height - 1.1) * 0.5, r * 0.7, (height - 1.1) * 0.5])
		else:
			var r := s * 0.95
			var trunk_h := 1.7 + s * 0.55 + h3 * 0.8
			var col: Color
			if v == 0:
				col = Color(0.13, 0.23, 0.1).lerp(Color(0.2, 0.31, 0.12), h3)
			else:
				col = Color(0.2, 0.33, 0.12).lerp(Color(0.3, 0.39, 0.14), h3)
			if h2 > 0.93:
				col = col.lerp(Color(0.55, 0.42, 0.16), 0.4)
			var cy := trunk_h + r * 0.62
			blob.append_array(_xf(yaw, r, r * (0.8 + 0.15 * h2), Vector3(x, gy + cy, z) + rake * (cy + 0.2), col, lean))
			var bark := Color(0.3, 0.22, 0.15) if h1 > 0.2 else Color(0.7, 0.68, 0.63)
			trunk.append_array(_xf(yaw, 0.1 + s * 0.05, cy + 0.2, Vector3(x, gy - 0.2 - GroundFit.sink(0.1 + s * 0.05, tslope), z), bark, lean))
			cols.append(Vector3(x, z, 0.1 + s * 0.05))
			crowns.append_array([x, z, gy + cy, r, r * (0.8 + 0.15 * h2)])
	species.merge({"crowns": crowns, TreeMeshes.TRUNK: trunk, TreeMeshes.BLOB: blob, TreeMeshes.CONIFER: conifer, "cols": cols})
	return species


static func _clear_pole_trees(data: Dictionary) -> Array:
	var trees: Array = data.get("trees", [])
	var poles: Array[Vector3] = []
	for pr: Array in data.get("props", []):
		var kind := int(pr[3])
		if kind == 1 or kind == 33 or kind == 23:
			poles.append(Vector3(float(pr[0]), float(pr[1]), 1.2))
		elif kind == 2:
			poles.append(Vector3(float(pr[0]), float(pr[1]), 0.9))
		elif kind == 24:
			poles.append(Vector3(float(pr[0]), float(pr[1]), 0.8))
	var power: Dictionary = data.get("power", {})
	for pr: Array in power.get("poles", []):
		poles.append(Vector3(float(pr[0]), float(pr[1]), 1.2))
	if poles.is_empty():
		return trees
	var out := []
	for t: Array in trees:
		var tx: float = t[0]
		var tz: float = t[1]
		var crown: float = float(t[2]) * 0.95
		var hit := false
		for p in poles:
			var lim: float = p.z + (0.35 * crown if p.z > 1.0 else 0.0)
			if Vector2(tx - p.x, tz - p.y).length_squared() < lim * lim:
				hit = true
				break
		if not hit:
			out.append(t)
	return out


const YARD_HALF_SIZES := {
	22: Vector2(1.0, 0.55), 25: Vector2(0.65, 0.5),
	40: Vector2(2.5, 1.5), 41: Vector2(3.12, 1.62), 42: Vector2(2.1, 0.6),
	43: Vector2(1.48, 0.6), 44: Vector2(1.3, 1.3), 45: Vector2(0.45, 0.49),
	46: Vector2(0.6, 0.6), 47: Vector2(1.3, 0.85), 48: Vector2(0.43, 0.4),
	50: Vector2(1.6, 2.6), 51: Vector2(1.5, 2.5), 52: Vector2(2.75, 2.6), 53: Vector2(0.85, 0.85),
}


static func _fit_yard_props(props: Array) -> Array:
	var out: Array = []
	var footprints: Array[PackedVector2Array] = []
	var bounds: Array[Rect2] = []
	for pr: Array in props:
		var kind := int(pr[3])
		if YARD_HALF_SIZES.has(kind):
			var variant := int(pr[4]) if pr.size() > 4 else 2
			if kind == 53 and decor_choice(variant, GameDate.season()) < 0:
				continue
			var half_size: Vector2 = YARD_HALF_SIZES[kind]
			if kind == 47 and variant == 1:
				half_size = Vector2(1.6, 1.6)
			var transform := Transform2D(-float(pr[2]), Vector2(float(pr[0]), float(pr[1])))
			var footprint := transform * PackedVector2Array([
				-half_size, Vector2(half_size.x, -half_size.y), half_size, Vector2(-half_size.x, half_size.y)])
			var aabb := Rect2(footprint[0], Vector2.ZERO)
			for point: Vector2 in footprint:
				aabb = aabb.expand(point)
			var blocked := false
			for i in bounds.size():
				if aabb.intersects(bounds[i]) and not Geometry2D.intersect_polygons(footprint, footprints[i]).is_empty():
					blocked = true
					break
			if blocked:
				continue
			bounds.append(aabb)
			footprints.append(footprint)
		out.append(pr)
	return out


static func _prop_buffers(props: Array, origin: Array, hk: Dictionary = {}) -> Dictionary:
	var cols := PackedVector3Array()
	var bench := PackedFloat32Array()
	var street_lamp := PackedFloat32Array()
	var park_lamp := PackedFloat32Array()
	var lamp_head := PackedFloat32Array()
	var park_head := PackedFloat32Array()
	var pool := PackedFloat32Array()
	var bin := PackedFloat32Array()
	var litter := PackedFloat32Array()
	var bed := PackedFloat32Array()
	var heads := PackedFloat32Array()
	var tuft := PackedFloat32Array()
	var wild := PackedFloat32Array()
	var rock := PackedFloat32Array()
	var bush := PackedFloat32Array()
	var ex := {}
	var gate_pts: Array[Vector2] = []
	var runs := BoxRuns.new(origin)
	var white := Color.WHITE
	for pr in props:
		var x: float = pr[0]
		var z: float = pr[1]
		var yaw: float = pr[2]
		var kind: int = pr[3]
		var pos := Vector3(x, _ground_y(x, z, origin), z)
		var gn := _ground_n(x, z, origin)
		if kind <= 2 or kind == 5 or kind >= 10:
			pos.y = _seat_prop(ex, kind, pos, yaw, origin)
		var hp := _hash_pos(hk, x, z)
		var h1 := _h(hp.x, hp.y, 11.0)
		var h2 := _h(hp.x, hp.y, 12.0)
		if kind >= 54 and kind <= 70:
			var seed_v := int(pr[4]) if pr.size() > 4 else int(hash(Vector2i(roundi(hp.x * 100.0), roundi(hp.y * 100.0))))
			_street_prop(ex, runs, kind, yaw, pos, seed_v, origin)
			continue
		if kind >= 10:
			var rad: float = float(pr[4]) if pr.size() > 4 else 2.0
			if kind == 14:
				pos.y = _ground_max(x, z, 0.5, origin)
			elif kind == 11:
				var gp := Vector2(x, z)
				var dup := false
				for g in gate_pts:
					if g.distance_to(gp) < 1.5:
						dup = true
						break
				if dup:
					continue
				gate_pts.append(gp)
			elif kind == 12 or kind == 13 or kind == 26 or kind == 36 or kind == 37:
				_fence_run(runs, kind, x, z, yaw, hp)
			elif kind == 35:
				_culvert_run(runs, x, z, yaw, rad)
			elif kind == 41:
				runs.add(41, x, z, yaw, 3.0, 3.0, 1.8)
			elif kind == 47 and int(rad) != 1:
				runs.add(47, x, z, yaw, 1.15, 1.4, 2.1)
			elif kind == 50:
				runs.add(50, x, z, yaw, 1.45, 4.8, 2.4)
			elif kind == 51:
				runs.add(51, x, z, yaw, 1.35, 4.5, 2.3)
			elif kind == 52:
				runs.add(52, x, z, yaw, 2.6, 4.8, 2.5)
			_extra_prop(ex, cols, kind, yaw, pos, gn, h1, h2, origin, rad, hp)
			continue
		match kind:
			3:
				var r := 0.55 + 0.6 * h1
				var col: Color = BUSH_COLS[int(h2 * BUSH_COLS.size()) % BUSH_COLS.size()]
				var sy := minf(0.65, r * (0.7 + 0.2 * h2))
				var gb := _ground_max(x, z, r * 0.8, origin)
				bush.append_array(_xf(yaw, r, sy, Vector3(x, gb + sy * 0.85, z), col))
			4:
				var s := 0.8 + 0.5 * h1
				var bp := Vector3(x, _ground_max(x, z, 0.8 * s, origin), z)
				runs.add(4, x, z, yaw, 0.6 * s, 1.2 * s, 0.4)
				bed.append_array(_xf_n(yaw, s, 1.0, bp, white, gn))
				heads.append_array(_xf_n(yaw, s, 1.0, bp, FLOWER_COLS[int(h2 * FLOWER_COLS.size()) % FLOWER_COLS.size()], gn))
			5:
				bin.append_array(_xf(yaw, 1.0, 1.0, pos, white))
				cols.append(Vector3(x, z, 0.3))
			6:
				litter.append_array(_xf_n(yaw, 0.8 + 0.5 * h1, 1.0, pos + Vector3(0, -0.04, 0), white.darkened(0.25 * h2), gn))
			7:
				var r := 0.35 + 0.7 * h1 * h1
				var g := 0.45 + 0.2 * h2
				rock.append_array(_xf(yaw, r, r * 0.55, pos + Vector3(0, r * 0.15, 0), Color(g, g * 0.98, g * 0.93)))
			8:
				var s := 0.8 + 0.9 * h1
				pos.y = _ground_max(x, z, 0.3 * s, origin)
				tuft.append_array(_xf(yaw, s, minf(1.45, s * (0.8 + 0.5 * h2)), pos, Color(0.42, 0.56, 0.26).lerp(Color(0.62, 0.62, 0.32), h2)))
			9:
				var s := 0.8 + 0.6 * h1
				pos.y = _ground_max(x, z, 0.3 * s, origin)
				tuft.append_array(_xf(yaw, s * 0.8, s, pos, Color(0.4, 0.55, 0.26)))
				wild.append_array(_xf(yaw, s, s, pos, WILD_COLS[int(h2 * WILD_COLS.size()) % WILD_COLS.size()]))
			0:
				bench.append_array(_xf(yaw, 1.0, 1.0, pos, white))
			1:
				street_lamp.append_array(_xf(yaw, 1.0, 1.0, pos, white))
				var tint := _lamp_tint(pos, origin, true)
				lamp_head.append_array(_xf(yaw, 1.0, 1.0, pos, tint))
				var head := pos + Vector3(-sin(yaw), 0, -cos(yaw)) * 1.6
				head.y = _ground_y(head.x, head.z, origin)
				pool.append_array(_xf_n(yaw, 6.5, 1.0, head + Vector3(0, 0.26, 0), tint, _ground_n(head.x, head.z, origin)))
				cols.append(Vector3(x, z, 0.12))
			_:
				park_lamp.append_array(_xf(yaw, 1.0, 1.0, pos, white))
				var ptint := _lamp_tint(pos, origin, false)
				park_head.append_array(_xf(yaw, 1.0, 1.0, pos, ptint))
				pool.append_array(_xf_n(yaw, 4.5, 1.0, pos + Vector3(0, 0.26, 0), ptint, gn))
				cols.append(Vector3(x, z, 0.1))
	if ex.has(PropMeshes.POOL):
		pool.append_array(ex[PropMeshes.POOL])
		ex.erase(PropMeshes.POOL)
	runs.flush()
	var out := {"box_faces": runs.faces, "rail_faces": runs.rail_faces, PropMeshes.BENCH: bench, PropMeshes.STREET_LAMP: street_lamp, PropMeshes.PARK_LAMP: park_lamp,
		PropMeshes.LAMP_HEAD: lamp_head, PropMeshes.PARK_HEAD: park_head, PropMeshes.POOL: pool,
		PropMeshes.BIN: bin, PropMeshes.LITTER: litter, PropMeshes.FLOWER_BED: bed, PropMeshes.FLOWER_HEADS: heads,
		PropMeshes.TUFT: tuft, PropMeshes.WILD_HEADS: wild, PropMeshes.ROCK: rock, PropMeshes.BUSH: bush, "cols": cols}
	out.merge(ex)
	return out


const STONE_TINTS := [Color(0.5, 0.5, 0.52), Color(0.72, 0.72, 0.7), Color(0.68, 0.62, 0.52), Color(0.32, 0.33, 0.35), Color(0.6, 0.58, 0.56)]
const PAINT_TINTS := [Color(0.78, 0.66, 0.5), Color(0.62, 0.62, 0.6), Color(0.52, 0.6, 0.52), Color(0.82, 0.8, 0.74), Color(0.5, 0.56, 0.64)]
const METAL_TINTS := [Color(0.5, 0.62, 0.55), Color(0.6, 0.62, 0.66), Color(0.8, 0.56, 0.45), Color(0.45, 0.5, 0.55)]
const WALL_TINTS := [Color(0.72, 0.52, 0.44), Color(0.84, 0.8, 0.72), Color(0.78, 0.76, 0.7)]
const BIN_TINTS := [Color(0.34, 0.46, 0.34), Color(0.52, 0.53, 0.55), Color(0.3, 0.38, 0.54)]
const BAG_TINTS := [Color(0.2, 0.2, 0.22), Color(0.3, 0.34, 0.42), Color(0.42, 0.46, 0.4), Color(0.7, 0.7, 0.66)]
const HAY_TINTS := [Color(0.95, 0.85, 0.55), Color(0.92, 0.8, 0.5), Color(0.46, 0.54, 0.48), Color(0.82, 0.84, 0.8)]
const CANDLE_TINTS := [Color(0.75, 0.14, 0.1), Color(0.85, 0.5, 0.12), Color(0.88, 0.84, 0.7), Color(0.75, 0.14, 0.1)]
const HEDGE_TINTS := [Color(0.18, 0.32, 0.14), Color(0.22, 0.36, 0.15), Color(0.15, 0.27, 0.13), Color(0.26, 0.38, 0.17)]
const FOUNTAIN_TINTS := [Color(0.82, 0.82, 0.8), Color(0.7, 0.7, 0.68), Color(0.76, 0.74, 0.7)]
const STATUE_TINTS := [Color(0.9, 0.9, 0.88), Color(0.74, 0.74, 0.72), Color(0.6, 0.62, 0.6), Color(0.8, 0.78, 0.74)]
const CAFE_TINTS := [Color(0.95, 0.91, 0.78), Color(0.96, 0.96, 0.95), Color(0.62, 0.16, 0.16), Color(0.16, 0.38, 0.24)]
const BEATER_TINTS :=[Color(0.85, 0.55, 0.45), Color(0.5, 0.65, 0.75), Color(0.55, 0.72, 0.55), Color(0.8, 0.8, 0.8)]
const VEG_TINTS := [Color(0.9, 1.0, 0.8), Color(0.62, 0.82, 0.72), Color(1.0, 0.95, 0.58), Color(0.72, 0.92, 0.6), Color(0.8, 0.9, 0.9)]
const DOG_TINTS := [Color(1.0, 1.0, 1.0), Color(0.78, 0.66, 0.52), Color(0.55, 0.7, 0.9), Color(0.6, 0.82, 0.6), Color(0.9, 0.55, 0.5)]
const FURN_TINTS := [Color(1.0, 1.0, 1.0), Color(0.42, 0.62, 0.45), Color(0.6, 0.45, 0.32), Color(0.5, 0.55, 0.6), Color(0.85, 0.82, 0.72)]
const PARASOL_TINTS := [Color(0.95, 0.9, 0.72), Color(0.9, 0.35, 0.3), Color(0.35, 0.55, 0.8), Color(0.45, 0.7, 0.45), Color(1.0, 1.0, 1.0)]
const BARREL_TINTS := [Color(0.3, 0.45, 0.75), Color(0.25, 0.55, 0.4), Color(0.42, 0.44, 0.46), Color(0.15, 0.17, 0.2), Color(0.8, 0.45, 0.2)]
const COMPOST_TINTS := [Color(0.85, 0.75, 0.6), Color(0.7, 0.6, 0.45), Color(0.95, 0.9, 0.8), Color(0.55, 0.5, 0.4)]
const CANOPY_TINTS := [Color(0.35, 0.6, 0.4), Color(0.85, 0.3, 0.28), Color(0.3, 0.45, 0.78), Color(0.92, 0.86, 0.66)]
const TRAMP_TINTS := [Color(0.2, 0.35, 0.75), Color(0.15, 0.5, 0.3), Color(0.8, 0.2, 0.2), Color(0.12, 0.12, 0.14)]


static func _street_prop(ex: Dictionary, runs: BoxRuns, kind: int, yaw: float, pos: Vector3, seed_v: int, origin: Array) -> void:
	const SORT_COLORS := [Color("#368451"), Color("#e8bf30"), Color("#2778ba"), Color("#80523d")]
	var mesh_id := PropMeshes.BIN_SLATTED + kind - 54
	if kind == 70:
		mesh_id = PropMeshes.MAST_GREY + posmod(seed_v, 2)
	var tint := Color.WHITE
	if mesh_id in [PropMeshes.WHEELIE_120, PropMeshes.WHEELIE_240, PropMeshes.CONTAINER_1100]:
		tint = SORT_COLORS[posmod(seed_v, SORT_COLORS.size())]
	var transform_data := _xf(yaw, 1.0, 1.0, pos, tint)
	if kind == 61 or kind == 69:
		transform_data = _xf_fence(pos, yaw, tint, origin, StreetPropMeshes.RAIL_SPAN * 0.5)
	if StreetPropMeshes.printed(mesh_id):
		transform_data[15] = (float(posmod(seed_v, ProcTex.STREET_VARIANTS)) + 0.5) / ProcTex.STREET_VARIANTS
	_push(ex, mesh_id, transform_data)
	if kind == 59:
		_push(ex, PropMeshes.BILLBOARD_LAMPS, _xf(yaw, 1.0, 1.0, pos, Color.WHITE))
	if kind == 70:
		_push(ex, PropMeshes.MAST_LIGHT, _xf(yaw, 1.0, 1.0, pos, Color.WHITE))
	for dims: Vector4 in Breakables.STREET_BOXES.get(kind, []):
		runs.add(kind, pos.x + dims.x * cos(yaw), pos.z - dims.x * sin(yaw), yaw, dims.y, dims.z, dims.w)


static func _push(ex: Dictionary, id: int, arr: PackedFloat32Array) -> void:
	if not ex.has(id):
		ex[id] = PackedFloat32Array()
	ex[id].append_array(arr)


static func _tint(list: Array, v: float) -> Color:
	return list[int(v * list.size()) % list.size()]


const FURN_SCALE := 1.7
const DECOR_EMPTY := 0.22
const DECOR_BY_SEASON := {
	"spring": [PropMeshes.DECO_POTS],
	"summer": [PropMeshes.DECO_GNOME, PropMeshes.DECOR_FLAMINGO, PropMeshes.DECOR_SUNFLOWERS],
	"autumn": [PropMeshes.DECOR_PUMPKINS, PropMeshes.DECOR_LEAVES],
	"winter": [PropMeshes.DECOR_SNOWMAN, PropMeshes.DECOR_SPRUCE],
}
const RAIL_TINTS := [Color(0.2, 0.22, 0.24), Color(0.16, 0.2, 0.2), Color(0.24, 0.24, 0.26)]


static func _xf_wide(yaw: float, sx: float, pos: Vector3, col: Color) -> PackedFloat32Array:
	var c := cos(yaw)
	var s := sin(yaw)
	return PackedFloat32Array([
		c * sx, 0.0, s, pos.x,
		0.0, 1.0, 0.0, pos.y,
		-s * sx, 0.0, c, pos.z,
		col.r, col.g, col.b, 1.0])


static func _xf_fence(pos: Vector3, yaw: float, col: Color, origin: Array, half: float = 1.25, sy: float = 1.0) -> PackedFloat32Array:
	var c := cos(yaw)
	var s := sin(yaw)
	var y0 := _ground_y(pos.x - c * half, pos.z + s * half, origin)
	var y1 := _ground_y(pos.x + c * half, pos.z - s * half, origin)
	var chord := (y0 + y1) * 0.5
	var sag := maxf(chord - _ground_y(pos.x, pos.z, origin), 0.0)
	return PackedFloat32Array([
		c, 0.0, s, pos.x,
		(y1 - y0) / (half * 2.0), sy, 0.0, chord - sag,
		-s, 0.0, c, pos.z,
		col.r, col.g, col.b, 1.0])


static func _grave_seat(pos: Vector3, gn: Vector3, c: float, sn: float, s: float, origin: Array) -> Vector3:
	var lift := 0.0
	var ny := maxf(gn.y, 0.2)
	for lx: float in [-0.55, 0.0, 0.55]:
		for lz: float in [-1.0, 0.1, 1.1]:
			var px: float = pos.x + (lx * c + lz * sn) * s
			var pz: float = pos.z + (-lx * sn + lz * c) * s
			var plane := pos.y - ((px - pos.x) * gn.x + (pz - pos.z) * gn.z) / ny
			lift = maxf(lift, _ground_y(px, pz, origin) - plane)
	return Vector3(pos.x, pos.y + lift + 0.03, pos.z)


static func _extra_prop(ex: Dictionary, cols: PackedVector3Array, kind: int, yaw: float, pos: Vector3, gn: Vector3, h1: float, h2: float, origin: Array, rad: float = 2.0, hp: Vector2 = Vector2.INF) -> void:
	var x := pos.x
	var z := pos.z
	if hp.x == INF:
		hp = Vector2(x, z)
	var h3 := _h(hp.x, hp.y, 13.0)
	var hc := _h(floorf(hp.x / 14.0), floorf(hp.y / 14.0), 21.0)
	var hc2 := _h(floorf(hp.x / 14.0), floorf(hp.y / 14.0), 22.0)
	var white := Color.WHITE
	match kind:
		10:
			var id := PropMeshes.GRAVE_SLAB
			if h1 >= 0.9:
				id = PropMeshes.GRAVE_TOMB
			elif h1 >= 0.65:
				id = PropMeshes.GRAVE_FRAME
			elif h1 >= 0.4:
				id = PropMeshes.GRAVE_CROSS
			var s := 0.92 + 0.16 * h3
			var c := cos(yaw)
			var sn := sin(yaw)
			var gpos := _grave_seat(pos, gn, c, sn, s, origin)
			_push(ex, id, _xf_n(yaw, s, s, gpos, _tint(STONE_TINTS, h2), gn))
			if h3 > 0.4:
				var sides: Array = [-0.27, 0.27] if h2 > 0.75 else [0.27 if h1 > 0.5 else -0.27]
				for lx: float in sides:
					var cx: float = x + lx * s * c + (-0.58 * s) * sn
					var cz: float = z - lx * s * sn + (-0.58 * s) * c
					var ct := _tint(CANDLE_TINTS, _h(cx, cz, 14.0))
					var cy := gpos.y - ((cx - x) * gn.x + (cz - z) * gn.z) / maxf(gn.y, 0.2) + 0.13 * s
					_push(ex, PropMeshes.CANDLE, _xf(yaw, 1.0, 1.0, Vector3(cx, cy, cz), ct))
		11:
			var id := PropMeshes.GATE_WOOD if hc < 0.45 else PropMeshes.GATE_METAL
			var col := _tint(PAINT_TINTS if hc < 0.45 else METAL_TINTS, hc2)
			_push(ex, id, _xf_fence(pos, yaw, col, origin, 1.7))
			var gc := cos(yaw)
			var gs := sin(yaw)
			var gy0 := _ground_y(x - gc * 1.7, z + gs * 1.7, origin)
			var gy1 := _ground_y(x + gc * 1.7, z - gs * 1.7, origin)
			var gb: PackedFloat32Array = ex.get("gates", PackedFloat32Array())
			gb.append_array(PackedFloat32Array([x, (gy0 + gy1) * 0.5, z, yaw, atan((gy1 - gy0) / 3.4), 0.0 if hc < 0.45 else 1.0, col.r, col.g, col.b]))
			ex["gates"] = gb
		12:
			var id := PropMeshes.FENCE_PICKET if hc < 0.55 else PropMeshes.FENCE_METAL
			var col := _tint(PAINT_TINTS if hc < 0.55 else METAL_TINTS, hc2)
			_push(ex, id, _xf_fence(pos, yaw, col, origin))
		13:
			var id := PropMeshes.WALL_LOW if hc < 0.6 else PropMeshes.WALL_RAIL
			_push(ex, id, _xf_fence(pos, yaw, _tint(WALL_TINTS, hc2), origin))
		14:
			var s := 0.9 + 0.9 * h1
			var col := Color(0.42, 0.54, 0.27).lerp(Color(0.66, 0.62, 0.34), h2 * h2)
			_push(ex, PropMeshes.GRASS, _xf_n(yaw, s, minf(1.4, s * (0.8 + 0.6 * h2)), pos, col, gn))
		15:
			var id := PropMeshes.BAG_ONE if h1 < 0.5 else PropMeshes.BAG_PILE
			var s := 0.85 + 0.3 * h2
			_push(ex, id, _xf_n(yaw, s, s, pos, _tint(BAG_TINTS, h3), gn))
		16:
			_push(ex, PropMeshes.CONTAINER, _xf(yaw, 1.0, 1.0, pos, _tint(BIN_TINTS, h2)))
			cols.append(Vector3(x, z, 0.7))
		17:
			_push(ex, PropMeshes.HYDRANT, _xf(yaw, 1.0, 1.0, pos, Color(0.62, 0.22, 0.18).lerp(Color(0.5, 0.32, 0.26), h2)))
			cols.append(Vector3(x, z, 0.15))
		18:
			var id := PropMeshes.SHRINE_PILLAR
			if h1 >= 0.8:
				id = PropMeshes.SHRINE_IRON
			elif h1 >= 0.45:
				id = PropMeshes.SHRINE_WOOD
			_push(ex, id, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.2 * h2)))
			cols.append(Vector3(x, z, 0.45))
		19:
			_push(ex, PropMeshes.CARPET_BEATER, _xf(yaw, 1.0, 1.0, pos, _tint(BEATER_TINTS, h2)))
		20:
			_push(ex, PropMeshes.PLAYGROUND, _xf_n(yaw, 1.0, 1.0, pos, white.darkened(0.12 * h2), gn))
		21:
			var s := 0.85 + 0.3 * h2
			_push(ex, PropMeshes.HAY_BALE, _xf_n(yaw, s, s, pos, _tint(HAY_TINTS, h3), gn))
			cols.append(Vector3(x, z, 0.7 * s))
		22:
			_push(ex, PropMeshes.WOODPILE, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.2 * h2)))
		23:
			var id := PropMeshes.POLE_CONCRETE if h1 < 0.5 else PropMeshes.POLE_WOOD
			_push(ex, id, _xf(yaw, 1.0, 0.92 + 0.16 * h2, pos, white))
			cols.append(Vector3(x, z, 0.15))
		24:
			var ids := [PropMeshes.SIGN_WARN, PropMeshes.SIGN_PRIO, PropMeshes.SIGN_ROUND, PropMeshes.SIGN_BLUE]
			_push(ex, ids[int(h1 * 4.0) % 4], _xf(yaw, 1.0, 1.0, pos, white.darkened(0.15 * h2)))
			cols.append(Vector3(x, z, 0.06))
		25:
			if h1 < 0.6:
				_push(ex, PropMeshes.PALLET, _xf(yaw, 1.0, 0.5 + 0.5 * h2, pos, white.darkened(0.2 * h3)))
			else:
				_push(ex, PropMeshes.CRATES, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.2 * h3)))
		26:
			var sy := 0.85 + 0.2 * hc + 0.05 * h3
			_push(ex, PropMeshes.HEDGE, _xf_fence(pos, yaw, _tint(HEDGE_TINTS, hc2), origin, 1.0, sy))
		27:
			var s := clampf(rad / 2.0, 0.3, 6.0)
			var fsy := 1.0 + maxf(s - 1.0, 0.0) * 0.35
			_push(ex, PropMeshes.FOUNTAIN, _xf(yaw, s, fsy, pos, _tint(FOUNTAIN_TINTS, h2)))
			_push(ex, PropMeshes.FOUNTAIN_WATER, _xf(yaw, s, fsy, pos, white))
			cols.append(Vector3(x, z, 0.65))
			if s > 1.5:
				var ring := int(TAU * s * 2.05 / 1.1)
				for i in ring:
					var fa := TAU * float(i) / float(ring)
					cols.append(Vector3(x + cos(fa) * s * 2.05, z + sin(fa) * s * 2.05, 0.65))
		28:
			var id := PropMeshes.STATUE if h1 >= 0.3 else PropMeshes.URN
			_push(ex, id, _xf(yaw, 1.0, 1.0, pos, _tint(STATUE_TINTS, h2)))
			cols.append(Vector3(x, z, 0.45))
		29:
			var ci := clampi(int(rad), 0, CAFE_TINTS.size() - 1)
			_push(ex, PropMeshes.CAFE_TOP, _xf(yaw + h2 * 0.4, FURN_SCALE, FURN_SCALE, pos, CAFE_TINTS[ci]))
			_push(ex, PropMeshes.CAFE_BASE, _xf(yaw + h2 * 0.4, FURN_SCALE, FURN_SCALE, pos, white.darkened(0.1 * h3)))
			cols.append(Vector3(x, z, 0.4 * FURN_SCALE))
		30:
			var side := clampf(rad, 1.0, 2.5)
			_push(ex, PropMeshes.PLANTER, _xf(yaw, side, 1.0, pos, white.darkened(0.12 * h3)))
			var cs := 0.8 + 0.2 * side
			var pid := PropMeshes.PLANTER_TREE if h1 < 0.6 else PropMeshes.PLANTER_FLOWERS
			_push(ex, pid, _xf(yaw + h2 * 3.0, cs, cs, pos, white.darkened(0.15 * h3)))
			var n := maxi(1, ceili(side / 1.1))
			var step := side / float(n)
			var cy := cos(yaw)
			var sy := sin(yaw)
			for i in n:
				for j in n:
					var lx := (float(i) + 0.5) * step - side * 0.5
					var lz := (float(j) + 0.5) * step - side * 0.5
					cols.append(Vector3(x + lx * cy + lz * sy, z - lx * sy + lz * cy, step * 0.55))
		31:
			_push(ex, PropMeshes.RACK, _xf(yaw, 1.0, 1.0, pos, white))
			for lx: float in [-0.7, 0.7]:
				cols.append(Vector3(x + lx * cos(yaw), z - lx * sin(yaw), 0.3))
		32:
			_push(ex, PropMeshes.BOLLARD, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.15 * h2)))
			cols.append(Vector3(x, z, 0.12))
		33:
			_push(ex, PropMeshes.ORNATE_LAMP, _xf(yaw, 1.0, 1.0, pos, white))
			var otint := _lamp_tint(pos, origin, false)
			_push(ex, PropMeshes.ORNATE_HEAD, _xf(yaw, 1.0, 1.0, pos, otint))
			_push(ex, PropMeshes.POOL, _xf_n(yaw, 5.5, 1.0, pos + Vector3(0, 0.26, 0), otint, gn))
			cols.append(Vector3(x, z, 0.2))
		34:
			_push(ex, PropMeshes.INFO_BOARD, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.1 * h2)))
			for lx: float in [-0.72, 0.72]:
				cols.append(Vector3(x + lx * cos(yaw), z - lx * sin(yaw), 0.15))
		35:
			var w := clampf(rad, 1.2, 12.0)
			var cs := cos(yaw)
			var sn := sin(yaw)
			var ct := Color(0.74, 0.74, 0.72).lerp(_tint(STONE_TINTS, hc2), 0.35)
			_push(ex, PropMeshes.CULVERT_WALL, _xf_wide(yaw, w, pos, ct))
			_push(ex, PropMeshes.CULVERT_PIPE, _xf(yaw, 1.0, 1.0, pos, ct))
			for sx in [-1.0, 1.0]:
				var lx: float = sx * (w * 0.5 - 0.15)
				var wp := Vector3(x + lx * cs + 0.62 * sn, pos.y, z - lx * sn + 0.62 * cs)
				_push(ex, PropMeshes.CULVERT_WING, _xf(yaw, 1.0, 1.0, wp, ct))
		36:
			_push(ex, PropMeshes.RAILING, _xf_fence(pos, yaw, _tint(RAIL_TINTS, hc2), origin, 1.25))
		37:
			var pc: Color = PICKET_COLS[clampi(int(rad), 0, PICKET_COLS.size() - 1)]
			_push(ex, PropMeshes.VERGE_PICKET, _xf_fence(pos, yaw, pc.darkened(0.08 * hc2), origin))
		38:
			var cid := PropMeshes.CROSS_ORTHO if int(rad) == 1 else PropMeshes.CROSS_LATIN
			_push(ex, cid, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.2 * h2)))
			cols.append(Vector3(x, z, 0.8))
		40:
			_push(ex, PropMeshes.VEG_BED, _xf_n(yaw, 1.0, 1.0, pos, white.darkened(0.15 * h2), gn))
			_push(ex, PropMeshes.VEG_PLANTS, _xf_n(yaw, 1.0, 1.0, pos, _tint(VEG_TINTS, h3), gn))
		41:
			pos.y = _seat_big(ex, 41, pos, yaw, origin, -0.12)
			_push(ex, PropMeshes.GREENHOUSE, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.08 * h2)))
		42:
			_push(ex, PropMeshes.WASH_LINE, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.1 * h2)))
			_push(ex, PropMeshes.WASH_CLOTHES_A if h1 < 0.5 else PropMeshes.WASH_CLOTHES_B, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.12 * h3)))
			for lx: float in [-2.0, 2.0]:
				cols.append(Vector3(x + lx * cos(yaw), z - lx * sin(yaw), 0.15))
		43:
			_push(ex, PropMeshes.DOGHOUSE, _xf(yaw, 1.0, 1.0, pos, _tint(DOG_TINTS, h2)))
			cols.append(Vector3(x, z, 0.55))
		44:
			var variant := int(rad) % 6
			var nch := 2 + variant % 3
			var furn := _tint(FURN_TINTS, h2)
			_push(ex, PropMeshes.GARDEN_TABLE, _xf(yaw, FURN_SCALE, FURN_SCALE, pos, furn))
			for i in nch:
				var ca := h3 * TAU + TAU * float(i) / float(nch)
				var cx := x + cos(ca) * 0.8 * FURN_SCALE
				var cz := z + sin(ca) * 0.8 * FURN_SCALE
				_push(ex, PropMeshes.GARDEN_CHAIR, _xf(atan2(-cos(ca), -sin(ca)), FURN_SCALE, FURN_SCALE, Vector3(cx, _ground_y(cx, cz, origin), cz), furn))
			if variant >= 3:
				_push(ex, PropMeshes.GARDEN_PARASOL, _xf(yaw, FURN_SCALE, FURN_SCALE, pos, _tint(PARASOL_TINTS, h1)))
			cols.append(Vector3(x, z, 0.72 * FURN_SCALE))
		45:
			_push(ex, PropMeshes.BARREL, _xf(yaw, 1.0, 0.9 + 0.2 * h3, pos, _tint(BARREL_TINTS, h2)))
			cols.append(Vector3(x, z, 0.42))
		46:
			_push(ex, PropMeshes.COMPOST, _xf(yaw, 1.0, 1.0, pos, _tint(COMPOST_TINTS, h2)))
			cols.append(Vector3(x, z, 0.65))
		47:
			if int(rad) == 1:
				_push(ex, PropMeshes.TRAMPOLINE, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.1 * h2)))
				_push(ex, PropMeshes.TRAMPOLINE_PAD, _xf(yaw, 1.0, 1.0, pos, _tint(TRAMP_TINTS, h3)))
				cols.append(Vector3(x, z, 0.72))
				for i in 6:
					var ta := TAU * float(i) / 6.0
					cols.append(Vector3(x + cos(ta) * 0.9, z + sin(ta) * 0.9, 0.72))
			else:
				_push(ex, PropMeshes.SWING, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.1 * h2)))
				_push(ex, PropMeshes.SWING_CANOPY, _xf(yaw, 1.0, 1.0, pos, _tint(CANOPY_TINTS, h3)))
		48:
			match int(rad) % 3:
				0:
					_push(ex, PropMeshes.DECO_GNOME, _xf(yaw, 1.0, 0.9 + 0.3 * h2, pos, white.darkened(0.1 * h3)))
					cols.append(Vector3(x, z, 0.2))
				1:
					_push(ex, PropMeshes.DECO_BIRDBATH, _xf(yaw, 1.0, 1.0, pos, _tint(STONE_TINTS, h2)))
					cols.append(Vector3(x, z, 0.3))
				_:
					_push(ex, PropMeshes.DECO_POTS, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.1 * h3)))
		50:
			pos.y = _seat_big(ex, 50, pos, yaw, origin, -0.15)
			_push(ex, PropMeshes.GARAGE_BRICK, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.12 * h2)))
		51:
			pos.y = _seat_big(ex, 51, pos, yaw, origin, -0.15)
			_push(ex, PropMeshes.GARAGE_TIN, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.2 * h2)))
		52:
			pos.y = _seat_big(ex, 52, pos, yaw, origin, -0.15)
			_push(ex, PropMeshes.GARAGE_DOUBLE, _xf(yaw, 1.0, 1.0, pos, white.darkened(0.1 * h2)))
		53:
			_decor_slot(ex, cols, yaw, pos, h2, int(rad))


static func decor_choice(seed_v: int, season: String) -> int:
	var r := _h(float(seed_v), float(seed_v) * 0.37, 31.0)
	if r < DECOR_EMPTY:
		return -1
	var t := (r - DECOR_EMPTY) / (1.0 - DECOR_EMPTY)
	var list: Array = DECOR_BY_SEASON.get(season, DECOR_BY_SEASON["summer"])
	return int(list[mini(int(t * list.size()), list.size() - 1)])


static func _decor_slot(ex: Dictionary, cols: PackedVector3Array, yaw: float, pos: Vector3, h2: float, seed_v: int) -> void:
	var id := decor_choice(seed_v, GameDate.season())
	if id < 0:
		return
	var x := pos.x
	var z := pos.z
	var tint := Color.WHITE.darkened(0.1 * h2)
	var sy := 0.9 + 0.25 * _h(float(seed_v), 1.0, 32.0)
	_push(ex, id, _xf(yaw, 1.0, sy, pos, tint))
	if id == PropMeshes.DECOR_LEAVES or id == PropMeshes.DECOR_SUNFLOWERS:
		return
	var rad := 0.3
	if id == PropMeshes.DECOR_SPRUCE:
		rad = 0.45
	cols.append(Vector3(x, z, rad))
