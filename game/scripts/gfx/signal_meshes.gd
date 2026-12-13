class_name SignalMeshes
extends RefCounted

const HOUSING := Color(0.09, 0.09, 0.1)
const PLATE := Color(0.05, 0.05, 0.06)
const BORDER := Color(0.95, 0.93, 0.8)
const POLE := Color(0.36, 0.38, 0.4)
const BUTTON_BOX := Color(0.78, 0.7, 0.18)
const LENS_OFF := [Color(0.06, 0.2, 0.09), Color(0.3, 0.23, 0.05), Color(0.32, 0.06, 0.05)]
const LENS_Y := [-0.33, 0.0, 0.33]
const PED_Y := [-0.14, 0.14]
const HEAD_TILT := -0.38
const MAIN_Y := 3.1
const MAST_H := 5.7
const MAST_ARM_Y := 5.35
const OVER_Y := 4.95
const PED_POS := Vector3(-0.17, 2.3, 0.0)

static var _cache: Dictionary = {}
static var _ped_post: ArrayMesh


static func head_xforms(arm: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = [Transform3D(Basis(Vector3.RIGHT, HEAD_TILT), Vector3(0.0, MAIN_Y, 0.0))]
	if arm > 0.0:
		out.append(Transform3D(Basis(Vector3.RIGHT, HEAD_TILT), Vector3(-arm, OVER_Y, 0.0)))
	return out


static func ped_xform(mirror := false) -> Transform3D:
	if mirror:
		return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-PED_POS.x, PED_POS.y, PED_POS.z))
	return Transform3D(Basis(Vector3.UP, -PI * 0.5), PED_POS)


static func ped_sites(end: Vector2, dir: Vector2, width: float, lane_off: float) -> Array[Vector2]:
	var right := Vector2(-dir.y, dir.x)
	var near := end + right * (width * 0.5 - lane_off + 0.9) + dir * 0.6
	var far := end - right * (lane_off + width * 0.5 + 0.9) + dir * 0.6
	return [near, far]


static func ped_post() -> ArrayMesh:
	if _ped_post != null:
		return _ped_post
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var id := Transform3D.IDENTITY
	PropMeshes._cyl(st, Vector3.ZERO, 0.09, 0.07, 2.75, POLE, 8)
	_box(st, id, Vector3(0.0, 2.75, 0.0), Vector3(0.14, 0.1, 0.14), POLE)
	_ped(st, ped_xform(true))
	_box(st, id, Vector3(0.1, 1.15, 0.0), Vector3(0.1, 0.22, 0.1), BUTTON_BOX)
	_box(st, id, Vector3(0.155, 1.2, 0.0), Vector3(0.02, 0.06, 0.06), PLATE)
	st.generate_normals()
	_ped_post = st.commit()
	return _ped_post


static func post(arm: float) -> ArrayMesh:
	var key := roundi(arm * 2.0)
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var id := Transform3D.IDENTITY
	if arm > 0.0:
		PropMeshes._cyl(st, Vector3.ZERO, 0.12, 0.08, MAST_H, POLE, 8)
		_box(st, id, Vector3(-arm * 0.5, MAST_ARM_Y, 0.0), Vector3(arm, 0.1, 0.1), POLE)
		_box(st, id, Vector3(-arm, MAST_ARM_Y - 0.14, 0.0), Vector3(0.06, 0.3, 0.06), POLE)
		_box(st, id, Vector3(-arm * 0.25, MAST_ARM_Y - 0.4, 0.0), Vector3(arm * 0.5, 0.05, 0.05), POLE)
	else:
		PropMeshes._cyl(st, Vector3.ZERO, 0.09, 0.07, MAIN_Y - 0.5, POLE, 8)
		_box(st, id, Vector3(0.0, MAIN_Y - 0.5, 0.0), Vector3(0.14, 0.1, 0.14), POLE)
	for hx in head_xforms(arm):
		_head(st, hx)
	_ped(st, ped_xform())
	_box(st, id, Vector3(-0.1, 1.15, 0.0), Vector3(0.1, 0.22, 0.1), BUTTON_BOX)
	_box(st, id, Vector3(-0.155, 1.2, 0.0), Vector3(0.02, 0.06, 0.06), PLATE)
	st.generate_normals()
	var m := st.commit()
	_cache[key] = m
	return m


static func _head(st: SurfaceTool, xf: Transform3D) -> void:
	_box(st, xf, Vector3.ZERO, Vector3(0.34, 1.0, 0.3), HOUSING)
	_box(st, xf, Vector3(0.0, 0.0, -0.17), Vector3(0.66, 1.32, 0.03), PLATE)
	_box(st, xf, Vector3(0.0, 0.6325, -0.1535), Vector3(0.66, 0.05, 0.004), BORDER)
	_box(st, xf, Vector3(0.0, -0.6325, -0.1535), Vector3(0.66, 0.05, 0.004), BORDER)
	_box(st, xf, Vector3(0.305, 0.0, -0.1535), Vector3(0.05, 1.32, 0.004), BORDER)
	_box(st, xf, Vector3(-0.305, 0.0, -0.1535), Vector3(0.05, 1.32, 0.004), BORDER)
	for i in 3:
		var y: float = LENS_Y[i]
		_box(st, xf, Vector3(0.0, y, 0.152), Vector3(0.23, 0.23, 0.008), LENS_OFF[i])
		_box(st, xf, Vector3(0.0, y + 0.15, 0.21), Vector3(0.3, 0.02, 0.12), HOUSING)


static func _ped(st: SurfaceTool, xf: Transform3D) -> void:
	_box(st, xf, Vector3.ZERO, Vector3(0.28, 0.56, 0.2), HOUSING)
	_box(st, xf, Vector3(0.0, PED_Y[1], 0.102), Vector3(0.18, 0.2, 0.008), LENS_OFF[2])
	_box(st, xf, Vector3(0.0, PED_Y[0], 0.102), Vector3(0.18, 0.2, 0.008), LENS_OFF[0])
	_box(st, xf, Vector3(0.0, PED_Y[1] + 0.13, 0.15), Vector3(0.24, 0.02, 0.1), HOUSING)
	_box(st, xf, Vector3(0.0, PED_Y[0] + 0.13, 0.15), Vector3(0.24, 0.02, 0.1), HOUSING)


static func _box(st: SurfaceTool, xf: Transform3D, c: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var o := c + n * h
		var du := u * h
		var dv := v * h
		var p := [o - du - dv, o + du - dv, o + du + dv, o - du + dv]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(xf * (p[i] as Vector3))
