shader_type spatial;
render_mode cull_disabled;

global uniform float night;

instance uniform float outline_a : instance_index(0) = 0.0;
instance uniform vec4 entry_plane : instance_index(1) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform float tint_a : instance_index(2) = 0.0;
instance uniform vec4 soft_move : instance_index(3) = vec4(0.0);
uniform float glow_mix = 0.45;
uniform float glow_emit = 0.35;
uniform float fill = 0.0;
uniform float rim = 0.0;
uniform float vivid = 0.0;
uniform float soft_light = 0.85;
uniform vec3 sky_fill : source_color = vec3(0.62, 0.7, 0.9);
uniform vec3 ground_fill : source_color = vec3(0.55, 0.42, 0.32);
varying float entry_distance;

void vertex() {
	if (COLOR.a < 0.5) {
		VERTEX.y -= soft_move.z;
		VERTEX += NORMAL * soft_move.z * 0.15;
	} else if (COLOR.a < 0.9) {
		VERTEX.xz += soft_move.xy * clamp((1.6 - VERTEX.y) / 0.7, 0.0, 1.0);
	}
	entry_distance = dot(entry_plane, vec4(VERTEX, 1.0));
}

void fragment() {
	if (entry_distance < 0.0) {
		discard;
	}
	vec3 low = COLOR.rgb / 12.92;
	vec3 high = pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4));
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : mix(low, high, step(vec3(0.04045), COLOR.rgb));
	float lum = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
	vec3 punch = mix(vec3(lum), ALBEDO, 1.0 + 1.5 * vivid);
	punch = pow(max(punch, vec3(0.0)), vec3(1.0 - 0.34 * vivid)) * (1.0 + 0.5 * vivid);
	ALBEDO = clamp(punch, 0.0, 1.0);
	ALBEDO = mix(ALBEDO, vec3(1.0), glow_mix * tint_a);
	EMISSION = vec3(glow_emit * tint_a);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float day = 1.0 - 0.75 * clamp(night, 0.0, 1.0);
	EMISSION += mix(ground_fill, sky_fill, wn.y * 0.5 + 0.5) * fill * day * (0.35 + ALBEDO * 4.0);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 6.0);
	EMISSION += mix(sky_fill, vec3(1.0), 0.5) * rim * fres * 0.5 * day;
	ROUGHNESS = outline_a > 0.35 ? 0.4314 : 0.88;
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float w = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float soft = smoothstep(0.28, 0.62, w) * 0.5 + smoothstep(0.62, 0.92, w) * 0.5;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * mix(nl, soft * 0.9, soft_light) / PI;
}
