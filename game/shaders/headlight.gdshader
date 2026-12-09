shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/sight_inc.gdshaderinc"

global uniform float night;
global uniform float rain;
instance uniform vec4 hgt = vec4(0.0);
instance uniform float h0 = 0.0;

varying vec2 wxz;

void vertex() {
	float t = clamp(1.0 - UV.y, 0.0, 1.0) * 4.0;
	float a = h0;
	float b = hgt.x;
	if (t > 3.0) { a = hgt.z; b = hgt.w; t -= 3.0; }
	else if (t > 2.0) { a = hgt.y; b = hgt.z; t -= 2.0; }
	else if (t > 1.0) { a = hgt.x; b = hgt.y; t -= 1.0; }
	VERTEX.y += mix(a, b, t);
	wxz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float along = clamp(1.0 - UV.y, 0.0, 1.0);
	float half_w = mix(0.2, 0.5, along);
	float x = abs(UV.x - 0.5);
	float side = 1.0 - smoothstep(half_w * 0.45, half_w, x);
	float fall = smoothstep(0.0, 0.25, along) * pow(1.0 - along, 1.6);
	float on = smoothstep(0.2, 0.55, max(night, rain * 0.5));
	ALBEDO = vec3(1.0, 0.93, 0.8) * side * fall * on * 0.28 * mix(0.15, 1.0, sight_vis(wxz));
}
