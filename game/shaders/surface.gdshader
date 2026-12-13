shader_type spatial;
render_mode cull_disabled;

uniform vec3 base_color : source_color = vec3(0.3, 0.3, 0.32);
uniform vec3 base_color_b : source_color = vec3(0.3, 0.3, 0.32);
uniform int pattern = 0;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float roughness_v = 0.95;
global uniform float wetness;
global uniform float rain;
global uniform float look;

varying vec3 wpos;
varying vec3 wnrm;
varying vec2 uvp;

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
	uvp = UV;
	if (wnrm.y < 0.0) {
		wnrm = -wnrm;
	}
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = texture(detail, p * 0.021).r;
	float n2 = texture(detail, p * 0.37 + vec2(0.31, 0.77)).r;
	vec3 col = mix(base_color, base_color_b, look);
	float rough = roughness_v;
	float wet_k = 1.0;
	float fw = fwidth(p.x) + fwidth(p.y);
	float fade = clamp(1.0 - fw * 1.5, 0.0, 1.0);
	float moss = smoothstep(0.5, 0.75, texture(detail, p * 0.23 + vec2(0.9, 0.3)).r);
	float dirt = smoothstep(0.55, 0.8, texture(detail, p * 0.09 + vec2(0.2, 0.7)).r);
	if (pattern == 11) {
		float area = texture(detail, p * 0.014 + vec2(0.43, 0.19)).r;
		col *= (0.87 + 0.23 * n1) * (0.91 + 0.18 * n2);
		if (area < 0.43) {
			float patch = smoothstep(0.58, 0.63, n1 * 0.65 + n2 * 0.35);
			col *= mix(vec3(0.58, 0.59, 0.62), vec3(0.78, 0.79, 0.80), patch);
		} else if (area < 0.61) {
			vec2 slab = p / vec2(3.2, 2.8);
			vec2 edge = 0.5 - abs(fract(slab) - 0.5);
			float joint = 1.0 - smoothstep(0.008, 0.035, min(edge.x, edge.y));
			col *= (0.92 + 0.13 * hash(floor(slab))) * (1.0 - 0.42 * joint * fade);
		} else {
			float crack = 1.0 - smoothstep(0.006, 0.026, abs(n2 - 0.56));
			col *= 1.04 - 0.38 * crack * fade * smoothstep(0.39, 0.62, n1);
		}
	} else if (pattern == 0) {
		float patch_n = smoothstep(0.55, 0.75, texture(detail, p * 0.006 + vec2(0.5, 0.2)).r);
		col *= 0.9 + 0.16 * n1 + 0.08 * (n2 - 0.5);
		col = mix(col, col * 1.12, patch_n * 0.6);
		float worn = smoothstep(0.5, 0.8, texture(detail, p * 0.035 + vec2(0.8, 0.4)).r);
		col = mix(col, col * 1.3 + vec3(0.02), worn * 0.5);
		float repair = smoothstep(0.6, 0.63, texture(detail, p * 0.11 + vec2(0.1, 0.9)).r);
		col *= 1.0 - 0.25 * repair;
		float cr = abs(texture(detail, p * 0.75 + vec2(0.3, 0.1)).r - 0.5);
		float crack = (1.0 - smoothstep(0.0, 0.012, cr)) * step(0.5, texture(detail, p * 0.09 + vec2(0.4, 0.2)).r);
		col *= 1.0 - 0.45 * crack * fade;
		float stain = smoothstep(0.72, 0.88, texture(detail, p * 0.27 + vec2(0.6, 0.5)).r);
		col *= 1.0 - 0.22 * stain;
	} else if (pattern == 1) {
		float setts = step(0.58, texture(detail, p * 0.017 + vec2(0.66, 0.14)).r);
		vec2 tile = p * mix(vec2(2.0, 2.0), vec2(4.0, 5.0), setts);
		vec2 cell = floor(tile);
		tile.x += mod(cell.y, 2.0) * 0.5;
		vec2 f = fract(tile);
		vec2 sid = floor(tile);
		float hid = hash(sid);
		float gw = 0.05 + 0.04 * hash(sid + 2.2);
		float grout = step(gw, f.x) * step(gw, f.y);
		col *= (0.82 + 0.3 * hid) * (0.92 + 0.1 * n1);
		float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		col *= mix(0.86, 1.0, smoothstep(0.0, 0.25, edge));
		float diag = abs(f.x - f.y * (0.6 + 0.8 * hash(sid + 5.1)) - 0.2 * hid);
		float crack = (1.0 - smoothstep(0.0, 0.025, diag)) * step(0.8, hid);
		col *= 1.0 - 0.4 * crack * fade;
		vec3 gcol = mix(col * 0.6, vec3(0.15, 0.26, 0.09) * (0.8 + 0.4 * n2), moss * 0.85);
		col = mix(col, col * vec3(0.78, 0.92, 0.62), moss * 0.35 * step(0.5, hid));
		col = mix(col, vec3(0.38, 0.31, 0.22) * (0.8 + 0.3 * n2), dirt * 0.35);
		col *= mix(vec3(1.0), vec3(0.83, 0.84, 0.87), setts);
		col = mix(gcol, col, mix(1.0, grout, fade));
	} else if (pattern == 2) {
		col *= 0.95 + 0.1 * n2;
	} else if (pattern == 3) {
		col *= 0.92 + 0.1 * n2;
	} else if (pattern == 4) {
		float g = hash(floor(p * 9.0));
		col *= 0.78 + 0.36 * g;
		col *= 0.9 + 0.15 * n1;
		wet_k = 0.6;
	} else if (pattern == 6) {
		float gr = hash(floor(p * 16.0));
		float gr2 = hash(floor(p * 5.0) + 3.7);
		col *= 0.9 + 0.16 * gr + 0.08 * gr2;
		col *= 0.95 + 0.1 * n2;
		col = mix(col, vec3(0.3, 0.26, 0.18) * (0.8 + 0.4 * n2), dirt * 0.4);
		col = mix(col, vec3(0.14, 0.26, 0.08), moss * 0.25);
		wet_k = 0.7;
	} else if (pattern == 7) {
		vec2 g = p * 3.5;
		vec2 gc = floor(g);
		vec2 gf = fract(g) - 0.5;
		float gh = hash(gc);
		vec2 goff = (vec2(hash(gc + 1.7), hash(gc + 4.1)) - 0.5) * 0.5;
		float gd = length(gf - goff);
		float dotm = step(gd, 0.13 + 0.06 * gh) * step(0.22, gh);
		float gk = hash(gc + 9.3);
		vec3 fcol = vec3(0.55, 0.25, 0.65);
		if (gk < 0.25) {
			fcol = vec3(0.8, 0.15, 0.12);
		} else if (gk < 0.5) {
			fcol = vec3(0.9, 0.75, 0.15);
		} else if (gk < 0.75) {
			fcol = vec3(0.9, 0.9, 0.85);
		}
		col *= 0.8 + 0.4 * n2;
		col = mix(col, fcol, dotm);
	} else if (pattern == 8) {
		vec2 pq = uvp * 2.0;
		vec2 sg = vec2(pq.x / 0.24, pq.y / 0.16);
		sg.x += mod(floor(sg.y), 2.0) * 0.5;
		vec2 sid = floor(sg);
		vec2 sf = fract(sg);
		float pgrout = step(0.07, sf.x) * step(0.1, sf.y);
		float da = abs(fract((pq.x + pq.y) * 0.10101525) - 0.5) * 7.0;
		float db = abs(fract((pq.x - pq.y) * 0.10101525) - 0.5) * 7.0;
		float stripe = 1.0 - smoothstep(0.27, 0.33, min(da, db));
		float stint = hash(sid);
		vec3 stone = col * (0.84 + 0.3 * stint);
		stone = mix(stone, col * 1.28 * (0.92 + 0.14 * hash(sid + 3.3)), stripe);
		stone *= 0.95 + 0.1 * n2;
		float bd = abs(fract(pq.y * 0.0714286) - 0.5) * 14.0;
		stone *= mix(0.86, 1.0, smoothstep(0.25, 0.45, bd));
		vec3 pg = mix(stone * 0.62, vec3(0.14, 0.24, 0.08) * (0.8 + 0.4 * n2), moss * 0.7);
		stone = mix(stone, vec3(0.36, 0.3, 0.21) * (0.8 + 0.3 * n2), dirt * 0.3);
		stone *= 1.0 - 0.18 * smoothstep(0.72, 0.88, texture(detail, p * 0.27 + vec2(0.6, 0.5)).r);
		col = mix(pg, stone, pgrout) * (0.95 + 0.1 * n1);
		wet_k = 0.9;
	} else if (pattern == 9) {
		float sand = smoothstep(0.25, 0.75, texture(detail, p * 0.05 + vec2(0.2, 0.9)).r) * 0.7;
		vec3 mud = mix(vec3(0.19, 0.16, 0.115), vec3(0.30, 0.27, 0.19), look);
		vec3 snd = mix(vec3(0.42, 0.37, 0.27), vec3(0.5, 0.44, 0.33), look);
		col = mix(mud, snd, sand) * (0.88 + 0.24 * n2) * (0.9 + 0.2 * n1);
		float peb = smoothstep(0.56, 0.8, texture(detail, p * 1.9 + vec2(0.43, 0.17)).r);
		float peb2 = texture(detail, p * 4.3 + vec2(0.9, 0.6)).r;
		vec3 pc = vec3(0.46, 0.44, 0.4) * (0.75 + 0.4 * peb2);
		col = mix(col, pc, peb * 0.55);
		col *= mix(0.82, 0.92, look);
		rough = mix(0.5, 0.8, sand);
		wet_k = 1.6;
	} else if (pattern == 10) {
		float pn = texture(detail, p * 0.11 + vec2(0.7, 0.3)).r * 0.6 + texture(detail, p * 0.43).r * 0.4;
		float pud = smoothstep(0.42, 0.78, pn);
		float sedge = smoothstep(0.4, 0.75, texture(detail, p * 0.8 + vec2(0.2, 0.55)).r);
		float blades = texture(detail, p * vec2(6.0, 3.5) + vec2(0.1, 0.8)).r;
		col *= 0.88 + 0.2 * n1;
		col = mix(col, col * vec3(1.08, 1.05, 0.82) * (0.85 + 0.3 * blades), sedge * (1.0 - pud) * 0.6);
		col = mix(col, vec3(0.1, 0.13, 0.1), pud * 0.45);
		rough = mix(0.95, 0.4, pud);
		wet_k = 0.6 + 0.8 * pud;
	} else {
		float w1 = texture(detail, p * 0.05 + vec2(TIME * 0.01, TIME * 0.006)).r;
		float w2 = texture(detail, p * 0.11 - vec2(TIME * 0.008, TIME * 0.012)).r;
		col *= 0.85 + 0.3 * (w1 * 0.6 + w2 * 0.4);
		rough = 0.12;
		wet_k = 0.0;
	}
	float wet = clamp(wetness, 0.0, 1.0) * wet_k;
	col *= 1.0 - 0.35 * wet;
	rough = mix(rough, 0.32, wet);
	if (rain > 0.01 && pattern != 3) {
		col += vec3(0.03) * min(ripples(p, TIME), 1.0) * rain * (pattern == 5 ? 1.5 : min(wet_k, 1.0));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.2, 0.4, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm), 0.0)).xyz);
}
