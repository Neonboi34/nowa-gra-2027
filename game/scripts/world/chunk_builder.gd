class_name ChunkBuilder
extends RefCounted

const GROUND_LAYERS := ["water", "rail", "road", "sidewalk", "curb", "marks"]
const SUB_LEN := 4.0

const RES_COLORS := [
	Color(0.93, 0.89, 0.78), Color(0.86, 0.86, 0.84), Color(0.94, 0.86, 0.66),
	Color(0.88, 0.76, 0.74), Color(0.76, 0.84, 0.88), Color(0.82, 0.86, 0.74),
]
const HOUSE_COLORS := [
	Color(0.96, 0.95, 0.9), Color(0.92, 0.84, 0.68), Color(0.84, 0.7, 0.5), Color(0.9, 0.9, 0.86),
]
const IND_COLORS := [
	Color(0.7, 0.72, 0.74), Color(0.6, 0.64, 0.7), Color(0.66, 0.55, 0.46), Color(0.78, 0.78, 0.74),
]
const ROOF_FLAT := [Color(0.42, 0.42, 0.44), Color(0.5, 0.49, 0.47), Color(0.36, 0.37, 0.4)]
const BUSH_COLS := [Color(0.2, 0.34, 0.14), Color(0.25, 0.4, 0.16), Color(0.17, 0.3, 0.15), Color(0.3, 0.42, 0.18)]
const FLOWER_COLS := [Color(0.9, 0.2, 0.22), Color(0.95, 0.8, 0.2), Color(0.85, 0.45, 0.75), Color(0.95, 0.95, 0.92), Color(0.55, 0.4, 0.9), Color(1.0, 0.55, 0.2)]
const WILD_COLS := [Color(0.95, 0.95, 0.9), Color(0.95, 0.85, 0.2), Color(0.45, 0.55, 0.95), Color(0.9, 0.3, 0.3), Color(0.8, 0.55, 0.9)]
const ROOF_HOUSE := [Color(0.55, 0.26, 0.2), Color(0.38, 0.32, 0.3), Color(0.32, 0.34, 0.38)]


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
		ground[layer] = _ground_arrays(flat, Mats.LAYER_HEIGHT[layer], Mats.LAYER_UV[layer], origin)
	out["ground"] = ground
	if data.has("splat"):
		var img := Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(data["splat"])) == OK:
			out["splat"] = img
	var b := _building_arrays(data.get("buildings", []), origin)
	out["walls"] = b[0]
	out["roofs"] = b[1]
	out["faces"] = b[2]
	out["trees"] = _tree_transforms(data.get("trees", []), origin)
	var props := _prop_buffers(data.get("props", []), origin)
	var tc: PackedVector3Array = out["trees"]["cols"]
	tc.append_array(props["cols"])
	out["trees"]["cols"] = tc
	props.erase("cols")
	out["props"] = props
	return out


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


static func _ground_arrays(flat: Array, lh: float, uvs: float, origin: Array) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var ox: float = origin[0]
	var oz: float = origin[1]
	var terrain := Terrain.loaded()
	var lim2 := SUB_LEN * SUB_LEN
	var st := PackedVector2Array()
	var cache := {}
	var tris := flat.size() / 6
	for t in tris:
		var a := Vector2(flat[t * 6], flat[t * 6 + 1])
		var b := Vector2(flat[t * 6 + 2], flat[t * 6 + 3])
		var c := Vector2(flat[t * 6 + 4], flat[t * 6 + 5])
		if not terrain:
			for p in [a, b, c]:
				verts.append(Vector3(p.x, lh, p.y))
				normals.append(Vector3.UP)
				uv.append(Vector2((p.x + ox) * uvs, (p.y + oz) * uvs))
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
			for p in [a, b, c]:
				var wx: float = p.x + ox
				var wz: float = p.y + oz
				var g: Vector4 = cache.get(p, Vector4.INF)
				if g.x == INF:
					var nr := Terrain.normal(wx, wz, 2.0)
					g = Vector4(Terrain.height(wx, wz), nr.x, nr.y, nr.z)
					cache[p] = g
				verts.append(Vector3(p.x, g.x + lh, p.y))
				normals.append(Vector3(g.y, g.z, g.w))
				uv.append(Vector2(wx * uvs, wz * uvs))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
	return arr


static func _pick(list: Array, seed_v: int) -> Color:
	return list[absi(seed_v) % list.size()]


static func _building_arrays(blds: Array, origin: Array) -> Array:
	var ox: float = origin[0]
	var oz: float = origin[1]
	var terrain := Terrain.loaded()
	var wv := PackedVector3Array()
	var wn := PackedVector3Array()
	var wu := PackedVector2Array()
	var wc := PackedColorArray()
	var rv := PackedVector3Array()
	var rn := PackedVector3Array()
	var ru := PackedVector2Array()
	var rc := PackedColorArray()
	for b in blds:
		var ring: Array = b["r"]
		var tris: Array = b["t"]
		var h: float = b["h"]
		var kind: String = b["k"]
		var n := ring.size() / 2
		if n < 3:
			continue
		var hs := int(float(ring[0]) * 13.0) * 31 + int(float(ring[1]) * 7.0)
		var wall_col: Color
		var roof_col: Color
		match kind:
			"industrial", "hall", "shop":
				wall_col = _pick(IND_COLORS, hs)
				roof_col = _pick(ROOF_FLAT, hs >> 3)
			"house", "farm":
				wall_col = _pick(HOUSE_COLORS, hs)
				roof_col = _pick(ROOF_HOUSE, hs >> 3)
			_:
				wall_col = _pick(RES_COLORS, hs)
				roof_col = _pick(ROOF_FLAT, hs >> 3)
		var floor_h := 3.0
		var bottom := 0.0
		var top := h
		if terrain:
			var lo := INF
			var hi := -INF
			for i in n:
				var gh := Terrain.height(float(ring[i * 2]) + ox, float(ring[i * 2 + 1]) + oz)
				lo = minf(lo, gh)
				hi = maxf(hi, gh)
			bottom = lo - 0.8
			top = hi + h
		var v1 := (top - bottom) / floor_h
		var u0 := 0.0
		for i in n:
			var j := (i + 1) % n
			var p0 := Vector3(ring[i * 2], bottom, ring[i * 2 + 1])
			var p1 := Vector3(ring[j * 2], bottom, ring[j * 2 + 1])
			var e := p1 - p0
			var ln := e.length()
			if ln < 0.01:
				continue
			var nrm := Vector3(e.z, 0, -e.x) / ln
			var u1 := u0 + ln / 3.0
			var shade := 0.9 + 0.1 * nrm.dot(Vector3(0.6, 0, -0.8))
			var col := wall_col * Color(shade, shade, shade, 1.0)
			col.a = fposmod(float(hs) * 0.61803, 1.0)
			var tp0 := Vector3(p0.x, top, p0.z)
			var tp1 := Vector3(p1.x, top, p1.z)
			var quad := [[p0, Vector2(u0, v1)], [p1, Vector2(u1, v1)], [tp1, Vector2(u1, 0)], [p0, Vector2(u0, v1)], [tp1, Vector2(u1, 0)], [tp0, Vector2(u0, 0)]]
			for q in quad:
				wv.append(q[0])
				wn.append(nrm)
				wu.append(q[1])
				wc.append(col)
			u0 = fmod(u1, 64.0)
		for k in range(0, tris.size(), 2):
			var p := Vector3(tris[k], top, tris[k + 1])
			rv.append(p)
			rn.append(Vector3.UP)
			ru.append(Vector2(p.x, p.z) * 0.15)
			rc.append(roof_col)
	var walls := []
	walls.resize(Mesh.ARRAY_MAX)
	walls[Mesh.ARRAY_VERTEX] = wv
	walls[Mesh.ARRAY_NORMAL] = wn
	walls[Mesh.ARRAY_TEX_UV] = wu
	walls[Mesh.ARRAY_COLOR] = wc
	var roofs := []
	roofs.resize(Mesh.ARRAY_MAX)
	roofs[Mesh.ARRAY_VERTEX] = rv
	roofs[Mesh.ARRAY_NORMAL] = rn
	roofs[Mesh.ARRAY_TEX_UV] = ru
	roofs[Mesh.ARRAY_COLOR] = rc
	return [walls if wv.size() > 0 else [], roofs if rv.size() > 0 else [], wv]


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


static func _ground_n(x: float, z: float, origin: Array) -> Vector3:
	return Terrain.normal(x + float(origin[0]), z + float(origin[1]), 1.5)


static func _tree_transforms(trees: Array, origin: Array) -> Dictionary:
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
		var h1 := _h(x, z, 1.0)
		var h2 := _h(x, z, 2.0)
		var h3 := _h(x, z, 3.0)
		var yaw := h1 * TAU
		var is_conifer := h2 < (0.72 if v == 0 else 0.06)
		if is_conifer:
			var r := s * 0.82
			var height := 4.0 + s * 3.1 * (0.85 + 0.3 * h3)
			var col := Color(0.11, 0.22, 0.13).lerp(Color(0.17, 0.3, 0.15), h3)
			conifer.append_array(_xf(yaw, r, height - 1.1, Vector3(x, gy + 1.1, z), col))
			trunk.append_array(_xf(yaw, 0.09 + s * 0.04, 1.6, Vector3(x, gy - 0.2, z), Color(0.27, 0.19, 0.13)))
			cols.append(Vector3(x, z, 0.09 + s * 0.04))
		else:
			var r := s * 0.95
			var trunk_h := 1.7 + s * 0.55 + h3 * 0.8
			var col: Color
			if v == 0:
				col = Color(0.15, 0.27, 0.12).lerp(Color(0.24, 0.36, 0.15), h3)
			else:
				col = Color(0.24, 0.39, 0.15).lerp(Color(0.36, 0.46, 0.18), h3)
			if h2 > 0.93:
				col = col.lerp(Color(0.55, 0.5, 0.18), 0.45)
			var cy := trunk_h + r * 0.62
			blob.append_array(_xf(yaw, r, r * (0.8 + 0.15 * h2), Vector3(x, gy + cy, z), col))
			var bark := Color(0.3, 0.22, 0.15) if h1 > 0.2 else Color(0.82, 0.8, 0.75)
			trunk.append_array(_xf(yaw, 0.1 + s * 0.05, cy + 0.2, Vector3(x, gy - 0.2, z), bark))
			cols.append(Vector3(x, z, 0.1 + s * 0.05))
	return {TreeMeshes.TRUNK: trunk, TreeMeshes.BLOB: blob, TreeMeshes.CONIFER: conifer, "cols": cols}


static func _prop_buffers(props: Array, origin: Array) -> Dictionary:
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
	var white := Color.WHITE
	for pr in props:
		var x: float = pr[0]
		var z: float = pr[1]
		var yaw: float = pr[2]
		var kind: int = pr[3]
		var pos := Vector3(x, _ground_y(x, z, origin), z)
		var gn := _ground_n(x, z, origin)
		var h1 := _h(x, z, 11.0)
		var h2 := _h(x, z, 12.0)
		match kind:
			3:
				var r := 0.55 + 0.6 * h1
				var col: Color = BUSH_COLS[int(h2 * BUSH_COLS.size()) % BUSH_COLS.size()]
				bush.append_array(_xf(yaw, r, r * (0.7 + 0.2 * h2), pos + Vector3(0, r * 0.45, 0), col))
			4:
				var s := 0.8 + 0.5 * h1
				bed.append_array(_xf_n(yaw, s, 1.0, pos, white, gn))
				heads.append_array(_xf_n(yaw, s, 1.0, pos, FLOWER_COLS[int(h2 * FLOWER_COLS.size()) % FLOWER_COLS.size()], gn))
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
				tuft.append_array(_xf(yaw, s, s * (0.8 + 0.5 * h2), pos, Color(0.42, 0.56, 0.26).lerp(Color(0.62, 0.62, 0.32), h2)))
			9:
				var s := 0.8 + 0.6 * h1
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
	return {PropMeshes.BENCH: bench, PropMeshes.STREET_LAMP: street_lamp, PropMeshes.PARK_LAMP: park_lamp,
		PropMeshes.LAMP_HEAD: lamp_head, PropMeshes.PARK_HEAD: park_head, PropMeshes.POOL: pool,
		PropMeshes.BIN: bin, PropMeshes.LITTER: litter, PropMeshes.FLOWER_BED: bed, PropMeshes.FLOWER_HEADS: heads,
		PropMeshes.TUFT: tuft, PropMeshes.WILD_HEADS: wild, PropMeshes.ROCK: rock, PropMeshes.BUSH: bush, "cols": cols}
