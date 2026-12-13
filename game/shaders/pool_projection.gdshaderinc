#include "res://shaders/sight_inc.gdshaderinc"

uniform sampler2D pool_depth : hint_depth_texture, filter_nearest, repeat_disable;

vec4 pool_receiver(vec2 uv, mat4 inv_projection) {
	float depth = textureLod(pool_depth, uv, 0.0).r;
	if (depth <= 0.0) {
		discard;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	vec4 p = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return p / p.w;
}

vec3 pool_world(vec3 receiver, mat4 view) {
	return transpose(mat3(view)) * (receiver - view[3].xyz);
}
