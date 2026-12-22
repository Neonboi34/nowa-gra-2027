shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled, ambient_light_disabled;

#include "res://shaders/sight_inc.gdshaderinc"

const int N = 40;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float now = 0.0;
uniform vec3 wind = vec3(0.0);
uniform vec3 ambient = vec3(0.45);
uniform vec4 motion[N];
uniform vec4 shape[N];
uniform vec4 look[N];
uniform vec4 end_col[N];

varying vec4 v_col;
varying vec3 v_world;
varying vec2 v_uv;
varying float v_emit;
varying float v_ink;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	vec3 diag = vec3(MODEL_MATRIX[0][0], MODEL_MATRIX[1][1], MODEL_MATRIX[2][2]);
	int id = clamp(int(diag.x + 0.5) - 1, 0, N - 1);
	float seed = hash11(dot(INSTANCE_CUSTOM.xyz, vec3(17.31, 5.77, 29.13)) + INSTANCE_CUSTOM.w * 7.13);
	float life = look[id].w * (0.75 + 0.5 * seed);
	float t = now - INSTANCE_CUSTOM.w;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 off = vec3(0.0);
	v_col = vec4(0.0);
	v_world = origin;
	v_uv = UV;
	v_emit = 0.0;
	v_ink = 0.0;
	if (t >= 0.0 && t < life) {
		float age = t / life;
		float drag = max(motion[id].y, 0.05);
		float e = (1.0 - exp(-drag * t)) / drag;
		vec3 drift = wind * motion[id].z + vec3(0.0, motion[id].x / drag, 0.0);
		vec3 move = INSTANCE_CUSTOM.xyz * e + drift * (t - e);
		vec3 right = vec3(VIEW_MATRIX[0][0], VIEW_MATRIX[1][0], VIEW_MATRIX[2][0]);
		vec3 up = vec3(VIEW_MATRIX[0][1], VIEW_MATRIX[1][1], VIEW_MATRIX[2][1]);
		vec3 back = vec3(VIEW_MATRIX[0][2], VIEW_MATRIX[1][2], VIEW_MATRIX[2][2]);
		float grow = 1.0 - (1.0 - age) * (1.0 - age);
		float size = mix(shape[id].x, shape[id].y, grow) * diag.y * (0.7 + 0.6 * hash11(seed * 91.7));
		vec3 corner;
		if (motion[id].w > 0.0) {
			vec3 vel = INSTANCE_CUSTOM.xyz * exp(-drag * t) + drift * (1.0 - exp(-drag * t));
			vec3 axis = vel - back * dot(vel, back);
			float speed = length(axis);
			axis = speed > 0.001 ? axis / speed : up;
			vec3 side = normalize(cross(back, axis));
			corner = side * VERTEX.x * size + axis * VERTEX.y * (size * 2.0 + speed * motion[id].w);
		} else {
			float a = seed * 6.2832 * step(0.001, look[id].z) + (seed - 0.5) * look[id].z * t * 2.0;
			vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
			corner = (right * q.x + up * q.y) * size;
		}
		float floor_y = -(diag.z - 1.0);
		if (move.y < floor_y + size * 0.18) {
			if (motion[id].x < -4.0) {
				size = 0.0;
				corner = vec3(0.0);
			}
			move.y = floor_y + size * 0.18;
		}
		off = move + corner;
		float fade_in = look[id].y > 0.0 ? smoothstep(0.0, look[id].y, age) : 1.0;
		float fade = fade_in * (1.0 - smoothstep(0.45, 1.0, age));
		float mixk = smoothstep(0.0, 0.7, age);
		v_col = vec4(mix(COLOR.rgb, end_col[id].rgb, mixk * end_col[id].a), COLOR.a * fade);
		float tiles = max(shape[id].w, 1.0);
		float tile = shape[id].z + floor(hash11(seed * 53.9) * tiles * 0.999);
		vec2 uv = UV;
		if (hash11(seed * 11.3) > 0.5 && motion[id].w <= 0.0) {
			uv.x = 1.0 - uv.x;
		}
		v_uv = (vec2(mod(tile, 4.0), floor(tile / 4.0)) + clamp(uv, 0.02, 0.98)) * 0.25;
		v_emit = look[id].x * (1.0 - 0.6 * age);
		v_ink = end_col[id].a < 0.5 && look[id].x < 0.5 ? 0.35 : 0.0;
		v_world = origin + off;
		NORMAL = normalize(vec3(0.0, 0.8, 0.0) + back * 0.5 + (right * VERTEX.x + up * VERTEX.y)) * diag;
	}
	VERTEX = off / diag;
}

void fragment() {
	vec4 tex = texture(atlas, v_uv);
	float alpha = tex.a * v_col.a;
	if (alpha < 0.008) {
		discard;
	}
	float scene_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	float soft = clamp((VERTEX.z - v.z / v.w) / 0.35, 0.0, 1.0);
	float vis = sight_vis(v_world.xz);
	vec3 c = v_col.rgb * mix(0.74, 1.08, smoothstep(0.4, 0.62, tex.r)) * (1.0 - v_ink * tex.g);
	ALBEDO = c * (1.0 - clamp(v_emit, 0.0, 1.0));
	EMISSION = c * v_emit * 2.2 + c * ambient * (1.0 - clamp(v_emit, 0.0, 1.0)) * 0.55;
	ALPHA = alpha * soft * mix(0.25, 1.0, vis);
}
