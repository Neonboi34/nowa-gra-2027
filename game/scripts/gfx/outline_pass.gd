class_name OutlinePass
extends MeshInstance3D

var pixel: PixelFilter
var _mat: ShaderMaterial
var _width := -1.0
var _style_rev := -1
var _edges := true
var _ring_ink := -1.0
var _ring_w := -1.0

const RECT_MAX := 4
const RECT_R := 1.7
const RECT_H := 2.6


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
	_edges = on
	_mat.set_shader_parameter("edges", 1.0 if on else 0.0)
	visible = on or CharMesh.ring_px() > 0.0


func toggle() -> String:
	Settings.outline = not Settings.outline
	Settings.save_all()
	set_enabled(Settings.outline)
	return "Outlines: %s" % ("On" if Settings.outline else "Off")


func _process(_delta: float) -> void:
	var ring_ink := CharMesh.ink_px()
	var ring_w := CharMesh.ring_px()
	if ring_ink != _ring_ink or ring_w != _ring_w:
		_ring_ink = ring_ink
		_ring_w = ring_w
		_mat.set_shader_parameter("ring_ink", ring_ink)
		_mat.set_shader_parameter("ring_w", ring_w)
		visible = _edges or ring_w > 0.0
	_update_rects()
	if not visible:
		return
	var w := 1.0
	var mul := 1.0
	var sp := LookStyle.LEGACY_P
	if pixel:
		sp = pixel.style_params
		mul = pixel.line_width_mul()
		if pixel.is_pixelated():
			w = maxf(1.0, roundf(pixel.block_size() * get_viewport().scaling_3d_scale * mul))
		elif pixel.style != LookStyle.LEGACY:
			w = maxf(1.0, roundf(get_viewport().get_visible_rect().size.y * get_viewport().scaling_3d_scale / 540.0 * mul))
	if w != _width or _style_rev != LookStyle.rev:
		_width = w
		_style_rev = LookStyle.rev
		_mat.set_shader_parameter("width", w)
		_mat.set_shader_parameter("strength", sp["line_strength"])
		_mat.set_shader_parameter("tint", sp["line_tint"])
		_mat.set_shader_parameter("line_color", sp["line_color"])
		_mat.set_shader_parameter("dist_weight", sp["line_dist"])
		_mat.set_shader_parameter("wobble", sp["line_wobble"])
		_mat.set_shader_parameter("depth_threshold", sp["depth_th"])
		_mat.set_shader_parameter("normal_threshold", sp["normal_th"])
		_mat.set_shader_parameter("fade_end", sp["line_fade_end"])


func _update_rects() -> void:
	var cam := get_viewport().get_camera_3d()
	var vsize := get_viewport().get_visible_rect().size
	var rects: Array[Vector4] = []
	for i in range(CharMesh.ringed.size() - 1, -1, -1):
		if not is_instance_valid(CharMesh.ringed[i]):
			CharMesh.ringed.remove_at(i)
	if cam != null and _ring_w > 0.0 and vsize.x > 0.0 and vsize.y > 0.0:
		var pad := Vector2(_ring_ink + _ring_w + 12.0, _ring_ink + _ring_w + 12.0)
		for sk in CharMesh.ringed:
			if rects.size() >= RECT_MAX:
				break
			if not is_instance_valid(sk) or not sk.is_inside_tree() or not sk.is_visible_in_tree():
				continue
			var origin := sk.global_position
			var body := sk.get_parent() as CharBody
			var radius := RECT_R
			var bottom := -0.4
			if body and body.is_ragdoll():
				origin = body.ground_pos()
				radius = 2.45
				bottom = -radius
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			var ok := true
			for dx: float in [-radius, radius]:
				for dz: float in [-radius, radius]:
					for dy: float in [bottom, RECT_H]:
						var wp := origin + Vector3(dx, dy, dz)
						if cam.is_position_behind(wp):
							ok = false
						var sp := cam.unproject_position(wp)
						lo = lo.min(sp)
						hi = hi.max(sp)
			if not ok:
				continue
			lo -= pad
			hi += pad
			rects.append(Vector4(lo.x / vsize.x, lo.y / vsize.y, hi.x / vsize.x, hi.y / vsize.y))
	var count := rects.size()
	while rects.size() < RECT_MAX:
		rects.append(Vector4.ZERO)
	_mat.set_shader_parameter("ring_rects", PackedVector4Array(rects))
	_mat.set_shader_parameter("ring_count", count)
