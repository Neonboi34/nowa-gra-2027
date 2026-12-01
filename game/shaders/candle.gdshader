shader_type spatial;

global uniform float night;

void fragment() {
	float on = smoothstep(0.25, 0.6, night);
	ALBEDO = COLOR.rgb * 0.7;
	EMISSION = COLOR.rgb * on * 2.2;
	ROUGHNESS = 0.5;
}
