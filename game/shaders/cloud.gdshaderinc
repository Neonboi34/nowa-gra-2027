global uniform float cloud_cover;
global uniform vec2 cloud_offset;

float cloud_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float cloud_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	i = mod(i, 256.0);
	vec2 j = mod(i + 1.0, 256.0);
	float a = cloud_hash(i);
	float b = cloud_hash(vec2(j.x, i.y));
	float c = cloud_hash(vec2(i.x, j.y));
	float d = cloud_hash(j);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float cloud_field(vec2 xz) {
	vec2 q = (xz - cloud_offset) * 0.0032;
	return cloud_vnoise(q) * 0.52 + cloud_vnoise(q * 2.17 + vec2(11.3, 5.9)) * 0.3 + cloud_vnoise(q * 4.6 + vec2(3.1, 17.7)) * 0.18;
}

float cloud_density(vec2 xz) {
	float thr = mix(0.78, 0.3, clamp(cloud_cover, 0.0, 1.0));
	return smoothstep(thr, thr + 0.16, cloud_field(xz));
}
