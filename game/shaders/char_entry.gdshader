shader_type spatial;
render_mode cull_disabled;

instance uniform vec4 entry_plane : instance_index(1) = vec4(0.0, 0.0, 0.0, 1.0);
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
	ROUGHNESS = 0.88;
}
