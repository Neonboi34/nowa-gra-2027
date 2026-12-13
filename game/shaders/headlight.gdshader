shader_type spatial;
render_mode blend_add, unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/ground_light_inc.gdshaderinc"

global uniform float night;
global uniform float rain;
instance uniform vec4 hgt = vec4(0.0);
instance uniform float h0 = 0.0;

instance uniform vec2 beam_size = vec2(1.0);

void vertex() {
	mat4 to_local = transpose(inverse(MODELVIEW_MATRIX));
	receiver_x = to_local[0];
	receiver_y = to_local[1];
	receiver_z = to_local[2];
}

void fragment() {
	vec4 receiver = pool_receiver(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 local = ground_light_local(receiver);
	float along = 0.5 - local.z / beam_size.y;
	float x = abs(local.x / beam_size.x);
	if (along <= 0.0 || along >= 1.0 || x >= 0.5) {
		discard;
	}
	float t = along * 4.0;
	float a = h0;
	float b = hgt.x;
	if (t > 3.0) { a = hgt.z; b = hgt.w; t -= 3.0; }
	else if (t > 2.0) { a = hgt.y; b = hgt.z; t -= 2.0; }
	else if (t > 1.0) { a = hgt.x; b = hgt.y; t -= 1.0; }
	float dy = local.y - mix(a, b, t);
	float height = (1.0 - smoothstep(0.35, 1.1, dy)) * smoothstep(-2.0, -0.65, dy);
	float half_w = mix(0.2, 0.5, along);
	float side = 1.0 - smoothstep(half_w * 0.45, half_w, x);
	float fall = smoothstep(0.0, 0.25, along) * pow(1.0 - along, 1.6);
	float on = smoothstep(0.2, 0.55, max(night, rain * 0.5));
	float vis = sight_vis(pool_world(receiver.xyz, VIEW_MATRIX).xz);
	ALBEDO = vec3(1.0, 0.93, 0.8) * side * fall * on * height * 0.28 * mix(0.15, 1.0, vis);
	ALPHA = 1.0;
}
