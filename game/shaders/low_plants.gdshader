shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/plant_bend.gdshaderinc"

uniform float sway = 0.12;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = MODEL_MATRIX[3].xyz;
	float h = max(wp.y - root.y, 0.0);
	vec3 bend = plant_bend(wp, h, 0.94);
	float gust = sin(dot(root.xz, vec2(0.25, 0.17)) + TIME * 1.8);
	bend.xz += vec2(0.65, 0.35) * gust * min(h * h, 0.45) * sway;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * bend;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
