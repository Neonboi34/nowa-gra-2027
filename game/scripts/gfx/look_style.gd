class_name LookStyle
extends RefCounted

const LEGACY := 0
const CRISP := 1
const INK := 2
const DETAILED := 3
const COUNT := 4
const NAMES: Array[String] = ["Legacy", "Crisp pixel", "Ink drawn", "Detailed pixel"]
const IDS: Array[String] = ["legacy", "a", "b", "c"]

static var current := 2
static var rev := 0

const LEGACY_P := {
	"height": -1, "mode": 0, "hard": false, "levels": 24.0, "dither": 0.6, "vignette": 0.25,
	"grain": 0.0, "hatch": 0.0, "paper": 0.0, "sat": 1.0, "ink_bands": 5.0,
	"line_width": 1.0, "line_strength": 0.85, "line_tint": 0.45, "line_color": Color(0.04, 0.03, 0.05),
	"line_dist": 0.0, "line_wobble": 0.0, "depth_th": 0.012, "normal_th": 0.45, "line_fade_end": 600.0,
	"line_grass": false,
	"ssao_radius": 1.3, "ssao_intensity": 1.5, "ssao_power": 1.6, "ssao_light_affect": 0.2,
	"glow": 0.35, "exposure": 1.0, "env_sat": 1.0, "env_con": 1.0, "shadow_blur": 1.0,
	"char_fill": 0.0, "char_rim": 0.0,
}

const CRISP_P := {
	"height": 300, "crisp_chars": false, "mode": 1, "hard": true, "levels": 24.0, "dither": 0.06, "vignette": 0.2,
	"grain": 0.0, "hatch": 0.0, "paper": 0.0, "sat": 1.0, "ink_bands": 5.0,
	"line_width": 1.0, "line_strength": 1.0, "line_tint": 0.3, "line_color": Color(0.03, 0.02, 0.06),
	"line_dist": 0.0, "line_wobble": 0.0, "depth_th": 0.007, "normal_th": 0.3, "line_fade_end": 700.0,
	"line_grass": false,
	"ssao_radius": 1.5, "ssao_intensity": 3.4, "ssao_power": 1.7, "ssao_light_affect": 0.5,
	"glow": 0.2, "exposure": 1.0, "env_sat": 1.12, "env_con": 1.04, "shadow_blur": 0.35,
	"char_fill": 0.03, "char_rim": 0.2,
}

const INK_P := {
	"height": 0, "mode": 2, "hard": true, "levels": 32.0, "dither": 0.0, "vignette": 0.3,
	"grain": 0.023, "hatch": 0.42, "paper": 0.64, "sat": 0.97, "ink_bands": 14.0,
	"line_width": 1.0, "line_strength": 0.72, "line_tint": 0.24, "line_color": Color(0.07, 0.05, 0.08),
	"line_dist": 0.4, "line_wobble": 0.25, "depth_th": 0.013, "normal_th": 0.45, "line_fade_end": 900.0,
	"line_grass": false,
	"ssao_radius": 1.1, "ssao_intensity": 1.2, "ssao_power": 1.5, "ssao_light_affect": 0.15,
	"glow": 0.1, "exposure": 1.0, "env_sat": 0.95, "env_con": 1.0, "shadow_blur": 0.6,
	"char_fill": 0.03, "char_rim": 0.2, "char_vivid": 1.0,
}

const DETAILED_P := {
	"height": 480, "mode": 3, "hard": true, "levels": 40.0, "dither": 0.3, "vignette": 0.22,
	"grain": 0.03, "hatch": 0.0, "paper": 0.0, "sat": 1.08, "ink_bands": 5.0,
	"line_width": 1.0, "line_strength": 0.7, "line_tint": 0.55, "line_color": Color(0.05, 0.04, 0.07),
	"line_dist": 0.0, "line_wobble": 0.0, "depth_th": 0.01, "normal_th": 0.4, "line_fade_end": 500.0,
	"line_grass": false,
	"ssao_radius": 1.2, "ssao_intensity": 2.2, "ssao_power": 1.7, "ssao_light_affect": 0.3,
	"glow": 0.3, "exposure": 1.0, "env_sat": 1.04, "env_con": 1.02, "shadow_blur": 0.6,
	"char_fill": 0.03, "char_rim": 0.2,
}


static func params(id: int) -> Dictionary:
	match id:
		CRISP:
			return CRISP_P
		INK:
			return INK_P
		DETAILED:
			return DETAILED_P
	return LEGACY_P


static func set_current(id: int) -> void:
	current = clampi(id, 0, COUNT - 1)
	rev += 1
