shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/egg_inc.gdshaderinc"

global uniform int nature_season;
uniform vec3 autumn_color : source_color;

varying vec3 tree_color;
varying vec3 wpos;
varying float crown_light;

void vertex() {
	tree_color = COLOR.rgb;
	crown_light = 1.0;
	if (UV.x > 0.5) {
		float seed = dot(MODEL_MATRIX[3].xz, vec2(0.137, 0.091)) + UV.x * 2.4;
		VERTEX.xz *= 1.0 + 0.085 * sin(seed);
		VERTEX.y += 0.065 * cos(seed);
		float up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
		crown_light = mix(0.66, 1.13, smoothstep(-0.8, 0.85, up)) * (0.95 + 0.08 * sin(seed));
	}
	if (COLOR.a > 0.5) {
		if (nature_season == 3) {
			VERTEX = vec3(0.0);
		} else if (nature_season == 2) {
			tree_color = mix(tree_color, autumn_color * (0.65 + COLOR.g), 0.86);
		} else if (nature_season == 0) {
			tree_color *= vec3(1.15, 1.14, 0.88);
		}
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	egg_cut(wpos, FRAGCOORD.xy);
	ALBEDO = tree_color * crown_light;
	ROUGHNESS = 1.0;
	SPECULAR = 0.12;
}
