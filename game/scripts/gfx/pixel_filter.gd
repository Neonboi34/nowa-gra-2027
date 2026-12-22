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
var _sub: SubViewport
var _sub_cam: Camera3D
var style := 0
var style_params: Dictionary = LookStyle.LEGACY_P

const SHADER_KEYS: Array[String] = ["mode", "hard", "levels", "dither", "vignette", "grain", "hatch", "paper", "sat", "ink_bands"]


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
	target_height = Settings.pixel
	set_style(Settings.style)


func set_height(h: int) -> void:
	target_height = h
	_resize()


func set_style(id: int) -> void:
	style = clampi(id, 0, LookStyle.COUNT - 1)
	style_params = LookStyle.params(style)
	LookStyle.set_current(style)
	for k in SHADER_KEYS:
		_mat.set_shader_parameter(k, style_params[k])
	CharMesh.set_fill(float(style_params["char_fill"]), float(style_params["char_rim"]), float(style_params.get("char_vivid", 0.0)))
	_resize()


func cycle_style() -> String:
	Settings.style = (style + 1) % LookStyle.COUNT
	Settings.save_all()
	set_style(Settings.style)
	return "Style: %s" % LookStyle.NAMES[style]


func line_width_mul() -> float:
	return float(style_params["line_width"])


func is_pixelated() -> bool:
	return _cell_height() > 0


func _cell_height() -> int:
	var h := int(style_params["height"])
	return target_height if h < 0 else h


func _filtered() -> bool:
	return style != LookStyle.LEGACY or target_height > 0


func cycle_char_read() -> String:
	Settings.char_read = (Settings.char_read + 1) % 3
	Settings.save_all()
	_resize()
	return "Characters: %s" % Settings.char_read_label(Settings.char_read)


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
	var on := _filtered()
	var cells := _cell_height()
	_rect.visible = on
	_reset_grid()
	var vp := get_viewport()
	var msaa := Viewport.MSAA_2X
	var scale := 1.0
	if on:
		var h := float(vp.get_visible_rect().size.y)
		_block = float(maxi(1, roundi(h / float(cells)))) if cells > 0 else 1.0
		_mat.set_shader_parameter("block", _block)
		if cells > 0:
			scale = clampf(2.0 / _block, 0.5, 1.0)
			msaa = Viewport.MSAA_DISABLED
	var crisp := on and cells > 0 and Settings.char_read == 2 and bool(style_params.get("crisp_chars", true))
	if crisp:
		scale = 1.0
	_set_overlay(crisp, vp.get_visible_rect().size)
	_mat.set_shader_parameter("crisp", crisp)
	CharMesh.apply_ink(Settings.char_read >= 1)
	var render_h := float(vp.get_visible_rect().size.y) * scale
	var ink_px := maxf(1.2, render_h / 720.0)
	var ring_px := maxf(1.5, render_h / 540.0)
	if on and cells > 0:
		ink_px = 0.8 * _block * scale
		ring_px = maxf(1.5, _block * scale)
	CharMesh.set_ink_px(ink_px, ring_px if Settings.char_ring and Settings.char_read >= 1 else 0.0)
	_apply_viewport.call_deferred(msaa, scale)


func _set_overlay(active: bool, size: Vector2) -> void:
	if _sub == null:
		if not active:
			return
		_sub = SubViewport.new()
		_sub.own_world_3d = false
		_sub.transparent_bg = true
		_sub.msaa_3d = Viewport.MSAA_DISABLED
		_sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_sub)
		_sub_cam = Camera3D.new()
		_sub_cam.cull_mask = CharMesh.CHAR_LAYER
		_sub.add_child(_sub_cam)
		_sub_cam.current = true
		_mat.set_shader_parameter("char_tex", _sub.get_texture())
	_sub.size = Vector2i(maxi(1, roundi(size.x)), maxi(1, roundi(size.y)))
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED


func _sync_overlay() -> void:
	if _sub == null or _sub.render_target_update_mode == SubViewport.UPDATE_DISABLED or not is_instance_valid(camera):
		return
	_sub_cam.global_transform = camera.global_transform
	_sub_cam.projection = camera.projection
	_sub_cam.keep_aspect = camera.keep_aspect
	_sub_cam.fov = camera.fov
	_sub_cam.size = camera.size
	_sub_cam.near = camera.near
	_sub_cam.far = camera.far
	_sub_cam.h_offset = camera.h_offset
	_sub_cam.v_offset = camera.v_offset
	_sub_cam.frustum_offset = camera.frustum_offset
	_sub_cam.attributes = camera.attributes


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
	_mat.set_shader_parameter("split_light", Vector3(Atmosphere.split_light.r, Atmosphere.split_light.g, Atmosphere.split_light.b))
	_mat.set_shader_parameter("split_shade", Vector3(Atmosphere.split_shade.r, Atmosphere.split_shade.g, Atmosphere.split_shade.b))
	_mat.set_shader_parameter("split_k", Atmosphere.split_k)
	_mat.set_shader_parameter("halation", Atmosphere.halation)
	if _cell_height() <= 0:
		return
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
	_sync_overlay()
