shader_type spatial;
render_mode cull_disabled;

uniform vec3 base_color : source_color = vec3(0.3, 0.3, 0.32);
uniform int pattern = 0;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float roughness_v = 0.95;

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float n1 = texture(detail, p * 0.021).r;
	float n2 = texture(detail, p * 0.37 + vec2(0.31, 0.77)).r;
	vec3 col = base_color;
	if (pattern == 0) {
		float patch_n = smoothstep(0.55, 0.75, texture(detail, p * 0.006 + vec2(0.5, 0.2)).r);
		col *= 0.9 + 0.16 * n1 + 0.08 * (n2 - 0.5);
		col = mix(col, col * 1.12, patch_n * 0.6);
	} else if (pattern == 1) {
		vec2 tile = p * vec2(2.0, 2.0);
		vec2 cell = floor(tile);
		tile.x += mod(cell.y, 2.0) * 0.5;
		vec2 f = fract(tile);
		float grout = step(0.07, f.x) * step(0.07, f.y);
		float tint = 0.93 + 0.12 * hash(floor(tile));
		col *= tint * (0.92 + 0.1 * n1);
		col = mix(col * 0.72, col, grout);
	} else if (pattern == 2) {
		col *= 0.95 + 0.1 * n2;
	} else {
		col *= 0.92 + 0.1 * n2;
	}
	ALBEDO = col;
	ROUGHNESS = roughness_v;
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
