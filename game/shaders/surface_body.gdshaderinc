#include "res://shaders/unmarked.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.3, 0.3, 0.32);
uniform vec3 base_color_b : source_color = vec3(0.3, 0.3, 0.32);
uniform int pattern = 0;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float roughness_v = 0.95;
global uniform float wetness;
global uniform float rain;
global uniform float look;
global uniform int nature_season;

varying vec3 wpos;
varying vec3 wnrm;
varying vec2 uvp;
varying vec4 lane;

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
	lane = COLOR;
	if (wnrm.y < 0.0) {
		wnrm = -wnrm;
	}
}

void fragment() {
	vec2 p = wpos.xz;
	vec4 lq = floor(lane * 255.0 + vec4(0.5));
	float lane_ok = step(0.05, lane.a) * (1.0 - step(0.99, lane.a));
	float jn = step(0.5, lane.a) * lane_ok;
	float half_w = max((lane.a - 0.5 * jn - 0.1) / 0.03, 0.0);
	float ang = (lq.r * 256.0 + lq.g) / 65535.0 * 3.14159265;
	vec2 ldir = lane_ok > 0.5 ? vec2(cos(ang), sin(ang)) : vec2(1.0, 0.0);
	float lat = (lane.b - 0.5) * 32.0;
	float along = lane_ok > 0.5 ? dot(p, ldir) : p.x;
	float to_edge = lane_ok > 0.5 ? max(half_w - abs(lat), 0.0) : 9.0;
	float from_edge = lane_ok > 0.5 ? max(abs(lat) - half_w, 0.0) : 0.0;
	float n1 = texture(detail, p * 0.021).r;
	float n2 = texture(detail, p * 0.37 + vec2(0.31, 0.77)).r;
	vec3 col = mix(base_color, base_color_b, look);
	float rough = roughness_v;
	float wet_k = 1.0;
	float puddle_wpath = 0.0;
	float mark_alpha = 1.0;
	float fw = fwidth(p.x) + fwidth(p.y);
	float fade = clamp(1.0 - fw * 1.5, 0.0, 1.0);
	float moss = smoothstep(0.5, 0.75, texture(detail, p * 0.23 + vec2(0.9, 0.3)).r);
	float dirt = smoothstep(0.55, 0.8, texture(detail, p * 0.09 + vec2(0.2, 0.7)).r);
	if (pattern == 11) {
		float area = texture(detail, p * 0.014 + vec2(0.43, 0.19)).r;
		col *= (0.94 + 0.12 * n1) * (0.96 + 0.08 * n2);
		if (area < 0.43) {
			float patch = smoothstep(0.5, 0.72, n1 * 0.65 + n2 * 0.35);
			col *= mix(vec3(0.96), vec3(1.0), patch);
		} else if (area < 0.61) {
			vec2 slab = p / vec2(3.2, 2.8);
			vec2 edge = 0.5 - abs(fract(slab) - 0.5);
			float joint = 1.0 - smoothstep(0.008, 0.035, min(edge.x, edge.y));
			col *= (0.95 + 0.08 * hash(floor(slab))) * (1.0 - 0.34 * joint * fade);
		} else {
			float crack = 1.0 - smoothstep(0.006, 0.026, abs(n2 - 0.56));
			col *= 1.02 - 0.2 * crack * fade * smoothstep(0.39, 0.62, n1);
		}
	} else if (pattern == 12) {
		float grain = hash(floor(p * 21.0));
		float aggr = step(0.965, hash(floor(p * 37.0) + 7.0));
		col *= (0.9 + 0.16 * n1) * (0.94 + 0.1 * n2);
		float grain2 = hash(floor(p * 57.0) + 3.1);
		col *= 1.0 + (grain - 0.5) * 0.1 * fade + (grain2 - 0.5) * 0.08 * fade * fade;
		col += vec3(0.08) * aggr * fade;
		col -= vec3(0.05) * step(0.96, grain2) * fade * fade;
		float lanes = clamp(floor(half_w * 2.0 / 3.3 + 0.5), 1.0, 6.0);
		float lm = (fract((lat + half_w) / max(half_w * 2.0, 0.1) * lanes) - 0.5) * 2.0 * (half_w / lanes);
		float vw = lane_ok * (1.0 - jn);
		float wmod = 0.55 + 0.7 * texture(detail, vec2(along * 0.06, lat * 0.2) + vec2(0.3, 0.6)).r;
		float wq = (abs(lm) - 0.8) / 0.38;
		float wpath = exp(-wq * wq) * vw;
		col *= 1.0 - 0.24 * wpath * wmod;
		col *= 1.0 + 0.04 * vw * (1.0 - wpath);
		float cen = exp(-(lm * lm) / 0.09) * vw;
		col *= 1.0 - 0.17 * cen * (0.7 + 0.5 * texture(detail, vec2(along * 0.05, 0.37)).r);
		float oil_n = texture(detail, p * 0.55 + vec2(0.6, 0.1)).r;
		float oil_m = mix(exp(-(lm * lm) / 0.16) * vw, 1.0, jn * lane_ok);
		float oil = smoothstep(mix(0.84, 0.7, jn), mix(0.92, 0.8, jn), oil_n) * oil_m;
		col *= 1.0 - 0.38 * oil;
		float dust = (1.0 - smoothstep(0.0, 1.0, to_edge)) * vw;
		col = mix(col, col * 1.32 + vec3(0.03, 0.027, 0.02), dust * (0.55 + 0.45 * n2));
		float sseg = along / 7.3;
		float sdist = abs(fract(sseg) - 0.5) * 7.3;
		float sact = step(0.45, hash(vec2(floor(sseg + 0.5), floor(p.x * 0.01 + p.y * 0.013) + 2.0)));
		float seam_t = (1.0 - smoothstep(0.018, 0.06, sdist)) * sact * vw;
		float seam_b = (1.0 - smoothstep(0.07, 0.2, sdist)) * sact * vw;
		col *= 1.0 + 0.16 * seam_b * fade;
		col *= 1.0 - 0.6 * seam_t * fade;
		float lseam = (1.0 - smoothstep(0.015, 0.05, abs(abs(lm) - (half_w / lanes) * 0.995))) * vw * step(1.5, lanes);
		col *= 1.0 - 0.3 * lseam * fade;
		float age = smoothstep(0.35, 0.7, texture(detail, p * 0.0075 + vec2(0.77, 0.52)).r);
		col = mix(col * vec3(0.92, 0.92, 0.95), col * vec3(1.32, 1.3, 1.26), age);
		float crumble = (1.0 - smoothstep(0.03, 0.3, to_edge + (n2 - 0.5) * 0.4)) * vw;
		col = mix(col, vec3(0.3, 0.27, 0.22) * (0.8 + 0.4 * n2), crumble * 0.8);
		float creep = (1.0 - smoothstep(0.0, 0.55, to_edge + (n1 - 0.5) * 0.6)) * vw * smoothstep(0.5, 0.7, n2) * fade;
		col = mix(col, vec3(0.16, 0.24, 0.09) * (0.8 + 0.5 * n1), creep * 0.7);
		float gl = (1.0 - smoothstep(0.03, 0.16, to_edge)) * vw;
		col *= 1.0 - 0.5 * gl;
		float gmask = (1.0 - smoothstep(0.4, 2.2, to_edge)) * smoothstep(0.45, 0.65, n1) * vw;
		if (gmask > 0.02 && fade > 0.2) {
			vec2 vg = p * 2.6;
			vec2 vc = floor(vg);
			vec2 vf = fract(vg);
			float d1 = 8.0;
			float d2 = 8.0;
			for (int j = -1; j <= 1; j++) {
				for (int i = -1; i <= 1; i++) {
					vec2 g = vec2(float(i), float(j));
					vec2 o = vec2(hash(vc + g + 11.1), hash(vc + g + 23.7));
					float d = length(g + o - vf);
					if (d < d1) {
						d2 = d1;
						d1 = d;
					} else if (d < d2) {
						d2 = d;
					}
				}
			}
			float ac = 1.0 - smoothstep(0.0, 0.1 + fw, d2 - d1);
			col *= 1.0 - 0.55 * ac * gmask * fade;
		}
		vec2 pc = vec2(along / 8.0, (lat + 16.0) / 3.5);
		vec2 pcell = floor(pc);
		vec2 pf = fract(pc);
		float ph = hash(pcell + 31.7);
		if (ph > 0.72) {
			vec2 plo = vec2(hash(pcell + 1.3), hash(pcell + 2.9)) * 0.35;
			vec2 phi = plo + vec2(0.25 + 0.35 * hash(pcell + 5.5), 0.3 + 0.35 * hash(pcell + 8.1));
			vec2 pin = step(plo, pf) * step(pf, phi);
			float inside_p = pin.x * pin.y;
			float seam = inside_p * (1.0 - step(0.03, min(min(pf.x - plo.x, phi.x - pf.x), min(pf.y - plo.y, phi.y - pf.y)) * 3.5));
			col *= mix(1.0, mix(0.68, 1.26, hash(pcell + 4.4)), inside_p);
			col *= 1.0 - 0.5 * seam * fade;
		}
		float cr = abs(texture(detail, p * 0.75 + vec2(0.3, 0.1)).r - 0.5);
		float cmask = texture(detail, p * 0.09 + vec2(0.4, 0.2)).r;
		float sealed = step(0.72, cmask);
		float crack = (1.0 - smoothstep(0.0, mix(0.011, 0.03, sealed), cr)) * step(0.5, cmask);
		col *= 1.0 - mix(0.42, 0.75, sealed) * crack * fade;
		rough = mix(0.9, 0.55, sealed * crack);
		rough = mix(rough, 0.75, wpath * 0.5);
		wet_k = 1.0 + 0.5 * wpath + 0.4 * oil;
		puddle_wpath = wpath;
	} else if (pattern == 0) {
		float patch_n = smoothstep(0.55, 0.75, texture(detail, p * 0.006 + vec2(0.5, 0.2)).r);
		col *= 0.9 + 0.16 * n1 + 0.08 * (n2 - 0.5);
		col = mix(col, col * 1.12, patch_n * 0.6);
		float worn = smoothstep(0.5, 0.8, texture(detail, p * 0.035 + vec2(0.8, 0.4)).r);
		col = mix(col, col * 1.3 + vec3(0.02), worn * 0.5);
		col *= 1.0 + (hash(floor(p * 21.0)) - 0.5) * 0.1 * fade;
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
		float fam = hash(sid + 13.7);
		vec3 tone = fam < 0.34 ? vec3(1.0) : (fam < 0.67 ? vec3(1.05, 0.98, 0.9) : vec3(0.93, 0.96, 1.02));
		col *= tone * (0.85 + 0.24 * hid) * (0.92 + 0.1 * n1);
		float odd = hash(sid + 21.1);
		float swap_k = step(0.94, odd) * (1.0 - setts);
		col = mix(col, col * (odd > 0.97 ? vec3(1.14, 1.12, 1.1) : vec3(0.78, 0.74, 0.72)), swap_k);
		float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		col *= mix(0.86, 1.0, smoothstep(0.0, 0.25, edge));
		col *= 1.0 + 0.08 * (1.0 - smoothstep(0.0, 0.12, 1.0 - f.y)) * fade - 0.07 * (1.0 - smoothstep(0.0, 0.12, f.x)) * fade;
		float diag = abs(f.x - f.y * (0.6 + 0.8 * hash(sid + 5.1)) - 0.2 * hid);
		float crack = (1.0 - smoothstep(0.0, 0.025, diag)) * step(0.8, hid);
		col *= 1.0 - 0.4 * crack * fade;
		float gutter = (1.0 - smoothstep(0.0, 0.5, from_edge)) * lane_ok;
		float outer = smoothstep(1.4, 2.6, from_edge) * lane_ok;
		float zone = max(gutter, outer);
		col = mix(col, col * 1.25 + vec3(0.03), (1.0 - smoothstep(0.08, 0.18, from_edge)) * lane_ok * 0.7);
		float wd = clamp(moss + zone * smoothstep(0.35, 0.65, n2) * 0.9, 0.0, 1.0);
		vec3 gcol = mix(col * 0.6, vec3(0.15, 0.26, 0.09) * (0.8 + 0.4 * n2), wd * 0.85);
		col = mix(col, col * vec3(0.78, 0.92, 0.62), moss * 0.35 * step(0.5, hid));
		col = mix(col, vec3(0.38, 0.31, 0.22) * (0.8 + 0.3 * n2), clamp(dirt * 0.35 + gutter * 0.3 + outer * 0.35, 0.0, 0.6));
		col *= mix(vec3(1.0), vec3(0.83, 0.84, 0.87), setts);
		vec2 gg = p * 1.9;
		vec2 gcl = floor(gg);
		vec2 gfl = fract(gg) - 0.5;
		float gh = hash(gcl + 41.3);
		vec2 go = (vec2(hash(gcl + 3.3), hash(gcl + 8.8)) - 0.5) * 0.6;
		float gum = step(length(gfl - go), 0.06) * step(0.9, gh) * fade;
		col = mix(col, vec3(0.2, 0.19, 0.18), gum * 0.8);
		if (nature_season == 2) {
			vec2 lg = p * 3.1;
			vec2 lcl = floor(lg);
			vec2 lfl = fract(lg) - 0.5;
			float lh = hash(lcl + 17.1);
			vec2 lo = (vec2(hash(lcl + 2.2), hash(lcl + 6.6)) - 0.5) * 0.5;
			float leaf = step(length((lfl - lo) * vec2(1.0, 1.7)), 0.17) * step(0.55, lh) * smoothstep(0.35, 0.6, n1) * fade;
			col = mix(col, mix(vec3(0.62, 0.34, 0.1), vec3(0.45, 0.22, 0.08), hash(lcl + 9.9)), leaf * 0.9);
		}
		float miss = step(0.983, hash(sid + 77.7)) * (1.0 - setts) * lane_ok;
		col = mix(col, vec3(0.28, 0.22, 0.15) * (0.7 + 0.6 * n2), miss * 0.9);
		col = mix(col, vec3(0.2, 0.32, 0.1) * (0.8 + 0.4 * n2), miss * step(0.5, hash(sid + 5.5)) * 0.6);
		col = mix(gcol, col, mix(1.0, grout, fade));
	} else if (pattern == 2) {
		float seg = floor(along / 1.0);
		float sh = hash(vec2(seg, 3.7));
		float sf = fract(along / 1.0);
		float kx = lane_ok > 0.5 ? from_edge : 0.15;
		col *= (0.88 + 0.2 * sh) * (0.95 + 0.1 * n2);
		col *= mix(vec3(1.0), vec3(1.04, 0.98, 0.92), step(0.7, hash(vec2(seg, 9.1))));
		col *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.03, min(sf, 1.0 - sf))) * fade * lane_ok;
		float chip = step(0.88, hash(floor(p * vec2(13.0, 13.0)) + 5.0)) * (1.0 - smoothstep(0.0, 0.07, min(kx, max(0.3 - kx, 0.0)))) * fade;
		col *= 1.0 - 0.28 * chip;
		float gut = (1.0 - smoothstep(0.0, 0.09, kx)) * lane_ok;
		col = mix(col, vec3(0.3, 0.26, 0.2) * (0.8 + 0.4 * n2), gut * 0.8);
		col = mix(col, vec3(0.84, 0.82, 0.78), smoothstep(0.06, 0.12, kx) * (1.0 - smoothstep(0.2, 0.3, kx)) * lane_ok * 0.5);
	} else if (pattern == 3) {
		float wear_area = smoothstep(0.25, 0.75, n1);
		float chip_n = texture(detail, p * 1.3 + vec2(0.2, 0.5)).r * 0.6 + texture(detail, p * 3.1 + vec2(0.7, 0.1)).r * 0.4;
		float chip_thr = 0.3 + 0.1 * wear_area;
		float aa = max(fwidth(chip_n) * 1.2, 0.025);
		mark_alpha = smoothstep(chip_thr - aa, chip_thr + aa, chip_n) * (0.88 + 0.12 * n2);
		col *= (0.86 + 0.14 * n2) * (1.0 - 0.1 * wear_area);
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
		float gv = hash(floor(p / 41.0) + 5.0);
		vec3 gtint = gv < 0.25 ? vec3(0.9, 0.9, 0.93) : (gv < 0.5 ? vec3(1.05, 0.98, 0.84) : (gv < 0.75 ? vec3(1.0, 0.9, 0.82) : vec3(0.82, 0.8, 0.76)));
		col *= gtint;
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
	if (pattern != 3 && pattern != 5 && pattern != 7) {
		float mac = texture(detail, p * 0.0033 + vec2(0.12, 0.66)).r;
		col *= 0.86 + 0.28 * mac;
		col *= mix(vec3(0.97, 0.99, 1.03), vec3(1.04, 1.0, 0.95), mac);
	}
	float wet = clamp(wetness, 0.0, 1.0) * wet_k;
	col *= 1.0 - 0.35 * wet;
	rough = mix(rough, 0.32, wet);
	if (rain > 0.01 && pattern != 3) {
		col += vec3(0.03) * min(ripples(p, TIME), 1.0) * rain * (pattern == 5 ? 1.5 : min(wet_k, 1.0));
	}
	float pud_k = 0.0;
	float pud_b = 0.0;
	if (pattern == 12) {
		pud_k = 1.0;
		pud_b = 0.1 * puddle_wpath + 0.07 * (1.0 - smoothstep(0.0, 1.2, to_edge)) * lane_ok * (1.0 - jn);
	} else if (pattern == 0) {
		pud_k = 1.0;
	} else if (pattern == 11) {
		pud_k = 0.8;
	} else if (pattern == 6) {
		pud_k = 0.9;
	} else if (pattern == 8) {
		pud_k = 0.5;
		pud_b = -0.04;
	} else if (pattern == 1) {
		pud_k = 0.35;
		pud_b = -0.08;
	}
	float pud = 0.0;
	if (pud_k > 0.0 && wetness > 0.05) {
		float pm = texture(detail, p * 0.052 + vec2(0.13, 0.47)).r * 0.65 + texture(detail, p * 0.21 + vec2(0.71, 0.29)).r * 0.35 + pud_b;
		float thr = mix(1.25, 0.6, smoothstep(0.1, 0.9, wetness));
		pud = smoothstep(thr, thr + 0.035, pm) * smoothstep(0.05, 0.3, wetness) * pud_k;
	}
	if (pud > 0.0) {
		col *= 1.0 - 0.4 * pud;
		rough = mix(rough, 0.05, pud);
		col += vec3(0.04) * min(ripples(p * 1.3 + vec2(5.0, 9.0), TIME), 1.0) * rain * pud;
	}
	ALBEDO = col;
#ifdef MARKS
	ALPHA = mark_alpha;
#endif
	ROUGHNESS = unmarked(rough);
	SPECULAR = mix(mix(0.2, 0.4, wet), 0.75, pud);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm), 0.0)).xyz);
}
