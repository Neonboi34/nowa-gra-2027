class_name OutlinePass
extends MeshInstance3D

var pixel: PixelFilter
var _mat: ShaderMaterial
var _width := -1.0


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	mesh = quad
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/outline.gdshader") as Shader
	_mat.render_priority = -100
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16384.0
	custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	position = Vector3(0, 0, -1)
	set_enabled(Settings.outline)


func set_enabled(on: bool) -> void:
	visible = on


func toggle() -> String:
	Settings.outline = not Settings.outline
	Settings.save_all()
	set_enabled(Settings.outline)
	return "Outlines: %s" % ("On" if Settings.outline else "Off")


func _process(_delta: float) -> void:
	if not visible:
		return
	var w := 1.0
	if pixel and pixel.target_height > 0:
		w = maxf(1.0, roundf(pixel.block_size() * get_viewport().scaling_3d_scale))
	if w != _width:
		_width = w
		_mat.set_shader_parameter("width", w)
