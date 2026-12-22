shader_type spatial;
render_mode cull_disabled;

uniform float dusk = 0.0;
uniform float energy = 3.2;

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	float on = step(custom.x, dusk - 0.01);
	float flick = 1.0;
	if (custom.y > 0.5) {
		float s = floor(TIME * 7.0) + custom.z * 40.0;
		flick = 0.35 + 0.65 * fract(sin(s * 12.9898) * 43758.5453);
	}
	ALBEDO = mix(vec3(0.16, 0.17, 0.19), COLOR.rgb, on);
	EMISSION = COLOR.rgb * on * energy * flick;
	ROUGHNESS = 0.4;
}
