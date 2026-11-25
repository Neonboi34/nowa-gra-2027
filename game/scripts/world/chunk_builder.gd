class_name ChunkBuilder
extends RefCounted

const GROUND_LAYERS := ["farmland", "grass", "forest", "wetland", "residential", "industrial", "water", "rail", "road", "marks"]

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
const ROOF_HOUSE := [Color(0.55, 0.26, 0.2), Color(0.38, 0.32, 0.3), Color(0.32, 0.34, 0.38)]


static func build(data: Dictionary) -> Dictionary:
	var out := {}
	var layers: Dictionary = data.get("layers", {})
	var ground := {}
	for layer in GROUND_LAYERS:
		var flat: Array = layers.get(layer, []) if layers.has(layer) else data.get(layer, [])
		if flat.is_empty():
			continue
		ground[layer] = _ground_arrays(flat, Mats.LAYER_HEIGHT[layer], Mats.LAYER_UV[layer], data["origin"])
	out["ground"] = ground
	var b := _building_arrays(data.get("buildings", []))
	out["walls"] = b[0]
	out["roofs"] = b[1]
	out["faces"] = b[2]
	out["trees"] = _tree_transforms(data.get("trees", []))
	return out


static func _ground_arrays(flat: Array, h: float, uvs: float, origin: Array) -> Array:
	var n := flat.size() / 2
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	verts.resize(n)
	normals.resize(n)
	uv.resize(n)
	var ox: float = origin[0]
	var oz: float = origin[1]
	for i in n:
		var x: float = flat[i * 2]
		var z: float = flat[i * 2 + 1]
		verts[i] = Vector3(x, h, z)
		normals[i] = Vector3.UP
		uv[i] = Vector2((x + ox) * uvs, (z + oz) * uvs)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
	return arr


static func _pick(list: Array, seed_v: int) -> Color:
	return list[absi(seed_v) % list.size()]


static func _building_arrays(blds: Array) -> Array:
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
			"industrial":
				wall_col = _pick(IND_COLORS, hs)
				roof_col = _pick(ROOF_FLAT, hs >> 3)
			"house":
				wall_col = _pick(HOUSE_COLORS, hs)
				roof_col = _pick(ROOF_HOUSE, hs >> 3)
			_:
				wall_col = _pick(RES_COLORS, hs)
				roof_col = _pick(ROOF_FLAT, hs >> 3)
		var floor_h := 3.0
		var v1 := h / floor_h
		var u0 := 0.0
		for i in n:
			var j := (i + 1) % n
			var p0 := Vector3(ring[i * 2], 0, ring[i * 2 + 1])
			var p1 := Vector3(ring[j * 2], 0, ring[j * 2 + 1])
			var e := p1 - p0
			var ln := e.length()
			if ln < 0.01:
				continue
			var nrm := Vector3(e.z, 0, -e.x) / ln
			var u1 := u0 + ln / 3.0
			var shade := 0.9 + 0.1 * nrm.dot(Vector3(0.6, 0, -0.8))
			var col := wall_col * Color(shade, shade, shade, 1.0)
			var tp0 := p0 + Vector3(0, h, 0)
			var tp1 := p1 + Vector3(0, h, 0)
			var quad := [[p0, Vector2(u0, v1)], [p1, Vector2(u1, v1)], [tp1, Vector2(u1, 0)], [p0, Vector2(u0, v1)], [tp1, Vector2(u1, 0)], [tp0, Vector2(u0, 0)]]
			for q in quad:
				wv.append(q[0])
				wn.append(nrm)
				wu.append(q[1])
				wc.append(col)
			u0 = fmod(u1, 64.0)
		for k in range(0, tris.size(), 2):
			var p := Vector3(tris[k], h, tris[k + 1])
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


static func _tree_transforms(trees: Array) -> Array:
	var groups := [[], []]
	for t in trees:
		var x: float = t[0]
		var z: float = t[1]
		var s: float = t[2]
		var v: int = t[3]
		var yaw := fmod(x * 12.9898 + z * 78.233, TAU)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(s * 2.0, 1.0, s * 2.0))
		groups[v].append(Transform3D(basis, Vector3(x, 2.5 + s * 1.2, z)))
	return groups
