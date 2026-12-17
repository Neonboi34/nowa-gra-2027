shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

#include "res://shaders/sight_inc.gdshaderinc"

global uniform vec4 sun_glow;
global uniform vec3 sun_dir;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 shallow_color : source_color = vec3(0.27, 0.56, 0.52);
uniform vec3 deep_color : source_color = vec3(0.04, 0.19, 0.27);
uniform vec3 foam_color : source_color = vec3(0.86, 0.94, 0.92);
uniform vec3 sky_day : source_color = vec3(0.55, 0.7, 0.84);
uniform vec3 sky_night : source_color = vec3(0.09, 0.12, 0.2);
uniform vec3 bank_tint : source_color = vec3(0.2, 0.17, 0.1);
uniform float ripple_str = 0.3;
uniform float absorb = 1.15;
uniform float min_thick = 0.0;
global uniform float rain;
global uniform float night;
global uniform vec2 wind_dir;
global uniform float wind_speed;
global uniform float wind_gust;
global uniform vec2 cloud_offset;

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

vec3 waves(vec2 p, vec2 drift, float tm, float wind) {
	vec3 acc = vec3(0.0);
	float period = 3.0;
	float ta = fract(tm / period);
	float tb = fract(tm / period + 0.5);
	float wa = 1.0 - abs(1.0 - 2.0 * ta);
	float wb = 1.0 - wa;
	vec2 pa = p - drift * ta * period;
	vec2 pb = p - drift * tb * period;
	vec3 n1 = vnoise(pa * 0.3) * wa + vnoise(pb * 0.3) * wb;
	vec3 n2 = vnoise(pa * 0.8 + vec2(5.2, 1.3)) * wa + vnoise(pb * 0.8 + vec2(5.2, 1.3)) * wb;
	vec3 n3 = vnoise(pa * 2.1 + vec2(2.7, 8.1)) * wa + vnoise(pb * 2.1 + vec2(2.7, 8.1)) * wb;
	acc.x = n1.x * 0.5 + n2.x * 0.3 + n3.x * 0.2;
	acc.yz = n1.yz * 0.3 + n2.yz * 0.2 + n3.yz * (0.1 + 0.16 * wind);
	return acc;
}

vec2 wind_grad(vec2 p, float tm, float wind) {
	vec2 wd = normalize(wind_dir + vec2(0.0001));
	vec2 side = vec2(-wd.y, wd.x);
	vec2 q = vec2(dot(p, wd) - tm * (0.22 + 0.4 * wind), dot(p, side));
	vec3 a = vnoise(vec2(q.x * 0.9, q.y * 2.6));
	vec3 b = vnoise(vec2(q.x * 1.7 + 4.0, q.y * 4.8 - tm * 0.12));
	vec2 g = vec2(a.y * 0.9 + b.y * 1.6, a.z * 2.6 * 0.9 + b.z * 4.8 * 0.6);
	return (wd * g.x + side * g.y) * 0.05 * wind;
}

vec2 rain_grad(vec2 p, float tm) {
	vec2 acc = vec2(0.0);
	for (int k = 0; k < 3; k++) {
		vec2 q = p * (1.1 + 0.4 * float(k)) + float(k) * vec2(0.37, 0.71);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float h = hash(cell + float(k) * 17.0);
		vec2 c = vec2(hash(cell + 3.1), hash(cell + 7.7)) * 0.6 + 0.2;
		float t = fract(tm * (0.9 + 0.2 * float(k)) + h);
		vec2 v = f - c;
		float d = max(length(v), 0.0001);
		float r = t * 0.42;
		float ring = 1.0 - smoothstep(0.0, 0.07, abs(d - r));
		acc += (v / d) * sign(d - r) * ring * (1.0 - t) * (1.0 - t);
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
	float wind = clamp(wind_speed * 0.8 + wind_gust * 0.25, 0.0, 1.0) * still + 0.15 * (1.0 - still);
	vec2 drift = vflow + wind_dir * (0.1 + 0.16 * wind) * still;
	vec3 wv = waves(p, drift, TIME, wind);
	float strength = ripple_str * mix(1.0, 0.7, still) * (1.0 + 0.4 * smoothstep(0.5, 2.5, fm)) * (0.7 + 0.6 * wind);
	vec2 slope = wv.yz * strength;
	slope += wind_grad(p, TIME, wind) * still;
	slope += rain_grad(p, TIME) * rain * 0.3;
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
	vec3 col = mix(shallow_color, deep_color, pow(k, 0.8));
	float shade = dot(slope, vec2(-0.6, -0.8));
	col *= 1.0 + clamp(shade * 1.8, -0.3, 0.3);

	vec2 cp = (p + cloud_offset) * 0.016;
	float cloud = vnoise(cp).x * 0.65 + vnoise(cp * 2.3 + vec2(3.1, 7.4)).x * 0.35;
	cloud = smoothstep(0.4, 0.8, cloud);
	vec3 sky = mix(sky_day, sky_night, night);
	sky = mix(sky, vec3(0.45, 0.47, 0.5) * (1.0 - 0.8 * night), rain * 0.6);
	sky = mix(sky, sky * 1.18 + 0.05, cloud * 0.5 * day);
	sky = mix(sky, sun_glow.rgb * 0.95, sun_glow.a * 0.75 * (1.0 - rain));
	float ndv = clamp(dot(nv, normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 4.0);
	float refl = clamp(0.06 + fres * 0.7, 0.0, 0.6) * mix(1.0, 0.55, rain);
	refl = clamp(refl * (1.0 + sun_glow.a * 0.9), 0.0, 0.75);
	col = mix(col, sky, refl);
	col *= mix(1.0, 0.5, night);

	float fn = vnoise(p * 1.4 + vec2(TIME * 0.12, 0.0)).x;
	float lap = 0.5 + 0.5 * sin(TIME * 0.9 + fn * 6.0);
	float edge = 0.1 + 0.07 * lap + 0.06 * fn;
	float foam_line = (1.0 - smoothstep(0.0, edge, thick)) * smoothstep(0.0, 0.012, thick);
	float lace = smoothstep(0.35, 0.7, vnoise(p * 3.2 + vec2(TIME * 0.2, -TIME * 0.1)).x);
	float fast = smoothstep(1.0, 2.2, fm) * smoothstep(0.55, 0.85, vnoise(p * 1.7 - vflow * TIME * 0.5).x);
	float foam = clamp(foam_line * (0.25 + 0.55 * lace) + fast * 0.5, 0.0, 1.0);
	float wet = 1.0 - smoothstep(0.0, 0.5, thick);
	col = mix(col, bank_tint * mix(1.0, 0.4, night), wet * 0.35);
	col = mix(col, foam_color * mix(1.0, 0.4, night), foam);

	float g = vnoise(p * 2.6 + slope * 12.0 + vec2(TIME * 0.3, -TIME * 0.2)).x;
	float glint = smoothstep(1.1, 1.3, g * (0.75 + 0.6 * vnoise(p * 4.3 - slope * 9.0).x)) * day * (1.0 - rain * 0.8);

	float alpha = mix(0.55, 0.97, smoothstep(0.0, 0.9, k));
	alpha *= smoothstep(0.0, 0.22, thick);
	alpha = max(alpha, foam * 0.55 * smoothstep(0.0, 0.01, thick));

	float vis = sight_vis(p);
	ALBEDO = sight_dim(col * 0.7, vis, night);
	ALPHA = clamp(alpha, 0.0, 1.0);
	NORMAL = nv;
	ROUGHNESS = mix(0.32, 0.7, foam);
	SPECULAR = 0.35 * mix(0.25, 1.0, vis);
	METALLIC = 0.0;
	EMISSION = (col * 0.3 * mix(1.0, 0.2, night) + mix(vec3(1.0, 0.97, 0.9), sun_glow.rgb * 1.2, sun_glow.a) * glint * (0.5 + sun_glow.a * 0.6)) * mix(0.3, 1.0, vis);
}
