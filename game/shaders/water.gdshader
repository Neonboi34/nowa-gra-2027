shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "res://shaders/sight_inc.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 shallow_color : source_color = vec3(0.2, 0.5, 0.56);
uniform vec3 deep_color : source_color = vec3(0.05, 0.22, 0.36);
uniform vec3 rim_color : source_color = vec3(0.82, 0.93, 0.92);
uniform vec3 sky_day : source_color = vec3(0.5, 0.64, 0.78);
uniform vec3 sky_night : source_color = vec3(0.03, 0.05, 0.09);
uniform float ripple_str = 0.35;
uniform float absorb = 1.3;
uniform float min_thick = 0.0;
global uniform float rain;
global uniform float night;

varying vec3 wpos;
varying vec2 vflow;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k4 = a - b - c + d;
	float v = a + k1 * u.x + k2 * u.y + k4 * u.x * u.y;
	vec2 g = du * vec2(k1 + k4 * u.y, k2 + k4 * u.x);
	return vec3(v, g);
}

vec3 waves(vec2 p, vec2 drift, float tm) {
	vec3 acc = vec3(0.0);
	float period = 3.0;
	float ta = fract(tm / period);
	float tb = fract(tm / period + 0.5);
	float wa = 1.0 - abs(1.0 - 2.0 * ta);
	float wb = 1.0 - wa;
	vec2 pa = p - drift * ta * period;
	vec2 pb = p - drift * tb * period;
	vec3 n1 = vnoise(pa * 0.35) * wa + vnoise(pb * 0.35) * wb;
	vec3 n2 = vnoise(pa * 0.9 + vec2(5.2, 1.3)) * wa + vnoise(pb * 0.9 + vec2(5.2, 1.3)) * wb;
	vec3 n3 = vnoise(pa * 2.3 + vec2(2.7, 8.1)) * wa + vnoise(pb * 2.3 + vec2(2.7, 8.1)) * wb;
	acc.x = n1.x * 0.5 + n2.x * 0.3 + n3.x * 0.2;
	acc.yz = n1.yz * 0.35 + n2.yz * 0.18 + n3.yz * 0.1;
	return acc;
}

vec2 rain_grad(vec2 p, float tm) {
	vec2 acc = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 q = p * 1.3 + float(k) * vec2(0.37, 0.71);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float h = hash(cell + float(k) * 17.0);
		vec2 c = vec2(hash(cell + 3.1), hash(cell + 7.7)) * 0.6 + 0.2;
		float t = fract(tm * 1.1 + h);
		vec2 v = f - c;
		float d = max(length(v), 0.0001);
		float r = t * 0.45;
		float ring = 1.0 - smoothstep(0.0, 0.06, abs(d - r));
		acc += (v / d) * sign(d - r) * ring * (1.0 - t);
	}
	return acc;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vflow = UV2;
}

void fragment() {
	vec2 p = wpos.xz;
	float fm = length(vflow);
	float still = 1.0 - smoothstep(0.0, 0.25, fm);
	vec2 drift = vflow + vec2(0.22, 0.1) * still;
	vec3 wv = waves(p, drift, TIME);
	float strength = ripple_str * mix(1.0, 0.6, still) * (1.0 + 0.4 * smoothstep(0.5, 2.5, fm));
	vec2 slope = wv.yz * strength;
	slope += rain_grad(p, TIME) * rain * 0.35;
	vec3 nw = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 nv = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	float dz = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	float thick = 20.0;
	if (dz > 0.00001 && dz < 0.99999) {
		vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, dz, 1.0);
		vec3 bed = up.xyz / up.w;
		thick = bed.z > VERTEX.z ? 0.0 : min(length(bed - VERTEX), 20.0);
	}
	thick = max(thick, min_thick);
	float day = 1.0 - night;

	float k = 1.0 - exp(-thick * absorb);
	vec3 col = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, k));
	float shade = dot(slope, vec2(-0.6, -0.8));
	col *= 1.0 + clamp(shade * 2.2, -0.35, 0.35);

	vec2 cp = p * 0.018 + vec2(TIME * 0.012, TIME * 0.006);
	float cloud = vnoise(cp).x * 0.65 + vnoise(cp * 2.3 + vec2(3.1, 7.4)).x * 0.35;
	cloud = smoothstep(0.42, 0.78, cloud);
	vec3 sky = mix(sky_day, sky_night, night);
	sky = mix(sky, vec3(0.42, 0.44, 0.47) * (1.0 - 0.8 * night), rain * 0.6);
	float fres = pow(1.0 - clamp(dot(nv, normalize(VIEW)), 0.0, 1.0), 3.0);
	float refl = clamp(0.12 + cloud * 0.28 + fres * 0.6, 0.0, 0.75) * mix(1.0, 0.5, rain);
	col = mix(col, sky, refl * 0.55);
	col *= mix(1.0, 0.45, night);

	float g = vnoise(p * 2.4 + slope * 14.0 + vec2(TIME * 0.35, -TIME * 0.22)).x;
	float g2 = vnoise(p * 4.1 - slope * 10.0 + vec2(-TIME * 0.27, TIME * 0.31)).x;
	float glint = smoothstep(0.82, 0.95, g * g2 * 1.25) * day * (1.0 - rain * 0.8);

	float fn = vnoise(p * 1.3 + vec2(TIME * 0.15, 0.0)).x;
	float wet_bank = 1.0 - smoothstep(0.0, 0.6, thick);
	col = mix(col, vec3(0.13, 0.12, 0.085) * mix(1.0, 0.4, night), wet_bank * 0.6);
	float rim = (1.0 - smoothstep(0.0, 0.05 + 0.04 * fn, thick)) * smoothstep(0.0, 0.01, thick);
	float fast = smoothstep(1.0, 2.2, fm) * smoothstep(0.55, 0.85, vnoise(p * 1.7 - vflow * TIME * 0.5).x);
	float foam = clamp(rim * 0.3 + fast * 0.45, 0.0, 1.0);
	vec3 foam_col = mix(rim_color, col, 0.5) * mix(1.0, 0.4, night);
	col = mix(col, foam_col, foam);

	float alpha = mix(0.9, 0.98, k);
	alpha *= smoothstep(0.0, 0.16, thick);
	alpha = max(alpha, foam * 0.5 * smoothstep(0.0, 0.01, thick));

	float vis = sight_vis(p);
	ALBEDO = sight_dim(col * 0.7, vis, night);
	ALPHA = clamp(alpha, 0.0, 1.0);
	NORMAL = nv;
	ROUGHNESS = mix(0.12, 0.6, foam);
	SPECULAR = 0.6 * mix(0.25, 1.0, vis);
	METALLIC = 0.0;
	EMISSION = (col * 0.35 * mix(1.0, 0.2, night) + vec3(1.0, 0.97, 0.9) * glint * 1.6) * mix(0.3, 1.0, vis);
}
