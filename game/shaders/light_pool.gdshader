shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

global uniform float night;
global uniform float wetness;

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float fall = pow(clamp(1.0 - r, 0.0, 1.0), 1.6);
	float on = smoothstep(0.25, 0.6, night);
	ALBEDO = vec3(1.0, 0.74, 0.42) * fall * on * (0.42 + 0.25 * wetness);
}
