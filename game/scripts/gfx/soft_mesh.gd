class_name SoftMesh
extends RefCounted

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()


func _vert(p: Vector3, n: Vector3, c: Color) -> int:
	verts.append(p)
	norms.append(n.normalized())
	cols.append(c)
	return verts.size() - 1


func _face(a: int, b: int, c: int) -> void:
	var out := norms[a] + norms[b] + norms[c]
	if (verts[b] - verts[a]).cross(verts[c] - verts[a]).dot(out) > 0.0:
		idx.append_array(PackedInt32Array([a, c, b]))
	else:
		idx.append_array(PackedInt32Array([a, b, c]))


func _quad(a: int, b: int, c: int, d: int) -> void:
	_face(a, b, c)
	_face(a, c, d)


func loft(points: Array, col: Color, seg := 8, under := Color(0, 0, 0, 0)) -> void:
	var rows: Array = []
	var n := points.size()
	for i in n:
		var c: Vector3 = points[i][0]
		var rx: float = points[i][1]
		var ry: float = points[i][2]
		var prev: Vector3 = points[maxi(i - 1, 0)][0]
		var next: Vector3 = points[mini(i + 1, n - 1)][0]
		var axis := (next - prev).normalized()
		if axis.length_squared() < 0.5:
			axis = Vector3.UP
		var u := axis.cross(Vector3.UP if absf(axis.y) < 0.92 else Vector3.BACK).normalized()
		var v := u.cross(axis).normalized()
		var row := PackedInt32Array()
		for k in seg:
			var a := TAU * k / seg
			var off := u * cos(a) * rx + v * sin(a) * ry
			var nrm := u * cos(a) / maxf(rx, 0.001) + v * sin(a) / maxf(ry, 0.001)
			var tint := col
			if under.a > 0.0 and off.y < -0.35 * ry:
				tint = under
			row.append(_vert(c + off, nrm, tint))
		rows.append(row)
	for i in n - 1:
		for k in seg:
			var j := (k + 1) % seg
			_quad(rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k])
	for end in [0, n - 1]:
		var c: Vector3 = points[end][0]
		var other: Vector3 = points[1 if end == 0 else n - 2][0]
		var out := (c - other).normalized()
		var tip := _vert(c + out * minf(points[end][1], points[end][2]) * 0.55, out, col)
		for k in seg:
			_face(tip, rows[end][k], rows[end][(k + 1) % seg])


func ball(c: Vector3, r: Vector3, col: Color, seg := 8) -> void:
	loft([[c + Vector3(0, -r.y * 0.82, 0), r.x * 0.55, r.z * 0.55], [c + Vector3(0, -r.y * 0.4, 0), r.x * 0.93, r.z * 0.93],
		[c + Vector3(0, r.y * 0.4, 0), r.x * 0.93, r.z * 0.93], [c + Vector3(0, r.y * 0.82, 0), r.x * 0.55, r.z * 0.55]], col, seg)


func tube(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, seg := 6) -> void:
	loft([[a, r0, r0], [b, r1, r1]], col, seg)


func rod(a: Vector3, b: Vector3, r: float, col: Color, seg := 4) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.92 else Vector3.BACK).normalized()
	var v := u.cross(axis).normalized()
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var d0 := (u * cos(a0) + v * sin(a0)) * r
		var d1 := (u * cos(a1) + v * sin(a1)) * r
		var n := (d0 + d1)
		_quad(_vert(a + d0, n, col), _vert(a + d1, n, col), _vert(b + d1, n, col), _vert(b + d0, n, col))


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, out: Vector3) -> void:
	_face(_vert(a, out, col), _vert(b, out, col), _vert(c, out, col))


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, out: Vector3) -> void:
	_quad(_vert(a, out, col), _vert(b, out, col), _vert(c, out, col), _vert(d, out, col))


func box(c: Vector3, size: Vector3, col: Color, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	for f: Array in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
			[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
			[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]:
		var n: Vector3 = f[0]
		var o := n * h
		var du: Vector3 = (f[1] as Vector3) * h
		var dv: Vector3 = (f[2] as Vector3) * h
		quad(c + basis * (o - du - dv), c + basis * (o + du - dv), c + basis * (o + du + dv), c + basis * (o - du + dv), col, basis * n)


func cyl(base: Vector3, r0: float, r1: float, h: float, col: Color, seg := 10, cap := true) -> void:
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		_quad(_vert(base + d0 * r0, d0, col), _vert(base + d1 * r0, d1, col),
			_vert(base + d1 * r1 + Vector3(0, h, 0), d1, col), _vert(base + d0 * r1 + Vector3(0, h, 0), d0, col))
		if cap:
			tri(base + Vector3(0, h, 0), base + d0 * r1 + Vector3(0, h, 0), base + d1 * r1 + Vector3(0, h, 0), col, Vector3.UP)


func mesh(mat: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	return m


static func matte(rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m
