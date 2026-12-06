shader_type spatial;
render_mode cull_disabled;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = w.x * 0.7 + w.z * 0.5;
	float s = UV.y * UV.y;
	VERTEX.x += (sin(TIME * 1.3 + ph) * 0.07 + sin(TIME * 2.7 + ph * 1.7) * 0.02) * s;
	VERTEX.z += cos(TIME * 1.1 + ph * 0.8) * 0.06 * s;
	VERTEX.y += UV.x * sin(TIME * 1.2 + ph * 2.0) * 0.012;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
