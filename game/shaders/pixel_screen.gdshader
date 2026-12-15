shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float block = 3.0;
uniform vec2 grid_offset = vec2(0.0);
uniform vec2 dither_phase = vec2(0.0);
uniform float levels = 24.0;
uniform float dither = 0.6;
uniform float vignette = 0.25;
uniform vec3 lift = vec3(0.0);
uniform vec3 gain = vec3(1.0);
uniform float gamma = 1.0;
uniform float green_sat = 1.0;
uniform float curve = 0.0;
uniform sampler2D char_tex : filter_nearest, repeat_disable;
uniform bool crisp = false;
uniform float tol = 0.06;

vec3 grade(vec3 c) {
	c = clamp(c * gain + lift * (1.0 - c), 0.0, 1.0);
	c = pow(c, vec3(1.0 / gamma));
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	float g = clamp((c.g - max(c.r, c.b)) * 5.0, 0.0, 1.0);
	c = mix(c, vec3(luma) + (c - vec3(luma)) * green_sat, g);
	return mix(c, c * c * (3.0 - 2.0 * c), curve);
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[idx]) + 0.5) / 16.0 - 0.5;
}

bool is_char(vec2 uv) {
	vec4 o = textureLod(char_tex, uv, 0.0);
	vec3 df = abs(o.rgb - textureLod(screen_tex, uv, 0.0).rgb);
	return o.a > 0.5 && max(df.r, max(df.g, df.b)) < tol;
}

vec2 pick(vec2 cell, vec2 texel) {
	vec2 centre = (cell + 0.5) * block;
	if (!crisp || !is_char(centre * texel)) {
		return centre;
	}
	vec2 offs[4] = vec2[](vec2(-0.45, -0.45), vec2(0.45, -0.45), vec2(-0.45, 0.45), vec2(0.45, 0.45));
	for (int i = 0; i < 4; i++) {
		vec2 p = centre + offs[i] * block;
		if (!is_char(p * texel)) {
			return p;
		}
	}
	return centre;
}

vec3 pixel_color(vec2 cell, vec2 texel) {
	vec2 centre = pick(cell, texel);
	vec3 c = grade(textureLod(screen_tex, centre * texel, 0.0).rgb);
	return floor(c * levels + 0.5 + bayer4(cell + dither_phase) * dither) / levels;
}

void fragment() {
	vec2 d = SCREEN_UV - 0.5;
	float v = 1.0 - vignette * smoothstep(0.25, 0.75, dot(d, d) * 2.0);
	bool direct = false;
	vec3 m = vec3(0.0);
	if (crisp) {
		m = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
		direct = is_char(SCREEN_UV);
	}
	if (direct) {
		vec3 g = floor(grade(m) * levels + 0.5) / levels;
		COLOR = vec4(clamp(g, 0.0, 1.0) * v, 1.0);
	} else {
		vec2 grid = (SCREEN_UV / SCREEN_PIXEL_SIZE + grid_offset) / block - 0.5;
		vec2 cell = floor(grid);
		vec2 blend = clamp((fract(grid) - 0.5) * block + 0.5, vec2(0.0), vec2(1.0));
		vec3 a = mix(pixel_color(cell, SCREEN_PIXEL_SIZE),
				pixel_color(cell + vec2(1.0, 0.0), SCREEN_PIXEL_SIZE), blend.x);
		vec3 b = mix(pixel_color(cell + vec2(0.0, 1.0), SCREEN_PIXEL_SIZE),
				pixel_color(cell + vec2(1.0), SCREEN_PIXEL_SIZE), blend.x);
		vec3 q = mix(a, b, blend.y);
		COLOR = vec4(clamp(q, 0.0, 1.0) * v, 1.0);
	}
}
