shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/egg_inc.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tex_scale = 0.8;

varying vec3 wpos;
varying float front;
varying vec3 wnrm;

void vertex() {
	front = near_weight(MODEL_MATRIX[3].xyz);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	if (!IN_SHADOW_PASS) {
		near_cut(wpos, FRAGCOORD.xy, front);
	}
	vec3 w = abs(wnrm);
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = wpos * tex_scale * vec3(1.0, -1.0, 1.0);
	ALBEDO = COLOR.rgb * (texture(tex, p.xy).rgb * w.z + texture(tex, p.xz).rgb * w.y + texture(tex, p.zy * vec2(-1.0, 1.0)).rgb * w.x);
	ROUGHNESS = 1.0;
}
