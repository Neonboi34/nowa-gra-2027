shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform float width = 1.0;
uniform float depth_threshold = 0.012;
uniform float normal_threshold = 0.45;
uniform vec3 line_color : source_color = vec3(0.04, 0.03, 0.05);
uniform float tint = 0.45;
uniform float strength = 0.85;
uniform float fade_start = 250.0;
uniform float fade_end = 600.0;
uniform float dist_weight = 0.0;
uniform float wobble = 0.0;
uniform float edges = 1.0;
uniform float ring_ink = 0.0;
uniform float ring_w = 0.0;
uniform float ring_min = 2.0;
uniform float ring_full_px = 24.0;
uniform float ring_alpha = 0.88;
uniform vec3 ring_color : source_color = vec3(1.0);
uniform vec4 ring_rects[4];
uniform int ring_count = 0;

const float RING_MARK = 0.4314;
const float RING_TOL = 0.007;
const float RING_BIAS = 0.4;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 view_normal(vec2 uv) {
	return normalize(textureLod(normal_tex, uv, 0.0).xyz * 2.0 - 1.0);
}

bool is_grass(vec2 uv) {
	return textureLod(normal_tex, uv, 0.0).a < 0.012 && textureLod(depth_tex, uv, 0.0).r > 0.0001;
}

bool is_mark(vec2 uv) {
	return abs(textureLod(normal_tex, uv, 0.0).a - RING_MARK) < RING_TOL;
}

float ring_cover(vec2 uv, float r, vec2 texel, int dirs) {
	for (int i = 0; i < dirs; i++) {
		float a = 6.2831853 * (float(i) + 0.5 * mod(r, 2.0)) / float(dirs);
		if (is_mark(uv + vec2(cos(a), sin(a)) * r * texel)) {
			return 1.0;
		}
	}
	return 0.0;
}

float ring_value(vec2 uv, mat4 inv_proj, mat4 proj, vec2 vsize) {
	float rmax = ring_ink + ring_w;
	if (rmax <= 0.0 || is_mark(uv)) {
		return 0.0;
	}
	vec2 texel = 1.0 / vsize;
	vec2 hit = vec2(-1.0);
	for (int i = 0; i < 8 && hit.x < 0.0; i++) {
		float a = 0.7853982 * float(i);
		vec2 d = vec2(cos(a), sin(a));
		vec2 q1 = uv + d * rmax * texel;
		vec2 q2 = uv + d * rmax * 0.55 * texel;
		if (is_mark(q1)) {
			hit = q1;
		} else if (is_mark(q2)) {
			hit = q2;
		}
	}
	if (hit.x < 0.0) {
		return 0.0;
	}
	float dq = lin_depth(hit, inv_proj);
	if (lin_depth(uv, inv_proj) < dq - (is_grass(uv) ? 0.02 : RING_BIAS)) {
		return 0.0;
	}
	float body_px = abs(proj[1][1]) / max(dq, 0.01) * vsize.y * 0.5;
	float k = clamp(body_px / ring_full_px, 0.0, 1.0);
	float ink_w = max(ring_ink * k, min(1.0, ring_ink));
	float r = ink_w + max(ring_w * k, min(ring_min, ring_w));
	float cover = max(ring_cover(uv, r, texel, 16), max(ring_cover(uv, r * 0.8, texel, 12), ring_cover(uv, r * 0.5, texel, 8)));
	return cover * ring_alpha * mix(0.65, 1.0, k);
}

float lin_depth_soft(vec2 uv, float fallback, mat4 inv_proj) {
	return is_grass(uv) ? fallback : lin_depth(uv, inv_proj);
}

void fragment() {
	bool near_ring = false;
	for (int i = 0; i < 4; i++) {
		if (i < ring_count) {
			vec4 r = ring_rects[i];
			near_ring = near_ring || (SCREEN_UV.x > r.x && SCREEN_UV.y > r.y && SCREEN_UV.x < r.z && SCREEN_UV.y < r.w);
		}
	}
	float ring = near_ring ? ring_value(SCREEN_UV, INV_PROJECTION_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE) : 0.0;
	if (ring > 0.0) {
		ALBEDO = ring_color;
		ALPHA = ring;
	} else {
		if (edges < 0.5) {
			discard;
		}
		vec2 uv = SCREEN_UV;
		if (wobble > 0.0) {
			vec2 sp = uv * VIEWPORT_SIZE;
			vec2 off = vec2(vnoise(sp / 7.0), vnoise(sp / 7.0 + 31.0)) - 0.5;
			uv += off * wobble / VIEWPORT_SIZE;
		}
		if (is_grass(uv)) {
			discard;
		}
		float dc = lin_depth(uv, INV_PROJECTION_MATRIX);
		float wmul = dist_weight > 0.0 ? mix(1.0 + dist_weight, 1.0 - dist_weight * 0.45, smoothstep(8.0, 90.0, dc)) : 1.0;
		vec2 px = width * wmul / VIEWPORT_SIZE;
		float dl = lin_depth_soft(uv - vec2(px.x, 0.0), dc, INV_PROJECTION_MATRIX);
		float dr = lin_depth_soft(uv + vec2(px.x, 0.0), dc, INV_PROJECTION_MATRIX);
		float dd = lin_depth_soft(uv - vec2(0.0, px.y), dc, INV_PROJECTION_MATRIX);
		float du = lin_depth_soft(uv + vec2(0.0, px.y), dc, INV_PROJECTION_MATRIX);
		float lap = max(dl + dr - 2.0 * dc, dd + du - 2.0 * dc) / dc;
		float e_depth = smoothstep(depth_threshold, depth_threshold * 2.0, lap);

		vec3 nc = view_normal(uv);
		vec3 nr = is_grass(uv + vec2(px.x, 0.0)) ? nc : view_normal(uv + vec2(px.x, 0.0));
		vec3 nu = is_grass(uv + vec2(0.0, px.y)) ? nc : view_normal(uv + vec2(0.0, px.y));
		float crease = 1.0 - min(dot(nc, nr), dot(nc, nu));
		float flat_side = step(abs(max(dr, du) - dc) / dc, depth_threshold * 4.0);
		float e_normal = smoothstep(normal_threshold, normal_threshold + 0.15, crease) * flat_side;

		float fade = 1.0 - smoothstep(fade_start, fade_end, dc);
		float e = max(e_depth, e_normal * 0.8) * fade * strength;
		if (e < 0.01) {
			discard;
		}
		vec3 scene = textureLod(screen_tex, uv, 0.0).rgb;
		ALBEDO = mix(line_color, scene * 0.3, tint);
		ALPHA = e;
	}
}
