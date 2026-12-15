shader_type spatial;
render_mode cull_disabled;

global uniform sampler2D plant_discs : filter_nearest, repeat_disable;
global uniform int plant_disc_count;
global uniform vec4 plant_disc_bounds;
global uniform sampler2D grass_trail : filter_nearest, repeat_disable;
global uniform vec4 grass_focus;
global uniform float grass_clock;
global uniform int nature_season;
global uniform float wetness;

const float TRAIL_CELL = 0.625;
const float TRAIL_SIDE = 256.0;

uniform vec3 straw = vec3(0.62, 0.55, 0.26);
uniform vec3 tip_warm = vec3(0.1, 0.1, 0.0);
uniform float glow = 0.9;
uniform float sway_scale = 1.0;
uniform float bend_scale = 1.0;

varying float v_h;
varying float v_tone;
varying float v_across;
varying float v_tall;

vec2 trail_push(vec2 p) {
	vec2 q = p / TRAIL_CELL - 0.5;
	vec2 base = floor(q);
	vec2 f = q - base;
	vec2 acc = vec2(0.0);
	for (int j = 0; j < 4; j++) {
		vec2 o = vec2(float(j % 2), float(j / 2));
		vec2 t = mod(base + o, TRAIL_SIDE);
		vec4 s = texelFetch(grass_trail, ivec2(t), 0);
		float age = grass_clock - s.r;
		if (age >= 0.0 && age < s.a) {
			float u = clamp(age / s.a, 0.0, 1.0);
			float rec = exp(-3.0 * u) * (0.82 + 0.18 * cos(16.0 * u));
			vec2 w2 = mix(vec2(1.0) - f, f, o);
			acc += s.gb * rec * w2.x * w2.y;
		}
	}
	return acc;
}

vec2 live_push(vec2 p) {
	if (plant_disc_count == 0 ||
		any(lessThan(p, plant_disc_bounds.xy)) ||
		any(greaterThan(p, plant_disc_bounds.zw))) {
		return vec2(0.0);
	}
	float pressure = 0.0;
	vec2 away = vec2(0.0);
	for (int i = 0; i < plant_disc_count; i++) {
		vec4 disc = texelFetch(plant_discs, ivec2(i, 0), 0);
		vec2 offset = p - disc.xy;
		float dist_sq = dot(offset, offset);
		if (dist_sq < disc.z * disc.z) {
			float dist = sqrt(dist_sq);
			float amount = disc.w * (1.0 - smoothstep(max(disc.z - 0.75, disc.z * 0.35), disc.z, dist));
			if (amount > pressure) {
				pressure = amount;
				away = offset / max(dist, 0.12);
			}
		}
	}
	return away * pressure;
}

void vertex() {
	v_h = UV.y;
	v_across = UV.x * 2.0 - 1.0;
	v_tone = UV2.x;
	v_tall = INSTANCE_CUSTOM.w;
	float rank = INSTANCE_CUSTOM.x;
	float phase = INSTANCE_CUSTOM.y;
	float lean = INSTANCE_CUSTOM.z;
	vec3 root = MODEL_MATRIX[3].xyz;
	if (grass_focus.w < 1.0) {
		VERTEX = vec3(0.0);
	} else {
		float dist = distance(root.xz, grass_focus.xy);
		float k = 1.0 - smoothstep(grass_focus.z, grass_focus.w, dist);
		float s = clamp((k - rank) * 14.0, 0.0, 1.0);
		float season_h = nature_season == 3 ? 0.6 : (nature_season == 2 ? 0.88 : 1.0);
		VERTEX.y *= s * season_h;
		VERTEX.xz *= (1.0 + (1.0 - k) * 1.25) * s;
		VERTEX.x += lean * v_h * v_h * 0.3;
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float hv = max(wp.y - root.y, 0.0);
		float hw = v_h * v_h;
		vec2 wd = vec2(0.83, 0.56);
		float tr = dot(wp.xz, wd);
		float g1 = sin(tr * 0.05 - TIME * 0.7);
		float g2 = sin(tr * 0.13 - TIME * 1.35 + dot(wp.xz, vec2(-wd.y, wd.x)) * 0.07);
		float gust = 0.5 + 0.5 * g1;
		float amp = (0.07 + 0.22 * gust * gust + 0.05 * g2) * (v_tall > 1.5 ? 0.55 : 1.0) * sway_scale;
		float flutter = sin(TIME * 3.1 + phase * 6.2832 + wp.x * 0.9) * 0.05 * (0.4 + gust);
		vec2 sway = wd * amp + vec2(-wd.y, wd.x) * flutter;
		vec2 push = live_push(wp.xz) + trail_push(wp.xz);
		float pl = length(push);
		if (pl > 1.0) {
			push /= pl;
			pl = 1.0;
		}
		pl *= bend_scale;
		vec3 off = vec3(sway.x * hv * hw, 0.0, sway.y * hv * hw);
		off.xz += push * hv * v_h * 1.15 * bend_scale;
		off.y -= hv * pl * v_h * 0.55;
		mat3 m = mat3(MODEL_MATRIX);
		VERTEX += vec3(dot(m[0], off) / dot(m[0], m[0]), dot(m[1], off) / dot(m[1], m[1]), dot(m[2], off) / dot(m[2], m[2]));
	}
}

void fragment() {
	float h = clamp(v_h, 0.0, 1.0);
	vec3 tip = COLOR.rgb * (0.92 + 0.16 * v_tone);
	if (nature_season == 0) {
		tip *= vec3(1.0, 1.1, 0.92);
	} else if (nature_season == 2) {
		tip = mix(tip, tip * vec3(1.3, 0.9, 0.65), 0.7);
	} else if (nature_season == 3) {
		tip = mix(tip, vec3(0.3, 0.29, 0.2), 0.7);
	}
	vec3 root = tip * vec3(0.38, 0.5, 0.3);
	vec3 col = mix(root, tip, smoothstep(0.0, 0.85, h));
	float dry = COLOR.a * mix(0.3, 1.0, h);
	col = mix(col, straw * (0.75 + 0.5 * v_tone), dry);
	col += tip_warm * smoothstep(0.6, 1.0, h);
	col *= 1.0 - 0.18 * abs(v_across);
	ALBEDO = col * (1.0 - 0.2 * clamp(wetness, 0.0, 1.0));
	ROUGHNESS = 0.0;
	SPECULAR = 0.0;
	AO = mix(0.3, 1.0, smoothstep(0.0, 0.55, h));
	AO_LIGHT_AFFECT = 0.6;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp(ndl * 0.6 + 0.4, 0.0, 1.0);
	float back = pow(clamp(-dot(LIGHT, VIEW), 0.0, 1.0), 2.5);
	float tip_k = v_h * v_h;
	float through = (0.16 + 0.84 * back) * tip_k * glow;
	vec3 lit = ATTENUATION * LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += lit * (wrap + through * 0.9);
	SPECULAR_LIGHT += lit * through * vec3(0.32, 0.3, 0.06);
}
