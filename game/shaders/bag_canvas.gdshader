shader_type spatial;
render_mode cull_disabled;

uniform vec3 motion;
uniform float pressure;
uniform bool flap;

void vertex() {
	// Keep the rim and strap mounts fixed. The loaded bottom lags behind.
	float loose = 1.0 - smoothstep(-0.12, 0.10, VERTEX.y);
	float middle = 1.0 - smoothstep(0.015, 0.18, abs(VERTEX.x));
	float fold = sin(57.0 * VERTEX.x + 23.0 * VERTEX.y + 16.0 * motion.x);
	float dent = pressure * smoothstep(0.055, 0.17, VERTEX.x);
	if (flap) {
		// Pin the hinge and the centre clasp while the corners flex.
		float edge = (1.0 - middle) * smoothstep(0.06, 0.16, -VERTEX.z);
		VERTEX.y += edge * (motion.x * sign(VERTEX.x) * 0.32 - 0.008);
		VERTEX.z -= edge * (0.008 + 0.005 * fold + 0.018 * dent);
	} else {
		VERTEX.y -= loose * (0.008 + 0.023 * middle + 2.0 * motion.y);
		VERTEX.x -= loose * (0.55 * motion.x + 0.036 * dent);
		VERTEX.z += loose * (motion.z + VERTEX.z * (0.10 * fold - 0.24 * dent));
	}
	NORMAL.x += loose * (0.21 * fold * abs(NORMAL.z) - 0.16 * dent);
	NORMAL = normalize(NORMAL);
}

void fragment() {
	vec3 low = COLOR.rgb / 12.92;
	vec3 high = pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4));
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : mix(low, high, step(vec3(0.04045), COLOR.rgb));
	ROUGHNESS = 0.4314;
}
