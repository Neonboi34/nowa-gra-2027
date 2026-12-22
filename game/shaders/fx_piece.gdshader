shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_schlick_ggx;

const int N = 40;

uniform float now = 0.0;
uniform vec4 motion[N];
uniform vec4 shape[N];
uniform vec4 look[N];

varying vec4 v_col;
varying float v_glint;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

vec3 spin_about(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	vec3 diag = vec3(MODEL_MATRIX[0][0], MODEL_MATRIX[1][1], MODEL_MATRIX[2][2]);
	int id = clamp(int(diag.x + 0.5) - 1, 0, N - 1);
	float seed = hash11(dot(INSTANCE_CUSTOM.xyz, vec3(17.31, 5.77, 29.13)) + INSTANCE_CUSTOM.w * 7.13);
	float life = look[id].w * (0.75 + 0.5 * seed);
	float t = now - INSTANCE_CUSTOM.w;
	vec3 off = vec3(0.0);
	vec3 local = vec3(0.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	v_col = COLOR;
	v_glint = 0.0;
	if (t >= 0.0 && t < life) {
		float g = max(-motion[id].x, 0.5);
		float h = diag.z - 1.0;
		vec3 v0 = INSTANCE_CUSTOM.xyz;
		float t1 = (v0.y + sqrt(v0.y * v0.y + 2.0 * g * h)) / g;
		float vb = max(-(v0.y - g * t1), 0.0) * motion[id].w;
		float tb = 2.0 * vb / g;
		float rest = t1 + tb;
		float y = 0.0;
		if (t < t1) {
			y = v0.y * t - 0.5 * g * t * t + h;
		} else if (t < rest) {
			float tau = t - t1;
			y = vb * tau - 0.5 * g * tau * tau;
		}
		float travel = min(t, t1) + 0.4 * clamp(t - t1, 0.0, tb + 0.1);
		off = vec3(v0.x * travel, y - h + 0.012, v0.z * travel);
		float size = shape[id].x * diag.y * (0.65 + 0.7 * hash11(seed * 91.7)) * (1.0 - smoothstep(0.85, 1.0, t / life));
		vec3 axis = normalize(vec3(hash11(seed * 3.1) - 0.5, hash11(seed * 5.3) - 0.5, hash11(seed * 7.7) - 0.5) + 0.001);
		float a = look[id].z * (0.5 + seed) * min(t, rest);
		float yaw = seed * 6.2832 + a * 0.3;
		float flat_k = smoothstep(max(rest - 0.18, 0.0), rest + 0.01, t);
		local = mix(spin_about(VERTEX, axis, a), spin_about(VERTEX * vec3(1.0, 0.4, 1.0), vec3(0.0, 1.0, 0.0), yaw), flat_k) * size;
		n = normalize(mix(spin_about(NORMAL, axis, a), vec3(0.0, 1.0, 0.0), flat_k));
		v_glint = look[id].x * step(0.82, sin(a * 1.7 + seed * 40.0));
		v_col = COLOR;
	}
	NORMAL = n * diag;
	VERTEX = (off + local) / diag;
}

void fragment() {
	ALBEDO = v_col.rgb;
	ROUGHNESS = 0.0;
	SPECULAR = 0.0;
	EMISSION = v_col.rgb * v_glint;
}
