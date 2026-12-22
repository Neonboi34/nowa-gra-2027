shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/egg_inc.gdshaderinc"
#include "res://shaders/plant_bend.gdshaderinc"
#include "res://shaders/wind.gdshaderinc"

global uniform float night;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tex_scale = 0.45;
uniform float canopy_gain = 1.0;
uniform bool bend_bush = false;

varying vec3 wpos;
varying float front;
varying vec3 wnrm;
varying float lobe_tint;

void vertex() {
	front = near_weight(MODEL_MATRIX[3].xyz);
	float seed = dot(MODEL_MATRIX[3].xz, vec2(0.137, 0.091));
	lobe_tint = 1.0;
	if (UV.x > 0.5 && !bend_bush) {
		lobe_tint = canopy_gain + 0.07 * sin(seed + UV.x * 3.1);
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 troot = MODEL_MATRIX[3].xyz;
	float th = max(wpos.y - troot.y, 0.0);
	float tpush = wind_push(troot.xz);
	float tosc = 0.7 + 0.3 * sin(TIME * 1.1 + seed * 3.0);
	float tsw = (0.03 + 0.5 * tpush) * tosc * (th * th) * 0.01;
	vec3 toff = vec3(wind_dir.x, 0.0, wind_dir.y) * min(tsw, th * 0.35);
	toff.x += sin(TIME * 2.3 + seed * 5.0 + th * 0.4) * 0.012 * tpush * th;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * toff;
	wpos += toff;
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
	if (!IN_SHADOW_PASS) {
		near_cut(wpos, FRAGCOORD.xy, front);
	}
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = wpos * tex_scale;
	float n = texture(tex, p.yz).r * w.x + texture(tex, p.xz).r * w.y + texture(tex, p.xy).r * w.z;
	float near_k = 1.0 - smoothstep(40.0, 110.0, -VERTEX.z);
	vec3 pl = p * 4.3;
	float leaf = texture(tex, pl.yz).g * w.x + texture(tex, pl.xz).g * w.y + texture(tex, pl.xy).g * w.z;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	if (!bend_bush && near_k > 0.0 && leaf < (1.0 - smoothstep(0.0, 0.5, facing)) * 0.8 * near_k) {
		discard;
	}
	float up = smoothstep(-0.75, 0.85, wnrm.y);
	float light = bend_bush ? mix(0.71, 1.15, up) : mix(0.5, 1.0, up * up * (3.0 - 2.0 * up));
	light *= bend_bush ? 1.0 : mix(0.68, 1.0, smoothstep(0.0, 0.7, abs(dot(normalize(NORMAL), normalize(VIEW)))));
	float clump_break = bend_bush ? 1.0 : mix(1.0, 0.72 + 0.56 * leaf, near_k * 0.75);
	ALBEDO = COLOR.rgb * mix(1.0, n, 1.25) * light * lobe_tint * clump_break;
	EMISSION = ALBEDO * (bend_bush ? 0.0 : mix(0.05, 0.10, up) * (1.0 - night));
	ROUGHNESS = 1.0;
}
