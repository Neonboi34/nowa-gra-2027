shader_type spatial;

global uniform float night;

void fragment() {
	float on = smoothstep(0.25, 0.6, night);
	float pulse = 0.65 + 0.35 * sin(TIME * 3.0);
	ALBEDO = mix(vec3(0.35, 0.08, 0.08), vec3(1.0, 0.1, 0.08), on);
	EMISSION = vec3(1.0, 0.08, 0.05) * (0.25 + on * 4.0 * pulse);
	ROUGHNESS = 0.4;
}
