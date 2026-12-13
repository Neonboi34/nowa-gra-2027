shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/plant_bend.gdshaderinc"

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 bend = plant_bend(wp, wp.y - root.y, 0.94);
	if (bend.y < 0.0) {
		VERTEX += inverse(mat3(MODEL_MATRIX)) * bend;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
