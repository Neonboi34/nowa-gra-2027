shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform float width = 1.0;
uniform float depth_threshold = 0.012;
uniform float normal_threshold = 0.45;
uniform vec3 line_color : source_color = vec3(0.04, 0.03, 0.05);
uniform float tint = 0.45;
uniform float strength = 0.85;
uniform float fade_start = 250.0;
uniform float fade_end = 600.0;
uniform float dist_weight = 0.0;
uniform float wobble = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 view_normal(vec2 uv) {
	return normalize(textureLod(normal_tex, uv, 0.0).xyz * 2.0 - 1.0);
}

bool is_grass(vec2 uv) {
	return textureLod(normal_tex, uv, 0.0).a < 0.012 && textureLod(depth_tex, uv, 0.0).r > 0.0001;
}

float lin_depth_soft(vec2 uv, float fallback, mat4 inv_proj) {
	return is_grass(uv) ? fallback : lin_depth(uv, inv_proj);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (wobble > 0.0) {
		vec2 sp = uv * VIEWPORT_SIZE;
		vec2 off = vec2(vnoise(sp / 7.0), vnoise(sp / 7.0 + 31.0)) - 0.5;
		uv += off * wobble / VIEWPORT_SIZE;
	}
	if (is_grass(uv)) {
		discard;
	}
	float dc = lin_depth(uv, INV_PROJECTION_MATRIX);
	float wmul = dist_weight > 0.0 ? mix(1.0 + dist_weight, 1.0 - dist_weight * 0.45, smoothstep(8.0, 90.0, dc)) : 1.0;
	vec2 px = width * wmul / VIEWPORT_SIZE;
	float dl = lin_depth_soft(uv - vec2(px.x, 0.0), dc, INV_PROJECTION_MATRIX);
	float dr = lin_depth_soft(uv + vec2(px.x, 0.0), dc, INV_PROJECTION_MATRIX);
	float dd = lin_depth_soft(uv - vec2(0.0, px.y), dc, INV_PROJECTION_MATRIX);
	float du = lin_depth_soft(uv + vec2(0.0, px.y), dc, INV_PROJECTION_MATRIX);
	float lap = max(dl + dr - 2.0 * dc, dd + du - 2.0 * dc) / dc;
	float e_depth = smoothstep(depth_threshold, depth_threshold * 2.0, lap);

	vec3 nc = view_normal(uv);
	vec3 nr = is_grass(uv + vec2(px.x, 0.0)) ? nc : view_normal(uv + vec2(px.x, 0.0));
	vec3 nu = is_grass(uv + vec2(0.0, px.y)) ? nc : view_normal(uv + vec2(0.0, px.y));
	float crease = 1.0 - min(dot(nc, nr), dot(nc, nu));
	float flat_side = step(abs(max(dr, du) - dc) / dc, depth_threshold * 4.0);
	float e_normal = smoothstep(normal_threshold, normal_threshold + 0.15, crease) * flat_side;

	float fade = 1.0 - smoothstep(fade_start, fade_end, dc);
	float e = max(e_depth, e_normal * 0.8) * fade * strength;
	if (e < 0.01) {
		discard;
	}
	vec3 scene = textureLod(screen_tex, uv, 0.0).rgb;
	ALBEDO = mix(line_color, scene * 0.3, tint);
	ALPHA = e;
}
