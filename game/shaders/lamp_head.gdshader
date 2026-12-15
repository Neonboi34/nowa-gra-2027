shader_type spatial;

#include "res://shaders/lamp_state_inc.gdshaderinc"

global uniform float night;

varying vec4 lamp_tint;

void vertex() {
	lamp_tint = COLOR;
}

void fragment() {
	float on = lamp_bright(night, lamp_tint);
	float warm = lamp_warm(night, lamp_tint);
	vec3 lit = mix(vec3(1.0, 0.4, 0.38), vec3(1.0, 0.85, 0.55), warm);
	vec3 glow = mix(vec3(0.9, 0.3, 0.3), vec3(1.0, 0.78, 0.45), warm);
	ALBEDO = mix(vec3(0.55, 0.55, 0.5), lit, on);
	EMISSION = glow * on * mix(1.0, 2.5, warm);
	ROUGHNESS = 0.4;
}
