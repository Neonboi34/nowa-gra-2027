shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/plant_bend.gdshaderinc"
#include "res://shaders/wind.gdshaderinc"

uniform float step_rate = 7.0;
uniform vec3 stem_col = vec3(0.3, 0.44, 0.19);
uniform float sway = 0.1;
uniform float base_dark = 0.68;
uniform float tip_light = 1.4;

global uniform float wetness;

const vec3 PAL[16] = vec3[16](
	vec3(0.9, 0.9, 0.84), vec3(0.9, 0.78, 0.2), vec3(0.35, 0.45, 0.9), vec3(0.82, 0.18, 0.15),
	vec3(0.72, 0.5, 0.8), vec3(0.92, 0.55, 0.22), vec3(0.95, 0.85, 0.4), vec3(0.85, 0.45, 0.6),
	vec3(0.85, 0.85, 0.8), vec3(0.5, 0.38, 0.24), vec3(0.28, 0.08, 0.14), vec3(0.62, 0.3, 0.7),
	vec3(0.88, 0.6, 0.7), vec3(0.95, 0.8, 0.1), vec3(0.95, 0.95, 0.9), vec3(0.1, 0.19, 0.15)
);

varying float vh;
varying float vtint;
varying float vpal;
varying float vbright;
varying float rigid;

void vertex() {
	vh = UV.x;
	vtint = UV.y;
	vbright = INSTANCE_CUSTOM.z;
	rigid = float(INSTANCE_CUSTOM.w < -0.5);
	vpal = UV2.y < 0.0 ? INSTANCE_CUSTOM.w : UV2.y;
	if (abs(UV2.x - INSTANCE_CUSTOM.x) > 0.5) {
		VERTEX = vec3(0.0);
	} else if (rigid < 0.5) {
		VERTEX.x += INSTANCE_CUSTOM.y * vh * 0.3;
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float tq = floor(TIME * step_rate) / step_rate;
		float push_w = wind_push(wp.xz);
		float wob = sin(tq * 1.7 + dot(wp.xz, vec2(0.37, 0.29)));
		float amp = (0.22 + 1.8 * push_w + 0.5 * push_w * wob) * sway * vh * vh;
		vec3 off = vec3(wind_dir.x, 0.0, wind_dir.y) * amp;
		vec3 bend = plant_bend(wp, wp.y - MODEL_MATRIX[3].y, 0.94);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * (off + bend);
	}
}

void fragment() {
	vec3 base;
	float g;
	if (vtint > 1.5) {
		base = PAL[clamp(int(vpal + 0.5), 0, 15)];
		g = mix(0.85, 1.1, smoothstep(0.0, 1.0, vh));
	} else {
		base = mix(stem_col, COLOR.rgb, vtint);
		g = mix(base_dark, tip_light, smoothstep(0.0, 1.0, vh));
	}
	vec3 col = base * g * vbright;
	if (rigid > 0.5) {
		col = COLOR.rgb * mix(0.7, 1.05, clamp(vh * 2.0, 0.0, 1.0));
	}
	ALBEDO = col * (1.0 - 0.2 * clamp(wetness, 0.0, 1.0));
	ROUGHNESS = rigid > 0.5 ? 1.0 : 0.0;
	SPECULAR = 0.05;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = normalize(mix(up, NORMAL, clamp(max(COLOR.a, rigid), 0.0, 1.0)));
}
