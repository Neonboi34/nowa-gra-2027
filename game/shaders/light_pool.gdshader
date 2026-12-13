shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/sight_inc.gdshaderinc"

global uniform float night;
global uniform float wetness;

varying vec2 wxz;

void vertex() {
	wxz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float fall = pow(clamp(1.0 - r, 0.0, 1.0), 1.6);
	float on = smoothstep(0.25, 0.6, night);
	if (on < 0.004 || r >= 1.0) {
		discard;
	}
	ALBEDO = vec3(1.0, 0.74, 0.42) * fall * on * (0.3 + 0.2 * wetness) * mix(0.15, 1.0, sight_vis(wxz));
}
