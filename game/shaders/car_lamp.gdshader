shader_type spatial;
render_mode unshaded, cull_disabled;

global uniform float night;
instance uniform vec3 lamp_col = vec3(0.6, 0.05, 0.03);
instance uniform float power = 0.0;

void fragment() {
	float base = 0.35 + 0.65 * smoothstep(0.2, 0.55, night);
	ALBEDO = lamp_col * max(base, power) * (1.0 + 2.0 * power);
}
