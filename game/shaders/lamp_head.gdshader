shader_type spatial;

global uniform float night;

void fragment() {
	float on = smoothstep(0.25, 0.6, night);
	ALBEDO = mix(vec3(0.55, 0.55, 0.5), vec3(1.0, 0.85, 0.55), on);
	EMISSION = vec3(1.0, 0.78, 0.45) * on * 4.0;
	ROUGHNESS = 0.4;
}
