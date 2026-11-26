shader_type spatial;
render_mode cull_disabled;

uniform vec3 base_color : source_color = vec3(0.3, 0.3, 0.32);
uniform int pattern = 0;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float roughness_v = 0.95;
global uniform float wetness;
global uniform float rain;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ripples(vec2 p, float tm) {
	float acc = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 q = p * 0.9 + float(k) * vec2(0.37, 0.71);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float h = hash(cell + float(k) * 17.0);
		vec2 c = vec2(hash(cell + 3.1), hash(cell + 7.7)) * 0.6 + 0.2;
		float t = fract(tm * 1.1 + h);
		float d = length(f - c);
		float ring = 1.0 - smoothstep(0.0, 0.05, abs(d - t * 0.4));
		acc += ring * (1.0 - t);
	}
	return acc;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (wnrm.y < 0.0) {
		wnrm = -wnrm;
	}
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = texture(detail, p * 0.021).r;
	float n2 = texture(detail, p * 0.37 + vec2(0.31, 0.77)).r;
	vec3 col = base_color;
	float rough = roughness_v;
	float wet_k = 1.0;
	if (pattern == 0) {
		float patch_n = smoothstep(0.55, 0.75, texture(detail, p * 0.006 + vec2(0.5, 0.2)).r);
		col *= 0.9 + 0.16 * n1 + 0.08 * (n2 - 0.5);
		col = mix(col, col * 1.12, patch_n * 0.6);
	} else if (pattern == 1) {
		vec2 tile = p * vec2(2.0, 2.0);
		vec2 cell = floor(tile);
		tile.x += mod(cell.y, 2.0) * 0.5;
		vec2 f = fract(tile);
		float grout = step(0.07, f.x) * step(0.07, f.y);
		float tint = 0.93 + 0.12 * hash(floor(tile));
		col *= tint * (0.92 + 0.1 * n1);
		col = mix(col * 0.72, col, grout);
	} else if (pattern == 2) {
		col *= 0.95 + 0.1 * n2;
	} else if (pattern == 3) {
		col *= 0.92 + 0.1 * n2;
	} else if (pattern == 4) {
		float g = hash(floor(p * 9.0));
		col *= 0.78 + 0.36 * g;
		col *= 0.9 + 0.15 * n1;
		wet_k = 0.6;
	} else {
		float w1 = texture(detail, p * 0.05 + vec2(TIME * 0.01, TIME * 0.006)).r;
		float w2 = texture(detail, p * 0.11 - vec2(TIME * 0.008, TIME * 0.012)).r;
		col *= 0.85 + 0.3 * (w1 * 0.6 + w2 * 0.4);
		rough = 0.12;
		wet_k = 0.0;
	}
	float wet = clamp(wetness, 0.0, 1.0) * wet_k;
	col *= 1.0 - 0.35 * wet;
	rough = mix(rough, 0.18, wet);
	if (rain > 0.01 && pattern != 3) {
		col += vec3(0.06) * ripples(p, TIME) * rain * (pattern == 5 ? 1.5 : wet_k);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.2, 0.6, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm), 0.0)).xyz);
}
