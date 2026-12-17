shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled, depth_draw_never;

uniform vec3 color : source_color = vec3(0.06, 0.05, 0.07);
uniform float shade = 0.32;
uniform float tinted = 0.75;
uniform float opacity = 1.0;
uniform float px_width = 2.0;
uniform float push = 0.15;
uniform float min_px = 1.0;
uniform float full_px = 24.0;
instance uniform vec4 entry_plane : instance_index(1) = vec4(0.0, 0.0, 0.0, 1.0);
varying float entry_distance;

void vertex() {
	entry_distance = dot(entry_plane, vec4(VERTEX, 1.0));
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz += normalize(vp.xyz) * push;
	vec4 clip = PROJECTION_MATRIX * vp;
	float body_px = abs(PROJECTION_MATRIX[1][1]) / max(abs(clip.w), 1e-4) * VIEWPORT_SIZE.y * 0.5;
	float k = clamp(body_px / full_px, 0.0, 1.0);
	float w_px = max(px_width * k, min(min_px, px_width));
	vec3 vn = normalize(mat3(MODELVIEW_MATRIX) * TANGENT);
	vec2 d = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float len = length(d);
	d = len > 1e-6 ? d / len : vec2(0.0);
	d.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	clip.xy += d * w_px * 2.0 / VIEWPORT_SIZE.y * clip.w;
	POSITION = clip;
}

void fragment() {
	if (entry_distance < 0.0) {
		discard;
	}
	vec3 low = COLOR.rgb / 12.92;
	vec3 high = pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4));
	vec3 own = OUTPUT_IS_SRGB ? COLOR.rgb : mix(low, high, step(vec3(0.04045), COLOR.rgb));
	ALBEDO = mix(color, own * shade, tinted);
	ALPHA = opacity;
}
