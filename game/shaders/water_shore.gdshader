shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley;

#include "res://shaders/sight_inc.gdshaderinc"

global uniform float night;
global uniform float wetness;

uniform int variant = 0;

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

	vec3 grass = mix(vec3(0.2, 0.3, 0.13), vec3(0.3, 0.4, 0.17), n2);
	vec3 col;
	float fade;
	float wet_edge = 1.0 - smoothstep(0.0, 0.5 + 0.9 * n1 + 0.8 * clamp(wetness, 0.0, 1.0), d);
	float nn = (n1 - 0.5) * 0.7 + (n3 - 0.5) * 0.25 + (n2 - 0.5) * 0.3;
	if (variant == 0) {
		vec3 soil = mix(vec3(0.27, 0.22, 0.13), vec3(0.36, 0.3, 0.18), n2);
		float soil_k = 1.0 - smoothstep(0.0, 0.9 + 1.2 * n1, d);
		float tuft = smoothstep(0.5, 0.8, vn(p * 6.0)) * 0.35;
		col = mix(grass, soil, clamp(soil_k * 0.85 - tuft * soil_k, 0.0, 1.0));
		col = mix(col, grass * 0.85, smoothstep(0.2, 0.6, t) * 0.5);
		fade = 1.0 - smoothstep(0.2, 0.95, t + nn * 0.9);
	} else if (variant == 1) {
		vec3 mud = mix(vec3(0.24, 0.19, 0.12), vec3(0.37, 0.3, 0.19), n2);
		vec3 silt = mix(vec3(0.34, 0.31, 0.2), vec3(0.42, 0.4, 0.24), n3);
		float mk = 1.0 - smoothstep(0.05, 0.55 + 0.3 * n1, t + nn * 0.5);
		col = mix(grass * 0.9, silt, 0.55 * smoothstep(0.15, 0.5, vn(p * 2.3)) * (1.0 - smoothstep(0.3, 0.8, t)));
		col = mix(col, mud, mk);
		float puddle = smoothstep(0.62, 0.8, vn(p * 4.0 + 3.0)) * (1.0 - smoothstep(0.2, 0.7, t));
		col = mix(col, vec3(0.18, 0.17, 0.12), puddle * 0.6);
		wet_edge = max(wet_edge, mk * 0.6);
		fade = 1.0 - smoothstep(0.4, 1.0, t + nn * 0.8);
	} else {
		vec3 gravel = mix(vec3(0.46, 0.44, 0.4), vec3(0.62, 0.59, 0.53), n2);
		float gk = 1.0 - smoothstep(0.15, 0.75, t + nn * 0.8);
		col = mix(grass, gravel, gk);
		float peb = cells(p * 5.5, 0.3);
		float peb2 = cells(p * 11.0 + 4.0, 0.45);
		vec3 pc = mix(vec3(0.34, 0.32, 0.3), vec3(0.68, 0.65, 0.6), hash(floor(p * 5.5)));
		col = mix(col, pc, peb * gk * 0.7);
		col = mix(col, pc * 0.8, peb2 * gk * 0.35);
		fade = 1.0 - smoothstep(0.3, 1.0, t + nn);
	}
	col *= 0.9 + 0.2 * n3;
	col *= mix(1.0, 0.68, wet_edge);

	float inner = smoothstep(-1.4, -0.4, d);
	float alpha = fade * max(inner, 0.0) * vfade;

	float vis = sight_vis(p);
	ALBEDO = sight_dim(col, vis, night);
	ALPHA = clamp(alpha, 0.0, 1.0);
	ROUGHNESS = mix(1.0, 0.55, wet_edge);
	SPECULAR = 0.15;
}
