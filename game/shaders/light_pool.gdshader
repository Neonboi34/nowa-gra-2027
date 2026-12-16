shader_type spatial;
render_mode blend_add, unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/ground_light_inc.gdshaderinc"
#include "res://shaders/lamp_state_inc.gdshaderinc"

global uniform float night;
global uniform float wetness;

varying vec4 lamp_tint;

void vertex() {
	lamp_tint = COLOR;
	mat4 to_local = transpose(inverse(MODELVIEW_MATRIX));
	receiver_x = to_local[0];
	receiver_y = to_local[1];
	receiver_z = to_local[2];
}

void fragment() {
	float on = lamp_bright(night, lamp_tint);
	float warm = lamp_warm(night, lamp_tint);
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
	float fall = pow(1.0 - r, 2.1);
	float vis = sight_vis(pool_world(receiver.xyz, VIEW_MATRIX).xz);
	vec3 pool_col = mix(vec3(0.95, 0.38, 0.34), vec3(1.0, 0.62, 0.28), warm);
	ALBEDO = pool_col * fall * height * on * (0.34 + 0.2 * wetness) * mix(0.15, 1.0, vis);
	ALPHA = 1.0;
}
