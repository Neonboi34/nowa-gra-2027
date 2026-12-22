class_name CarDeform
extends RefCounted

enum { FRONT, REAR, LEFT, RIGHT }

const MAX_EDGE := 0.5
const MAX_VERTS := 90000

var vehicle: Vehicle
var _bins: Array[PackedFloat32Array] = [PackedFloat32Array([0, 0, 0, 0, 0]), PackedFloat32Array([0, 0, 0, 0, 0]),
	PackedFloat32Array([0, 0, 0, 0, 0, 0, 0]), PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])]
var _col_pts := PackedVector2Array()
var _skins: Array = []
var _seed := 0


func _init(v: Vehicle) -> void:
	vehicle = v
	_seed = randi()


func reset() -> void:
	for b in _bins:
		b.fill(0.0)
	for sk: Dictionary in _skins:
		var mi := sk["mi"] as MeshInstance3D
		if is_instance_valid(mi):
			mi.mesh = sk["mesh"]
	_skins.clear()
	_col_pts = PackedVector2Array()
	vehicle.restore_collision()
	if vehicle.parts:
		for p in vehicle.parts.parts:
			if p.has("node") and p["kind"] != CarParts.WHEEL:
				(p["node"] as Node3D).position = p["pos"]


func _bin(zone: int, c: float) -> int:
	var n := _bins[zone].size()
	var half := vehicle.length * 0.5 if zone >= LEFT else vehicle.width * 0.5
	return clampi(int((c / half * 0.5 + 0.5) * n), 0, n - 1)


func _stiff(zone: int, d: float, along: float) -> float:
	var l := vehicle.length
	var k: float
	match zone:
		FRONT:
			k = 1.0 if d < l * 0.08 else (6.0 if d < l * 0.25 else 25.0)
		REAR:
			k = 1.0 if d < l * 0.08 else (3.5 if d < l * 0.2 else 18.0)
		_:
			k = 1.5 if d < 0.12 else (6.0 if d < 0.35 else 20.0)
			var ax := minf(absf(along + vehicle.cg_to_front), absf(along - vehicle.cg_to_rear))
			if ax < 0.45:
				k *= 1.6
	return k * vehicle.stiff_k


func dent(local: Vector3, dv: float, body: MeshInstance3D) -> void:
	var base_dv := 2.0 if vehicle.two_wheel else 3.0
	var energy := (dv - base_dv) * (dv - base_dv) * (0.012 if vehicle.two_wheel else 0.008)
	if energy < 0.02:
		return
	var hw := vehicle.width * 0.5
	var hl := vehicle.length * 0.5
	var side := absf(local.x) / hw > absf(local.z) / hl
	var dir: Vector2
	var p: Vector2
	var zone: int
	var limit: float
	var along: float
	if side:
		dir = Vector2(-signf(local.x), 0.0)
		p = Vector2(signf(local.x) * hw, clampf(local.z, -hl, hl))
		zone = LEFT if local.x < 0.0 else RIGHT
		limit = vehicle.width * 0.38
		energy *= 1.7
		along = p.y
	else:
		dir = Vector2(0.0, -signf(local.z))
		p = Vector2(clampf(local.x, -hw, hw), signf(local.z) * hl)
		zone = FRONT if local.z < 0.0 else REAR
		limit = vehicle.length * (0.12 if vehicle.heavy else 0.3)
		along = p.x
	var bi := _bin(zone, along)
	var prev := _bins[zone][bi]
	var d := prev
	var e := energy
	while e > 0.0 and d < limit:
		var k := _stiff(zone, d, along)
		var step := minf(0.04, e / k)
		d += step
		e -= step * k
	var target := minf(d, limit)
	if target - prev < 0.015:
		return
	var radius := (0.8 + minf(target, 1.0) * 0.9) if side else (hw * 1.1 + minf(target, 1.0) * 0.6)
	var bins := _bins[zone]
	var half := hl if side else hw
	for b in bins.size():
		var c := (float(b) + 0.5) / bins.size() * 2.0 * half - half
		bins[b] = maxf(bins[b], target * falloff(absf(c - along), radius))
	_bins[zone] = bins
	_dent_mesh(p, dir, prev, target, radius, body)
	_dent_lamps(p, dir, prev, target, radius)
	_dent_parts(p, dir, prev, target, radius, dv, side)
	if vehicle.two_wheel:
		_dent_bike(dir, target - prev, dv, side)
	else:
		_dent_collision(p, dir, target, radius)
	if vehicle.systems:
		vehicle.systems.crush(p, dir, prev, target, radius)


func _dent_collision(p: Vector2, dir: Vector2, target: float, radius: float) -> void:
	var hw := vehicle.width * 0.5
	var hl := vehicle.length * 0.5
	if _col_pts.is_empty():
		for i in 5:
			var x := lerpf(-hw, hw, float(i) / 4.0)
			_col_pts.append(Vector2(x, -hl))
			_col_pts.append(Vector2(x, hl))
		for i in range(1, 8):
			var z := lerpf(-hl, hl, float(i) / 8.0)
			_col_pts.append(Vector2(-hw, z))
			_col_pts.append(Vector2(hw, z))
	var perp := Vector2(-dir.y, dir.x)
	for i in _col_pts.size():
		var q := _col_pts[i]
		var rel := q - p
		var push := target * falloff(absf(rel.dot(perp)), radius) - rel.dot(dir)
		if push <= 0.0:
			continue
		q += dir * push
		_col_pts[i] = Vector2(clampf(q.x, -hw, hw), clampf(q.y, -hl, hl))
	var bh := vehicle.body_height * 0.5
	var pts := PackedVector3Array()
	for q in _col_pts:
		pts.append(Vector3(q.x, -bh, q.y))
		pts.append(Vector3(q.x, bh, q.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	vehicle.set_collision_hull(shape)


static func falloff(lat: float, radius: float) -> float:
	var t := clampf(lat / radius, 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


func _n(q: Vector3) -> float:
	return fposmod(sin(q.x * 127.1 + q.y * 311.7 + q.z * 74.7 + float(_seed % 997)) * 43758.5453, 1.0) * 2.0 - 1.0


func _capture(body: MeshInstance3D) -> bool:
	if not _skins.is_empty():
		return true
	var targets: Array = [body]
	if vehicle._door:
		targets.append(vehicle._door)
	for mi: MeshInstance3D in targets:
		var m := mi.mesh as ArrayMesh
		if m == null or m.get_surface_count() == 0:
			continue
		var arr := m.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bottom := INF
		for q in verts:
			bottom = minf(bottom, q.y)
		_skins.append({"mi": mi, "mesh": m, "orig": verts, "verts": verts.duplicate(), "cols": arr[Mesh.ARRAY_COLOR],
			"shading": arr[Mesh.ARRAY_NORMAL], "onrm": _face_normals(verts), "bottom": bottom})
	return not _skins.is_empty()


static func _face_n(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a)


static func _face_normals(verts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(verts.size() / 3)
	for t in out.size():
		out[t] = _face_n(verts[t * 3], verts[t * 3 + 1], verts[t * 3 + 2])
	return out


static func _near(a: Vector3, b: Vector3, c: Vector2, r: float) -> bool:
	var pa := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - pa
	var l2 := ab.length_squared()
	var t := 0.0 if l2 < 1e-9 else clampf((c - pa).dot(ab) / l2, 0.0, 1.0)
	return (pa + ab * t).distance_squared_to(c) < r * r


func _refine(s: Dictionary, c: Vector2, r: float) -> void:
	var orig: PackedVector3Array = s["orig"]
	var verts: PackedVector3Array = s["verts"]
	var cols: PackedColorArray = s["cols"]
	var shading: PackedVector3Array = s["shading"]
	var l2 := MAX_EDGE * MAX_EDGE
	for _pass in 6:
		var no := PackedVector3Array()
		var nv := PackedVector3Array()
		var nc := PackedColorArray()
		var ns := PackedVector3Array()
		var changed := false
		for t in range(0, orig.size() - 2, 3):
			var o0 := orig[t]
			var o1 := orig[t + 1]
			var o2 := orig[t + 2]
			var s0 := o0.distance_squared_to(o1) > l2 and _near(o0, o1, c, r)
			var s1 := o1.distance_squared_to(o2) > l2 and _near(o1, o2, c, r)
			var s2 := o2.distance_squared_to(o0) > l2 and _near(o2, o0, c, r)
			if not (s0 or s1 or s2):
				no.append(o0)
				no.append(o1)
				no.append(o2)
				nv.append(verts[t])
				nv.append(verts[t + 1])
				nv.append(verts[t + 2])
				nc.append(cols[t])
				nc.append(cols[t + 1])
				nc.append(cols[t + 2])
				for j in 3:
					ns.append(shading[t + j])
				continue
			var po: Array[Vector3] = [o0, o1, o2]
			var split: Array[bool] = [s0, s1, s2]
			var n := int(s0) + int(s1) + int(s2)
			changed = true
			var pv: Array[Vector3] = [verts[t], verts[t + 1], verts[t + 2]]
			var pc: Array[Color] = [cols[t], cols[t + 1], cols[t + 2]]
			var mo: Array[Vector3] = []
			var mv: Array[Vector3] = []
			var mc: Array[Color] = []
			for i in 3:
				var j := (i + 1) % 3
				mo.append((po[i] + po[j]) * 0.5)
				mv.append((pv[i] + pv[j]) * 0.5)
				mc.append(pc[i].lerp(pc[j], 0.5))
			var idx: Array = []
			if n == 1:
				var i := split.find(true)
				var k := (i + 1) % 3
				var j := (i + 2) % 3
				idx = [[i, 3 + i, j], [3 + i, k, j]]
			elif n == 2:
				var j := split.find(false)
				var k := (j + 1) % 3
				var a := (j + 2) % 3
				idx = [[a, 3 + a, 3 + k], [j, k, 3 + k], [j, 3 + k, 3 + a]]
			else:
				idx = [[0, 3, 5], [3, 1, 4], [5, 4, 2], [3, 4, 5]]
			for tri: Array in idx:
				for e in tri:
					var ei := int(e)
					no.append(po[ei] if ei < 3 else mo[ei - 3])
					nv.append(pv[ei] if ei < 3 else mv[ei - 3])
					nc.append(pc[ei] if ei < 3 else mc[ei - 3])
					if ei < 3:
						ns.append(shading[t + ei])
					else:
						ns.append((shading[t + ei - 3] + shading[t + (ei + 1) % 3]).normalized())
		orig = no
		verts = nv
		cols = nc
		shading = ns
		if not changed or orig.size() > MAX_VERTS:
			break
	s["shading"] = shading
	s["orig"] = orig
	s["verts"] = verts
	s["cols"] = cols
	s["onrm"] = _face_normals(orig)


func _dent_mesh(p: Vector2, dir: Vector2, prev: float, target: float, radius: float, body: MeshInstance3D) -> void:
	if not _capture(body):
		return
	for s: Dictionary in _skins:
		_refine(s, p, radius + 0.2)
		_dent_skin(s, p, dir, prev, target, radius)


func _dent_skin(s: Dictionary, p: Vector2, dir: Vector2, prev: float, target: float, radius: float) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var orig: PackedVector3Array = s["orig"]
	var verts: PackedVector3Array = s["verts"]
	var cols: PackedColorArray = s["cols"]
	var bottom: float = s["bottom"]
	var gain := target - prev
	var wheels := _wheel_wells()
	for i in verts.size():
		var q := verts[i]
		var q2 := Vector2(q.x, q.z)
		var rel := q2 - p
		var w := falloff(absf(rel.dot(perp)), radius)
		if w <= 0.0:
			continue
		var inc := gain * w
		var sk := rel.dot(dir) - prev * w
		var reach := inc + 0.12
		if sk >= reach:
			continue
		var g := 1.0 if sk <= 0.0 else 1.0 - sk / reach
		var k := w * g
		var o := orig[i]
		var amp := minf(inc * 3.0, 1.0) * k
		q2 += dir * inc * g + perp * _n(o) * 0.05 * amp + dir * absf(_n(o + Vector3.ONE)) * 0.03 * amp
		var y := q.y
		if y > bottom + 0.05:
			y = maxf(o.y * 0.62, y - (y - bottom) * 0.16 * k * minf(gain * 1.5, 1.0))
		verts[i] = _clear_of_wheels(Vector3(q2.x, y, q2.y), o, wheels)
		if inc * g > 0.002:
			cols[i] = cols[i].darkened(0.12 * k)
	s["verts"] = verts
	s["cols"] = cols
	_commit_skin(s)


func _wheel_wells() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if vehicle.two_wheel or vehicle.parts == null:
		return out
	for p: Dictionary in vehicle.parts.parts:
		if p["kind"] != CarParts.WHEEL or not p.has("node"):
			continue
		var at: Vector3 = p["pos"]
		out.append_array(PackedFloat32Array([at.x, at.y, at.z, float(p["r"]), float(p["half_width"])]))
	return out


static func _clear_of_wheels(v: Vector3, rest: Vector3, wheels: PackedFloat32Array) -> Vector3:
	for i in range(0, wheels.size(), 5):
		var x := wheels[i]
		if v.x * x <= 0.0 or absf(v.x) < absf(x) - wheels[i + 4] * 1.2:
			continue
		var hub := Vector2(wheels[i + 2], wheels[i + 1])
		var clear := minf(wheels[i + 3] + 0.015, Vector2(rest.z, rest.y).distance_to(hub))
		var from := Vector2(v.z, v.y) - hub
		if from.length() >= clear:
			continue
		var out := from.normalized() if from.length() > 0.001 else Vector2(0, 1)
		var moved := hub + out * clear
		v = Vector3(v.x, moved.y, moved.x)
	return v


func _commit_skin(s: Dictionary) -> void:
	var verts: PackedVector3Array = s["verts"]
	var cols: PackedColorArray = s["cols"]
	var onrm: PackedVector3Array = s["onrm"]
	var out_v := verts.duplicate()
	var out_c := cols.duplicate()
	var shading: PackedVector3Array = s["shading"]
	var orig: PackedVector3Array = s["orig"]
	var norms := shading.duplicate()
	for t in range(0, verts.size() - 2, 3):
		if verts[t] == orig[t] and verts[t+1] == orig[t+1] and verts[t+2] == orig[t+2]:
			continue
		var n := _face_n(verts[t], verts[t + 1], verts[t + 2])
		var on := onrm[t / 3]
		if n.length_squared() < 1e-12:
			n = on
		elif n.dot(on) < 0.0:
			out_v[t + 1] = verts[t + 2]
			out_v[t + 2] = verts[t + 1]
			out_c[t + 1] = cols[t + 2]
			out_c[t + 2] = cols[t + 1]
			n = -n
		n = n.normalized()
		norms[t] = n
		norms[t + 1] = n
		norms[t + 2] = n
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_v
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = out_c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	(s["mi"] as MeshInstance3D).mesh = m


func _dent_lamps(p: Vector2, dir: Vector2, prev: float, target: float, radius: float) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var gain := target - prev
	var bottom := vehicle.bottom
	if not _skins.is_empty():
		bottom = _skins[0]["bottom"]
	var parts := vehicle.parts
	for lamp in vehicle.lamp_nodes():
		if not lamp.visible:
			continue
		var q := Vector2(lamp.position.x, lamp.position.z)
		var rel := q - p
		var w := falloff(absf(rel.dot(perp)), radius)
		if w <= 0.0:
			continue
		var plane := target * w
		var push := plane - rel.dot(dir)
		var sk := rel.dot(dir) - prev * w
		var reach := gain * w + 0.12
		var g := 1.0 if sk <= 0.0 else maxf(1.0 - sk / reach, 0.0)
		var y := lamp.position.y
		if g > 0.0 and y > bottom + 0.05:
			y = maxf(vehicle.lamp_home(lamp).y * 0.62, y - (y - bottom) * 0.16 * w * g * minf(gain * 1.5, 1.0))
		var in_parts := parts != null and (lamp in vehicle.lamp_heads() or lamp in vehicle.lamp_tails())
		if not in_parts or vehicle.lamp_is_broken(lamp):
			if push > 0.22:
				lamp.visible = false
			elif push > 0.0:
				q += dir * (push + 0.02)
		lamp.position = Vector3(q.x, y, q.y)


func _dent_parts(p: Vector2, dir: Vector2, prev: float, target: float, radius: float, dv: float, side: bool) -> void:
	var cp := vehicle.parts
	if cp == null:
		return
	var perp := Vector2(-dir.y, dir.x)
	var lost := []
	for part in cp.parts:
		if not part.has("node"):
			continue
		var node := part["node"] as Node3D
		var q := Vector2(node.position.x, node.position.z)
		var rel := q - p
		var s := rel.dot(dir)
		var w := falloff(absf(rel.dot(perp)), radius)
		if w <= 0.0:
			continue
		var plane := target * w
		var push := plane - s
		match int(part["kind"]):
			CarParts.WHEEL:
				var base := 0.0 if side else vehicle.wheel_radius * 0.8
				var pen := push + base
				if pen <= 0.0:
					continue
				if pen > (0.42 if side else vehicle.wheel_radius * 2.4) and (not vehicle.two_wheel or dv >= CarParts.CYCLE_WHEEL_DV):
					lost.append(part)
					continue
				var inc := pen - maxf(prev * w - s + base, 0.0)
				if inc > 0.0:
					var sgn: float
					if side:
						sgn = -dir.x if p.y < q.y else dir.x
					else:
						sgn = signf(p.x - q.x + 0.001) * dir.y
					cp.bend_wheel(int(part["index"]), sgn * inc * (0.6 if side else 0.5))
				if push > 0.0 and not side:
					node.position += Vector3(dir.x, 0.0, dir.y) * push
			CarParts.MIRROR:
				if push > (0.06 if side else -0.3):
					lost.append(part)
			_:
				if push > 0.22:
					lost.append(part)
				elif push > 0.0:
					q += dir * (push + 0.02)
					node.position = Vector3(q.x, node.position.y, q.y)
	for part in lost:
		cp.detach(part, dv)
	for lamp in vehicle.lamp_heads() + vehicle.lamp_tails():
		if not lamp.visible or not vehicle.lamp_is_broken(lamp):
			continue
		var rel := Vector2(lamp.position.x, lamp.position.z) - p
		if target * falloff(absf(rel.dot(perp)), radius) > rel.dot(dir) - 0.05:
			lamp.visible = false


func _dent_bike(dir: Vector2, gain: float, dv: float, side: bool) -> void:
	var cp := vehicle.parts
	if cp == null:
		return
	if not side:
		if dir.y > 0.0:
			cp.bend_bars(clampf(gain * 0.9, 0.0, 0.3) * (1.0 if _seed % 2 == 0 else -1.0))
	elif dv > 5.0:
		cp.bend_bars(clampf(dv * 0.01, 0.0, 0.15) * signf(dir.x))


func scrape(side_sign: float, amount: float) -> void:
	var body := vehicle.body_node()
	if body == null or not _capture(body):
		return
	var ss := side_sign if side_sign != 0.0 else 1.0
	for s: Dictionary in _skins:
		var verts: PackedVector3Array = s["verts"]
		var cols: PackedColorArray = s["cols"]
		var bottom: float = s["bottom"]
		for i in verts.size():
			var q := verts[i]
			if q.x * ss < -0.02:
				continue
			var low := clampf(1.0 - (q.y - bottom) / 0.9, 0.0, 1.0)
			var n := absf(_n(q * 3.1))
			var k := amount * low * (0.35 + 0.65 * n)
			if k > 0.02:
				cols[i] = cols[i].darkened(minf(k, 0.55))
		s["cols"] = cols
		_commit_skin(s)


func blacken(amount: float) -> void:
	var body := vehicle.body_node()
	if body == null or not _capture(body):
		return
	for s: Dictionary in _skins:
		var cols: PackedColorArray = s["cols"]
		for i in cols.size():
			cols[i] = cols[i].darkened(amount * (0.6 + 0.4 * absf(_n(Vector3(float(i), 1.0, 2.0)))))
		s["cols"] = cols
		_commit_skin(s)
