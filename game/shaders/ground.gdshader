shader_type spatial;
render_mode cull_disabled;

uniform sampler2D splat : filter_linear, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_fine : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_a = vec3(0.15, 0.31, 0.09);
uniform vec3 grass_b = vec3(0.23, 0.39, 0.12);
uniform vec3 grass_d = vec3(0.08, 0.23, 0.08);
uniform vec3 field_a = vec3(0.5, 0.4, 0.22);
uniform vec3 field_b = vec3(0.34, 0.46, 0.15);
uniform vec3 field_c = vec3(0.34, 0.26, 0.17);
uniform vec3 forest_col = vec3(0.07, 0.2, 0.06);
uniform vec3 urban_a = vec3(0.34, 0.27, 0.17);
uniform vec3 urban_b = vec3(0.16, 0.31, 0.09);
uniform vec3 tone_ref = vec3(0.38, 0.44, 0.26);
uniform float contrast = 0.6;
uniform vec3 grass_a_b = vec3(0.17, 0.34, 0.1);
uniform vec3 grass_b_b = vec3(0.27, 0.43, 0.14);
uniform vec3 grass_d_b = vec3(0.1, 0.26, 0.09);
uniform vec3 forest_col_b = vec3(0.06, 0.18, 0.06);
uniform vec3 urban_a_b = vec3(0.38, 0.31, 0.2);
uniform vec3 urban_b_b = vec3(0.2, 0.36, 0.11);
uniform float contrast_b = 1.0;

global uniform float wetness;
global uniform float look;
global uniform int nature_season;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (wnrm.y < 0.0) {
		wnrm = -wnrm;
	}
}

void fragment() {
	float n1 = texture(detail, wpos.xz * 0.013).r;
	float n2 = texture(detail_fine, wpos.xz * 0.09).r;
	float n3 = texture(detail, wpos.xz * 0.045 + vec2(0.37, 0.71)).r;
	float n4 = texture(detail_fine, wpos.xz * 0.33 + vec2(0.2, 0.6)).r;
	float edge_d = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)) * 256.0;
	float warp_k = smoothstep(0.0, 6.0, edge_d);
	vec2 wq = (vec2(texture(detail_fine, wpos.xz * 0.19).r, texture(detail_fine, wpos.xz * 0.19 + vec2(0.37, 0.91)).r) - 0.5) * (7.0 / 256.0) * warp_k;
	vec2 jitter = (vec2(n3, texture(detail, wpos.xz * 0.045 + vec2(0.11, 0.53)).r) - 0.5) * 0.02 * warp_k + wq;
	float bl = 1.6 / 256.0 * warp_k;
	vec3 sp = (texture(splat, UV + jitter + vec2(bl, 0.0)).rgb + texture(splat, UV + jitter - vec2(bl, 0.0)).rgb + texture(splat, UV + jitter + vec2(0.0, bl)).rgb + texture(splat, UV + jitter - vec2(0.0, bl)).rgb) * 0.25;
	float e = (n2 - 0.5) * 0.7 + (n4 - 0.5) * 0.35;
	float w_field = smoothstep(0.28, 0.72, sp.r + e);
	float w_forest = smoothstep(0.28, 0.72, sp.g + e);
	float w_urban = smoothstep(0.3, 0.7, sp.b + e * 0.6);

	float lush = smoothstep(0.36, 0.64, n3);
	float mown = smoothstep(0.56, 0.76, n1);
	vec3 grass = mix(mix(grass_a, grass_a_b, look), mix(grass_d, grass_d_b, look), lush * 0.9);
	grass = mix(grass, mix(grass_b, grass_b_b, look), mown * 0.85);
	float dry = smoothstep(0.66, 0.82, n1 - 0.25 * (n3 - 0.5));
	float clover = smoothstep(0.52, 0.70, n3 + 0.32 * (n2 - 0.5)) * (1.0 - dry);
	grass = mix(grass, vec3(0.5, 0.45, 0.25), dry * 0.5);
	grass = mix(grass, vec3(0.085, 0.27, 0.10), clover * 0.78);
	float moss = smoothstep(0.06, 0.46, sp.g) * smoothstep(0.38, 0.66, n2);
	grass = mix(grass, vec3(0.16, 0.25, 0.08), moss * 0.88);
	grass *= (0.86 + 0.28 * n2) * (0.92 + 0.16 * n4);
	float big = texture(detail, wpos.xz * 0.0042 + vec2(0.17, 0.43)).r;
	float reg = texture(detail, wpos.xz * 0.0019 + vec2(0.63, 0.27)).r;
	float zone = smoothstep(0.3, 0.7, reg * 0.65 + big * 0.35);
	grass *= mix(vec3(0.74, 0.95, 0.84), vec3(1.1, 1.03, 0.84), zone);
	grass *= 0.8 + 0.38 * smoothstep(0.25, 0.75, big);
	float fw_g = fwidth(wpos.x) + fwidth(wpos.z);
	float fine_fade = clamp(1.0 - fw_g * 0.8, 0.0, 1.0);
	grass = mix(grass, vec3(dot(grass, vec3(0.34, 0.5, 0.16))), 0.12);
	if (nature_season == 0) {
		grass *= vec3(0.98, 1.04, 0.94);
	} else if (nature_season == 2) {
		grass = mix(grass, grass * vec3(1.23, 0.92, 0.71), 0.75);
	} else if (nature_season == 3) {
		grass = mix(grass, vec3(0.27, 0.27, 0.19) * (0.75 + 0.5 * n2), 0.76);
	}
	float steep = 1.0 - normalize(wnrm).y;
	float slope_k = smoothstep(0.004, 0.03, steep + (n3 - 0.5) * 0.008);
	float crag = smoothstep(0.02, 0.055, steep + (n2 - 0.5) * 0.03);
	float rise = clamp(wpos.y / 11.0, -0.6, 1.0);
	grass = mix(grass, grass * vec3(1.32, 1.12, 0.8) + vec3(0.02, 0.012, 0.0), slope_k * 0.55);
	grass *= mix(vec3(0.82, 0.93, 0.9), vec3(1.16, 1.08, 0.92), smoothstep(-0.5, 0.9, rise));
	grass = mix(grass, vec3(0.42, 0.32, 0.2) * (0.72 + 0.56 * n4), crag * 0.6);
	float disturbed = max(sp.r, sp.b);
	float verge = smoothstep(0.07, 0.24, disturbed) * (1.0 - smoothstep(0.38, 0.75, disturbed));
	float worn_track = (1.0 - smoothstep(0.018, 0.072, abs(n3 - 0.51))) * smoothstep(0.43, 0.63, n2);
	float soil = max(verge * smoothstep(0.40, 0.66, n2), worn_track * dry * 0.78);
	grass = mix(grass, vec3(0.29, 0.22, 0.14) * (0.78 + 0.42 * n4), soil);
	float bare_n = texture(detail, wpos.xz * 0.027 + vec2(0.31, 0.88)).r * 0.7 + n4 * 0.3;
	float bare_spot = smoothstep(0.76, 0.82, bare_n) * (0.4 + 0.4 * zone);
	float bare_rim = smoothstep(0.7, 0.76, bare_n) * (1.0 - bare_spot);
	grass = mix(grass, grass * vec3(1.1, 1.04, 0.86), bare_rim * 0.5);
	grass = mix(grass, vec3(0.36, 0.27, 0.17) * (0.75 + 0.5 * n2), bare_spot * 0.8);
	soil = max(soil, bare_spot);
	vec2 mg = wpos.xz * 0.7;
	vec2 mc = floor(mg);
	vec2 mf = fract(mg) - 0.5;
	float mh = hash(mc + 61.7);
	vec2 mo = (vec2(hash(mc + 4.1), hash(mc + 9.9)) - 0.5) * 0.4;
	float md = length(mf - mo);
	float mole = (1.0 - smoothstep(0.1, 0.17, md)) * step(0.985, mh) * fine_fade * (1.0 - soil);
	grass = mix(grass, vec3(0.2, 0.14, 0.09) * (0.8 + 0.4 * n4), mole * 0.9);
	grass = mix(grass, grass * 1.25, (1.0 - smoothstep(0.17, 0.26, md)) * step(md, 0.24) * smoothstep(0.1, 0.17, md) * step(0.985, mh) * fine_fade * 0.4);
	float mowed = smoothstep(0.5, 0.7, mown) * (1.0 - clover);
	float mow_dir = hash(floor((wpos.xz + (n3 - 0.5) * 20.0) / 64.0) + 3.7) * 3.14159;
	float mow_s = sin(dot(wpos.xz, vec2(cos(mow_dir), sin(mow_dir))) * 1.3);
	grass *= 1.0 + 0.05 * mow_s * mowed * fine_fade;
	grass = mix(grass, grass * vec3(0.97, 1.03, 0.92) + vec3(0.0, 0.01, 0.0), mowed * 0.35);
	vec2 sg = wpos.xz * 2.3;
	vec2 sc = floor(sg);
	vec2 sf = fract(sg) - 0.5;
	float sh0 = hash(sc + 3.3);
	vec2 so = (vec2(hash(sc + 1.1), hash(sc + 7.7)) - 0.5) * 0.5;
	float sfade = clamp(1.0 - (fwidth(sg.x) + fwidth(sg.y)) * 1.4, 0.0, 1.0);
	float spk = step(length(sf - so), 0.13) * step(0.95, sh0) * sfade;
	vec3 spc = sh0 < 0.94 ? vec3(0.9, 0.78, 0.15) : (sh0 < 0.97 ? vec3(0.92, 0.92, 0.84) : vec3(0.7, 0.5, 0.8));
	float meadow = smoothstep(0.43, 0.61, n1 + 0.25 * (n3 - 0.5)) * (1.0 - max(clover, soil));
	float bloom = nature_season == 0 || nature_season == 1 ? 1.0 : 0.0;
	grass = mix(grass, spc, spk * meadow * bloom * 0.85);
	vec2 cg = wpos.xz * 4.1;
	vec2 cc = floor(cg);
	vec2 cf = fract(cg) - 0.5;
	float ch = hash(cc + 19.4);
	vec2 co = (vec2(hash(cc + 5.1), hash(cc + 9.3)) - 0.5) * 0.5;
	float cspk = step(length(cf - co), 0.085) * step(0.93, ch) * sfade * clover * (1.0 - soil);
	grass = mix(grass, ch < 0.93 ? vec3(0.78, 0.8, 0.7) : vec3(0.6, 0.45, 0.58), cspk * bloom * 0.7);

	vec2 cell = floor((wpos.xz + (n3 - 0.5) * 20.0) / 64.0);
	float h = hash(cell);
	float ang = h * 3.14159;
	vec2 dir = vec2(cos(ang), sin(ang));
	float along = dot(wpos.xz, dir);
	float stripe = floor(along / (5.0 + h * 7.0));
	float sh = hash(vec2(stripe, h * 91.0));
	vec3 fcol = sh < 0.4 ? field_a : (sh < 0.75 ? field_b : field_c);
	fcol *= 0.9 + 0.14 * n2;
	float across = dot(wpos.xz, vec2(-dir.y, dir.x));
	float fur = 0.5 + 0.5 * sin(across * 5.0);
	fcol *= 1.0 - 0.09 * (1.0 - fur) * fine_fade;
	fcol = mix(fcol, fcol * vec3(0.6, 0.54, 0.5), smoothstep(0.52, 0.72, n3) * 0.75);
	fcol = mix(fcol, fcol * vec3(1.18, 1.14, 1.0), smoothstep(0.58, 0.8, n1) * 0.6);
	fcol *= 0.9 + 0.2 * n4;
	float stub = step(0.78, hash(floor(wpos.xz * 12.0))) * fine_fade * step(sh, 0.4);
	fcol = mix(fcol, vec3(0.78, 0.66, 0.34), stub * 0.45);
	float clod = smoothstep(0.55, 0.8, n4) * step(0.75, sh);
	fcol *= 1.0 - 0.25 * clod * fine_fade;
	fcol *= 0.92 + 0.16 * smoothstep(0.3, 0.7, texture(detail, wpos.xz * 0.011 + vec2(0.2, 0.9)).r);

	vec3 forest = mix(forest_col, forest_col_b, look) * (0.75 + 0.45 * n2) * (0.9 + 0.2 * n1);
	forest = mix(forest, vec3(0.17, 0.26, 0.09), smoothstep(0.52, 0.72, n3) * 0.55);
	float litter = smoothstep(0.5, 0.72, n2 * 0.5 + n3 * 0.5);
	forest = mix(forest, vec3(0.3, 0.2, 0.1) * (0.7 + 0.6 * n4), litter * 0.55);
	float nd = hash(floor(wpos.xz * vec2(9.0, 5.0)) + 11.3);
	forest = mix(forest, vec3(0.36, 0.25, 0.12), step(0.9, nd) * fine_fade * 0.6);
	forest = mix(forest, forest * 0.6, smoothstep(0.55, 0.8, n1) * 0.5);
	float bare = smoothstep(0.45, 0.78, texture(detail, wpos.xz * 0.06 + vec2(0.6, 0.15)).r) * 0.55 + smoothstep(0.62, 0.8, n4) * 0.2;
	vec3 yard = mix(mix(urban_b, urban_b_b, look), mix(urban_a, urban_a_b, look), clamp(bare, 0.0, 1.0));
	vec3 urban = yard * (0.82 + 0.3 * n2) * (0.9 + 0.2 * n4);

	float sq = mix(contrast, contrast_b, look);
	vec3 col = grass;
	col = mix(col, tone_ref + (fcol - tone_ref) * sq, w_field);
	col = mix(col, forest, w_forest);
	col = mix(col, urban, w_urban);
	ALBEDO = col * (1.0 - 0.22 * clamp(wetness, 0.0, 1.0));
	ROUGHNESS = 1.0 - 0.35 * clamp(wetness, 0.0, 1.0);
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm), 0.0)).xyz);
}
