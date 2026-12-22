global uniform vec4 egg_cam;
global uniform vec4 egg_r;
global uniform vec4 egg_u;
global uniform vec4 egg_f;
global uniform vec4 egg_p;
global uniform vec4 egg_h;

void egg_cut(vec3 wp, vec2 frag) {
	if (egg_cam.w < 0.01) {
		return;
	}
	float steep = egg_f.w;
	float min_h = mix(1.2, 2.6, steep);
	float hf = smoothstep(min_h, min_h + 0.7, wp.y - egg_u.w);
	if (hf <= 0.0) {
		return;
	}
	vec3 rel = wp - egg_cam.xyz;
	float depth = dot(rel, egg_f.xyz);
	if (depth < 0.1) {
		return;
	}
	vec2 s = vec2(dot(rel, egg_r.xyz), dot(rel, egg_u.xyz)) / depth;
	vec2 d = (s - egg_p.xy / egg_p.z) * egg_p.z;
	float rad = egg_r.w * egg_cam.w * mix(1.0, 0.5, steep);
	float e = length(d / vec2(rad * 1.3, rad * 0.95));
	if (e >= 1.0) {
		return;
	}
	float edge = 1.0 - smoothstep(0.84, 1.0, e);
	float hd = egg_h.w - dot(rel, egg_h.xyz);
	float margin = mix(-0.4, -3.0, steep);
	float side = smoothstep(margin, margin + 0.55, hd);
	float cutw = edge * side * hf;
	float th = fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
	if (cutw > th) {
		discard;
	}
}

float near_weight(vec3 root) {
	return egg_p.w * smoothstep(-0.3, 1.7, egg_h.w - dot(root - egg_cam.xyz, egg_h.xyz));
}

void near_cut(vec3 wp, vec2 frag, float weight) {
	float cutw = weight * smoothstep(1.7, 2.4, wp.y - egg_u.w);
	float th = fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
	if (cutw > th) {
		discard;
	}
}
