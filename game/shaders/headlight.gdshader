shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

global uniform float night;
global uniform float rain;

void fragment() {
	float along = 1.0 - UV.y;
	float half_w = mix(0.12, 0.5, along);
	float x = abs(UV.x - 0.5);
	float side = 1.0 - smoothstep(half_w * 0.6, half_w, x);
	float fall = smoothstep(0.0, 0.12, along) * pow(1.0 - along, 1.3);
	float on = smoothstep(0.2, 0.55, max(night, rain * 0.5));
	ALBEDO = vec3(1.0, 0.93, 0.78) * side * fall * on * 0.55;
}
