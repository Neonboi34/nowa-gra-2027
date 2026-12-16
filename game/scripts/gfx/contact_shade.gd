class_name ContactShade
extends RefCounted

const LIFT := 0.22
const SHADER := preload("res://shaders/contact_shade.gdshader")
const MAX_TREE_DISCS := 900
const MAX_PROP_SHADES := 700
const STRIP_HALF := {11: 1.7, 12: 1.25, 13: 1.25, 26: 1.0, 36: 1.25, 37: 1.25, 61: 1.25, 69: 1.25}
const PROP_DISC := {0: Vector2(1.1, 0.55), 1: Vector2(0.85, 0.65), 2: Vector2(0.7, 0.6), 5: Vector2(0.75, 0.55), 23: Vector2(0.65, 0.55), 24: Vector2(0.6, 0.5)}
const STREET_DISC := Vector2(0.85, 0.5)

static var _material: ShaderMaterial
static var _blobs := {}


static func build(data: Dictionary, origin: Array) -> ArrayMesh:
	var ox := float(origin[0])
	var oz := float(origin[1])
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for b: Dictionary in data.get("buildings", []):
		_skirt(verts, cols, uvs, b, ox, oz)
	var trees: Array = data.get("trees", [])
	for i in mini(trees.size(), MAX_TREE_DISCS):
		var t: Array = trees[i]
		var r := clampf(float(t[2]) * 0.3, 0.9, 4.5)
		_disc_quad(verts, cols, uvs, float(t[0]), float(t[1]), r, 0.34, ox, oz)
	var shaded := 0
	for pr: Array in data.get("props", []):
		if shaded >= MAX_PROP_SHADES:
			break
		var kind := int(pr[3])
		var x := float(pr[0])
		var z := float(pr[1])
		if STRIP_HALF.has(kind):
			_strip(verts, cols, uvs, x, z, float(pr[2]), float(STRIP_HALF[kind]), ox, oz)
			shaded += 1
		elif PROP_DISC.has(kind) or (kind >= 54 and kind <= 70):
			var d: Vector2 = PROP_DISC.get(kind, STREET_DISC)
			_disc_quad(verts, cols, uvs, x, z, d.x, d.y, ox, oz)
			shaded += 1
	if verts.is_empty():
		return null
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.render_priority = -3
	return _material


static func blob_mesh(half_x: float, half_z: float, alpha: float) -> ArrayMesh:
	var key := Vector3(snappedf(half_x, 0.05), snappedf(half_z, 0.05), alpha)
	if _blobs.has(key):
		return _blobs[key]
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for ci: int in [0, 1, 2, 0, 2, 3]:
		var c: Vector2 = corners[ci]
		verts.append(Vector3(c.x * half_x, 0.0, c.y * half_z))
		cols.append(Color(1.0, 0.0, 0.0, alpha))
		uvs.append(c)
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_blobs[key] = m
	return m


static func make_blob(half_x: float, half_z: float, alpha: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = blob_mesh(half_x, half_z, alpha)
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _y(x: float, z: float, ox: float, oz: float) -> float:
	return (Terrain.height(x + ox, z + oz) if Terrain.loaded() else 0.0) + LIFT


static func _disc_quad(verts: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, x: float, z: float, r: float, alpha: float, ox: float, oz: float) -> void:
	var y := _y(x, z, ox, oz)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for ci: int in [0, 1, 2, 0, 2, 3]:
		var c: Vector2 = corners[ci]
		verts.append(Vector3(x + c.x * r, y, z + c.y * r))
		cols.append(Color(1.0, 0.0, 0.0, alpha))
		uvs.append(c)


static func _strip(verts: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, x: float, z: float, yaw: float, half: float, ox: float, oz: float) -> void:
	var d := Vector2(cos(yaw), -sin(yaw))
	var nrm := Vector2(-d.y, d.x) * 0.7
	var a := Vector2(x, z) - d * half
	var b := Vector2(x, z) + d * half
	var ya := _y(a.x, a.y, ox, oz)
	var yb := _y(b.x, b.y, ox, oz)
	var rows := [[-nrm, 0.0], [Vector2.ZERO, 0.65], [nrm, 0.0]]
	for r in 2:
		var r0: Array = rows[r]
		var r1: Array = rows[r + 1]
		var q := [
			[a + (r0[0] as Vector2), ya, r0[1]], [b + (r0[0] as Vector2), yb, r0[1]],
			[b + (r1[0] as Vector2), yb, r1[1]], [a + (r1[0] as Vector2), ya, r1[1]]]
		for ci: int in [0, 1, 2, 0, 2, 3]:
			var e: Array = q[ci]
			var p: Vector2 = e[0]
			verts.append(Vector3(p.x, float(e[1]), p.y))
			cols.append(Color(0.0, 0.0, 0.0, float(e[2])))
			uvs.append(Vector2.ZERO)


static func _skirt(verts: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, b: Dictionary, ox: float, oz: float) -> void:
	var ring: Array = b["r"]
	var n := ring.size() / 2
	if n < 3:
		return
	var pts := PackedVector2Array()
	var area := 0.0
	for i in n:
		pts.append(Vector2(float(ring[i * 2]), float(ring[i * 2 + 1])))
	for i in n:
		var j := (i + 1) % n
		area += pts[i].x * pts[j].y - pts[j].x * pts[i].y
	if absf(area) < 4.0:
		return
	var sg := 1.0 if area > 0.0 else -1.0
	var h := float(b.get("h", 6.0))
	var w := clampf(1.2 + h * 0.16, 1.4, 3.4)
	var outer := PackedVector2Array()
	for i in n:
		var p := pts[i]
		var e0 := (p - pts[(i + n - 1) % n]).normalized()
		var e1 := (pts[(i + 1) % n] - p).normalized()
		var n0 := Vector2(e0.y, -e0.x) * sg
		var n1 := Vector2(e1.y, -e1.x) * sg
		var m := n0 + n1
		var ml := m.length()
		if ml < 0.2:
			outer.append(p + n1 * w)
			continue
		m /= ml
		var k := minf(1.0 / maxf(m.dot(n1), 0.45), 2.2)
		outer.append(p + m * w * k)
	var a_in := 1.0
	for i in n:
		var j := (i + 1) % n
		var q0 := Vector3(pts[i].x, _y(pts[i].x, pts[i].y, ox, oz), pts[i].y)
		var q1 := Vector3(pts[j].x, _y(pts[j].x, pts[j].y, ox, oz), pts[j].y)
		var q2 := Vector3(outer[j].x, _y(outer[j].x, outer[j].y, ox, oz), outer[j].y)
		var q3 := Vector3(outer[i].x, _y(outer[i].x, outer[i].y, ox, oz), outer[i].y)
		var ci := Color(0.0, 0.0, 0.0, a_in)
		var co := Color(0.0, 0.0, 0.0, 0.0)
		for entry: Array in [[q0, ci], [q1, ci], [q2, co], [q0, ci], [q2, co], [q3, co]]:
			verts.append(entry[0])
			cols.append(entry[1])
			uvs.append(Vector2.ZERO)
