shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float block = 3.0;
uniform vec2 grid_offset = vec2(0.0);
uniform float levels = 24.0;
uniform float dither = 0.6;
uniform float vignette = 0.25;

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[idx]) + 0.5) / 16.0 - 0.5;
}

void fragment() {
	vec2 p = floor((FRAGCOORD.xy + grid_offset) / block);
	vec2 centre = (p + 0.5) * block - grid_offset;
	vec2 uv = clamp(centre * SCREEN_PIXEL_SIZE, vec2(0.0), vec2(1.0));
	vec3 c = textureLod(screen_tex, uv, 0.0).rgb;
	vec3 q = floor(c * levels + 0.5 + bayer4(p) * dither) / levels;
	vec2 d = SCREEN_UV - 0.5;
	float v = 1.0 - vignette * smoothstep(0.25, 0.75, dot(d, d) * 2.0);
	COLOR = vec4(clamp(q, 0.0, 1.0) * v, 1.0);
}
