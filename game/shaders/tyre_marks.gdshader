shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Black coverage can only darken the already lit road, including its shadows.
void fragment() {
	float edge = abs(UV.y * 2.0 - 1.0);
	float ribs = smoothstep(0.06, 0.16 + fwidth(edge), abs(edge - 0.38));
	ALBEDO = vec3(0.0);
	ALPHA = COLOR.a * (1.0 - smoothstep(0.69, 1.0, edge)) * mix(0.6, 1.0, ribs);
}
