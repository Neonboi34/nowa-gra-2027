shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://shaders/sight_inc.gdshaderinc"

global uniform float night;
global uniform float wetness;

uniform float strength = 0.95;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float k = COLOR.a;
	if (COLOR.r > 0.5) {
		k = COLOR.a * (1.0 - smoothstep(0.0, 1.0, length(UV)));
	}
	k = pow(clamp(k, 0.0, 1.0), 0.85);
	float a = k * strength * (1.0 - 0.3 * night) * (1.0 + 0.25 * wetness);
	a *= mix(0.2, 1.0, sight_vis(wpos.xz));
	ALBEDO = vec3(0.025, 0.022, 0.035);
	ALPHA = clamp(a, 0.0, 0.85);
}
