shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec3 near_col : source_color = vec3(0.032, 0.045, 0.075);
uniform vec3 far_col : source_color = vec3(0.012, 0.02, 0.04);
uniform vec2 centre = vec2(0.0);
uniform float radius = 30.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float d = length((local.xz - centre) / radius);
	float k = smoothstep(0.25, 1.0, d);
	ALBEDO = mix(near_col, far_col, k);
}
