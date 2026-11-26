class_name PixelFilter
extends CanvasLayer

const PRESETS: Array[int] = [360, 270, 0, 480]

var camera: Camera3D
var target_height := 360
var _rect: ColorRect
var _mat: ShaderMaterial
var _preset := 0
var _block := 3.0


func _ready() -> void:
	layer = 0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/pixel_screen.gdshader") as Shader
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.material = _mat
	add_child(_rect)
	get_viewport().size_changed.connect(_resize)
	_resize()


func cycle() -> String:
	_preset = (_preset + 1) % PRESETS.size()
	target_height = PRESETS[_preset]
	_resize()
	return "Pixel filter: off" if target_height <= 0 else "Pixel filter: %dp" % target_height


func _resize() -> void:
	var on := target_height > 0
	_rect.visible = on
	if not on:
		return
	var h := float(get_viewport().get_visible_rect().size.y)
	_block = float(maxi(1, roundi(h / float(target_height))))
	_mat.set_shader_parameter("block", _block)


func _process(_delta: float) -> void:
	if not _rect.visible or camera == null or not is_instance_valid(camera):
		return
	var size := get_viewport().get_visible_rect().size
	var cp := camera.global_position
	var m_per_px := 2.0 * maxf(cp.y, 0.01) * tan(deg_to_rad(camera.fov) * 0.5) / size.y
	var off := Vector2(cp.x, cp.z) / m_per_px - size * 0.5
	_mat.set_shader_parameter("grid_offset", Vector2(fposmod(off.x, _block), fposmod(off.y, _block)))
