class_name Mats
extends RefCounted

const LAYER_COLORS := {
	"base": Color(0.47, 0.54, 0.32),
	"farmland": Color(0.64, 0.6, 0.38),
	"grass": Color(0.42, 0.56, 0.3),
	"forest": Color(0.2, 0.31, 0.17),
	"wetland": Color(0.33, 0.41, 0.32),
	"residential": Color(0.52, 0.53, 0.47),
	"industrial": Color(0.5, 0.49, 0.47),
	"water": Color(0.2, 0.33, 0.45),
	"rail": Color(0.36, 0.31, 0.28),
	"road": Color(0.34, 0.34, 0.36),
	"sidewalk": Color(0.66, 0.64, 0.6),
	"curb": Color(0.8, 0.79, 0.76),
	"marks": Color(0.88, 0.88, 0.83),
}

const LAYER_HEIGHT := {
	"base": -0.05,
	"farmland": 0.0,
	"grass": 0.01,
	"forest": 0.02,
	"wetland": 0.03,
	"residential": 0.04,
	"industrial": 0.05,
	"water": 0.03,
	"rail": 0.05,
	"road": 0.08,
	"sidewalk": 0.16,
	"curb": 0.2,
	"marks": 0.1,
}

const LAYER_UV := {
	"farmland": 0.05,
	"grass": 0.08,
	"forest": 0.08,
	"wetland": 0.08,
	"residential": 0.1,
	"industrial": 0.1,
	"water": 0.03,
	"rail": 0.5,
	"road": 0.25,
	"sidewalk": 0.5,
	"curb": 0.5,
	"marks": 1.0,
	"base": 0.05,
}

static var _mats: Dictionary = {}


const SURFACE_PATTERN := {"road": 0, "sidewalk": 1, "curb": 2, "marks": 3}
static var _surface_shader: Shader


static func ground(layer: String) -> Material:
	if _mats.has(layer):
		return _mats[layer]
	if SURFACE_PATTERN.has(layer):
		if _surface_shader == null:
			_surface_shader = load("res://shaders/surface.gdshader")
		var sm := ShaderMaterial.new()
		sm.shader = _surface_shader
		sm.set_shader_parameter("base_color", LAYER_COLORS[layer])
		sm.set_shader_parameter("pattern", SURFACE_PATTERN[layer])
		sm.set_shader_parameter("detail", ProcTex.noise_gray(31, 0.0, 1.0, 0.03))
		sm.set_shader_parameter("roughness_v", 0.9 if layer == "road" else 1.0)
		_mats[layer] = sm
		return sm
	var m := StandardMaterial3D.new()
	m.albedo_color = LAYER_COLORS.get(layer, Color.MAGENTA)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if layer == "water":
		m.albedo_texture = ProcTex.noise_gray(11, 0.9, 1.05, 0.04)
		m.roughness = 0.15
		m.metallic_specular = 0.8
	elif layer == "marks":
		m.albedo_texture = null
	else:
		m.albedo_texture = ProcTex.noise_gray(layer.hash() & 0xffff, 0.8, 1.05, 0.05)
	_mats[layer] = m
	return m


static func walls() -> StandardMaterial3D:
	if _mats.has("_walls"):
		return _mats["_walls"]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = ProcTex.wall()
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats["_walls"] = m
	return m


static func roofs() -> StandardMaterial3D:
	if _mats.has("_roofs"):
		return _mats["_roofs"]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = ProcTex.noise_gray(77, 0.78, 1.0, 0.12)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["_roofs"] = m
	return m


static var _ground_shader: Shader


static func ground_splat(splat: Texture2D) -> ShaderMaterial:
	if _ground_shader == null:
		_ground_shader = load("res://shaders/ground.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _ground_shader
	m.set_shader_parameter("splat", splat)
	m.set_shader_parameter("detail", ProcTex.noise_gray(5, 0.0, 1.0, 0.03))
	m.set_shader_parameter("detail_fine", ProcTex.noise_gray(9, 0.0, 1.0, 0.08))
	return m
