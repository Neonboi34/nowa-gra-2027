shader_type spatial;
render_mode cull_disabled;

instance uniform vec4 entry_plane : instance_index(1) = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform float tint_a : instance_index(2) = 0.0;
uniform float glow_mix = 0.45;
uniform float glow_emit = 0.35;
varying float entry_distance;

void vertex() {
	entry_distance = dot(entry_plane, vec4(VERTEX, 1.0));
}

void fragment() {
	if (entry_distance < 0.0) {
		discard;
	}
	vec3 low = COLOR.rgb / 12.92;
	vec3 high = pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4));
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : mix(low, high, step(vec3(0.04045), COLOR.rgb));
	ALBEDO = mix(ALBEDO, vec3(1.0), glow_mix * tint_a);
	EMISSION = vec3(glow_emit * tint_a);
	ROUGHNESS = 0.88;
}
