global uniform vec2 wind_dir;
global uniform float wind_speed;
global uniform vec2 wind_offset;
global uniform float wind_gust;

float wind_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float wind_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	i = mod(i, 256.0);
	vec2 j = mod(i + 1.0, 256.0);
	float a = wind_hash(i);
	float b = wind_hash(vec2(j.x, i.y));
	float c = wind_hash(vec2(i.x, j.y));
	float d = wind_hash(j);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float wind_front(vec2 xz) {
	vec2 q = (xz - wind_offset) * 0.017;
	float n = wind_vnoise(q) * 0.65 + wind_vnoise(q * 2.3 + vec2(7.1, 3.7)) * 0.35;
	return smoothstep(0.3, 0.75, n);
}

float wind_push(vec2 xz) {
	return clamp(wind_speed * (0.5 + 1.0 * wind_front(xz)), 0.0, 1.5);
}

float wind_flutter(vec2 xz, float t, float phase) {
	return sin(t * 2.4 + phase + dot(xz, vec2(0.9, 0.7)));
}
