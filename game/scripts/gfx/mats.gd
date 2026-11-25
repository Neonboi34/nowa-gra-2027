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
	"road": Color(0.25, 0.25, 0.27),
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
	"water": 0.06,
	"rail": 0.08,
	"road": 0.1,
	"marks": 0.12,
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
	"marks": 1.0,
	"base": 0.05,
}

static var _mats: Dictionary = {}


static func ground(layer: String) -> StandardMaterial3D:
	if _mats.has(layer):
		return _mats[layer]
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


static func tree(variant: int) -> StandardMaterial3D:
	var key := "_tree_%d" % variant
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	var base := Color(0.16, 0.3, 0.14) if variant == 0 else Color(0.28, 0.42, 0.18)
	m.albedo_texture = ProcTex.tree(base, 100 + variant)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mats[key] = m
	return m
