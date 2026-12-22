shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/unmarked.gdshaderinc"
#include "res://shaders/aa_lines.gdshaderinc"

#include "res://shaders/egg_inc.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

global uniform float night;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float rh(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float roof_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rh(i), rh(i + vec2(1.0, 0.0)), f.x), mix(rh(i + vec2(0.0, 1.0)), rh(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	egg_cut(wpos, FRAGCOORD.xy);
	vec3 t = texture(tex, UV).rgb;
	float ma = COLOR.a;
	int mat = 0;
	if (ma > 0.32 && ma < 0.4) {
		mat = int(round((ma - 0.31) / 0.02));
	}
	vec3 pat = vec3(1.0);
	float rough = 1.0;
	if (mat == 1) {
		float rib = fract(UV.x * 7.0);
		pat = vec3(0.84 + 0.2 * mix(0.7, smoothstep(0.0, 0.3, rib) * (1.0 - smoothstep(0.7, 1.0, rib)), aa_keep(UV.x * 7.0)));
		float lap = aa_line(UV.y * 1.4, 0.025);
		pat *= 1.0 - 0.25 * lap;
		rough = 0.5;
	} else if (mat == 2) {
		float wave = 0.5 + 0.5 * sin(UV.x * 15.8 * 6.2831) * aa_keep(UV.x * 15.8);
		pat = vec3(0.8 + 0.22 * wave);
		float streak = mix(0.5, rh(vec2(floor(UV.x * 15.8), 3.0)), aa_keep(UV.x * 15.8));
		pat *= 0.9 + 0.14 * streak;
		float lichen = step(0.86, rh(floor(vec2(UV.x * 3.0, UV.y * 3.0))));
		pat = mix(pat, pat * vec3(0.7, 0.8, 0.6), lichen * 0.6);
	} else if (mat == 3) {
		float row = floor(UV.y * 8.5);
		float ry = fract(UV.y * 8.5);
		float cx = fract(UV.x * 14.0 + 0.5 * mod(row, 2.0));
		float seam = min(aa_line(UV.x * 14.0 + 0.5 * mod(row, 2.0), 0.06) + aa_line(UV.y * 8.5, 0.1), 1.0);
		float tone = 0.88 + 0.22 * mix(0.5, rh(vec2(floor(UV.x * 14.0 + 0.5 * mod(row, 2.0)), row)), aa_keep(UV.y * 8.5));
		pat = vec3(tone * (1.0 - 0.28 * seam) * (0.8 + 0.2 * mix(0.65, smoothstep(0.0, 0.7, ry), aa_keep(UV.y * 8.5))));
	} else if (mat == 4) {
		vec2 m = UV / 0.12;
		float roll = floor(m.x);
		float len = m.y + 7.0 * rh(vec2(roll, 5.0));
		float seam = 1.0 - smoothstep(0.0, 0.05, min(fract(m.x), 1.0 - fract(m.x)));
		float lap = 1.0 - smoothstep(0.0, 0.05, abs(fract(len / 7.5) - 0.5) * 7.5);
		float big = roof_noise(m * 0.16);
		float mid = roof_noise(m * 0.7 + 13.0);
		float fine = mix(0.5, rh(floor(m * 9.0)), aa_keep(m.x * 9.0) * aa_keep(m.y * 9.0));
		vec2 pc = floor(m / 5.0);
		vec2 pf = (fract(m / 5.0) - 0.5) * 5.0;
		float has_patch = step(0.8, rh(pc + 2.3));
		float patch_k = has_patch * step(abs(pf.x), 0.5 + 0.9 * rh(pc)) * step(abs(pf.y), 0.4 + 1.3 * rh(pc + 9.0));
		pat = vec3(0.8 + 0.26 * big + 0.12 * (fine - 0.5)) * (0.94 + 0.1 * rh(vec2(roll, floor(len / 7.5 + 0.5))));
		pat = mix(pat, pat * vec3(0.62, 0.6, 0.62), patch_k * 0.7);
		pat *= 1.0 - 0.34 * max(seam, lap) * (1.0 - patch_k);
		float damp = smoothstep(0.62, 0.74, big * 0.7 + mid * 0.3);
		pat *= mix(vec3(1.0), vec3(0.68, 0.72, 0.76), damp);
		float moss = smoothstep(0.66, 0.8, mid) * smoothstep(0.5, 0.7, big);
		pat = mix(pat, vec3(0.75, 0.98, 0.5), moss * 0.45);
		t = mix(t, vec3(0.9), 0.8);
		rough = mix(0.95, 0.35, damp);
	}
	if (ma > 0.60 && ma < 0.64) {
		pat = mix(vec3(1.0),vec3(0.88,0.82,0.7)/max(COLOR.rgb,vec3(0.03)),step(0.52,fract(UV.x*5.2)));
	}
	if (ma > 0.53 && ma < 0.57) {
		EMISSION = COLOR.rgb * smoothstep(0.1,0.55,night)*2.1;
	}
	ALBEDO = COLOR.rgb * t * pat;
	ROUGHNESS = unmarked(rough);
}
