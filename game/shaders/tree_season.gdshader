shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/egg_inc.gdshaderinc"

#include "res://shaders/wind.gdshaderinc"

global uniform int nature_season;
global uniform float night;
uniform vec3 autumn_color : source_color;

varying vec3 tree_color;
varying vec3 wpos;
varying float front;
varying float crown_light;
varying float crown_fill;

void vertex() {
	front = near_weight(MODEL_MATRIX[3].xyz);
	tree_color = COLOR.rgb;
	crown_light = 1.0;
	crown_fill = 0.0;
	if (UV.x > 0.5) {
		float seed = dot(MODEL_MATRIX[3].xz, vec2(0.137, 0.091)) + UV.x * 2.4;
		float up = smoothstep(-0.8, 0.85, NORMAL.y);
		crown_light = mix(0.59, 0.94, up) * (1.0 + 0.045 * sin(seed));
		crown_fill = mix(0.045, 0.11, up) * (1.0 - night);
	}
	if (COLOR.a > 0.5) {
		if (nature_season == 3) {
			VERTEX = vec3(0.0);
		} else if (nature_season == 2) {
			tree_color = mix(tree_color, autumn_color * (0.65 + COLOR.g), 0.86);
		} else if (nature_season == 0) {
			tree_color *= vec3(1.02, 1.12, 0.97);
		}
	}
	float sway = wind_push(MODEL_MATRIX[3].xz) * VERTEX.y * VERTEX.y * 0.006;
	VERTEX.xz += (inverse(mat3(MODEL_MATRIX)) * vec3(wind_dir.x, 0.0, wind_dir.y)).xz * sway;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	egg_cut(wpos, FRAGCOORD.xy);
	if (!IN_SHADOW_PASS) {
		near_cut(wpos, FRAGCOORD.xy, front);
	}
	ALBEDO = tree_color * crown_light;
	EMISSION = tree_color * crown_fill;
	ROUGHNESS = 1.0;
	SPECULAR = 0.12;
}
