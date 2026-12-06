class_name EditorDraw
extends MeshInstance3D

const LIFT := 1.2

var unit := 1.0
var _mesh := ArrayMesh.new()
var _verts := PackedVector3Array()
var _cols := PackedColorArray()


func _ready() -> void:
	mesh = _mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = 100
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))


func begin() -> void:
	_verts.clear()
	_cols.clear()


func finish() -> void:
	_mesh.clear_surfaces()
	if _verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _verts
	arr[Mesh.ARRAY_COLOR] = _cols
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)


func _pt(p: Vector2) -> Vector3:
	return Vector3(p.x, Terrain.height(p.x, p.y) + LIFT, p.y)


func line(a: Vector2, b: Vector2, col: Color) -> void:
	_verts.append(_pt(a))
	_verts.append(_pt(b))
	_cols.append(col)
	_cols.append(col)


func bold(a: Vector2, b: Vector2, col: Color) -> void:
	var dv := b - a
	if dv.length() < 0.001:
		return
	var n := Vector2(-dv.y, dv.x).normalized() * unit * 0.4
	line(a, b, col)
	line(a + n, b + n, col)
	line(a - n, b - n, col)


func polyline(pts: PackedVector2Array, col: Color, closed := false, thick := false) -> void:
	for i in pts.size() - 1:
		if thick:
			bold(pts[i], pts[i + 1], col)
		else:
			line(pts[i], pts[i + 1], col)
	if closed and pts.size() > 2:
		if thick:
			bold(pts[pts.size() - 1], pts[0], col)
		else:
			line(pts[pts.size() - 1], pts[0], col)


func cross(p: Vector2, r: float, col: Color) -> void:
	line(p + Vector2(-r, 0), p + Vector2(r, 0), col)
	line(p + Vector2(0, -r), p + Vector2(0, r), col)


func square(p: Vector2, r: float, col: Color) -> void:
	var c := PackedVector2Array([p + Vector2(-r, -r), p + Vector2(r, -r), p + Vector2(r, r), p + Vector2(-r, r)])
	polyline(c, col, true)


func circle(p: Vector2, r: float, col: Color, seg := 20) -> void:
	var prev := p + Vector2(r, 0)
	for i in range(1, seg + 1):
		var a := TAU * float(i) / float(seg)
		var cur := p + Vector2(cos(a), sin(a)) * r
		line(prev, cur, col)
		prev = cur


func pin(p: Vector2, col: Color, height := 8.0) -> void:
	var y := Terrain.height(p.x, p.y)
	_verts.append(Vector3(p.x, y, p.y))
	_verts.append(Vector3(p.x, y + height, p.y))
	_cols.append(col)
	_cols.append(col)
	circle(p, 1.6, col)
	cross(p, 1.0, col)
