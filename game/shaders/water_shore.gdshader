shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;

#include "res://shaders/sight_inc.gdshaderinc"

global uniform float night;
global uniform float wetness;

varying vec3 wpos;
varying float vfade;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float cells(vec2 p, float thr) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float h = hash(i);
	vec2 c = vec2(hash(i + 3.3), hash(i + 8.1)) * 0.6 + 0.2;
	float r = 0.12 + 0.18 * hash(i + 5.7);
	return (1.0 - smoothstep(r * 0.7, r, length(f - c))) * step(thr, h);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vfade = UV2.x;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec2 p = wpos.xz;
	float d = UV.x;
	float width = max(UV.y, 0.5);
	float t = d / width;
	float n1 = vn(p * 0.9);
	float n2 = vn(p * 3.1 + vec2(7.0, 2.0));
	float n3 = vn(p * 9.0 + vec2(3.0, 11.0));

	vec4 w = COLOR + (vec4(n1, n2, vn(p * 1.3 + 4.0), vn(p * 1.1 + 9.0)) - 0.5) * 0.55;
	w.a += smoothstep(0.35, 1.0, t) * 0.6;
	float best = max(max(w.r, w.g), max(w.b, w.a));
	vec3 sand = mix(vec3(0.7, 0.62, 0.43), vec3(0.8, 0.73, 0.53), n2);
	vec3 gravel = mix(vec3(0.5, 0.48, 0.44), vec3(0.64, 0.61, 0.56), n2);
	vec3 mud = mix(vec3(0.32, 0.26, 0.17), vec3(0.42, 0.34, 0.22), n2);
	vec3 grass = mix(vec3(0.22, 0.33, 0.14), vec3(0.32, 0.42, 0.18), n2);
	vec3 col = sand;
	float sel = smoothstep(0.0, 0.12, w.r - best + 0.12);
	col = mix(col, gravel, smoothstep(0.0, 0.12, w.g - best + 0.12) * (1.0 - sel));
	col = mix(col, mud, smoothstep(0.0, 0.12, w.b - best + 0.12) * (1.0 - sel));
	col = mix(col, grass, smoothstep(0.0, 0.12, w.a - best + 0.12) * (1.0 - sel));

	float gravel_k = clamp(w.g * 1.5, 0.0, 1.0);
	float peb = cells(p * 5.5, 0.35);
	float peb2 = cells(p * 11.0 + 4.0, 0.5);
	vec3 pc = mix(vec3(0.36, 0.34, 0.31), vec3(0.66, 0.63, 0.58), hash(floor(p * 5.5)));
	col = mix(col, pc, peb * gravel_k * 0.7);
	col = mix(col, pc * 0.8, peb2 * gravel_k * 0.35);
	col *= 0.88 + 0.24 * n3;

	float wet_edge = 1.0 - smoothstep(0.0, 0.5 + 0.9 * n1 + 0.8 * clamp(wetness, 0.0, 1.0), d);
	col *= mix(1.0, 0.68, wet_edge);
	float drift = 1.0 - smoothstep(0.0, 0.18, abs(d - (0.9 + 0.5 * n1)));
	col = mix(col, vec3(0.5, 0.45, 0.33) * (0.8 + 0.3 * n3), drift * 0.25 * w.a);

	float fade = 1.0 - smoothstep(0.55, 1.0, t + (n1 - 0.5) * 0.45 + (n3 - 0.5) * 0.15);
	float inner = smoothstep(-1.4, -0.4, d);
	float alpha = fade * max(inner, 0.0) * vfade;

	float vis = sight_vis(p);
	ALBEDO = sight_dim(col, vis, night);
	ALPHA = clamp(alpha, 0.0, 1.0);
	ROUGHNESS = mix(1.0, 0.55, wet_edge);
	SPECULAR = 0.15;
}
