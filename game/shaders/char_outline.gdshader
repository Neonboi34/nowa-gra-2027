shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled, depth_draw_never;

uniform vec3 color : source_color = vec3(1.0);
uniform float thickness = 0.0013;
uniform float px_width = 0.0;
uniform float opacity = 0.55;
uniform float push = 0.3;
instance uniform float outline_a : instance_index(0) = 1.0;
instance uniform vec4 entry_plane : instance_index(1) = vec4(0.0, 0.0, 0.0, 1.0);
varying float entry_distance;

void vertex() {
	entry_distance = dot(entry_plane, vec4(VERTEX, 1.0));
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vp.xyz += normalize(vp.xyz) * push;
	vec4 clip = PROJECTION_MATRIX * vp;
	vec3 vn = normalize(mat3(MODELVIEW_MATRIX) * TANGENT);
	vec2 d = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float len = length(d);
	d = len > 1e-6 ? d / len : vec2(0.0);
	d.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	float t = max(thickness, px_width / VIEWPORT_SIZE.y);
	clip.xy += d * t * (0.3 + 0.7 * outline_a) * 2.0 * clip.w;
	POSITION = clip;
}

void fragment() {
	if (entry_distance < 0.0) {
		discard;
	}
	ALBEDO = color;
	ALPHA = opacity * outline_a;
}
