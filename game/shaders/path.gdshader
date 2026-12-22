shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/unmarked.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
global uniform float wetness;
global uniform float rain;
global uniform float look;
global uniform int nature_season;

varying vec3 wpos;
varying vec3 wnrm;
varying vec2 st;
varying vec2 geo;
varying flat vec4 pk;

struct Ctx {
	vec2 p;
	float s;
	float t;
	float at;
	float hw;
	float seed;
	float tier;
	float age;
	float e;
	float n1;
	float n2;
	float n3;
	float fade;
	float sh;
	float sh2;
};

struct Res {
	vec3 col;
	float a;
	float rough;
	float wet;
	float grass;
	float puddle;
};

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float h1(float x) {
	return fract(sin(x * 127.1 + 311.7) * 43758.5453);
}

float nz(vec2 q) {
	return texture(detail, q).r;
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
	st = UV;
	geo = UV2;
	pk = COLOR;
	if (wnrm.y < 0.0) {
		wnrm = -wnrm;
	}
}

vec3 concrete_tone(Ctx c, float k) {
	vec3 base = vec3(0.5, 0.49, 0.47) * (0.86 + 0.26 * c.sh);
	base = mix(base, base * vec3(0.9, 0.92, 0.96), c.sh2 * 0.6);
	return base * (1.0 - 0.12 * c.age) * k;
}

vec3 brick_bond(vec2 q, float kx, float ky, float stagger) {
	float row = floor(q.y / ky);
	float off = mod(row, 2.0) * stagger * kx;
	vec2 cell = vec2((q.x + off) / kx, q.y / ky);
	vec2 f = fract(cell);
	vec2 id = floor(cell);
	float j = min(min(f.x, 1.0 - f.x) * kx, min(f.y, 1.0 - f.y) * ky);
	return vec3(hash(id + 1.7), j, hash(id + 7.3));
}

vec3 basket(vec2 q, float k) {
	vec2 g = q / (2.0 * k);
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float vert = mod(cell.x + cell.y, 2.0);
	float a = vert < 0.5 ? f.y : f.x;
	float b = vert < 0.5 ? f.x : f.y;
	float hf = floor(a * 2.0);
	float fa = fract(a * 2.0);
	float j = min(min(fa, 1.0 - fa) * k, min(b, 1.0 - b) * 2.0 * k);
	return vec3(hash(cell * 2.0 + hf + 3.3), j, hash(cell + hf * 3.1 + 5.0));
}

vec3 pave(vec2 q, int mode, float k) {
	if (mode == 0) {
		return brick_bond(q, 2.0 * k, k, 0.5);
	}
	if (mode == 1) {
		vec2 r = vec2(q.x + q.y, q.x - q.y) * 0.70710678;
		return brick_bond(r, 2.0 * k, k, 0.5);
	}
	return basket(q, k);
}

vec3 paver_colour(float pal, float pid, float pid2) {
	vec3 a;
	vec3 b;
	if (pal < 0.3) {
		a = vec3(0.52, 0.52, 0.5);
		b = vec3(0.42, 0.42, 0.42);
	} else if (pal < 0.5) {
		a = vec3(0.33, 0.33, 0.35);
		b = vec3(0.46, 0.46, 0.47);
	} else if (pal < 0.7) {
		a = vec3(0.56, 0.35, 0.26);
		b = vec3(0.44, 0.27, 0.22);
	} else if (pal < 0.85) {
		a = vec3(0.66, 0.58, 0.42);
		b = vec3(0.55, 0.5, 0.4);
	} else {
		a = vec3(0.5, 0.3, 0.24);
		b = vec3(0.42, 0.42, 0.42);
	}
	return mix(a, b, step(0.5, pid2)) * (0.86 + 0.24 * pid);
}

Res init_res() {
	Res r;
	r.col = vec3(0.5);
	r.a = 1.0;
	r.rough = 0.95;
	r.wet = 1.0;
	r.grass = 0.0;
	r.puddle = 0.0;
	return r;
}

float edge_alpha(Ctx c, float soft, float rag) {
	return smoothstep(-soft, soft, c.e + (c.n3 - 0.5) * rag);
}

float creep(Ctx c, float reach, float amount) {
	float edge_zone = 1.0 - smoothstep(0.0, reach, c.e + (c.n1 - 0.5) * reach);
	return edge_zone * smoothstep(0.42, 0.7, c.n2) * amount * (0.35 + c.age);
}

float cracks(Ctx c, float amount) {
	float cr = abs(nz(c.p * 0.75 + vec2(0.3, 0.1)) - 0.5);
	float cm = nz(c.p * 0.09 + vec2(0.4, 0.2));
	float line = (1.0 - smoothstep(0.0, 0.012 + 0.012 * c.age, cr)) * step(0.5 - amount * 0.2, cm);
	return line * c.fade;
}

Res k_slab(Ctx c) {
	Res r = init_res();
	float slen = 2.0 + 1.1 * h1(c.seed * 13.7);
	float side = step(0.0, c.t);
	float ss = c.s / slen + side * 0.5 * step(1.7, c.hw);
	vec2 id = vec2(floor(ss), side);
	vec2 f = fract(vec2(ss, 0.0));
	float jd = min(f.x, 1.0 - f.x) * slen;
	float centre = step(1.7, c.hw) * (1.0 - smoothstep(0.015, 0.045, abs(c.t)));
	float joint = max(1.0 - smoothstep(0.012, 0.04, jd), centre) * c.fade;
	vec3 col = concrete_tone(c, 0.9 + 0.2 * hash(id + c.seed * 9.0));
	col *= 0.94 + 0.1 * c.n1 + 0.06 * (c.n2 - 0.5);
	col *= 1.0 - 0.4 * joint;
	float wheel = exp(-pow((c.at - 0.78) / 0.22, 2.0)) * (0.4 + 0.6 * nz(vec2(c.s * 0.12, c.seed * 3.0)));
	col *= 1.0 - 0.15 * wheel * (0.3 + c.age);
	col *= 1.0 - 0.38 * cracks(c, 0.8) * (0.4 + 0.8 * c.age);
	col = mix(col, col * vec3(0.78, 0.9, 0.62), smoothstep(0.6, 0.82, c.n1) * c.age * 0.5);
	float crumble = 1.0 - smoothstep(0.0, 0.18, c.e + (c.n2 - 0.5) * 0.3);
	col = mix(col, vec3(0.38, 0.32, 0.24) * (0.8 + 0.4 * c.n2), crumble * (0.3 + 0.5 * c.age));
	r.col = col;
	r.a = edge_alpha(c, 0.04, 0.16 * (0.4 + c.age));
	r.grass = creep(c, 0.7, 0.8) + joint * smoothstep(0.55, 0.8, c.n2) * c.age * 0.4;
	r.rough = 0.92;
	return r;
}

Res k_asphalt(Ctx c) {
	Res r = init_res();
	vec3 col = vec3(0.22, 0.22, 0.24) * (0.85 + 0.3 * c.sh);
	col = mix(col, col * 1.55 + vec3(0.02), smoothstep(0.35, 0.8, c.age + (c.n1 - 0.5) * 0.4) * 0.55);
	float grain = hash(floor(c.p * 21.0));
	float grain2 = hash(floor(c.p * 47.0) + 3.1);
	col *= 1.0 + (grain - 0.5) * 0.14 * c.fade + (grain2 - 0.5) * 0.1 * c.fade;
	col += vec3(0.07) * step(0.965, hash(floor(c.p * 37.0) + 7.0)) * c.fade;
	vec2 pc = vec2(c.s / 2.6, (c.t + 8.0) / 1.9);
	vec2 pid = floor(pc);
	vec2 pf = fract(pc);
	float ph = hash(pid + c.seed * 5.0);
	float patch_in = step(0.78, ph) * step(0.04, pf.x) * step(pf.x, 0.96) * step(0.06, pf.y) * step(pf.y, 0.94);
	col *= mix(1.0, 0.72 + 0.5 * hash(pid + 4.4), patch_in);
	float patch_edge = patch_in * (1.0 - step(0.05, min(min(pf.x, 1.0 - pf.x) * 2.6, min(pf.y, 1.0 - pf.y) * 1.9)));
	col *= 1.0 - 0.45 * patch_edge * c.fade;
	float wheel = exp(-pow((c.at - 0.76) / 0.26, 2.0));
	col *= 1.0 + 0.1 * wheel * (nz(vec2(c.s * 0.1, 0.4)) - 0.4);
	float cr = cracks(c, 1.0);
	col *= 1.0 - 0.55 * cr;
	float pot = smoothstep(0.78, 0.86, nz(c.p * 0.31 + vec2(0.7, 0.2))) * step(0.5, c.age);
	col = mix(col, vec3(0.1, 0.1, 0.11), pot * 0.8);
	float crumble = 1.0 - smoothstep(0.0, 0.4, c.e + (c.n2 - 0.5) * 0.5);
	col = mix(col, vec3(0.34, 0.3, 0.24) * (0.8 + 0.4 * c.n2), crumble * 0.6);
	r.col = col;
	r.a = edge_alpha(c, 0.22, 0.55 * (0.4 + 0.6 * c.age));
	r.grass = creep(c, 0.9, 0.9);
	r.rough = mix(0.85, 0.55, step(0.72, nz(c.p * 0.09 + vec2(0.4, 0.2))) * cr);
	r.puddle = 0.6 + pot;
	return r;
}

Res k_kostka(Ctx c, int mode, float k, bool drive) {
	Res r = init_res();
	float pal = h1(c.seed * 3.3 + 1.0);
	vec3 pv = pave(vec2(c.s, c.t), mode, k);
	vec3 col = paver_colour(pal, pv.x, pv.z) * (0.9 + 0.2 * c.n1);
	float kerb_w = 0.15;
	float border_w = kerb_w + 0.2 * step(0.55, h1(c.seed * 8.1));
	float gap = 0.012 + 0.006 * c.age;
	float jt = 1.0 - smoothstep(gap, gap + 0.025, pv.y);
	vec3 joint_col = vec3(0.3, 0.27, 0.22) * (0.8 + 0.4 * c.n2);
	if (c.e < border_w && c.e >= kerb_w) {
		vec3 bc = paver_colour(fract(pal + 0.35), pv.x, pv.z);
		col = mix(col, bc, 0.9);
	}
	if (c.e < kerb_w) {
		col = vec3(0.62, 0.61, 0.58) * (0.9 + 0.15 * c.sh2) * (1.0 - 0.1 * c.age);
		float kj = abs(fract(c.s / 1.0) - 0.5) * 1.0;
		col *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.03, 0.5 - kj)) * c.fade;
		jt = 0.0;
	}
	col = mix(col, joint_col, jt * 0.85 * c.fade);
	col *= 1.0 - 0.08 * smoothstep(0.62, 0.8, c.n2) * c.age;
	float wheel = exp(-pow((c.at - 0.78) / 0.24, 2.0));
	if (drive) {
		col *= 1.0 - 0.1 * wheel * (0.3 + c.age) * nz(vec2(c.s * 0.1, 0.9));
	}
	col = mix(col, col * vec3(0.78, 0.92, 0.62), smoothstep(0.6, 0.82, c.n1) * c.age * 0.5);
	float sink = smoothstep(0.72, 0.82, nz(c.p * 0.17 + vec2(0.3, 0.9))) * c.age;
	col *= 1.0 - 0.1 * sink;
	r.col = col;
	r.a = edge_alpha(c, 0.03, 0.08);
	r.grass = creep(c, 0.5, 0.7) * step(kerb_w, c.e + 0.2) + jt * smoothstep(0.58, 0.8, c.n2) * c.age * 0.5;
	r.rough = 0.88;
	return r;
}

Res k_strips(Ctx c) {
	Res r = init_res();
	float sc = min(c.hw * 0.62, 0.85);
	float ds = abs(c.at - sc);
	float wsh = 0.34;
	float inside = 1.0 - smoothstep(wsh - 0.03, wsh + 0.03, ds + (c.n3 - 0.5) * 0.1);
	float jd = abs(fract(c.s / 2.0) - 0.5) * 2.0;
	float joint = (1.0 - smoothstep(0.0, 0.03, 1.0 - jd)) * c.fade;
	vec3 col = concrete_tone(c, 0.92 + 0.14 * hash(vec2(floor(c.s / 2.0), step(0.0, c.t) + c.seed * 7.0)));
	col *= 1.0 - 0.38 * joint;
	col *= 1.0 - 0.34 * cracks(c, 1.0);
	float edge_in = 1.0 - smoothstep(0.0, 0.16, wsh - ds);
	col = mix(col, vec3(0.35, 0.3, 0.22) * (0.8 + 0.4 * c.n2), edge_in * (0.2 + 0.4 * c.age));
	float mid = 1.0 - smoothstep(0.0, 0.5, c.at);
	float drip = smoothstep(0.55, 0.8, nz(c.p * 0.3 + vec2(0.5, 0.4)));
	vec3 soil = vec3(0.24, 0.2, 0.13) * (0.7 + 0.5 * c.n2);
	float soil_a = mid * (0.18 + 0.5 * drip) * smoothstep(0.35, 0.7, nz(c.p * 0.7 + vec2(0.1, 0.9)));
	r.col = mix(soil, col, inside);
	r.a = max(inside, soil_a);
	r.grass = edge_in * smoothstep(0.5, 0.8, c.n2) * (0.3 + c.age) * 0.5;
	r.rough = 0.92;
	r.puddle = inside;
	return r;
}

Res k_gravel_drive(Ctx c, bool ruts, bool garden) {
	Res r = init_res();
	float g1 = hash(floor(c.p * 24.0));
	float g2 = hash(floor(c.p * 9.0) + 3.7);
	float g3 = hash(floor(c.p * 52.0) + 1.3);
	vec3 base = vec3(0.7, 0.66, 0.56);
	if (c.sh2 < 0.3) {
		base = vec3(0.62, 0.62, 0.6);
	} else if (c.sh2 < 0.55) {
		base = vec3(0.76, 0.7, 0.55);
	} else if (c.sh2 < 0.75) {
		base = vec3(0.66, 0.56, 0.48);
	}
	vec3 col = base * (0.74 + 0.16 * g1 + 0.1 * g2);
	col *= 0.96 + 0.08 * c.n2;
	col -= vec3(0.12) * step(0.9, g3) * c.fade;
	col += vec3(0.1) * step(0.95, hash(floor(c.p * 33.0) + 9.1)) * c.fade;
	col = mix(col, vec3(0.3, 0.26, 0.18) * (0.8 + 0.4 * c.n2), smoothstep(0.55, 0.8, c.n1) * 0.25 * (0.3 + c.age));
	float sc = min(c.hw * 0.62, 0.85);
	if (ruts) {
		float rut = exp(-pow((c.at - sc) / 0.26, 2.0)) * (0.5 + 0.5 * nz(vec2(c.s * 0.11, c.seed * 5.0)));
		col = mix(col, col * 0.62 * vec3(1.0, 0.97, 0.92), rut * 0.85);
		float ridge = exp(-pow(c.at / 0.3, 2.0));
		col = mix(col, vec3(0.2, 0.3, 0.1) * (0.8 + 0.5 * c.n1), ridge * smoothstep(0.45, 0.7, c.n2) * (0.25 + 0.6 * c.age));
	}
	float side_dirt = 1.0 - smoothstep(0.0, 0.5, c.e);
	col = mix(col, vec3(0.3, 0.25, 0.17) * (0.8 + 0.4 * c.n2), side_dirt * 0.35);
	float a;
	if (garden) {
		float edging = smoothstep(0.1, 0.055, c.e) * step(0.0, c.e);
		vec3 ec = c.sh > 0.5 ? vec3(0.6, 0.59, 0.55) : vec3(0.16, 0.14, 0.12);
		col = mix(col, ec * (0.9 + 0.2 * c.n2), edging);
		a = smoothstep(-0.02, 0.03, c.e);
		r.grass = creep(c, 0.4, 0.6) * (1.0 - edging);
	} else {
		a = edge_alpha(c, 0.28, 0.7);
		r.grass = creep(c, 0.9, 1.0);
	}
	r.col = col;
	r.a = a;
	r.rough = 1.0;
	r.wet = 0.7;
	r.puddle = 0.9;
	return r;
}

Res k_dirt_track(Ctx c, bool field) {
	Res r = init_res();
	float sc = min(c.hw * (field ? 0.58 : 0.64), field ? 1.1 : 0.9);
	float rw = field ? 0.4 : 0.32;
	float ds = abs(c.at - sc);
	float rut = 1.0 - smoothstep(rw - 0.12, rw + 0.12, ds + (c.n3 - 0.5) * 0.2);
	vec3 soil = vec3(0.37, 0.28, 0.19) * (0.8 + 0.35 * c.sh);
	soil = mix(soil, vec3(0.5, 0.4, 0.27) * (0.85 + 0.3 * c.sh2), smoothstep(0.5, 0.8, c.n1) * 0.5);
	vec3 col = soil * (0.85 + 0.3 * c.n2) * (0.9 + 0.2 * hash(floor(c.p * 14.0)));
	float hollow = smoothstep(0.62, 0.76, nz(vec2(c.s * 0.16, c.p.x * 0.08 + c.seed * 9.0) + vec2(0.2, 0.4)) * 0.6 + nz(c.p * 0.31) * 0.4);
	col = mix(col, col * vec3(0.55, 0.52, 0.5), hollow * 0.8);
	vec3 gcol = (field ? vec3(0.4, 0.4, 0.15) : vec3(0.16, 0.3, 0.09)) * (0.8 + 0.5 * c.n1);
	float strip = 1.0 - rut;
	float tuft = smoothstep(0.38, 0.62, nz(c.p * 2.4 + vec2(0.7, 0.2)));
	col = mix(col, gcol, strip * (0.55 + 0.35 * tuft));
	float centre_dirt = exp(-pow(c.at / 0.2, 2.0)) * smoothstep(0.4, 0.7, c.n2) * 0.6;
	col = mix(col, soil * 0.9, centre_dirt * strip);
	r.col = col;
	r.a = edge_alpha(c, 0.2, 0.6) * (rut + strip * 0.3 * tuft);
	r.rough = mix(0.95, 0.3, hollow);
	r.wet = 0.9;
	r.puddle = 1.2 * rut + hollow;
	r.grass = 0.0;
	return r;
}

Res k_trylinka(Ctx c) {
	Res r = init_res();
	vec2 q = vec2(c.s, c.t) / 0.62;
	vec2 sv = vec2(1.7320508, 1.0);
	vec4 hc = floor(vec4(q, q - vec2(1.0, 0.5)) / sv.xyxy) + 0.5;
	vec4 h = vec4(q - hc.xy * sv, q - (hc.zw + 0.5) * sv);
	vec4 hx = dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, hc.xy) : vec4(h.zw, hc.zw + 0.5);
	vec2 ap = abs(hx.xy);
	float hd = max(dot(ap, vec2(0.8660254, 0.5)), ap.y);
	float inner = (0.5 - hd) * 0.62;
	float id = hash(hx.zw + c.seed * 11.0);
	vec3 col = concrete_tone(c, 0.85 + 0.25 * id);
	col *= 0.95 + 0.1 * c.n1;
	float gap = 1.0 - smoothstep(0.014, 0.04, inner);
	vec3 gc = mix(vec3(0.26, 0.22, 0.17), vec3(0.14, 0.24, 0.09), smoothstep(0.45, 0.7, c.n2) * (0.3 + c.age));
	col *= 0.93 + 0.12 * smoothstep(0.0, 0.1, inner);
	col = mix(col, col * 1.06, step(0.7, hash(hx.zw + 5.0)) * 0.6);
	float chip = step(0.93, hash(hx.zw + c.seed * 3.0)) * (1.0 - smoothstep(0.0, 0.08, inner));
	col *= 1.0 - 0.25 * chip;
	col = mix(col, gc, gap * c.fade);
	col = mix(col, col * vec3(0.78, 0.92, 0.62), smoothstep(0.6, 0.82, c.n1) * c.age * 0.5);
	float broken = step(0.985, hash(hx.zw + 31.0)) * step(0.4, c.age);
	col = mix(col, vec3(0.28, 0.22, 0.15) * (0.7 + 0.6 * c.n2), broken);
	r.col = col;
	r.a = edge_alpha(c, 0.15, 0.4);
	r.grass = creep(c, 0.6, 0.7) + gap * smoothstep(0.55, 0.8, c.n2) * c.age * 0.4;
	r.rough = 0.9;
	return r;
}

Res k_step(Ctx c) {
	Res r = init_res();
	int mode = int(c.sh * 3.0);
	float pitch = 0.85 + 0.35 * h1(c.seed * 5.1);
	float idx = floor(c.s / pitch);
	float ls = c.s - idx * pitch - pitch * 0.5;
	float r1 = hash(vec2(idx, c.seed * 53.0));
	float r2 = hash(vec2(idx + 13.0, c.seed * 17.0));
	float r3 = hash(vec2(idx + 29.0, c.seed * 23.0));
	vec2 d = vec2(ls, c.t - (r1 - 0.5) * 0.26);
	float ang = (r2 - 0.5) * 0.7;
	float ca = cos(ang);
	float sa = sin(ang);
	d = vec2(ca * d.x - sa * d.y, sa * d.x + ca * d.y);
	float hs = clamp(0.27 + 0.08 * h1(c.seed * 9.0) + 0.05 * r3, 0.15, max(c.hw - 0.02, 0.15));
	hs = min(hs, pitch * 0.4);
	float dist;
	if (mode == 0) {
		vec2 q = abs(d) - vec2(hs - 0.04);
		dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.04;
	} else if (mode == 1) {
		dist = length(d * vec2(1.0, 0.9)) - hs * 0.95;
	} else {
		float an = atan(d.y, d.x);
		float rad = hs * (1.0 + 0.16 * sin(an * 3.0 + r1 * 6.0) + 0.1 * sin(an * 5.0 + r2 * 6.0));
		dist = (length(d) - rad) * 0.9;
	}
	vec3 col;
	if (mode == 0) {
		col = concrete_tone(c, 0.9 + 0.2 * r3);
	} else if (mode == 1) {
		col = vec3(0.45, 0.45, 0.46) * (0.8 + 0.4 * r3);
	} else {
		col = mix(vec3(0.62, 0.52, 0.38), vec3(0.5, 0.45, 0.4), r3) * (0.85 + 0.3 * r1);
	}
	col *= 0.93 + 0.12 * c.n2;
	col *= 0.86 + 0.18 * smoothstep(-0.08, 0.0, dist);
	col = mix(col, col * vec3(0.72, 0.92, 0.56), smoothstep(0.55, 0.75, nz(c.p * 0.9 + 0.3)) * c.age * 0.7);
	col *= 1.0 - 0.3 * cracks(c, 0.6) * c.age;
	r.col = col;
	r.a = 1.0 - smoothstep(-0.015, 0.02, dist);
	r.grass = (1.0 - smoothstep(0.0, 0.05, -dist)) * 0.35 * (0.3 + c.age);
	r.rough = mix(0.92, 0.8, step(1.5, float(mode)));
	return r;
}

Res k_worn(Ctx c) {
	Res r = init_res();
	vec3 soil = vec3(0.42, 0.32, 0.21) * (0.82 + 0.3 * c.sh);
	soil = mix(soil, vec3(0.55, 0.45, 0.3), smoothstep(0.5, 0.8, c.n1) * 0.5);
	vec3 col = soil * (0.85 + 0.3 * c.n2) * (0.92 + 0.14 * hash(floor(c.p * 18.0)));
	float core = exp(-pow(c.at / (c.hw * 0.7 + 0.01), 2.0));
	col *= 0.86 + 0.2 * (1.0 - core);
	r.col = col;
	float sparse_grass = step(0.58, nz(c.p * 3.1 + vec2(0.1, 0.6)));
	float fringe = 1.0 - smoothstep(0.0, 0.45, c.e + (c.n3 - 0.5) * 0.6);
	r.a = smoothstep(-0.3, 0.12, c.e + (c.n3 - 0.5) * 0.7) * (1.0 - 0.55 * sparse_grass * fringe);
	r.grass = fringe * 0.7;
	r.rough = 1.0;
	r.wet = 0.8;
	r.puddle = 0.7;
	return r;
}

Res k_brick(Ctx c) {
	Res r = init_res();
	int mode = int(h1(c.seed * 2.2) * 3.0);
	vec3 pv = pave(vec2(c.s, c.t), mode, 0.11);
	float pal = h1(c.seed * 3.9);
	vec3 a = pal < 0.5 ? vec3(0.55, 0.28, 0.2) : vec3(0.46, 0.22, 0.16);
	vec3 b = pal < 0.5 ? vec3(0.62, 0.38, 0.28) : vec3(0.32, 0.2, 0.17);
	vec3 col = mix(a, b, step(0.55, pv.z)) * (0.82 + 0.3 * pv.x);
	col *= 0.94 + 0.12 * c.n1;
	float jt = 1.0 - smoothstep(0.012, 0.035, pv.y);
	col = mix(col, vec3(0.36, 0.3, 0.24) * (0.8 + 0.4 * c.n2), jt * 0.8 * c.fade);
	float soldier = 1.0 - smoothstep(0.1, 0.12, c.e);
	vec3 sc = vec3(0.3, 0.17, 0.14) * (0.8 + 0.4 * pv.x);
	col = mix(col, sc, soldier);
	col = mix(col, col * vec3(0.76, 0.92, 0.6), smoothstep(0.55, 0.8, c.n1) * c.age * 0.6);
	r.col = col;
	r.a = edge_alpha(c, 0.03, 0.1);
	r.grass = creep(c, 0.45, 0.7) + jt * smoothstep(0.55, 0.8, c.n2) * c.age * 0.4;
	r.rough = 0.88;
	return r;
}

Res k_park_asphalt(Ctx c) {
	Res r = init_res();
	vec3 col = vec3(0.26, 0.26, 0.28) * (0.88 + 0.24 * c.sh);
	col = mix(col, col * 1.4, smoothstep(0.4, 0.8, c.age) * 0.5);
	float grain = hash(floor(c.p * 21.0));
	col *= 1.0 + (grain - 0.5) * 0.12 * c.fade;
	col += vec3(0.05) * step(0.96, hash(floor(c.p * 37.0) + 7.0)) * c.fade;
	col *= 0.94 + 0.1 * c.n1;
	col *= 1.0 - 0.45 * cracks(c, 0.7) * (0.3 + c.age);
	float kerb_w = 0.14;
	if (c.e < kerb_w) {
		col = vec3(0.66, 0.65, 0.62) * (0.9 + 0.14 * c.sh2) * (1.0 - 0.15 * c.age);
		float kj = abs(fract(c.s / 1.0) - 0.5);
		col *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.03, 0.5 - kj)) * c.fade;
	}
	if (nature_season == 2) {
		vec2 lg = c.p * 3.1;
		vec2 lcl = floor(lg);
		vec2 lfl = fract(lg) - 0.5;
		float lh = hash(lcl + 17.1);
		vec2 lo = (vec2(hash(lcl + 2.2), hash(lcl + 6.6)) - 0.5) * 0.5;
		float leaf = step(length((lfl - lo) * vec2(1.0, 1.7)), 0.17) * step(0.55, lh) * smoothstep(0.35, 0.6, c.n1) * c.fade;
		col = mix(col, mix(vec3(0.62, 0.34, 0.1), vec3(0.45, 0.22, 0.08), hash(lcl + 9.9)), leaf * 0.9);
	}
	r.col = col;
	r.a = edge_alpha(c, 0.03, 0.07);
	r.grass = creep(c, 0.5, 0.5) * step(kerb_w, c.e);
	r.rough = 0.85;
	r.puddle = 0.8;
	return r;
}

Res k_mineral(Ctx c) {
	Res r = init_res();
	vec3 base = mix(vec3(0.74, 0.66, 0.5), vec3(0.68, 0.64, 0.56), c.sh);
	float rake = 0.5 + 0.5 * sin(c.t * 34.0 + nz(vec2(c.s * 0.2, c.t * 0.3)) * 7.0);
	vec3 col = base * (0.88 + 0.12 * rake * c.fade) * (0.9 + 0.14 * hash(floor(c.p * 30.0)));
	col *= 0.94 + 0.1 * c.n1;
	float edge_dark = 1.0 - smoothstep(0.0, 0.4, c.e);
	col = mix(col, col * vec3(0.78, 0.72, 0.62), edge_dark * 0.5);
	float hollow = smoothstep(0.64, 0.78, nz(c.p * 0.23 + vec2(0.6, 0.1)));
	col = mix(col, col * 0.78, hollow * 0.6);
	col = mix(col, vec3(0.3, 0.26, 0.18) * (0.8 + 0.4 * c.n2), smoothstep(0.55, 0.8, c.n1) * 0.18);
	r.col = col;
	r.a = smoothstep(-0.14, 0.14, c.e + (c.n3 - 0.5) * 0.3);
	r.grass = creep(c, 0.6, 0.7);
	r.rough = 0.95;
	r.wet = 0.8;
	r.puddle = 0.9 + hollow;
	return r;
}

Res k_park_paver(Ctx c) {
	Res r = init_res();
	vec2 q = vec2(c.s, c.t);
	vec3 pv = brick_bond(q, 0.5, 0.5, step(0.5, c.sh2) * 0.5);
	vec3 col = concrete_tone(c, 0.86 + 0.26 * pv.x);
	col *= 0.95 + 0.1 * c.n1;
	float jt = 1.0 - smoothstep(0.012, 0.035, pv.y);
	col = mix(col, vec3(0.3, 0.27, 0.22) * (0.8 + 0.4 * c.n2), jt * 0.75 * c.fade);
	float kerb_w = 0.12;
	if (c.e < kerb_w) {
		col = vec3(0.7, 0.69, 0.66) * (0.92 + 0.1 * c.sh2);
		float kj = abs(fract(c.s / 1.0) - 0.5);
		col *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.03, 0.5 - kj)) * c.fade;
	}
	col = mix(col, col * vec3(0.78, 0.92, 0.62), smoothstep(0.6, 0.82, c.n1) * c.age * 0.5);
	r.col = col;
	r.a = edge_alpha(c, 0.03, 0.07);
	r.grass = creep(c, 0.5, 0.6) * step(kerb_w, c.e) + jt * smoothstep(0.58, 0.8, c.n2) * c.age * 0.4;
	r.rough = 0.88;
	return r;
}

Res k_forest(Ctx c, int kind) {
	Res r = init_res();
	vec3 col;
	float soft = 0.4;
	float edge_a;
	if (kind == 15) {
		vec3 soil = vec3(0.26, 0.19, 0.12) * (0.8 + 0.35 * c.sh);
		col = soil * (0.85 + 0.3 * c.n2) * (0.9 + 0.2 * hash(floor(c.p * 16.0)));
		float root_n = abs(nz(vec2(c.s * 0.55 + c.t * 0.5, c.t * 0.8 + c.seed * 7.0)) - 0.5);
		float root = (1.0 - smoothstep(0.0, 0.035, root_n)) * smoothstep(0.35, 0.6, nz(c.p * 0.12 + 0.2));
		col = mix(col, vec3(0.38, 0.27, 0.18) * (0.8 + 0.4 * c.n1), root * 0.8);
		float stone = step(0.93, hash(floor(c.p * 9.0) + 2.1)) * c.fade;
		col = mix(col, vec3(0.5, 0.48, 0.44) * (0.8 + 0.4 * c.n2), stone * 0.8);
		float hollow = smoothstep(0.64, 0.78, nz(c.p * 0.27 + vec2(0.9, 0.4)));
		col = mix(col, col * vec3(0.55, 0.52, 0.5), hollow * 0.8);
		float cg = exp(-pow(c.at / 0.25, 2.0)) * c.sh2 * smoothstep(0.35, 0.65, nz(c.p * 1.9 + 0.4)) * 0.6;
		col = mix(col, vec3(0.15, 0.27, 0.09) * (0.8 + 0.5 * c.n1), cg);
		r.puddle = 1.0 + hollow;
		r.rough = mix(0.95, 0.3, hollow);
		r.wet = 0.9;
		edge_a = smoothstep(-0.45, 0.05, c.e + (c.n3 - 0.5) * 0.6);
	} else if (kind == 16) {
		float ang = h1(c.seed * 4.0) * 3.14159;
		vec2 dir = vec2(cos(ang), sin(ang));
		vec2 q = vec2(dot(c.p, dir), dot(c.p, vec2(-dir.y, dir.x)));
		float streak = nz(vec2(q.x * 0.35, q.y * 6.5) + 0.3);
		float streak2 = nz(vec2(q.x * 0.5 + 0.4, q.y * 11.0));
		vec3 nee = mix(vec3(0.36, 0.22, 0.11), vec3(0.52, 0.34, 0.17), streak) * (0.8 + 0.4 * streak2);
		vec3 sand = vec3(0.6, 0.52, 0.36) * (0.85 + 0.3 * c.n2);
		float sand_k = smoothstep(0.5, 0.75, c.n1) * 0.5 + exp(-pow(c.at / 0.35, 2.0)) * 0.3;
		col = mix(nee, sand, sand_k) * (0.9 + 0.16 * hash(floor(c.p * 20.0)));
		vec2 cg = c.p * 0.9;
		vec2 cc = floor(cg);
		vec2 cf = fract(cg) - 0.5;
		vec2 co = (vec2(hash(cc + 3.0), hash(cc + 8.0)) - 0.5) * 0.4;
		float cone = step(length((cf - co) * vec2(1.0, 1.7)), 0.13) * step(0.82, hash(cc + 1.1)) * c.fade;
		col = mix(col, vec3(0.22, 0.14, 0.09), cone * 0.85);
		col = mix(col, vec3(0.1, 0.18, 0.07), smoothstep(0.62, 0.8, c.n2) * 0.3 * (1.0 - sand_k));
		r.rough = 1.0;
		r.wet = 0.7;
		r.puddle = 0.4;
		edge_a = smoothstep(-0.4, 0.2, c.e + (c.n3 - 0.5) * 0.8);
	} else if (kind == 18) {
		vec3 sand = mix(vec3(0.74, 0.64, 0.44), vec3(0.8, 0.72, 0.52), c.sh);
		float rip = 0.5 + 0.5 * sin(c.p.x * 9.0 + c.p.y * 3.0 + nz(c.p * 0.5) * 8.0);
		col = sand * (0.9 + 0.1 * rip * c.fade) * (0.92 + 0.12 * hash(floor(c.p * 26.0)));
		col = mix(col, vec3(0.34, 0.24, 0.13), step(0.94, hash(floor(c.p * 11.0) + 7.0)) * 0.7 * c.fade);
		col = mix(col, vec3(0.48, 0.38, 0.24), exp(-pow(c.at / 0.3, 2.0)) * 0.35);
		float dry_grass = smoothstep(0.55, 0.75, nz(c.p * 1.7 + 0.8)) * (1.0 - smoothstep(0.0, 0.5, c.e));
		col = mix(col, vec3(0.45, 0.42, 0.2), dry_grass * 0.7);
		r.rough = 1.0;
		r.wet = 0.6;
		r.puddle = 0.2;
		edge_a = smoothstep(-0.45, 0.25, c.e + (c.n3 - 0.5) * 0.9) * (1.0 - 0.35 * step(0.6, nz(c.p * 2.7 + 0.1)) * (1.0 - smoothstep(0.0, 0.5, c.e)));
	} else {
		col = vec3(0.4, 0.3, 0.2);
		edge_a = 1.0;
	}
	if (nature_season == 2) {
		vec2 lg = c.p * 3.1;
		vec2 lcl = floor(lg);
		vec2 lfl = fract(lg) - 0.5;
		float lh = hash(lcl + 17.1);
		vec2 lo = (vec2(hash(lcl + 2.2), hash(lcl + 6.6)) - 0.5) * 0.5;
		float leaf = step(length((lfl - lo) * vec2(1.0, 1.7)), 0.17) * step(0.5, lh) * smoothstep(0.3, 0.6, c.n1) * c.fade;
		col = mix(col, mix(vec3(0.62, 0.34, 0.1), vec3(0.45, 0.22, 0.08), hash(lcl + 9.9)), leaf * 0.9);
	}
	r.col = col;
	r.a = edge_a;
	r.grass = creep(c, 0.9, 1.0) * 0.8;
	return r;
}

void fragment() {
	int kind = int(pk.x * 255.0 + 0.5);
	Ctx c;
	c.p = wpos.xz;
	c.s = st.x;
	c.t = st.y;
	c.at = abs(st.y);
	c.hw = geo.x;
	c.seed = pk.y * 255.0;
	c.tier = pk.z;
	c.sh = h1(c.seed * 1.7 + 0.3);
	c.sh2 = h1(c.seed * 2.9 + 4.1);
	c.n1 = nz(c.p * 0.021);
	c.n2 = nz(c.p * 0.37 + vec2(0.31, 0.77));
	c.n3 = nz(c.p * 1.3 + vec2(0.62, 0.18));
	float fwp = fwidth(c.p.x) + fwidth(c.p.y);
	c.fade = clamp(1.0 - fwp * 1.5, 0.0, 1.0);
	c.age = clamp(c.sh2 * 0.9 + 0.25 - c.tier * 0.2 + (c.n1 - 0.5) * 0.3, 0.0, 1.0);
	c.e = c.hw - c.at;
	Res r;
	if (kind == 0) {
		r = k_slab(c);
	} else if (kind == 1) {
		r = k_asphalt(c);
	} else if (kind == 2) {
		r = k_kostka(c, int(h1(c.seed * 6.1) * 3.0), 0.19, true);
	} else if (kind == 3) {
		r = k_strips(c);
	} else if (kind == 4) {
		r = k_gravel_drive(c, true, false);
	} else if (kind == 5) {
		r = k_dirt_track(c, false);
	} else if (kind == 6) {
		r = k_trylinka(c);
	} else if (kind == 7) {
		r = k_step(c);
	} else if (kind == 8) {
		r = k_kostka(c, int(h1(c.seed * 6.1) * 3.0), 0.12, false);
	} else if (kind == 9) {
		r = k_gravel_drive(c, false, true);
	} else if (kind == 10) {
		r = k_worn(c);
	} else if (kind == 11) {
		r = k_brick(c);
	} else if (kind == 12) {
		r = k_park_asphalt(c);
	} else if (kind == 13) {
		r = k_mineral(c);
	} else if (kind == 14) {
		r = k_park_paver(c);
	} else if (kind == 17) {
		r = k_dirt_track(c, true);
	} else {
		r = k_forest(c, kind);
	}
	vec3 col = r.col * mix(1.0, 1.06, look);
	vec3 gcol = vec3(0.17, 0.31, 0.09) * (0.85 + 0.4 * c.n2);
	if (nature_season == 2) {
		gcol = mix(gcol, gcol * vec3(1.23, 0.92, 0.71), 0.75);
	} else if (nature_season == 3) {
		gcol = mix(gcol, vec3(0.27, 0.27, 0.19) * (0.75 + 0.5 * c.n2), 0.76);
	}
	col = mix(col, gcol, clamp(r.grass, 0.0, 1.0) * 0.8);
	float mac = nz(c.p * 0.0033 + vec2(0.12, 0.66));
	col *= 0.9 + 0.2 * mac;
	float wet = clamp(wetness, 0.0, 1.0) * r.wet;
	col *= 1.0 - 0.32 * wet;
	float rough = mix(r.rough, 0.32, wet);
	float pud = 0.0;
	if (wetness > 0.05) {
		float pm = nz(c.p * 0.052 + vec2(0.13, 0.47)) * 0.65 + nz(c.p * 0.21 + vec2(0.71, 0.29)) * 0.35;
		float thr = mix(1.25, 0.62, smoothstep(0.1, 0.9, wetness));
		pud = smoothstep(thr, thr + 0.035, pm * (0.7 + 0.3 * min(r.puddle, 1.5))) * smoothstep(0.05, 0.3, wetness) * min(r.puddle, 1.0);
	}
	if (pud > 0.0) {
		col *= 1.0 - 0.4 * pud;
		rough = mix(rough, 0.05, pud);
		col += vec3(0.04) * min(ripples(c.p * 1.3 + vec2(5.0, 9.0), TIME), 1.0) * rain * pud;
	}
	ALBEDO = col;
	ALPHA = clamp(r.a, 0.0, 1.0);
	ROUGHNESS = unmarked(rough);
	SPECULAR = mix(mix(0.2, 0.4, wet), 0.75, pud);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm), 0.0)).xyz);
}
