shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/egg_inc.gdshaderinc"
#include "res://shaders/plant_bend.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tex_scale = 0.45;
uniform bool bend_bush = false;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (bend_bush) {
		float height = wpos.y - MODEL_MATRIX[3].y + 0.85 * length(MODEL_MATRIX[1].xyz);
		vec3 bend = plant_bend(wpos, height, 0.84);
		if (bend.y < 0.0) {
			VERTEX += inverse(mat3(MODEL_MATRIX)) * bend;
			wpos += bend;
		}
	}
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	egg_cut(wpos, FRAGCOORD.xy);
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = wpos * tex_scale;
	float n = texture(tex, p.yz).r * w.x + texture(tex, p.xz).r * w.y + texture(tex, p.xy).r * w.z;
	ALBEDO = COLOR.rgb * n;
	ROUGHNESS = 1.0;
}
