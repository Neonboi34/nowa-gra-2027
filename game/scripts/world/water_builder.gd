class_name WaterBuilder
extends RefCounted

const SUB_LEN := 4.0
const SEG_LEN := 2.0
const RAIL_MIN_LEN := 8.0
const WALL_TOP := Color(0.62, 0.61, 0.58)
const WALL_BOT := Color(0.3, 0.3, 0.28)
const CURB := Color(0.66, 0.65, 0.62)
const STEEL := Color(0.26, 0.3, 0.32)
const WOOD := Color(0.4, 0.28, 0.18)
const WOOD_DARK := Color(0.3, 0.21, 0.14)
const PIER := Color(0.5, 0.49, 0.46)
const REED_BASE := Color(0.17, 0.25, 0.09)
const REED_TIP := Color(0.5, 0.5, 0.22)
const CAT_HEAD := Color(0.3, 0.16, 0.09)
const LILY_COLS := [Color(0.14, 0.32, 0.12), Color(0.2, 0.36, 0.13), Color(0.12, 0.27, 0.14), Color(0.24, 0.35, 0.15)]
const PETAL_COLS := [Color(0.95, 0.94, 0.9), Color(0.92, 0.62, 0.74), Color(0.97, 0.9, 0.55)]

static var _mats: Dictionary = {}
static var _water_shader: Shader
static var _reed_shader: Shader


class Acc:
	extends RefCounted

	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var faces := PackedVector3Array()

	func tri3(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
		var nr := (b - a).cross(c - a)
		if nr.length_squared() < 1e-12:
			return
		nr = nr.normalized()
		vs.append(a)
		vs.append(b)
		vs.append(c)
		ns.append(nr)
		ns.append(nr)
		ns.append(nr)
		cols.append(ca)
		cols.append(cb)
		cols.append(cc)
		uvs.append(ua)
		uvs.append(ub)
		uvs.append(uc)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, top: Color, bot: Color) -> void:
		tri3(a, b, c, top, top, bot)
		tri3(a, c, d, top, bot, bot)

	func solid(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		faces.append_array(PackedVector3Array([a, b, c, a, c, d]))

	func rail_box(a: Vector3, b: Vector3, y_lo: float, y_hi: float, thick: float) -> void:
		var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var ln := d.length()
		if ln < 0.01:
			return
		d /= ln
		var n := Vector3(-d.z, 0.0, d.x) * thick * 0.5
		var a0 := Vector3(a.x, 0.0, a.z) - d * 0.05
		var b0 := Vector3(b.x, 0.0, b.z) + d * 0.05
		var lo := Vector3(0.0, y_lo, 0.0)
		var hi := Vector3(0.0, y_hi, 0.0)
		var p0 := a0 - n + lo
		var p1 := b0 - n + lo
		var p2 := b0 + n + lo
		var p3 := a0 + n + lo
		var t0 := a0 - n + hi
		var t1 := b0 - n + hi
		var t2 := b0 + n + hi
		var t3 := a0 + n + hi
		solid(t0, t1, t2, t3)
		solid(p0, p3, p2, p1)
		solid(p0, p1, t1, t0)
		solid(p1, p2, t2, t1)
		solid(p2, p3, t3, t2)
		solid(p3, p0, t0, t3)

	func prism(a: Vector3, b: Vector3, side: Vector3, h: float, col: Color) -> void:
		var up := Vector3(0.0, h, 0.0)
		var a0 := a - side
		var a1 := a + side
		var b0 := b - side
		var b1 := b + side
		quad(a0 + up, a1 + up, b1 + up, b0 + up, col, col)
		quad(a0, b0, b0 + up, a0 + up, col, col)
		quad(a1, a1 + up, b1 + up, b1, col, col)
		quad(a0, a0 + up, a1 + up, a1, col, col)
		quad(b0, b1, b1 + up, b0 + up, col, col)

	func arrays() -> Array:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_TEX_UV] = uvs
		return arr


static func _list(data: Dictionary, key: String) -> Array:
	if data.has(key):
		return data[key]
	var layers: Dictionary = data.get("layers", {})
	return layers.get(key, [])


static func build(data: Dictionary, origin: Array) -> Dictionary:
	var meshes: Array = []
	var faces := PackedVector3Array()
	var flat: Array = _list(data, "water")
	if flat.size() >= 6:
		meshes.append({"arrays": _water_arrays(flat, _list(data, "wflow"), origin), "mat": "water" if Terrain.has_water() else "water_flat", "shadow": false})
	var bridges: Array = _list(data, "bridges")
	if not bridges.is_empty():
		var acc := Acc.new()
		for b in bridges:
			if b is Array and b.size() >= 6:
				_bridge(acc, b, origin)
		if not acc.vs.is_empty():
			meshes.append({"arrays": acc.arrays(), "mat": "water_bridge", "shadow": true})
		faces = acc.faces
	var wprops: Array = _list(data, "wprops")
	if not wprops.is_empty():
		var pacc := Acc.new()
		for p in wprops:
			if p is Array and p.size() >= 5:
				_wprop(pacc, p, origin)
		if not pacc.vs.is_empty():
			meshes.append({"arrays": pacc.arrays(), "mat": "water_reeds", "shadow": false})
	return {"meshes": meshes, "faces": faces}


static func _d2(a: Vector4, b: Vector4) -> float:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy


static func _water_arrays(flat: Array, flow: Array, origin: Array) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ox: float = origin[0]
	var oz: float = origin[1]
	var has_flow := flow.size() >= flat.size()
	var lim2 := SUB_LEN * SUB_LEN
	var lim := Terrain.NO_WATER * 0.5
	var st := PackedVector4Array()
	var cache := {}
	var tris := flat.size() / 6
	for t in tris:
		var fsum := 0.0
		var fcount := 0
		for k in 3:
			var i := t * 3 + k
			var fx := 0.0
			var fz := 0.0
			if has_flow:
				fx = float(flow[i * 2])
				fz = float(flow[i * 2 + 1])
			var cv := Vector4(float(flat[i * 2]), float(flat[i * 2 + 1]), fx, fz)
			st.append(cv)
			var cl := Terrain.water_level(cv.x + ox, cv.y + oz)
			if cl > lim:
				fsum += cl
				fcount += 1
		var fb := fsum / float(fcount) if fcount > 0 else Terrain.NO_WATER
		while not st.is_empty():
			var m := st.size()
			var a := st[m - 3]
			var b := st[m - 2]
			var c := st[m - 1]
			st.resize(m - 3)
			var ab := _d2(a, b)
			var bc := _d2(b, c)
			var ca := _d2(c, a)
			var mx := maxf(ab, maxf(bc, ca))
			if mx > lim2:
				if mx == ab:
					var mid := (a + b) * 0.5
					st.append_array(PackedVector4Array([a, mid, c, mid, b, c]))
				elif mx == bc:
					var mid := (b + c) * 0.5
					st.append_array(PackedVector4Array([a, b, mid, a, mid, c]))
				else:
					var mid := (c + a) * 0.5
					st.append_array(PackedVector4Array([a, b, mid, mid, b, c]))
				continue
			for p in [a, b, c]:
				var pv: Vector4 = p
				var wx := pv.x + ox
				var wz := pv.y + oz
				var key := Vector2(pv.x, pv.y)
				var lv: float = cache.get(key, NAN)
				if is_nan(lv):
					lv = Terrain.water_level(wx, wz)
					if lv > lim:
						cache[key] = lv
					elif fb > lim:
						lv = fb
					else:
						lv = Terrain.height(wx, wz) + 0.05
				verts.append(Vector3(pv.x, lv, pv.y))
				normals.append(Vector3.UP)
				uv.append(Vector2(wx, wz))
				uv2.append(Vector2(pv.z, pv.w))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	return arr


static func _edge_level(wx: float, wz: float, y: float) -> float:
	var lv := Terrain.water_level(wx, wz)
	if lv <= Terrain.NO_WATER * 0.5:
		return y - 1.5
	return lv


static func _bridge(acc: Acc, b: Array, origin: Array) -> void:
	var ox: float = origin[0]
	var oz: float = origin[1]
	var p0 := Vector2(float(b[0]), float(b[1]))
	var p1 := Vector2(float(b[2]), float(b[3]))
	var w := float(b[4])
	var kind := int(b[5])
	var length := p0.distance_to(p1)
	if length < 1.0:
		return
	var d := (p1 - p0) / length
	var nv := Vector2(-d.y, d.x)
	var d3 := Vector3(d.x, 0.0, d.y)
	var n3 := Vector3(nv.x, 0.0, nv.y)
	var up := Vector3.UP
	var segs := maxi(1, ceili(length / SEG_LEN))
	var hw := w * 0.5
	var railed := length >= RAIL_MIN_LEN
	for sd in [1.0, -1.0]:
		var sgn: float = sd
		var pts: Array[Vector3] = []
		var bots: Array[float] = []
		for i in segs + 1:
			var e := p0.lerp(p1, float(i) / float(segs)) + nv * hw * sgn
			var y := Terrain.height(e.x + ox, e.y + oz)
			var lv := _edge_level(e.x + ox, e.y + oz, y)
			pts.append(Vector3(e.x, y, e.y))
			bots.append(minf(lv - 0.5, y - 0.4))
		var inward := -n3 * sgn
		var inset := 0.15 if kind == 0 else 0.08
		for i in segs:
			var a := pts[i]
			var c := pts[i + 1]
			acc.quad(a, c, Vector3(c.x, bots[i + 1], c.z), Vector3(a.x, bots[i], a.z), WALL_TOP, WALL_BOT)
			if not railed:
				continue
			if kind == 0:
				acc.prism(a + inward * 0.15, c + inward * 0.15, n3 * 0.15, 0.3, CURB)
				var ra := a + inward * 0.12
				var rc := c + inward * 0.12
				acc.prism(ra + up * 0.3, ra + up * 0.3 + d3 * 0.06, n3 * 0.03, 0.75, STEEL)
				acc.prism(ra + up * 0.65,rc + up * 0.65, n3 * 0.025, 0.05, STEEL)
				acc.prism(ra + up * 0.98, rc + up * 0.98, n3 * 0.03, 0.07, STEEL)
			else:
				var ra := a + inward * inset
				var rc := c + inward * inset
				acc.prism(ra, ra + d3 * 0.08, n3 * 0.04, 1.0, WOOD)
				acc.prism(ra + up * 0.45, rc + up * 0.45, n3 * 0.025, 0.05, WOOD_DARK)
				acc.prism(ra + up * 0.94, rc + up * 0.94, n3 * 0.06, 0.07, WOOD)
		var gi := 0
		while railed and gi < segs:
			var ge := mini(gi + 6, segs)
			var y_lo := INF
			var y_hi := -INF
			for k in range(gi, ge + 1):
				y_lo = minf(y_lo, pts[k].y)
				y_hi = maxf(y_hi, pts[k].y)
			acc.rail_box(pts[gi] + inward * 0.1, pts[ge] + inward * 0.1, y_lo - 0.3, y_hi + 1.1, 0.15)
			gi = ge
		if not railed:
			continue
		var last := pts[segs]
		var li := last + inward * (0.12 if kind == 0 else inset)
		if kind == 0:
			acc.prism(li + up * 0.3, li + up * 0.3 + d3 * 0.06, n3 * 0.03, 0.75, STEEL)
		else:
			acc.prism(li, li + d3 * 0.08, n3 * 0.04, 1.0, WOOD)
	if length > 16.0:
		var count := int(length / 12.0)
		for k in range(1, count + 1):
			var s := length * float(k) / float(count + 1)
			var c := p0 + d * s
			for sd in [1.0, -1.0]:
				var sgn: float = sd
				var e := c + nv * hw * sgn
				var y := Terrain.height(e.x + ox, e.y + oz)
				var lv := _edge_level(e.x + ox, e.y + oz, y)
				var bottom := minf(lv, y - 0.4) - 1.8
				var top := y - 0.3
				var a := Vector3(e.x - d.x * 0.45, bottom, e.y - d.y * 0.45)
				acc.prism(a, a + d3 * 0.9, n3 * 0.3, top - bottom, PIER)


static func _blade(acc: Acc, base: Vector3, yaw: float, h: float, lean: Vector2, w: float, cb: Color, ct: Color, sway: float) -> void:
	var dir := Vector3(cos(yaw), 0.0, sin(yaw)) * w * 0.5
	var mid := base + Vector3(lean.x * 0.4, h * 0.55, lean.y * 0.4)
	var tip := base + Vector3(lean.x, h, lean.y)
	var cm := cb.lerp(ct, 0.55)
	var u0 := Vector2(0.0, 0.0)
	var um := Vector2(0.0, 0.55 * sway)
	var ut := Vector2(0.0, sway)
	var bl := base - dir
	var br := base + dir
	var ml := mid - dir * 0.7
	var mr := mid + dir * 0.7
	acc.tri3(bl, br, mr, cb, cb, cm, u0, u0, um)
	acc.tri3(bl, mr, ml, cb, cm, cm, u0, um, um)
	acc.tri3(ml, mr, tip, cm, cm, ct, um, um, ut)


static func _wprop(acc: Acc, p: Array, origin: Array) -> void:
	var x := float(p[0])
	var z := float(p[1])
	var kind := int(p[3])
	var sc := clampf(float(p[4]), 0.5, 2.0)
	var wx := x + float(origin[0])
	var wz := z + float(origin[1])
	var gy := Terrain.height(wx, wz)
	var lv := Terrain.water_level(wx, wz)
	if lv <= Terrain.NO_WATER * 0.5:
		lv = gy + 0.05
	var rng := RandomNumberGenerator.new()
	rng.seed = (int(x * 13.0) * 73856093) ^ (int(z * 13.0) * 19349663) ^ (kind * 83492791)
	match kind:
		0:
			var n := 6 + int(sc * 4.0)
			for i in n:
				var ang := rng.randf() * TAU
				var rad := rng.randf() * 0.3 * sc
				var base := Vector3(x + cos(ang) * rad, gy - 0.1, z + sin(ang) * rad)
				var h := rng.randf_range(1.2, 2.2) * clampf(0.7 + 0.3 * sc, 0.7, 1.3)
				var la := rng.randf() * TAU
				var ll := rng.randf_range(0.1, 0.45)
				var v := rng.randf_range(0.85, 1.15)
				_blade(acc, base, rng.randf() * PI, h, Vector2(cos(la), sin(la)) * ll, 0.07, REED_BASE * v, REED_TIP * v, 1.0)
		2:
			var n := 3 + int(sc * 2.0)
			for i in n:
				var ang := rng.randf() * TAU
				var rad := rng.randf() * 0.25 * sc
				var base := Vector3(x + cos(ang) * rad, gy - 0.1, z + sin(ang) * rad)
				var h := rng.randf_range(1.7, 2.4)
				var la := rng.randf() * TAU
				var lean := Vector2(cos(la), sin(la)) * rng.randf_range(0.05, 0.25)
				_blade(acc, base, rng.randf() * PI, h, lean, 0.035, REED_BASE, REED_BASE.lerp(REED_TIP, 0.3), 1.0)
				var mid := base + Vector3(lean.x * 0.4, h * 0.55, lean.y * 0.4)
				var tip := base + Vector3(lean.x, h, lean.y)
				var hc := mid.lerp(tip, 0.55)
				_cattail_head(acc, hc, rng.randf_range(0.24, 0.32), 0.82)
			for i in 3 + int(sc):
				var ang := rng.randf() * TAU
				var rad := rng.randf() * 0.2 * sc
				var base := Vector3(x + cos(ang) * rad, gy - 0.1, z + sin(ang) * rad)
				var la := rng.randf() * TAU
				_blade(acc, base, rng.randf() * PI, rng.randf_range(1.1, 1.8), Vector2(cos(la), sin(la)) * rng.randf_range(0.2, 0.5), 0.1, REED_BASE, REED_TIP * 0.9, 1.0)
		3:
			var tone := rng.randf_range(0.42, 0.62)
			_stone(acc, Vector3(x, gy, z), 0.2 * sc, rng, Color(tone, tone * 0.97, tone * 0.9))
		_:
			var n := 3 + int(sc * 2.0)
			var y := lv + 0.03
			for i in n:
				var ang := rng.randf() * TAU
				var rad := rng.randf_range(0.1, 0.9) * sc
				var c := Vector3(x + cos(ang) * rad, y, z + sin(ang) * rad)
				var pr := rng.randf_range(0.22, 0.42)
				var col: Color = LILY_COLS[rng.randi() % LILY_COLS.size()]
				_lily_pad(acc, c, pr, col, rng.randi() % 10)
				if rng.randf() < 0.4:
					_lily_flower(acc, c + Vector3(rng.randf_range(-0.05, 0.05), 0.02, rng.randf_range(-0.05, 0.05)), PETAL_COLS[rng.randi() % PETAL_COLS.size()])


static func _stone(acc: Acc, c: Vector3, r: float, rng: RandomNumberGenerator, col: Color) -> void:
	var sides := 6
	var uv := Vector2.ZERO
	var rx := r * rng.randf_range(1.0, 1.5)
	var rz := r * rng.randf_range(0.7, 1.0)
	var yaw := rng.randf() * TAU
	var lo: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for i in sides:
		var a := float(i) / float(sides) * TAU
		var k := rng.randf_range(0.85, 1.1)
		var p := Vector3(cos(a) * rx * k, 0.0, sin(a) * rz * k).rotated(Vector3.UP, yaw)
		lo.append(c + p * 1.15 - Vector3(0.0, 0.06, 0.0))
		mid.append(c + p * 0.85 + Vector3(0.0, r * 0.55, 0.0))
	var top := c + Vector3(0.0, r * 0.8, 0.0)
	var dark := col * 0.7
	var light := col * 1.1
	for i in sides:
		var j := (i + 1) % sides
		acc.tri3(lo[i], lo[j], mid[j], dark, dark, col, uv, uv, uv)
		acc.tri3(lo[i], mid[j], mid[i], dark, col, col, uv, uv, uv)
		acc.tri3(mid[i], mid[j], top, col, col, light, uv, uv, uv)


static func _cattail_head(acc: Acc, c: Vector3, h: float, sway: float) -> void:
	var sides := 6
	var r := 0.045
	var uv := Vector2(0.0, sway)
	for i in sides:
		var a0 := float(i) / float(sides) * TAU
		var a1 := float(i + 1) / float(sides) * TAU
		var p0 := Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var lo := c - Vector3(0.0, h * 0.5, 0.0)
		var hi := Vector3(0.0, h, 0.0)
		acc.tri3(lo + p0, lo + p1, lo + p1 + hi, CAT_HEAD, CAT_HEAD, CAT_HEAD, uv, uv, uv)
		acc.tri3(lo + p0, lo + p1 + hi, lo + p0 + hi, CAT_HEAD, CAT_HEAD, CAT_HEAD, uv, uv, uv)
		acc.tri3(lo + hi + p0, lo + hi + p1, lo + hi + Vector3(0.0, 0.03, 0.0), CAT_HEAD, CAT_HEAD, CAT_HEAD, uv, uv, uv)


static func _lily_pad(acc: Acc, c: Vector3, r: float, col: Color, skip: int) -> void:
	var sides := 10
	var uv := Vector2(1.0, 0.0)
	for i in sides:
		if i == skip:
			continue
		var a0 := float(i) / float(sides) * TAU
		var a1 := float(i + 1) / float(sides) * TAU
		var dark := col * 0.85
		acc.tri3(c, c + Vector3(cos(a1) * r, 0.0, sin(a1) * r), c + Vector3(cos(a0) * r, 0.0, sin(a0) * r), col, dark, dark, uv, uv, uv)


static func _lily_flower(acc: Acc, c: Vector3, col: Color) -> void:
	var uv := Vector2(1.0, 0.0)
	var centre := Color(0.95, 0.8, 0.25)
	for i in 6:
		var a0 := float(i) / 6.0 * TAU
		var a1 := (float(i) + 1.0) / 6.0 * TAU
		var am := (a0 + a1) * 0.5
		var b0 := c + Vector3(cos(a0) * 0.03, 0.0, sin(a0) * 0.03)
		var b1 := c + Vector3(cos(a1) * 0.03, 0.0, sin(a1) * 0.03)
		var tip := c + Vector3(cos(am) * 0.11, 0.06, sin(am) * 0.11)
		acc.tri3(b0, b1, tip, col, col, col.lerp(Color.WHITE, 0.3), uv, uv, uv)
	acc.tri3(c, c + Vector3(0.02, 0.0, 0.0), c + Vector3(0.0, 0.04, 0.02), centre, centre, centre, uv, uv, uv)


static func material(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m: Material
	if key == "water_bridge":
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true
		sm.roughness = 0.9
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		m = sm
	elif key == "water_reeds":
		if _reed_shader == null:
			_reed_shader = load("res://shaders/water_reeds.gdshader")
		var rm := ShaderMaterial.new()
		rm.shader = _reed_shader
		m = rm
	else:
		if _water_shader == null:
			_water_shader = load("res://shaders/water.gdshader")
		var wm := ShaderMaterial.new()
		wm.shader = _water_shader
		if key == "water_flat":
			wm.set_shader_parameter("min_thick", 1.2)
		m = wm
	_mats[key] = m
	return m
