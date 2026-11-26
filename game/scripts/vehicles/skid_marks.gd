class_name SkidMarks
extends MultiMeshInstance3D

const MAX_MARKS := 6000

var _next := 0
var _count := 0
var _last: Dictionary = {}


func _ready() -> void:
	add_to_group("skid_marks")
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX_MARKS
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1, 1)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = -1
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func track(key: String, pos: Vector3, intensity: float, width: float) -> void:
	if intensity < 0.05:
		_last.erase(key)
		return
	pos.y = Terrain.height(pos.x, pos.z) + 0.15
	if not _last.has(key):
		_last[key] = pos
		return
	var prev: Vector3 = _last[key]
	var d := pos - prev
	var ln := d.length()
	if ln < 0.35:
		return
	if ln > 4.0:
		_last[key] = pos
		return
	var dir := d / ln
	var side := Vector3(-dir.z, 0, dir.x)
	var basis := Basis(dir * (ln + 0.05), Vector3.UP, side * width)
	multimesh.set_instance_transform(_next, Transform3D(basis, prev + d * 0.5))
	multimesh.set_instance_color(_next, Color(0.05, 0.05, 0.05, clampf(intensity, 0.0, 1.0) * 0.55))
	_next = (_next + 1) % MAX_MARKS
	_count = mini(_count + 1, MAX_MARKS)
	multimesh.visible_instance_count = _count
	_last[key] = pos
