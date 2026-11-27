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

void fragment() {
	vec2 px = width / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	float dc = lin_depth(uv, INV_PROJECTION_MATRIX);
	float dl = lin_depth(uv - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float dr = lin_depth(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float dd = lin_depth(uv - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float du = lin_depth(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float lap = max(dl + dr - 2.0 * dc, dd + du - 2.0 * dc) / dc;
	float e_depth = smoothstep(depth_threshold, depth_threshold * 2.0, lap);

	vec3 nc = view_normal(uv);
	vec3 nr = view_normal(uv + vec2(px.x, 0.0));
	vec3 nu = view_normal(uv + vec2(0.0, px.y));
	float crease = 1.0 - min(dot(nc, nr), dot(nc, nu));
	float flat_side = step(abs(max(dr, du) - dc) / dc, depth_threshold * 4.0);
	float e_normal = smoothstep(normal_threshold, normal_threshold + 0.15, crease) * flat_side;

	float fade = 1.0 - smoothstep(fade_start, fade_end, dc);
	float e = max(e_depth, e_normal) * fade * strength;
	if (e < 0.01) {
		discard;
	}
	vec3 scene = textureLod(screen_tex, uv, 0.0).rgb;
	ALBEDO = mix(line_color, scene * 0.3, tint);
	ALPHA = e;
}
