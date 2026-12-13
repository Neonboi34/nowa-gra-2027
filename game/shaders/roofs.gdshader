shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/egg_inc.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	egg_cut(wpos, FRAGCOORD.xy);
	ALBEDO = COLOR.rgb * texture(tex, UV).rgb;
	ROUGHNESS = 1.0;
}
