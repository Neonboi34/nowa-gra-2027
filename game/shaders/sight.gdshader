shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

#include "res://shaders/sight_inc.gdshaderinc"

global uniform vec4 los_eye;
global uniform float night;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform float blur_near = 1.2;
uniform float blur_grow = 0.05;
uniform vec3 fog_color : source_color = vec3(0.46, 0.46, 0.47);
uniform float fog_min = 0.15;
uniform float fog_max = 0.5;
uniform float fog_scale = 0.04;
uniform vec2 fog_wind = vec2(1.1, 0.45);
uniform vec3 light_color : source_color = vec3(1.0, 0.88, 0.68);
uniform float light_gain = 0.3;
uniform float night_glow = 0.035;
uniform float ray_gain = 0.1;
uniform float ray_freq = 6.0;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	i = mod(i, 256.0);
	vec2 j = mod(i + 1.0, 256.0);
	float a = hash(i);
	float b = hash(vec2(j.x, i.y));
	float c = hash(vec2(i.x, j.y));
	float d = hash(j);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = vnoise(p) * 0.55;
	v += vnoise(p * 2.03 + 17.1) * 0.3;
	v += vnoise(p * 4.07 + 41.7) * 0.15;
	return v;
}

float sight_ring(vec2 q, float r) {
	float rd = r * 0.7071;
	float s = sight_vis(q + vec2(r, 0.0)) + sight_vis(q - vec2(r, 0.0)) + sight_vis(q + vec2(0.0, r)) + sight_vis(q - vec2(0.0, r));
	s += sight_vis(q + vec2(rd, rd)) + sight_vis(q - vec2(rd, rd)) + sight_vis(q + vec2(rd, -rd)) + sight_vis(q + vec2(-rd, rd));
	return s;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	if (los_rect.w < 0.5) {
		discard;
	}
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (d <= 0.00001) {
		discard;
	}
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 vp = v.xyz / v.w;
	vec3 wp = transpose(mat3(VIEW_MATRIX)) * (vp - VIEW_MATRIX[3].xyz);
	vec2 q = wp.xz;
	vec2 rel = q - los_eye.xy;
	float dist = length(rel);

	float b = blur_near + dist * blur_grow;
	float m = sight_vis(q) * 0.12 + sight_ring(q, b * 0.5) * 0.07 + sight_ring(q, b) * 0.04;
	m = smoothstep(0.04, 0.96, m);

	vec3 scene = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;

	float fall = exp(-dist / max(los_eye.z, 1.0));
	vec2 dir = rel / max(dist, 0.001);
	float streak = fbm(dir * ray_freq + vec2(TIME * 0.05, -TIME * 0.04)) - 0.45;
	float glow = light_gain * fall + ray_gain * streak * smoothstep(1.5, 6.0, dist) * (0.35 + 0.65 * fall);
	vec3 lit = scene * (vec3(1.0) + glow * light_color) + light_color * (night_glow * night * fall);

	vec3 base = sight_grey(scene, night);
	vec2 fq = (q + TIME * fog_wind) * fog_scale;
	float n = fbm(fq) * 0.7 + fbm(fq * 2.7 - TIME * fog_wind.yx * fog_scale * 0.6 + vec2(31.7, 12.3)) * 0.3;
	vec3 fc = fog_color * (1.0 - 0.8 * night);
	vec3 fogged = mix(base, fc, mix(fog_min, fog_max, smoothstep(0.25, 0.75, n)));

	ALBEDO = mix(fogged, lit, m);
	ALPHA = 1.0;
}
