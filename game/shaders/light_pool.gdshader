shader_type spatial;
render_mode blend_add, unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/ground_light_inc.gdshaderinc"

global uniform float night;
global uniform float wetness;

void vertex() {
	mat4 to_local = transpose(inverse(MODELVIEW_MATRIX));
	receiver_x = to_local[0];
	receiver_y = to_local[1];
	receiver_z = to_local[2];
}

void fragment() {
	float on = smoothstep(0.25, 0.6, night);
	if (on < 0.004) {
		discard;
	}
	vec4 receiver = pool_receiver(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 local = ground_light_local(receiver);
	float r = length(local.xz);
	float height = (1.0 - smoothstep(0.35, 1.1, local.y))
		* smoothstep(-1.95, -0.75, local.y);
	if (r >= 1.0 || height <= 0.0) {
		discard;
	}
	float fall = pow(1.0 - r, 1.6);
	float vis = sight_vis(pool_world(receiver.xyz, VIEW_MATRIX).xz);
	ALBEDO = vec3(1.0, 0.74, 0.42) * fall * height * on * (0.3 + 0.2 * wetness) * mix(0.15, 1.0, vis);
	ALPHA = 1.0;
}
