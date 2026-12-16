shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://shaders/cloud.gdshaderinc"

global uniform float night;
global uniform float rain;

uniform float visibility = 0.0;
uniform vec2 hole = vec2(0.0);
uniform float hole_r = 60.0;
uniform vec2 centre = vec2(0.0);
uniform vec2 sun_xz = vec2(0.5, 0.5);
uniform float reach = 1700.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = wpos.xz;
	float d = cloud_density(xz);
	float edge = 1.0 - smoothstep(reach * 0.6, reach, distance(xz, centre));
	float clear = smoothstep(hole_r * 0.6, hole_r * 1.3, distance(xz, hole));
	float a = d * visibility * edge * clear;
	if (a < 0.01) {
		discard;
	}
	float toward = cloud_density(xz + sun_xz * 70.0);
	float thick = clamp((cloud_field(xz) - mix(0.78, 0.3, clamp(cloud_cover, 0.0, 1.0))) / 0.35, 0.0, 1.0);
	float puff = cloud_vnoise((xz - cloud_offset) * 0.045);
	float lit = clamp(0.72 + (d - toward) * 0.5 + thick * 0.25 + (puff - 0.5) * 0.25, 0.35, 1.2);
	vec3 col = mix(vec3(0.58, 0.63, 0.72), vec3(1.0, 0.99, 0.96), clamp(lit - 0.3, 0.0, 1.0));
	col *= 1.0 - 0.45 * clamp(rain, 0.0, 1.0);
	col = mix(col, vec3(0.05, 0.06, 0.1), night * 0.9);
	ALBEDO = col;
	ALPHA = clamp(a * (0.55 + 0.6 * thick), 0.0, 0.92);
}
