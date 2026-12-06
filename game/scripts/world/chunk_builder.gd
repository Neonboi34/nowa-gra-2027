class_name ChunkBuilder
extends RefCounted

const GROUND_LAYERS := ["shore", "marsh", "rail", "road", "gravel", "flower", "plaza", "sidewalk", "curb", "marks"]
const SUB_LEN := 4.0
const DRAPE_TOL := 0.35

const RES_COLORS := [
	Color(0.62, 0.6, 0.56), Color(0.72, 0.66, 0.55), Color(0.76, 0.7, 0.5),
	Color(0.6, 0.66, 0.55), Color(0.58, 0.64, 0.68), Color(0.72, 0.6, 0.55),
]
const KAM_COLORS := [
	Color(0.72, 0.58, 0.36), Color(0.74, 0.5, 0.42), Color(0.8, 0.74, 0.58),
	Color(0.58, 0.56, 0.52), Color(0.66, 0.6, 0.46),
]
const SHOP_COLORS := [
	Color(0.72, 0.68, 0.58), Color(0.62, 0.6, 0.56), Color(0.7, 0.62, 0.5), Color(0.55, 0.36, 0.28),
]
const HOUSE_COLORS := [
	Color(0.78, 0.72, 0.58), Color(0.76, 0.68, 0.46), Color(0.52, 0.28, 0.2), Color(0.66, 0.62, 0.55),
	Color(0.7, 0.7, 0.66), Color(0.74, 0.6, 0.52), Color(0.6, 0.55, 0.42),
]
const BARN_COLORS := [
	Color(0.36, 0.26, 0.18), Color(0.3, 0.22, 0.17), Color(0.42, 0.2, 0.15), Color(0.45, 0.42, 0.38),
]
const ROOF_BARN := [Color(0.3, 0.3, 0.32), Color(0.34, 0.26, 0.2), Color(0.4, 0.22, 0.17)]
const IND_COLORS := [
	Color(0.55, 0.56, 0.55), Color(0.62, 0.64, 0.62), Color(0.36, 0.45, 0.38),
	Color(0.38, 0.4, 0.43), Color(0.55, 0.4, 0.3),
]
const ROOF_FLAT := [Color(0.34, 0.34, 0.35), Color(0.42, 0.4, 0.37), Color(0.28, 0.29, 0.31)]
const ACCENT_COLS := [Color(0.7, 0.45, 0.25), Color(0.35, 0.5, 0.55), Color(0.55, 0.22, 0.2), Color(0.8, 0.65, 0.25)]
const SIGN_COLS := [Color(0.55, 0.2, 0.18), Color(0.2, 0.35, 0.5), Color(0.25, 0.42, 0.3), Color(0.72, 0.58, 0.2), Color(0.3, 0.3, 0.32)]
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
const WILD_COLS := [Color(0.85, 0.84, 0.78), Color(0.85, 0.75, 0.2), Color(0.42, 0.5, 0.82), Color(0.78, 0.28, 0.26), Color(0.7, 0.5, 0.78)]
const ROOF_HOUSE := [
	Color(0.5, 0.24, 0.17), Color(0.36, 0.24, 0.18), Color(0.24, 0.25, 0.27), Color(0.4, 0.36, 0.33),
	Color(0.3, 0.4, 0.33), Color(0.3, 0.31, 0.34), Color(0.5, 0.24, 0.17),
]


static func build(data: Dictionary) -> Dictionary:
	var out := {}
	var layers: Dictionary = data.get("layers", {})
	var origin: Array = data["origin"]
	if Terrain.loaded():
		out["terrain"] = _terrain_arrays(origin, float(data.get("size", 256.0)))
	var ground := {}
	for layer in GROUND_LAYERS:
		var flat: Array = layers.get(layer, []) if layers.has(layer) else data.get(layer, [])
		if flat.is_empty():
			continue
		var uv_rot := float(data.get("plaza_axis", 0.0)) if layer == "plaza" else 0.0
		var fine: bool = layer == "flower" or layer == "gravel"
		ground[layer] = _ground_arrays(flat, Mats.LAYER_HEIGHT[layer] + (0.03 if fine else 0.0), Mats.LAYER_UV[layer], origin, uv_rot, 2.0 if fine else SUB_LEN)
	out["ground"] = ground
	if data.has("splat"):
		var img := Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(data["splat"])) == OK:
			out["splat"] = img
	var b := _building_arrays(data.get("buildings", []), origin)
	out["walls"] = b[0]
	out["roofs"] = b[1]
	var faces: PackedVector3Array = b[2]
	var extra: Array = []
	for part: Dictionary in [WaterBuilder.build(data, origin), CropBuilder.build(data, origin)]:
		extra.append_array(part.get("meshes", []))
		var pf: PackedVector3Array = part.get("faces", PackedVector3Array())
		faces.append_array(pf)
	out["faces"] = faces
	out["extra"] = extra
	var hk := _hash_keys(data.get("hk", []))
	out["trees"] = _tree_transforms(data.get("trees", []), origin, hk)
	var props := _prop_buffers(data.get("props", []), origin, hk)
	var tc: PackedVector3Array = out["trees"]["cols"]
	tc.append_array(props["cols"])
	out["trees"]["cols"] = tc
	props.erase("cols")
	var all_faces: PackedVector3Array = out["faces"]
	all_faces.append_array(props["box_faces"])
	out["faces"] = all_faces
	props.erase("box_faces")
	out["sight"] = Sight.build_index(data.get("buildings", []), origin)
	out["water_index"] = _water_index(layers.get("water", []) if layers.has("water") else data.get("water", []))
	out["props"] = props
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
		_kind = -1
		var c := (_a + _b) * 0.5
		var span := _a.distance_to(_b)
		var ya := ChunkBuilder._ground_y(_a.x, _a.y, _origin)
		var yb := ChunkBuilder._ground_y(_b.x, _b.y, _origin)
		var ym := ChunkBuilder._ground_y(c.x, c.y, _origin)
		var y_lo := minf(ya, minf(yb, ym)) - 0.3
		var y_hi := maxf(ya, maxf(yb, ym)) + _h
		var basis := Basis(Vector3.UP, _yaw)
		var hx := span * 0.5 + 0.05
		var hz := _thick * 0.5
		var mid := Vector3(c.x, (y_lo + y_hi) * 0.5, c.y)
		var hy := (y_hi - y_lo) * 0.5
		var p: Array[Vector3] = []
		for sy in [-1.0, 1.0]:
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					p.append(mid + basis * Vector3(sx * hx, sy * hy, sz * hz))
		for q in [[4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
			faces.append_array(PackedVector3Array([p[q[0]], p[q[1]], p[q[2]], p[q[0]], p[q[2]], p[q[3]]]))


static func _terrain_arrays(origin: Array, size: float) -> Array:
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
			verts[k] = Vector3(float(i) * c, Terrain.grid_height(gx, gz), float(j) * c)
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


static func _ground_arrays(flat: Array, lh: float, uvs: float, origin: Array, uv_rot: float = 0.0, sub_len: float = SUB_LEN) -> Array:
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
	var rc := cos(uv_rot)
	var rs := sin(uv_rot)
	var tris := flat.size() / 6
	for t in tris:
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
				verts.append(Vector3(p.x, g.x + lh, p.y))
				normals.append(Vector3(g.y, g.z, g.w))
				uv.append(Vector2(wx * rc + wz * rs, wz * rc - wx * rs) * uvs)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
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
	var rv := PackedVector3Array()
	var rn := PackedVector3Array()
	var ru := PackedVector2Array()
	var rc := PackedColorArray()
	var faces := PackedVector3Array()
	var kind_id := 0.0
	var style := 0.0
	var lo := 0.0
	var fh := 3.0

	func w_vert(p: Vector3, n: Vector3, u: float, col: Color, nowin: bool) -> void:
		wv.append(p)
		wn.append(n)
		wu.append(Vector2(u, (p.y - lo) / fh))
		wu2.append(Vector2(kind_id + (8.0 if nowin else 0.0), style))
		wc.append(col)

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

	func w_tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua: float, ub: float, uc: float, col: Color) -> void:
		w_vert(a, n, ua, col, true)
		w_vert(b, n, ub, col, true)
		w_vert(c, n, uc, col, true)
		faces.append(a)
		faces.append(b)
		faces.append(c)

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
		return [walls if wv.size() > 0 else [], roofs if rv.size() > 0 else [], faces]


static func _bh(hs: int, k: int) -> float:
	var v := sin(float(hs % 100003) * 12.9898 + float(k) * 78.233) * 43758.5453
	return v - floorf(v)


static func _shade(c: Color, k: float, a: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, a)


static func _v3(v: Vector2, y: float) -> Vector3:
	return Vector3(v.x, y, v.y)


static func _building_arrays(blds: Array, origin: Array) -> Array:
	var ox: float = origin[0]
	var oz: float = origin[1]
	var terrain := Terrain.loaded()
	var acc := BldAcc.new()
	for b in blds:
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
		var lo := 0.0
		var hi := 0.0
		if terrain:
			lo = INF
			hi = -INF
			for i in n:
				var gh := Terrain.height(pts[i].x + ox, pts[i].y + oz)
				lo = minf(lo, gh)
				hi = maxf(hi, gh)
		_add_building(acc, pts, tris, h, kind, hs, lo, hi, 1.0 if area >= 0.0 else -1.0, b)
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


static func _add_tower(acc: BldAcc, pts: PackedVector2Array, info: Dictionary, h: float, lo: float, hi: float, orthodox: bool, roof_col: Color, wall_col: Color, trim: Color, seed_a: float, townhall: bool = false, hs: int = 0) -> void:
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
	var base_y := lo - 0.8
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


static func _add_building(acc: BldAcc, pts: PackedVector2Array, tris: Array, h: float, kind: String, hs: int, lo: float, hi: float, osign: float, info: Dictionary = {}) -> void:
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
	var wk := 0.78 if rf else 0.62
	var wall_top := hi + h
	var ridge := wall_top
	if pitched > 0:
		if hall:
			var rise := clampf(hw * 0.16, 0.7, 1.6)
			wall_top = hi + h - rise
			ridge = hi + h
		elif barn:
			wall_top = maxf(lo + 0.5 * h, hi + 2.2)
			ridge = minf(hi + h + 0.8, wall_top + hw * 0.9)
		else:
			wall_top = maxf(lo + wk * h, hi + 2.5)
			ridge = minf(maxf(hi + h, wall_top + 1.3), wall_top + hw * 0.95)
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
	acc.style = float(lm_id) + 0.9 * _bh(hs, 1) if kid == 7 else _bh(hs, 1) + (2.0 if rynek else 0.0)
	acc.lo = lo
	acc.fh = wallh / float(nf)
	var fh := acc.fh
	var base_y := lo - 0.8
	var seed_a := fposmod(float(hs) * 0.61803, 1.0)
	var lm_u0 := PackedFloat32Array()
	var lm_u1 := PackedFloat32Array()
	var lm_nw := PackedFloat32Array()
	if kid == 7:
		var runs := _lm_runs(pts, cw)
		lm_u0 = runs[0]
		lm_u1 = runs[1]
		lm_nw = runs[2]
	var accent := kid == 1 and _bh(hs, 7) < 0.3
	var accent_col: Color = _pick(ACCENT_COLS, hs >> 5)
	var balc := kid == 1 and rect and _bh(hs, 8) < 0.5
	var sign_col: Color = _pick(SIGN_COLS, hs >> 4)
	var sign_i := 0
	var best := 0.0
	for i in n:
		var l := pts[i].distance_to(pts[(i + 1) % n])
		if l > best:
			best = l
			sign_i = i
	var slab_col := wall_col.lerp(CAP_COL, 0.5)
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
			var co := nrm2 * 0.2
			var tcol := _shade(trim_col, shade, seed_a)
			acc.w_quad(p0 + co, p1 + co, wall_top - 0.6, wall_top, nrm, u0, u1, tcol, tcol, true, false)
			acc.r_flat_quad(p0 + co, p1 + co, p1, p0, wall_top, trim_col)
		else:
			acc.w_quad(p0, p1, base_y, wall_top, nrm, u0, u1, c_lo, c_hi, false, true)
			if rynek:
				var rco := nrm2 * 0.18
				var rtc := _shade(trim_col, shade, seed_a)
				acc.w_quad(p0 + rco, p1 + rco, wall_top - 0.5, wall_top, nrm, u0, u1, rtc, rtc, true, false)
				acc.r_flat_quad(p0 + rco, p1 + rco, p1, p0, wall_top, trim_col)
		if pitched == 0 and par_h > 0.0:
			var pc := _shade(wall_col, shade * 0.86, seed_a)
			var outer := nrm2 * par_off
			if par_off > 0.0:
				acc.w_quad(p0 + outer, p1 + outer, wall_top - 0.45, wall_top + par_h, nrm, u0, u1, pc, pc, true, true)
			else:
				acc.w_quad(p0, p1, wall_top, wall_top + par_h, nrm, u0, u1, pc, pc, true, true)
			var inner := -nrm2 * 0.28
			acc.r_flat_quad(p0 + outer, p1 + outer, p1 + inner, p0 + inner, wall_top + par_h, CAP_COL)
		if kid == 3 and i == sign_i:
			var off := nrm2 * 0.1
			var sc := _shade(sign_col, shade, seed_a)
			acc.w_quad(p0 + off + dir * 0.4, p1 + off - dir * 0.4, lo + fh * 0.76, lo + fh * 0.97, nrm, u0, u1, sc, sc, true, false)
		if accent and cells >= 4 and ln >= 12.0:
			var bi := cells / 2
			var a0 := p0 + dir * (ln * float(bi) / float(cells))
			var a1 := p0 + dir * (ln * float(bi + 1) / float(cells))
			var off := nrm2 * 0.05
			var ac := _shade(accent_col, shade, seed_a)
			acc.w_quad(a0 + off, a1 + off, base_y, wall_top, nrm, u0 + float(bi), u0 + float(bi + 1), ac, _shade(accent_col, shade * 0.93, seed_a), false, false)
		if balc and ln >= 12.0:
			var bc := _shade(slab_col, shade, 1.0)
			var bi := 1
			while bi < cells - 1:
				var mid := p0 + dir * (ln * (float(bi) + 0.5) / float(cells))
				var a0 := mid - dir * 0.95
				var a1 := mid + dir * 0.95
				var f2 := a0 + nrm2 * 1.1
				var f3 := a1 + nrm2 * 1.1
				for k in range(1, nf):
					var y := lo + float(k) * fh
					acc.r_flat_quad(a0, a1, f3, f2, y, bc)
					acc.r_side(f2, f3, y - 0.14, y + 0.85, nrm, bc)
				bi += 2
		u0 = fmod(u1, 64.0)
	if kid == 7 and info.has("tw"):
		_add_tower(acc, pts, info, h, lo, hi, lm_orth, roof_col, wall_col, trim_col, seed_a, lm_id == 2, hs)
	if not plan.is_empty():
		_emit_inset(acc, plan, wall_top, roof_col)
		return
	if pitched > 0:
		_roof_pitched(acc, q, wall_top, ridge, pitched == 2, 0.15 if hall else (0.5 if barn else 0.4), roof_col, wall_col, seed_a)
		if kid == 0:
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
				var y_roof := ridge - absf(wo) * slope
				acc.r_box(c, ux, 0.28, 0.28, y_roof - 0.3, ridge + 0.8, brick, brick * 0.7)
		if rf and kid >= 1 and kid <= 3:
			_add_dormers(acc, cen, ux, wx, hl, hw, wall_top, ridge, wall_col, roof_col)
		return
	for k in range(0, tris.size(), 2):
		var pr := Vector3(tris[k], wall_top, tris[k + 1])
		acc.r_vert(pr, Vector3.UP, Vector2(pr.x, pr.z) * 0.12, roof_col)
	if rect and kid == 1:
		var cnt := 1 + (1 if _bh(hs, 20) > 0.5 else 0)
		for bi in cnt:
			var sgn := 1.0 if bi == 0 else -1.0
			var bx := minf(1.4 + 0.6 * _bh(hs, 21 + bi), hl * 0.3)
			var bz := minf(1.2 + 0.4 * _bh(hs, 23 + bi), hw * 0.4)
			var c := cen + ux * (sgn * hl * 0.45 * (0.6 + 0.4 * _bh(hs, 25 + bi))) + wx * (hw * 0.3 * (_bh(hs, 27 + bi) - 0.5) * 2.0)
			var bh := 2.3 + 0.5 * _bh(hs, 29 + bi)
			acc.r_box(c, ux, bx, bz, wall_top - 0.1, wall_top + bh, _shade(wall_col, 0.82, 1.0), CAP_COL)
	elif rect and hall and _bh(hs, 31) < 0.55:
		var c := cen + ux * (hl * 0.3 * (_bh(hs, 32) - 0.5) * 2.0)
		acc.r_box(c, ux, 0.9, 0.9, wall_top - 0.1, wall_top + 1.0, _shade(wall_col, 0.8, 1.0), CAP_COL)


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


static func _add_dormers(acc: BldAcc, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float, eaves: float, ridge: float, wall_col: Color, roof_col: Color) -> void:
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
	var wall := wall_col.lightened(0.05)
	for si in 2:
		var sg := 1.0 if si == 0 else -1.0
		var out := wx * sg
		var out3 := Vector3(out.x, 0.0, out.y)
		for k in cnt:
			var along := -half_r + (float(k) + 0.5) * step
			var c := cen + ux * along + out * wo
			var yb := ridge - wo * slope - 0.6 * slope - 0.1
			acc.r_box(c, ux, 0.5, 0.5, yb, yb + 1.3, wall, roof_col)
			var fc := c + out * 0.52
			acc.r_side(fc - ux * 0.25, fc + ux * 0.25, yb + 0.25, yb + 1.0, out3, glass)
			var apex := _v3(c, yb + 1.9)
			var k0 := c - ux * 0.58 - out * 0.58
			var k1 := c + ux * 0.58 - out * 0.58
			var k2 := c + ux * 0.58 + out * 0.58
			var k3 := c - ux * 0.58 + out * 0.58
			var ks: Array[Vector2] = [k0, k1, k2, k3]
			for i in 4:
				acc.r_pitch_tri(_v3(ks[i], yb + 1.3), _v3(ks[(i + 1) % 4], yb + 1.3), apex, roof_col, ux, wx)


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


static func _xf(yaw: float, sx: float, sy: float, pos: Vector3, col: Color) -> PackedFloat32Array:
	var c := cos(yaw)
	var s := sin(yaw)
	return PackedFloat32Array([
		c * sx, 0.0, s * sx, pos.x,
		0.0, sy, 0.0, pos.y,
		-s * sx, 0.0, c * sx, pos.z,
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


static func _fence_run(runs: BoxRuns, kind: int, x: float, z: float, yaw: float, hp: Vector2) -> void:
	var hc := _h(floorf(hp.x / 14.0), floorf(hp.y / 14.0), 21.0)
	match kind:
		12:
			runs.add(12, x, z, yaw, 1.25, 0.2, 1.3)
		36:
			runs.add(36, x, z, yaw, 1.25, 0.15, 1.1)
		37:
			runs.add(37, x, z, yaw, 1.25, 0.15, 1.05)
		13:
			runs.add(13 if hc < 0.6 else 113, x, z, yaw, 1.25, 0.4, 1.25 if hc < 0.6 else 1.5)
		_:
			runs.add(26, x, z, yaw, 1.0, 0.7, 1.0)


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


static func _tree_transforms(trees: Array, origin: Array, hk: Dictionary = {}) -> Dictionary:
	var trunk := PackedFloat32Array()
	var cols := PackedVector3Array()
	var blob := PackedFloat32Array()
	var conifer := PackedFloat32Array()
	for t in trees:
		var x: float = t[0]
		var z: float = t[1]
		var s: float = t[2]
		var v: int = t[3]
		var gy := _ground_y(x, z, origin)
		var hp := _hash_pos(hk, x, z)
		var h1 := _h(hp.x, hp.y, 1.0)
		var h2 := _h(hp.x, hp.y, 2.0)
		var h3 := _h(hp.x, hp.y, 3.0)
		var yaw := h1 * TAU
		var is_conifer := h2 < (0.72 if v == 0 else 0.06)
		if is_conifer:
			var r := s * 0.82
			var height := 4.0 + s * 3.1 * (0.85 + 0.3 * h3)
			var col := Color(0.09, 0.18, 0.11).lerp(Color(0.14, 0.25, 0.13), h3)
			conifer.append_array(_xf(yaw, r, height - 1.1, Vector3(x, gy + 1.1, z), col))
			trunk.append_array(_xf(yaw, 0.09 + s * 0.04, 1.6, Vector3(x, gy - 0.2, z), Color(0.27, 0.19, 0.13)))
			cols.append(Vector3(x, z, 0.09 + s * 0.04))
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
			blob.append_array(_xf(yaw, r, r * (0.8 + 0.15 * h2), Vector3(x, gy + cy, z), col))
			var bark := Color(0.3, 0.22, 0.15) if h1 > 0.2 else Color(0.7, 0.68, 0.63)
			trunk.append_array(_xf(yaw, 0.1 + s * 0.05, cy + 0.2, Vector3(x, gy - 0.2, z), bark))
			cols.append(Vector3(x, z, 0.1 + s * 0.05))
	return {TreeMeshes.TRUNK: trunk, TreeMeshes.BLOB: blob, TreeMeshes.CONIFER: conifer, "cols": cols}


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
		var hp := _hash_pos(hk, x, z)
		var h1 := _h(hp.x, hp.y, 11.0)
		var h2 := _h(hp.x, hp.y, 12.0)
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
			_extra_prop(ex, cols, kind, yaw, pos, gn, h1, h2, origin, rad, hp)
			continue
		match kind:
			3:
				var r := 0.55 + 0.6 * h1
				var col: Color = BUSH_COLS[int(h2 * BUSH_COLS.size()) % BUSH_COLS.size()]
				var sy := r * (0.7 + 0.2 * h2)
				var gb := _ground_max(x, z, r * 0.8, origin)
				bush.append_array(_xf(yaw, r, sy, Vector3(x, gb + sy * 0.85, z), col))
			4:
				var s := 0.8 + 0.5 * h1
				var bp := Vector3(x, _ground_max(x, z, 0.8 * s, origin), z)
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
				tuft.append_array(_xf(yaw, s, s * (0.8 + 0.5 * h2), pos, Color(0.42, 0.56, 0.26).lerp(Color(0.62, 0.62, 0.32), h2)))
			9:
				var s := 0.8 + 0.6 * h1
				pos.y = _ground_max(x, z, 0.3 * s, origin)
				tuft.append_array(_xf(yaw, s * 0.8, s, pos, Color(0.4, 0.55, 0.26)))
				wild.append_array(_xf(yaw, s, s, pos, WILD_COLS[int(h2 * WILD_COLS.size()) % WILD_COLS.size()]))
			0:
				bench.append_array(_xf(yaw, 1.0, 1.0, pos, white))
			1:
				street_lamp.append_array(_xf(yaw, 1.0, 1.0, pos, white))
				lamp_head.append_array(_xf(yaw, 1.0, 1.0, pos, white))
				var head := pos + Vector3(-sin(yaw), 0, -cos(yaw)) * 1.6
				head.y = _ground_y(head.x, head.z, origin)
				pool.append_array(_xf_n(yaw, 6.5, 1.0, head + Vector3(0, 0.26, 0), white, _ground_n(head.x, head.z, origin)))
				cols.append(Vector3(x, z, 0.12))
			_:
				park_lamp.append_array(_xf(yaw, 1.0, 1.0, pos, white))
				park_head.append_array(_xf(yaw, 1.0, 1.0, pos, white))
				pool.append_array(_xf_n(yaw, 4.5, 1.0, pos + Vector3(0, 0.26, 0), white, gn))
				cols.append(Vector3(x, z, 0.1))
	if ex.has(PropMeshes.POOL):
		pool.append_array(ex[PropMeshes.POOL])
		ex.erase(PropMeshes.POOL)
	runs.flush()
	var out := {"box_faces": runs.faces,PropMeshes.BENCH: bench, PropMeshes.STREET_LAMP: street_lamp, PropMeshes.PARK_LAMP: park_lamp,
		PropMeshes.LAMP_HEAD: lamp_head, PropMeshes.PARK_HEAD: park_head, PropMeshes.POOL: pool,
		PropMeshes.BIN: bin, PropMeshes.LITTER: litter, PropMeshes.FLOWER_BED: bed, PropMeshes.FLOWER_HEADS: heads,
		PropMeshes.TUFT: tuft, PropMeshes.WILD_HEADS: wild, PropMeshes.ROCK: rock, PropMeshes.BUSH: bush, "cols": cols}
	out.merge(ex)
	return out


const STONE_TINTS := [Color(0.5, 0.5, 0.52), Color(0.72, 0.72, 0.7), Color(0.68, 0.62, 0.52), Color(0.32, 0.33, 0.35), Color(0.6, 0.58, 0.56)]
const PAINT_TINTS := [Color(0.78, 0.66, 0.5), Color(0.62, 0.62, 0.6), Color(0.52, 0.6, 0.52), Color(0.82, 0.8, 0.74), Color(0.5, 0.56, 0.64)]
const METAL_TINTS := [Color(0.5, 0.62, 0.55), Color(0.6, 0.62, 0.66), Color(0.8, 0.56, 0.45), Color(0.45, 0.5, 0.55)]
const WALL_TINTS := [Color(0.72, 0.52, 0.44), Color(0.84, 0.8, 0.72), Color(0.68, 0.68, 0.66)]
const BIN_TINTS := [Color(0.34, 0.46, 0.34), Color(0.52, 0.53, 0.55), Color(0.3, 0.38, 0.54)]
const BAG_TINTS := [Color(0.2, 0.2, 0.22), Color(0.3, 0.34, 0.42), Color(0.42, 0.46, 0.4), Color(0.7, 0.7, 0.66)]
const HAY_TINTS := [Color(0.95, 0.85, 0.55), Color(0.92, 0.8, 0.5), Color(0.46, 0.54, 0.48), Color(0.82, 0.84, 0.8)]
const CANDLE_TINTS := [Color(0.75, 0.14, 0.1), Color(0.85, 0.5, 0.12), Color(0.88, 0.84, 0.7), Color(0.75, 0.14, 0.1)]
const HEDGE_TINTS := [Color(0.18, 0.32, 0.14), Color(0.22, 0.36, 0.15), Color(0.15, 0.27, 0.13), Color(0.26, 0.38, 0.17)]
const FOUNTAIN_TINTS := [Color(0.82, 0.82, 0.8), Color(0.7, 0.7, 0.68), Color(0.76, 0.74, 0.7)]
const STATUE_TINTS := [Color(0.9, 0.9, 0.88), Color(0.74, 0.74, 0.72), Color(0.6, 0.62, 0.6), Color(0.8, 0.78, 0.74)]
const CAFE_TINTS := [Color(0.95, 0.91, 0.78), Color(0.96, 0.96, 0.95), Color(0.62, 0.16, 0.16), Color(0.16, 0.38, 0.24)]
const BEATER_TINTS :=[Color(0.85, 0.55, 0.45), Color(0.5, 0.65, 0.75), Color(0.55, 0.72, 0.55), Color(0.8, 0.8, 0.8)]


static func _push(ex: Dictionary, id: int, arr: PackedFloat32Array) -> void:
	if not ex.has(id):
		ex[id] = PackedFloat32Array()
	ex[id].append_array(arr)


static func _tint(list: Array, v: float) -> Color:
	return list[int(v * list.size()) % list.size()]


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
	return PackedFloat32Array([
		c, 0.0, s, pos.x,
		(y1 - y0) / (half * 2.0), sy, 0.0, (y0 + y1) * 0.5,
		-s, 0.0, c, pos.z,
		col.r, col.g, col.b, 1.0])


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
			_push(ex, id, _xf_n(yaw, s, s, pos, _tint(STONE_TINTS, h2), gn))
			if h3 > 0.4:
				var c := cos(yaw)
				var sn := sin(yaw)
				var sides: Array = [-0.27, 0.27] if h2 > 0.75 else [0.27 if h1 > 0.5 else -0.27]
				for lx: float in sides:
					var cx: float = x + lx * s * c + (-0.58 * s) * sn
					var cz: float = z - lx * s * sn + (-0.58 * s) * c
					var ct := _tint(CANDLE_TINTS, _h(cx, cz, 14.0))
					_push(ex, PropMeshes.CANDLE, _xf(yaw, 1.0, 1.0, Vector3(cx, _ground_y(cx, cz, origin) + 0.13, cz), ct))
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
			_push(ex, PropMeshes.GRASS, _xf_n(yaw, s, s * (0.8 + 0.6 * h2), pos, col, gn))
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
			_push(ex, PropMeshes.CAFE_TOP, _xf(yaw + h2 * 0.4, 1.0, 1.0, pos, CAFE_TINTS[ci]))
			_push(ex, PropMeshes.CAFE_BASE, _xf(yaw + h2 * 0.4, 1.0, 1.0, pos, white.darkened(0.1 * h3)))
			cols.append(Vector3(x, z, 0.4))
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
			_push(ex, PropMeshes.ORNATE_HEAD, _xf(yaw, 1.0, 1.0, pos, white))
			_push(ex, PropMeshes.POOL, _xf_n(yaw, 5.5, 1.0, pos + Vector3(0, 0.26, 0), white, gn))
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
