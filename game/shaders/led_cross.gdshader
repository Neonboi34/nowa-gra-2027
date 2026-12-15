shader_type spatial;
render_mode cull_disabled, shadows_disabled;

global uniform float night;

const float GRID = 12.0;

bool in_cross(vec2 c) {
	return min(abs(c.x), abs(c.y)) < 0.17 && max(abs(c.x), abs(c.y)) < 0.5;
}

bool on_edge(vec2 c) {
	float s = 1.0 / GRID;
	return !(in_cross(c + vec2(s, 0.0)) && in_cross(c - vec2(s, 0.0)) && in_cross(c + vec2(0.0, s)) && in_cross(c - vec2(0.0, s)));
}

void fragment() {
	vec2 cell = UV * GRID;
	vec2 id = floor(cell);
	vec2 c = (id + 0.5) / GRID - 0.5;
	if (!in_cross(c)) {
		discard;
	}
	float dot_mask = 1.0 - smoothstep(0.30, 0.42, length(fract(cell) - 0.5));
	float t = TIME + COLOR.r * 24.0;
	float phase = mod(t, 12.0);
	float lit = 0.0;
	bool edge = on_edge(c);
	if (phase < 4.0) {
		float pulse = 0.5 + 0.5 * sin(phase * 3.1416 * 1.0);
		lit = edge ? 0.55 + 0.45 * pulse : 0.15 + 0.85 * pulse * pulse;
	} else if (phase < 8.0) {
		float grow = (phase - 4.0) / 4.0 * 1.5;
		float r = max(abs(c.x), abs(c.y)) * 2.0;
		lit = r < grow ? 1.0 : 0.1;
		if (grow > 1.2) {
			lit = mix(lit, 0.6 + 0.4 * sin((phase - 4.0) * 10.0), 0.5);
		}
	} else {
		float angle = fract(atan(c.y, c.x) / 6.28318 - (phase - 8.0) * 0.5);
		float run = 1.0 - smoothstep(0.0, 0.35, angle);
		lit = edge ? 0.1 + 0.9 * run : 0.12;
	}
	float strength = dot_mask * lit;
	vec3 green = vec3(0.1, 1.0, 0.32);
	ALBEDO = mix(vec3(0.02, 0.05, 0.03), green * 0.5, strength * 0.5);
	EMISSION = green * strength * mix(0.5, 3.2, smoothstep(0.2, 0.7, night));
	ROUGHNESS = 0.5;
}
