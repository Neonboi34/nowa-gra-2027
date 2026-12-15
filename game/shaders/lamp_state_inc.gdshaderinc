float lamp_bright(float night, vec4 tint) {
	float seed = tint.r;
	if (seed > 0.995) {
		return smoothstep(0.25, 0.6, night);
	}
	float start = 0.15 + 0.2 * seed;
	float ramp = tint.g > 0.5 ? 0.07 : 0.025;
	float b = smoothstep(start, start + ramp, night);
	if (fract(seed * 173.13) < 0.02 && night > start + 0.1) {
		float f = sin(TIME * 13.0 + seed * 50.0) * sin(TIME * 7.3 + seed * 20.0) + 0.3 * sin(TIME * 29.0);
		b *= mix(0.15, 1.0, step(-0.1, f));
	}
	return b;
}

float lamp_warm(float night, vec4 tint) {
	float seed = tint.r;
	if (seed > 0.995 || tint.g < 0.5) {
		return 1.0;
	}
	float start = 0.15 + 0.2 * seed;
	return smoothstep(start, start + 0.2, night);
}
