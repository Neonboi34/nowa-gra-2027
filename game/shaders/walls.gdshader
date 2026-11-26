shader_type spatial;
render_mode cull_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float night;
global uniform float wetness;

varying vec3 wpos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(tex, UV).rgb * COLOR.rgb;
	ALBEDO = col * (1.0 - 0.12 * wetness);
	ROUGHNESS = 0.9;
	vec2 f = fract(UV);
	float win = step(0.29, f.x) * step(f.x, 0.71) * step(0.27, f.y) * step(f.y, 0.73);
	vec2 cell = floor(UV);
	float lit = step(0.55, hash(vec3(cell, floor(COLOR.a * 997.0))));
	float warm = hash(vec3(cell.yx, 3.0));
	vec3 lamp = mix(vec3(1.0, 0.78, 0.45), vec3(0.85, 0.9, 1.0), step(0.8, warm));
	EMISSION = lamp * win * lit * smoothstep(0.15, 0.6, night) * 1.4;
}
