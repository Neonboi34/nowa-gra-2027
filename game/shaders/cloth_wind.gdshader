shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/unmarked.gdshaderinc"

#include "res://shaders/wind.gdshaderinc"

uniform int mode = 0;
uniform float pin_y = 1.9;
uniform float span = 0.9;
uniform float strength = 1.0;
uniform float roughness_v = 0.7;
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	float ph = wp.x * 0.91 + wp.z * 1.37;
	float gust = 0.12 + wind_push(wp.xz) * 1.7;
	if (mode == 0) {
		float w = clamp((pin_y - VERTEX.y) / span, 0.0, 1.0);
		w = w * w * (3.0 - 2.0 * w);
		float t = TIME * 2.3 + ph;
		float swing = sin(t + VERTEX.x * 1.7) * 0.07 + sin(t * 2.1 + VERTEX.x * 3.1) * 0.025;
		float lift = (0.5 + 0.5 * sin(t * 0.7)) * 0.04;
		VERTEX.z += swing * w * gust * strength;
		VERTEX.x += sin(t * 0.8 + 1.3) * 0.03 * w * gust * strength;
		VERTEX.y += lift * w * w * gust * strength - abs(swing) * w * 0.3 * gust * strength;
	} else {
		float r = length(VERTEX.xz);
		float w = smoothstep(0.2, 1.3, r) * step(VERTEX.y, pin_y + 0.05);
		float a = atan(VERTEX.z, VERTEX.x);
		float t = TIME * 1.6 + ph;
		VERTEX.y += (sin(t + a * 2.0) * 0.035 + sin(t * 2.3 - a * 3.0) * 0.015) * w * gust * strength;
		VERTEX.x += sin(t * 0.6) * 0.02 * w * gust * strength;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = unmarked(roughness_v);
}
