global uniform sampler2D los_mask : filter_linear, repeat_disable;
global uniform vec4 los_rect;

const float SIGHT_FLAT = 0.6;
const float SIGHT_LEVEL = 0.08;
const vec3 SIGHT_FOG = vec3(0.179, 0.179, 0.187);

float sight_vis(vec2 w) {
	if (los_rect.w < 0.5) {
		return 1.0;
	}
	vec2 uv = (w - los_rect.xy) / los_rect.z;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return textureLod(los_mask, uv, 0.0).r;
}

vec3 sight_grey(vec3 c, float nt) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return vec3(mix(l, SIGHT_LEVEL * (1.0 - 0.8 * nt), SIGHT_FLAT));
}

vec3 sight_dim(vec3 c, float vis, float nt) {
	vec3 g = mix(sight_grey(c, nt), SIGHT_FOG * (1.0 - 0.8 * nt), 0.3);
	return mix(g, c, vis);
}
