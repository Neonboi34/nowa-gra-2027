shader_type spatial;
render_mode cull_disabled;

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
		pat = vec3(0.84 + 0.2 * smoothstep(0.0, 0.3, rib) * (1.0 - smoothstep(0.7, 1.0, rib)));
		float lap = step(fract(UV.y * 1.4), 0.025);
		pat *= 1.0 - 0.25 * lap;
		rough = 0.5;
	} else if (mat == 2) {
		float wave = 0.5 + 0.5 * sin(UV.x * 15.8 * 6.2831);
		pat = vec3(0.8 + 0.22 * wave);
		float streak = rh(vec2(floor(UV.x * 15.8), 3.0));
		pat *= 0.9 + 0.14 * streak;
		float lichen = step(0.86, rh(floor(vec2(UV.x * 3.0, UV.y * 3.0))));
		pat = mix(pat, pat * vec3(0.7, 0.8, 0.6), lichen * 0.6);
	} else if (mat == 3) {
		float row = floor(UV.y * 8.5);
		float ry = fract(UV.y * 8.5);
		float cx = fract(UV.x * 14.0 + 0.5 * mod(row, 2.0));
		float seam = min(step(cx, 0.06) + step(ry, 0.1), 1.0);
		float tone = 0.88 + 0.22 * rh(vec2(floor(UV.x * 14.0 + 0.5 * mod(row, 2.0)), row));
		pat = vec3(tone * (1.0 - 0.28 * seam) * (0.8 + 0.2 * smoothstep(0.0, 0.7, ry)));
	} else if (mat == 4) {
		float strip = step(fract(UV.x * 8.3), 0.03);
		float blot = rh(floor(UV * 6.0));
		pat = vec3((0.86 + 0.2 * blot) * (1.0 - 0.3 * strip));
	}
	if (ma > 0.60 && ma < 0.64) {
		pat = mix(vec3(1.0),vec3(0.88,0.82,0.7)/max(COLOR.rgb,vec3(0.03)),step(0.52,fract(UV.x*5.2)));
	}
	if (ma > 0.53 && ma < 0.57) {
		EMISSION = COLOR.rgb * smoothstep(0.1,0.55,night)*2.1;
	}
	ALBEDO = COLOR.rgb * t * pat;
	ROUGHNESS = rough;
}
