shader_type spatial;
render_mode blend_add, unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/pool_projection.gdshaderinc"

global uniform float night;

varying flat vec2 outward;
varying flat vec3 window_origin;

void vertex() {
	window_origin = (MODEL_MATRIX * vec4(UV.x, UV2.y, UV.y, 1.0)).xyz;
	outward = vec2(cos(UV2.x), sin(UV2.x));
}

void fragment() {
	float on = smoothstep(0.15, 0.6, night);
	if (on <= 0.0) {
		discard;
	}
	vec3 receiver = pool_world(pool_receiver(SCREEN_UV, INV_PROJECTION_MATRIX).xyz, VIEW_MATRIX);
	vec2 offset = receiver.xz - window_origin.xz;
	float forward = dot(offset, outward);
	float side = dot(offset, vec2(-outward.y, outward.x));
	float radius = length(vec2(side / 1.8, (forward - 1.6) / 2.6));
	if (radius >= 1.0 || forward <= 0.0) {
		discard;
	}
	float falloff = (1.0 - smoothstep(0.0, 1.0, radius)) * smoothstep(0.0, 0.45, forward);
	float height = receiver.y - window_origin.y;
	float receive = smoothstep(-1.8, -0.5, height) * (1.0 - smoothstep(0.5, 1.6, height));
	vec3 lamp = COLOR.r > 0.5 ? vec3(0.8, 0.88, 1.0) : vec3(1.0, 0.66, 0.34);
	ALBEDO = lamp * falloff * receive * on * sight_vis(receiver.xz) * 0.24;
	ALPHA = 1.0;
}
