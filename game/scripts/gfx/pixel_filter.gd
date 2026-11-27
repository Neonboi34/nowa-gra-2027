class_name PixelFilter
extends CanvasLayer

var camera: Camera3D
var target_height := 360
var _rect: ColorRect
var _mat: ShaderMaterial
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
	set_height(Settings.pixel)


func set_height(h: int) -> void:
	target_height = h
	_resize()


func block_size() -> float:
	return _block


func cycle() -> String:
	var presets := Settings.PIXEL_PRESETS
	var i := (presets.find(target_height) + 1) % presets.size()
	Settings.pixel = presets[i]
	Settings.save_all()
	set_height(Settings.pixel)
	return "Pixel filter: %s" % Settings.pixel_label(Settings.pixel)


func _resize() -> void:
	var on := target_height > 0
	_rect.visible = on
	var vp := get_viewport()
	var msaa := Viewport.MSAA_2X
	var scale := 1.0
	if on:
		var h := float(vp.get_visible_rect().size.y)
		_block = float(maxi(1, roundi(h / float(target_height))))
		_mat.set_shader_parameter("block", _block)
		msaa = Viewport.MSAA_DISABLED
		scale = clampf(2.0 / _block, 0.5, 1.0)
	_apply_viewport.call_deferred(msaa, scale)


func _apply_viewport(msaa: Viewport.MSAA, scale: float) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if vp.msaa_3d != msaa:
		vp.msaa_3d = msaa
	if not is_equal_approx(vp.scaling_3d_scale, scale):
		vp.scaling_3d_scale = scale


func _process(_delta: float) -> void:
	if not _rect.visible or camera == null or not is_instance_valid(camera):
		return
	var size := get_viewport().get_visible_rect().size
	var cp := camera.global_position
	var m_per_px := 2.0 * maxf(cp.y, 0.01) * tan(deg_to_rad(camera.fov) * 0.5) / size.y
	var off := Vector2(cp.x, cp.z) / m_per_px - size * 0.5
	_mat.set_shader_parameter("grid_offset", Vector2(fposmod(off.x, _block), fposmod(off.y, _block)))
