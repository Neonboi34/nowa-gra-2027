shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

#include "res://shaders/cloud.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float strength = 0.25;
uniform float base_h = 240.0;
uniform vec2 slant = vec2(0.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (d <= 0.00001 || strength <= 0.001) {
		discard;
	}
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 vp = v.xyz / v.w;
	vec3 wp = transpose(mat3(VIEW_MATRIX)) * (vp - VIEW_MATRIX[3].xyz);
	float c = cloud_density(wp.xz - slant * max(base_h - wp.y, 0.0));
	ALBEDO = vec3(1.0 - strength * c);
	ALPHA = 1.0;
}
