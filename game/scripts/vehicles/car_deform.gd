class_name CarDeform
extends RefCounted

enum { FRONT, REAR, LEFT, RIGHT }

var vehicle: Vehicle
var crush := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _orig := PackedVector3Array()
var _orig_n := PackedVector3Array()
var _verts := PackedVector3Array()
var _cols := PackedColorArray()
var _img: Image
var _tex: ImageTexture
var _seed := 0


func _init(v: Vehicle) -> void:
	vehicle = v
	_seed = randi()


func reset() -> void:
	crush.fill(0.0)
	_orig = PackedVector3Array()
	_orig_n = PackedVector3Array()
	_verts = PackedVector3Array()
	_cols = PackedColorArray()
	_img = null
	_tex = null
	if vehicle.parts:
		for p in vehicle.parts.parts:
			if p.has("node") and p["kind"] != CarParts.WHEEL:
				(p["node"] as Node3D).position = p["pos"]


func dent(local: Vector3, dv: float, body: MeshInstance3D, sprite: Sprite3D) -> void:
	var bus := vehicle.kind == "bus"
	var depth := (dv - 3.0) * (0.025 if bus else 0.05)
	if depth < 0.03:
		return
	var hw := vehicle.width * 0.5
	var hl := vehicle.length * 0.5
	var side := absf(local.x) / hw > absf(local.z) / hl
	var dir: Vector2
	var p: Vector2
	var zone: int
	var radius: float
	var limit: float
	if side:
		dir = Vector2(-signf(local.x), 0.0)
		p = Vector2(signf(local.x) * hw, clampf(local.z, -hl, hl))
		zone = LEFT if local.x < 0.0 else RIGHT
		radius = 0.8 + minf(depth, 1.0) * 0.9
		limit = vehicle.width * 0.32
	else:
		dir = Vector2(0.0, -signf(local.z))
		p = Vector2(clampf(local.x, -hw, hw), signf(local.z) * hl)
		zone = FRONT if local.z < 0.0 else REAR
		radius = hw * 1.1 + minf(depth, 1.0) * 0.6
		limit = vehicle.length * (0.12 if bus else 0.3)
	if crush[zone] >= limit:
		return
	var prev := crush[zone]
	var target := minf(prev + depth, limit)
	crush[zone] = target
	_dent_mesh(p, dir, target, radius, body)
	_dent_sprite(p, dir, target, radius, sprite)
	_dent_parts(p, dir, prev, target, radius, dv, side)
	if vehicle.systems:
		vehicle.systems.crush(p, dir, prev, target, radius)


static func falloff(lat: float, radius: float) -> float:
	var t := clampf(lat / radius, 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


func _n(q: Vector3) -> float:
	return fposmod(sin(q.x * 127.1 + q.y * 311.7 + q.z * 74.7 + float(_seed % 997)) * 43758.5453, 1.0) * 2.0 - 1.0


func _capture(body: MeshInstance3D) -> bool:
	if not _orig.is_empty():
		return true
	var m := body.mesh as ArrayMesh
	if m == null or m.get_surface_count() == 0:
		return false
	var arr := m.surface_get_arrays(0)
	_orig = arr[Mesh.ARRAY_VERTEX]
	_orig_n = arr[Mesh.ARRAY_NORMAL]
	_cols = arr[Mesh.ARRAY_COLOR]
	_verts = _orig.duplicate()
	return true


func _dent_mesh(p: Vector2, dir: Vector2, target: float, radius: float, body: MeshInstance3D) -> void:
	if not _capture(body):
		return
	var perp := Vector2(-dir.y, dir.x)
	var lim := Vector2(vehicle.width * 0.36, vehicle.length * 0.33)
	var bottom := INF
	for q in _orig:
		bottom = minf(bottom, q.y)
	for i in _verts.size():
		var q := _verts[i]
		var q2 := Vector2(q.x, q.z)
		var rel := q2 - p
		var s := rel.dot(dir)
		var w := falloff(absf(rel.dot(perp)), radius)
		var plane := target * w
		if w <= 0.0 or s >= plane + 0.25:
			continue
		var o := _orig[i]
		var push := maxf(0.0, plane - s)
		var k := clampf(1.0 - (s - plane) / 0.25, 0.0, 1.0) * w
		q2 += dir * push + perp * _n(o) * 0.07 * k + dir * absf(_n(o + Vector3.ONE)) * 0.05 * k
		var off := q2 - Vector2(o.x, o.z)
		off.x = clampf(off.x, -lim.x, lim.x)
		off.y = clampf(off.y, -lim.y, lim.y)
		q2 = Vector2(o.x, o.z) + off
		var y := q.y
		if y > bottom + 0.05:
			y = maxf(o.y * 0.62, y - (y - bottom) * 0.16 * k * minf(target, 1.0))
		_verts[i] = Vector3(q2.x, y, q2.y)
		if push > 0.0:
			_cols[i] = _cols[i].darkened(0.12 * k)
	var norms := PackedVector3Array()
	norms.resize(_verts.size())
	for t in range(0, _verts.size() - 2, 3):
		var a := _verts[t]
		var n := (_verts[t + 1] - a).cross(_verts[t + 2] - a)
		if n.length_squared() < 1e-10:
			n = _orig_n[t]
		n = n.normalized()
		if n.dot(_orig_n[t]) < 0.0:
			n = -n
		norms[t] = n
		norms[t + 1] = n
		norms[t + 2] = n
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = _cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	body.mesh = m


func _dent_sprite(p: Vector2, dir: Vector2, target: float, radius: float, sprite: Sprite3D) -> void:
	if _img == null:
		var src := sprite.texture.get_image()
		if src == null:
			return
		_img = src.duplicate() as Image
		if _img.is_compressed():
			_img.decompress()
		_img.clear_mipmaps()
		_img.convert(Image.FORMAT_RGBA8)
	var iw := _img.get_width()
	var ih := _img.get_height()
	var ps := sprite.pixel_size
	var perp := Vector2(-dir.y, dir.x)
	var band := ps * 3.0 + 0.05
	var reach := target + band + 0.45
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + int(target * 1000.0)
	var x0 := 0
	var x1 := iw
	var y0 := 0
	var y1 := ih
	if absf(dir.x) > 0.5:
		var edge_u := (p.x + dir.x * reach) / ps + iw * 0.5
		var pu := p.x / ps + iw * 0.5
		x0 = clampi(int(floor(minf(edge_u, pu))) - 1, 0, iw)
		x1 = clampi(int(ceil(maxf(edge_u, pu))) + 1, 0, iw)
	else:
		var edge_v := (p.y + dir.y * reach) / ps + ih * 0.5
		var pv := p.y / ps + ih * 0.5
		y0 = clampi(int(floor(minf(edge_v, pv))) - 1, 0, ih)
		y1 = clampi(int(ceil(maxf(edge_v, pv))) + 1, 0, ih)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var c := _img.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var q := Vector2((x + 0.5 - iw * 0.5) * ps, (y + 0.5 - ih * 0.5) * ps)
			var rel := q - p
			var s := rel.dot(dir)
			var w := falloff(absf(rel.dot(perp)), radius)
			if w <= 0.0:
				continue
			var plane := target * w
			var jag := rng.randf_range(-1.0, 1.0) * ps * 1.2 * w
			if s < plane + jag:
				_img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif s < plane + band:
				var r := rng.randf()
				if r < 0.18:
					_img.set_pixel(x, y, c.lerp(Color(0.75, 0.74, 0.72), 0.55))
				else:
					_img.set_pixel(x, y, c.darkened(rng.randf_range(0.3, 0.65)))
			elif s < plane + band + 0.45 * w and rng.randf() < 0.22 * w:
				_img.set_pixel(x, y, c.darkened(rng.randf_range(0.1, 0.3)))
	var mip := _img.duplicate() as Image
	mip.generate_mipmaps()
	if _tex == null:
		_tex = ImageTexture.create_from_image(mip)
	else:
		_tex.update(mip)
	sprite.texture = _tex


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
				var wr := vehicle.wheel_radius
				var pen := push + wr * 0.8
				if pen <= 0.0:
					continue
				if pen > (0.42 if side else wr * 2.4):
					lost.append(part)
					continue
				var inc := pen - maxf(prev * w - s + wr * 0.8, 0.0)
				if inc > 0.0:
					var sgn: float
					if side:
						sgn = -dir.x if p.y < q.y else dir.x
					else:
						sgn = signf(p.x - q.x + 0.001) * dir.y
					cp.bend_wheel(int(part["index"]), sgn * inc * (1.1 if side else 0.5))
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
