shader_type spatial;
render_mode unshaded, cull_disabled;

global uniform float night;
instance uniform vec3 lamp_col = vec3(0.6, 0.05, 0.03);
instance uniform float power = 0.0;

void fragment() {
	float base = 0.35 + 0.65 * smoothstep(0.2, 0.55, night);
	vec2 p = UV * 2.0 - 1.0;
	float detail = 1.0 - smoothstep(0.035, 0.14, fwidth(UV.x));
	float ribs = cos(69.115 * UV.x) * detail;
	float reflector = 1.13 - 0.46 * dot(p, p) + 0.12 * ribs;
	float glint = 1.0 - smoothstep(0.015, 0.19, abs(p.y + 0.42 - p.x * 0.09));
	vec3 lens = lamp_col * mix(reflector, 1.0, clamp(power, 0.0, 1.0));
	lens += vec3(0.38, 0.45, 0.52) * glint * (1.0 - night) * detail;
	if (UV2.x > 0.5) {
		float x = p.x * UV2.y;
		float path = abs(p.y + 0.45 - 0.26*x);
		if (UV2.x > 3.5) {
			path = min(abs(p.y - 0.56), abs(x - 0.73));
		} else if (UV2.x > 2.5) {
			path = min(abs(x - 0.42), abs(x + 0.42));
		} else if (UV2.x > 1.5) {
			path = abs(length(vec2(abs(x)-0.47,p.y*0.68))-0.34);
		}
		float strip = 1.0 - smoothstep(0.07,0.23,path);
		lens *= mix(0.64 + strip*1.35,1.0,clamp(power,0.0,1.0));
	}
	ALBEDO = lens * max(base, power) * (1.0 + 0.6 * power);
}
