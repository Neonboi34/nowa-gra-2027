float aa_line(float v, float w) {
	float d = max(fwidth(v), 0.0001);
	if (d > 1.0) {
		return w;
	}
	float a = v - 0.5 * d;
	float b = v + 0.5 * d;
	float fa = floor(a) * w + min(fract(a), w);
	float fb = floor(b) * w + min(fract(b), w);
	return clamp((fb - fa) / d, 0.0, 1.0);
}

float aa_keep(float v) {
	return 1.0 - smoothstep(0.3, 0.9, fwidth(v));
}
