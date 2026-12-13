class_name PixelFilter
extends CanvasLayer

var camera: Camera3D
var target_height := 360
var _rect: ColorRect
var _mat: ShaderMaterial
var _block := 3.0
var _anchor := Vector3.ZERO
var _anchored := false
var _phase := Vector2.ZERO


func _ready() -> void:
	layer = 0
	process_priority = 1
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
	_reset_grid()
	var vp := get_viewport()
	var msaa := Viewport.MSAA_2X
	var scale := 1.0
	if on:
		var h := float(vp.get_visible_rect().size.y)
		_block = float(maxi(1, roundi(h / float(target_height))))
		_mat.set_shader_parameter("block", _block)
		scale = clampf(2.0 / _block, 0.5, 1.0)
		msaa = Viewport.MSAA_DISABLED
	_apply_viewport.call_deferred(msaa, scale)


func _apply_viewport(msaa: Viewport.MSAA, scale: float) -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if vp.msaa_3d != msaa:
		vp.msaa_3d = msaa
	if not is_equal_approx(vp.scaling_3d_scale, scale):
		vp.scaling_3d_scale = scale


func _reset_grid() -> void:
	_anchored = false
	_phase = Vector2.ZERO
	if is_instance_valid(camera):
		camera.h_offset = 0.0
		camera.v_offset = 0.0
	_mat.set_shader_parameter("grid_offset", Vector2.ZERO)
	_mat.set_shader_parameter("dither_phase", Vector2.ZERO)


func _exit_tree() -> void:
	if is_instance_valid(camera):
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _process(_delta: float) -> void:
	if not _rect.visible or not is_instance_valid(camera):
		return
	var size := get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_mat.set_shader_parameter("lift", Vector3(Atmosphere.grade_lift.r, Atmosphere.grade_lift.g, Atmosphere.grade_lift.b))
	_mat.set_shader_parameter("gain", Vector3(Atmosphere.grade_gain.r, Atmosphere.grade_gain.g, Atmosphere.grade_gain.b))
	_mat.set_shader_parameter("gamma", Atmosphere.grade_gamma)
	_mat.set_shader_parameter("green_sat", Atmosphere.grade_green)
	_mat.set_shader_parameter("curve", Atmosphere.grade_curve)
	var cp := camera.global_position
	var axes := camera.global_basis.orthonormalized()
	var ground := Terrain.height(cp.x, cp.z)
	if camera is TopDownCamera:
		ground = (camera as TopDownCamera).focus_height()
	var depth := maxf((cp.y - ground) / maxf(axes.z.y, 0.01), camera.near)
	var fov_axis := size.y if camera.keep_aspect == Camera3D.KEEP_HEIGHT else size.x
	var meters_per_pixel := 2.0 * depth * tan(deg_to_rad(camera.fov) * 0.5) / fov_axis
	var step := meters_per_pixel * _block
	var focus := cp - axes.z * depth
	if not _anchored or focus.distance_squared_to(_anchor) > 64.0 * 64.0:
		_anchor = focus
		_anchored = true
	var travel := focus - _anchor
	var plane := Vector2(travel.dot(axes.x), -travel.dot(axes.y))
	var cells := (plane / step).round()
	var remainder := plane - cells * step
	_anchor = focus - axes.x * remainder.x + axes.y * remainder.y
	camera.h_offset = -remainder.x
	camera.v_offset = remainder.y
	_phase = (_phase + cells).posmod(4.0)
	_mat.set_shader_parameter("grid_offset", remainder / meters_per_pixel)
	_mat.set_shader_parameter("dither_phase", _phase)
