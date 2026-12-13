global uniform vec4 egg_cam;
global uniform vec4 egg_r;
global uniform vec4 egg_u;
global uniform vec4 egg_f;
global uniform vec4 egg_p;

const float EGG_MIN_HEIGHT = 1.2;

void egg_cut(vec3 wp, vec2 frag) {
	if (egg_cam.w < 0.01 || wp.y < egg_u.w + EGG_MIN_HEIGHT) {
		return;
	}
	vec3 rel = wp - egg_cam.xyz;
	float depth = dot(rel, egg_f.xyz);
	if (depth < 0.1 || depth > egg_p.z - 0.5) {
		return;
	}
	vec2 s = vec2(dot(rel, egg_r.xyz), dot(rel, egg_u.xyz)) / depth;
	vec2 d = (s - egg_p.xy / egg_p.z) * egg_p.z;
	float rad = egg_r.w * egg_cam.w;
	float e = length(d / vec2(rad * 1.3, rad * 0.95));
	float keep = smoothstep(0.62, 1.0, e);
	float th = fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
	if (e < 1.0 && keep < th) {
		discard;
	}
}
