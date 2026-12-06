shader_type spatial;
render_mode cull_disabled;

uniform sampler2D splat : filter_linear, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_fine : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_a = vec3(0.33, 0.43, 0.22);
uniform vec3 grass_b = vec3(0.42, 0.5, 0.26);
uniform vec3 field_a = vec3(0.6, 0.52, 0.32);
uniform vec3 field_b = vec3(0.44, 0.5, 0.26);
uniform vec3 field_c = vec3(0.42, 0.32, 0.23);
uniform vec3 forest_col = vec3(0.14, 0.21, 0.11);
uniform vec3 urban_a = vec3(0.42, 0.42, 0.38);
uniform vec3 urban_b = vec3(0.36, 0.4, 0.31);
uniform vec3 tone_ref = vec3(0.38, 0.44, 0.26);
uniform float contrast = 0.6;
uniform vec3 grass_a_b = vec3(0.27, 0.44, 0.18);
uniform vec3 grass_b_b = vec3(0.36, 0.52, 0.22);
uniform vec3 forest_col_b = vec3(0.10, 0.19, 0.09);
uniform vec3 urban_a_b = vec3(0.46, 0.45, 0.42);
uniform vec3 urban_b_b = vec3(0.38, 0.43, 0.32);
uniform float contrast_b = 1.0;

global uniform float wetness;
global uniform float look;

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
	vec2 jitter = (vec2(n3, texture(detail, wpos.xz * 0.045 + vec2(0.11, 0.53)).r) - 0.5) * 0.02;
	vec3 sp = texture(splat, UV + jitter).rgb;
	float e = (n2 - 0.5) * 0.5;
	float w_field = smoothstep(0.3, 0.7, sp.r + e);
	float w_forest = smoothstep(0.3, 0.7, sp.g + e);
	float w_urban = smoothstep(0.34, 0.66, sp.b + e * 0.4);

	vec3 grass = mix(mix(grass_a, grass_a_b, look), mix(grass_b, grass_b_b, look), n1) * (0.88 + 0.22 * n2);

	vec2 cell = floor((wpos.xz + (n3 - 0.5) * 20.0) / 64.0);
	float h = hash(cell);
	float ang = h * 3.14159;
	vec2 dir = vec2(cos(ang), sin(ang));
	float along = dot(wpos.xz, dir);
	float stripe = floor(along / (5.0 + h * 7.0));
	float sh = hash(vec2(stripe, h * 91.0));
	vec3 fcol = sh < 0.4 ? field_a : (sh < 0.75 ? field_b : field_c);
	fcol *= 0.9 + 0.14 * n2;
	fcol *= 0.95 + 0.05 * sin(dot(wpos.xz, vec2(-dir.y, dir.x)) * 5.0);

	vec3 forest = mix(forest_col, forest_col_b, look) * (0.75 + 0.45 * n2) * (0.9 + 0.2 * n1);
	vec3 urban = mix(mix(urban_a, urban_a_b, look), mix(urban_b, urban_b_b, look), n1) * (0.88 + 0.16 * n2);

	vec3 col = grass;
	col = mix(col, fcol, w_field);
	col = mix(col, forest, w_forest);
	col = mix(col, urban, w_urban);
	col = tone_ref + (col - tone_ref) * mix(contrast, contrast_b, look);
	ALBEDO = col * (1.0 - 0.22 * clamp(wetness, 0.0, 1.0));
	ROUGHNESS = 1.0 - 0.35 * clamp(wetness, 0.0, 1.0);
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm), 0.0)).xyz);
}
