shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/plant_bend.gdshaderinc"
#include "res://shaders/wind.gdshaderinc"

uniform float sway = 0.12;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = MODEL_MATRIX[3].xyz;
	float h = max(wp.y - root.y, 0.0);
	vec3 bend = plant_bend(wp, h, 0.94);
	float push_w = wind_push(root.xz);
	float gust = 0.35 + push_w * 2.2 + wind_flutter(root.xz, TIME, 0.0) * (0.1 + push_w * 0.6);
	bend.xz += wind_dir * gust * min(h * h, 0.45) * sway;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * bend;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
