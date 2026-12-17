shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled, depth_draw_never;

uniform vec3 color : source_color = vec3(1.0);
uniform float thickness = 0.0013;
uniform float px_width = 0.0;
uniform float opacity = 0.55;
uniform float push = 0.3;
uniform float min_px = 2.0;
uniform float full_px = 24.0;
instance uniform float outline_a : instance_index(0) = 1.0;
instance uniform vec4 entry_plane : instance_index(1) = vec4(0.0, 0.0, 0.0, 1.0);
varying float entry_distance;
varying float size_fade;

void vertex() {
	entry_distance = dot(entry_plane, vec4(VERTEX, 1.0));
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz += normalize(vp.xyz) * push;
	vec4 clip = PROJECTION_MATRIX * vp;
	float body_px = abs(PROJECTION_MATRIX[1][1]) / max(abs(clip.w), 1e-4) * VIEWPORT_SIZE.y * 0.5;
	float k = clamp(body_px / full_px, 0.0, 1.0);
	size_fade = mix(0.55, 1.0, smoothstep(0.0, 1.0, k));
	vec3 vn = normalize(mat3(MODELVIEW_MATRIX) * TANGENT);
	vec2 d = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float len = length(d);
	d = len > 1e-6 ? d / len : vec2(0.0);
	d.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	float w_px = max(px_width * k, min(min_px, px_width));
	float t = max(thickness * k, w_px / VIEWPORT_SIZE.y);
	clip.xy += d * t * (0.3 + 0.7 * outline_a) * 2.0 * clip.w;
	POSITION = clip;
}

void fragment() {
	if (entry_distance < 0.0) {
		discard;
	}
	ALBEDO = color;
	ALPHA = opacity * outline_a * size_fade;
}
