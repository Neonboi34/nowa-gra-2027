shader_type spatial;
render_mode cull_disabled, depth_draw_never;

varying vec4 tint;

void vertex() {
	tint = COLOR;
	if (COLOR.a > 0.5) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (tint.a > 0.5) {
		discard;
	}
	float sky = smoothstep(-0.15, 0.48, (mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL)).y);
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	float seal = tint.g > 0.95 ? smoothstep(0.0, 0.05, min(tint.b, 1.0 - tint.b)) : 1.0;
	ALBEDO = mix(vec3(0.009,0.017,0.029), vec3(0.076,0.137,0.21), sky * seal);
	ROUGHNESS = 0.26;
	SPECULAR = 0.25;
	ALPHA = FRONT_FACING ? min(0.92, 0.47 + 0.34 * edge + 0.39 * (1.0 - seal) + (tint.r < 0.06 ? 0.2 : 0.0)) : 0.72;
}
