shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float strength = 0.3;

void fragment() {
	vec2 e = smoothstep(vec2(0.0), vec2(0.14), UV) * smoothstep(vec2(0.0), vec2(0.14), 1.0 - UV);
	float bar = min(smoothstep(0.012, 0.035, abs(UV.x - 0.5)), smoothstep(0.012, 0.035, abs(UV.y - 0.55)));
	ALBEDO = tint;
	ALPHA = strength * e.x * e.y * mix(0.35, 1.0, bar) * mix(1.0, 0.45, UV.y) * COLOR.r;
}
