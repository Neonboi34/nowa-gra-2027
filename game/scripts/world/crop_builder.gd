class_name CropBuilder
extends RefCounted

const SUB_LEN := 4.0
const LIFT := 0.035
const COLORS := [
	Color(0.62, 0.5, 0.24), Color(0.56, 0.5, 0.34), Color(0.64, 0.55, 0.28), Color(0.2, 0.36, 0.14),
	Color(0.24, 0.38, 0.16), Color(0.5, 0.46, 0.26), Color(0.34, 0.25, 0.17), Color(0.62, 0.55, 0.34),
	Color(0.28, 0.45, 0.18), Color(0.55, 0.55, 0.45), Color(0.18, 0.34, 0.14), Color(0.38, 0.46, 0.2),
]

static var _mat: ShaderMaterial


static func build(data: Dictionary, origin: Array) -> Dictionary:
	var out := {"meshes": [], "faces": PackedVector3Array()}
	var crops: Array = data.get("crops", [])
	if crops.is_empty():
		return out
	var ox: float = origin[0]
	var oz: float = origin[1]
	var terrain := Terrain.loaded()
	var lim2 := SUB_LEN * SUB_LEN
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var st := PackedVector2Array()
	var cache := {}
	for strip: Array in crops:
		var id := clampi(int(strip[0]), 0, COLORS.size() - 1)
		var ang := float(strip[1])
		var dir := Vector2(cos(ang), sin(ang))
		var side := Vector2(-dir.y, dir.x)
		var sum := Vector2.ZERO
		var cnt := 0
		for i in range(2, strip.size() - 1, 2):
			sum += Vector2(float(strip[i]), float(strip[i + 1]))
			cnt += 1
		var centre := sum / float(maxi(cnt, 1))
		var hv := _hash(centre + Vector2(ox, oz))
		var col := _jitter(COLORS[id], hv)
		var tag := Vector2(float(id), float((hv >> 12) % 1000) / 1000.0)
		var tris := (strip.size() - 2) / 6
		for t in tris:
			var k := 2 + t * 6
			var a := Vector2(float(strip[k]), float(strip[k + 1]))
			var b := Vector2(float(strip[k + 2]), float(strip[k + 3]))
			var c := Vector2(float(strip[k + 4]), float(strip[k + 5]))
			if not terrain:
				for p: Vector2 in [a, b, c]:
					verts.append(Vector3(p.x, LIFT, p.y))
					normals.append(Vector3.UP)
					cols.append(col)
					var lp := p - centre
					uv.append(Vector2(lp.dot(dir), lp.dot(side)))
					uv2.append(tag)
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
				for p: Vector2 in [a, b, c]:
					var g: Vector4 = cache.get(p, Vector4.INF)
					if g.x == INF:
						var wx: float = p.x + ox
						var wz: float = p.y + oz
						var nr := Terrain.normal(wx, wz, 2.0)
						g = Vector4(Terrain.height(wx, wz), nr.x, nr.y, nr.z)
						cache[p] = g
					verts.append(Vector3(p.x, g.x + LIFT, p.y))
					normals.append(Vector3(g.y, g.z, g.w))
					cols.append(col)
					var lp := p - centre
					uv.append(Vector2(lp.dot(dir), lp.dot(side)))
					uv2.append(tag)
	if verts.is_empty():
		return out
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	out["meshes"] = [{"arrays": arr, "mat": "crops", "shadow": false}]
	return out


static func _hash(p: Vector2) -> int:
	var h := (int(floorf(p.x * 3.0)) * 73856093) ^ (int(floorf(p.y * 3.0)) * 19349663)
	return absi(h)


static func _jitter(base: Color, hv: int) -> Color:
	var a := float(hv % 997) / 997.0 - 0.5
	var b := float((hv >> 5) % 991) / 991.0 - 0.5
	var c := float((hv >> 9) % 983) / 983.0 - 0.5
	return Color.from_hsv(fposmod(base.h + a * 0.04, 1.0), clampf(base.s + b * 0.14, 0.0, 1.0), clampf(base.v * (1.0 + c * 0.2), 0.0, 1.0))


static func material(_key: String) -> Material:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/crop.gdshader")
		_mat.set_shader_parameter("detail", ProcTex.noise_gray(41, 0.0, 1.0, 0.03))
	return _mat
