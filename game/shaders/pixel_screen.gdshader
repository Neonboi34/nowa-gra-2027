shader_type canvas_item;

global uniform float night;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float block = 3.0;
uniform vec2 grid_offset = vec2(0.0);
uniform vec2 dither_phase = vec2(0.0);
uniform float levels = 24.0;
uniform float dither = 0.6;
uniform float vignette = 0.25;
uniform vec3 lift = vec3(0.0);
uniform vec3 gain = vec3(1.0);
uniform float gamma = 1.0;
uniform float green_sat = 1.0;
uniform float curve = 0.0;
uniform sampler2D char_tex : filter_nearest, repeat_disable;
uniform bool crisp = false;
uniform float tol = 0.06;
uniform int mode = 0;
uniform bool hard = false;
uniform float grain = 0.0;
uniform float hatch = 0.0;
uniform float paper = 0.0;
uniform float sat = 1.0;
uniform float ink_bands = 5.0;
uniform vec3 split_light = vec3(1.0);
uniform vec3 split_shade = vec3(0.5);
uniform float split_k = 0.0;
uniform float halation = 0.0;

vec3 split_tone(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 lo = split_shade / max(dot(split_shade, vec3(0.299, 0.587, 0.114)), 0.05);
	vec3 hi = split_light / max(dot(split_light, vec3(0.299, 0.587, 0.114)), 0.05);
	vec3 s = mix(vec3(1.0), lo, (1.0 - smoothstep(0.05, 0.42, l)) * 0.34 * split_k);
	vec3 h = mix(vec3(1.0), hi, smoothstep(0.4, 0.85, l) * 0.42 * split_k);
	return c * s * h;
}

vec3 halo(vec2 uv) {
	vec3 b = textureLod(screen_tex, uv, 3.0).rgb * 0.4 + textureLod(screen_tex, uv, 4.5).rgb * 0.35 + textureLod(screen_tex, uv, 6.0).rgb * 0.25;
	float l = dot(b, vec3(0.299, 0.587, 0.114));
	return b * smoothstep(0.42, 0.9, l) * vec3(1.0, 0.72, 0.5) * halation;
}

vec3 grade(vec3 c) {
	c = clamp(c * gain + lift * (1.0 - c), 0.0, 1.0);
	c = pow(c, vec3(1.0 / gamma));
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	float g = clamp((c.g - max(c.r, c.b)) * 5.0, 0.0, 1.0);
	c = mix(c, vec3(luma) + (c - vec3(luma)) * green_sat, g);
	return mix(c, c * c * (3.0 - 2.0 * c), curve);
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[idx]) + 0.5) / 16.0 - 0.5;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

vec3 palette(vec3 c, float dn) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float warm = smoothstep(0.55, 0.9, l);
	float cool = smoothstep(0.5, 0.12, l);
	float keep = smoothstep(0.1, 0.26, rgb2hsv(clamp(c, 0.0, 1.0)).y);
	c *= mix(vec3(1.0), mix(mix(vec3(1.0), vec3(1.07, 1.02, 0.9), warm), vec3(0.94, 0.97, 1.05), cool), keep);
	vec3 h = rgb2hsv(clamp(c, 0.0, 1.0));
	h.y = clamp(pow(h.y, 0.8) * sat, 0.0, 1.0);
	h.y = h.y < 0.16 ? 0.0 : floor(h.y * 5.0 + 0.5) / 5.0;
	h.x = mix(h.x, floor(h.x * 20.0 + 0.5) / 20.0, keep);
	h.z = floor(h.z * 8.0 + 0.5 + dn) / 8.0;
	return hsv2rgb(vec3(h.x, h.y, max(h.z, 0.07)));
}

vec3 finish(vec3 c, vec2 cell, bool use_dither) {
	float dn = use_dither ? bayer4(cell + dither_phase) * dither : 0.0;
	if (mode == 1) {
		return palette(c, dn);
	}
	vec3 q = floor(c * levels + 0.5 + dn) / levels;
	if (mode == 3) {
		float l = dot(q, vec3(0.299, 0.587, 0.114));
		q = mix(vec3(l), q, sat);
	}
	return q;
}

bool is_char(vec2 uv) {
	vec4 o = textureLod(char_tex, uv, 0.0);
	vec3 df = abs(o.rgb - textureLod(screen_tex, uv, 0.0).rgb);
	return o.a > 0.5 && max(df.r, max(df.g, df.b)) < tol;
}

vec2 pick(vec2 cell, vec2 texel) {
	vec2 centre = (cell + 0.5) * block;
	if (!crisp || !is_char(centre * texel)) {
		return centre;
	}
	vec2 offs[4] = vec2[](vec2(-0.45, -0.45), vec2(0.45, -0.45), vec2(-0.45, 0.45), vec2(0.45, 0.45));
	for (int i = 0; i < 4; i++) {
		vec2 p = centre + offs[i] * block;
		if (!is_char(p * texel)) {
			return p;
		}
	}
	return centre;
}

vec3 pixel_color(vec2 cell, vec2 texel) {
	vec2 centre = pick(cell, texel);
	return finish(split_tone(grade(textureLod(screen_tex, centre * texel, 0.0).rgb)), cell, true);
}

vec3 ink_color(vec2 uv, vec2 p) {
	vec3 src = textureLod(screen_tex, uv, 0.0).rgb;
	vec3 hl = halo(uv);
	vec3 c = split_tone(grade(src + hl * (1.0 - src)));
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float nt = clamp(night, 0.0, 1.0);
	c = pow(c, vec3(mix(0.86, 0.74, nt)));
	l = dot(c, vec3(0.299, 0.587, 0.114));
	float bx = l * ink_bands;
	float band = (floor(bx) + smoothstep(0.3, 0.7, fract(bx))) / ink_bands;
	float tl = mix(l, band, 0.6 * (1.0 - nt));
	c *= clamp(tl / max(l, 0.03), 0.6, 1.5);
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(g), c, sat);
	c = floor(c * levels + 0.5) / levels;
	float ps = vnoise(p / 2.0) * 0.6 + vnoise(p / 9.0) * 0.4;
	float fibre = vnoise(vec2(p.x * 0.35, p.y * 0.04) + 11.0);
	c *= mix(vec3(1.0), vec3(1.04, 0.99, 0.9), paper * 0.55);
	c *= 1.0 - paper * (grain * (ps - 0.5) * 2.0 + 0.018 * (fibre - 0.5));
	float thr = mix(0.36, 0.27, nt);
	float dark = smoothstep(thr, thr * 0.55, l) * (0.75 + 0.25 * vnoise(p / 23.0));
	float dark2 = smoothstep(thr * 0.6, thr * 0.3, l);
	vec2 q = p + vec2(sin(p.y * 0.11) * 0.9, sin(p.x * 0.09) * 0.9);
	float a1 = smoothstep(0.26, 0.2, fract((q.x + q.y) / 5.0)) * dark;
	float a2 = smoothstep(0.26, 0.2, fract((q.x - q.y) / 5.0)) * dark2;
	vec3 ink = vec3(0.05, 0.04, 0.08);
	c = mix(c, ink, clamp(max(a1, a2) * 0.55 * hatch, 0.0, 1.0));
	float shade = 1.0 - smoothstep(0.0, 0.4, l);
	c = mix(c, c * vec3(0.86, 0.9, 1.08), shade * 0.5);
	return c;
}

vec3 cell_color(vec2 pix, vec2 texel) {
	bool direct = false;
	vec3 m = vec3(0.0);
	if (crisp) {
		m = textureLod(screen_tex, pix * texel, 0.0).rgb;
		direct = is_char(pix * texel);
	}
	if (direct) {
		return finish(grade(m), vec2(0.0), false);
	}
	vec2 grid = (pix + grid_offset) / block - 0.5;
	vec2 cell = floor(grid);
	if (hard) {
		return pixel_color(cell + step(vec2(0.5), fract(grid)), texel);
	}
	vec2 blend = clamp((fract(grid) - 0.5) * block + 0.5, vec2(0.0), vec2(1.0));
	vec3 a = mix(pixel_color(cell, texel),
			pixel_color(cell + vec2(1.0, 0.0), texel), blend.x);
	vec3 b = mix(pixel_color(cell + vec2(0.0, 1.0), texel),
			pixel_color(cell + vec2(1.0), texel), blend.x);
	return mix(a, b, blend.y);
}

void fragment() {
	vec2 d = SCREEN_UV - 0.5;
	float v = 1.0 - vignette * smoothstep(0.25, 0.75, dot(d, d) * 2.0);
	vec2 pix = SCREEN_UV / SCREEN_PIXEL_SIZE;
	vec3 res;
	if (mode == 2) {
		res = ink_color(SCREEN_UV, pix);
	} else {
		res = cell_color(pix, SCREEN_PIXEL_SIZE);
		if (grain > 0.0) {
			float t = floor(TIME * 12.0);
			res *= 1.0 + (hash21(floor(pix) + t * 17.0) - 0.5) * grain * 2.0;
		}
	}
	COLOR = vec4(clamp(res, 0.0, 1.0) * v, 1.0);
}
