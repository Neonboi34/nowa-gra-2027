class_name Mats
extends RefCounted

const LAYER_COLORS := {
	"base": Color(0.4, 0.46, 0.28),
	"farmland": Color(0.58, 0.52, 0.34),
	"grass": Color(0.38, 0.48, 0.27),
	"forest": Color(0.17, 0.25, 0.15),
	"wetland": Color(0.3, 0.37, 0.3),
	"residential": Color(0.46, 0.46, 0.4),
	"industrial": Color(0.44, 0.43, 0.41),
	"water": Color(0.2, 0.3, 0.38),
	"rail": Color(0.32, 0.28, 0.25),
	"road": Color(0.47, 0.48, 0.5),
	"parking_asphalt": Color(0.28, 0.28, 0.29),
	"parking_concrete": Color(0.43, 0.42, 0.4),
	"sidewalk": Color(0.52, 0.5, 0.46),
	"curb": Color(0.7, 0.68, 0.64),
	"marks": Color(0.74, 0.72, 0.66),
	"gravel": Color(0.78, 0.72, 0.58),
	"flower": Color(0.17, 0.24, 0.12),
	"plaza": Color(0.6, 0.59, 0.56),
	"shore": Color(0.36, 0.32, 0.24),
	"marsh": Color(0.33, 0.4, 0.26),
}

const LAYER_COLORS_B := {
	"base": Color(0.4, 0.46, 0.28),
	"farmland": Color(0.58, 0.52, 0.34),
	"grass": Color(0.38, 0.48, 0.27),
	"forest": Color(0.17, 0.25, 0.15),
	"wetland": Color(0.3, 0.37, 0.3),
	"residential": Color(0.46, 0.46, 0.4),
	"industrial": Color(0.44, 0.43, 0.41),
	"water": Color(0.2, 0.3, 0.38),
	"rail": Color(0.32, 0.28, 0.25),
	"road": Color(0.5, 0.51, 0.54),
	"parking_asphalt": Color(0.21, 0.21, 0.23),
	"parking_concrete": Color(0.50, 0.48, 0.45),
	"sidewalk": Color(0.62, 0.61, 0.58),
	"curb": Color(0.86, 0.85, 0.81),
	"marks": Color(0.85, 0.84, 0.8),
	"gravel": Color(0.84, 0.79, 0.66),
	"flower": Color(0.17, 0.24, 0.12),
	"plaza": Color(0.66, 0.64, 0.6),
	"shore": Color(0.36, 0.32, 0.24),
	"marsh": Color(0.33, 0.4, 0.26),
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
	"parking_asphalt": 0.08,
	"parking_concrete": 0.08,
	"sidewalk": 0.16,
	"curb": 0.2,
	"marks": 0.1,
	"gravel": 0.06,
	"flower": 0.065,
	"plaza": 0.15,
	"shore": 0.012,
	"marsh": 0.025,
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
	"parking_asphalt": 0.25,
	"parking_concrete": 0.25,
	"sidewalk": 0.5,
	"curb": 0.5,
	"marks": 1.0,
	"gravel": 0.5,
	"flower": 0.5,
	"plaza": 0.5,
	"shore": 0.25,
	"marsh": 0.1,
	"base": 0.05,
}

static var _mats: Dictionary = {}


const SURFACE_PATTERN := {"road": 12, "sidewalk": 1, "curb": 2, "marks": 3, "rail": 4, "water": 5, "gravel": 6, "flower": 7,
	"plaza": 8, "shore": 9, "marsh": 10, "parking_asphalt": 0, "parking_concrete": 11}
static var _surface_shader: Shader
static var _marks_shader: Shader


static func ground(layer: String) -> Material:
	if _mats.has(layer):
		return _mats[layer]
	if SURFACE_PATTERN.has(layer):
		if _surface_shader == null:
			_surface_shader = load("res://shaders/surface.gdshader")
			_marks_shader = load("res://shaders/marks.gdshader")
		var sm := ShaderMaterial.new()
		sm.shader = _marks_shader if layer == "marks" else _surface_shader
		sm.set_shader_parameter("base_color", LAYER_COLORS[layer])
		sm.set_shader_parameter("base_color_b", LAYER_COLORS_B[layer])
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
	m.albedo_texture = ProcTex.noise_gray(layer.hash() & 0xffff, 0.8, 1.05, 0.05)
	_mats[layer] = m
	return m


static var _path_shader: Shader


static func path() -> Material:
	if _mats.has("_path"):
		return _mats["_path"]
	if _path_shader == null:
		_path_shader = load("res://shaders/path.gdshader")
	var sm := ShaderMaterial.new()
	sm.shader = _path_shader
	sm.set_shader_parameter("detail", ProcTex.noise_gray(31, 0.0, 1.0, 0.03))
	_mats["_path"] = sm
	return sm


static func walls() -> Material:
	if _mats.has("_walls"):
		return _mats["_walls"]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/walls.gdshader")
	m.set_shader_parameter("tex", ProcTex.wall())
	_mats["_walls"] = m
	return m


static func roofs() -> Material:
	if _mats.has("_roofs"):
		return _mats["_roofs"]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/roofs.gdshader")
	m.set_shader_parameter("tex", ProcTex.roof())
	_mats["_roofs"] = m
	return m


static var _ground_shader: Shader


static func ground_terrain() -> ShaderMaterial:
	if _mats.has("_terrain"):
		return _mats["_terrain"]
	var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
	img.fill(Color.BLACK)
	var m := ground_splat(ImageTexture.create_from_image(img))
	_mats["_terrain"] = m
	return m


static func ground_splat(splat: Texture2D) -> ShaderMaterial:
	if _ground_shader == null:
		_ground_shader = load("res://shaders/ground.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _ground_shader
	m.set_shader_parameter("splat", splat)
	m.set_shader_parameter("detail", ProcTex.noise_gray(5, 0.0, 1.0, 0.03))
	m.set_shader_parameter("detail_fine", ProcTex.noise_gray(9, 0.0, 1.0, 0.08))
	return m
