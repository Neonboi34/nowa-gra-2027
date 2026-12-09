shader_type spatial;

instance uniform vec3 paint = vec3(0.6, 0.1, 0.1);
instance uniform vec3 paint2 = vec3(0.1, 0.1, 0.1);
instance uniform vec4 wear = vec4(0.0);
instance uniform vec4 dims = vec4(0.9, 2.2, 0.0, 0.0);

varying vec4 v_col;
varying vec3 v_pos;
varying float v_up;

vec3 to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_col = COLOR;
	v_pos = VERTEX;
	v_up = NORMAL.y;
}

void fragment() {
	vec4 vc = v_col;
	vec3 col;
	float rough = 0.7;
	float metal = 0.0;
	float spec = 0.5;
	float role = 0.0;
	if (vc.a > 0.95) {
		col = vc.rgb;
		role = 1.0;
	} else if (vc.a > 0.75) {
		col = vc.rgb;
		rough = 0.25;
		metal = 0.6;
		role = 2.0;
	} else if (vc.a > 0.5) {
		vec3 base = vc.b > 0.5 ? paint2 : paint;
		col = base * (vc.r * 2.0);
		col = mix(col, vec3(1.0), vc.g);
		rough = mix(0.31, 0.57, clamp(wear.x + wear.z, 0.0, 1.0));
		role = 3.0;
	} else {
		float sky = smoothstep(0.55, 1.8, v_pos.y + v_pos.z * 0.14);
		float edge = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
		col = mix(vc.rgb * 0.72, vec3(0.24, 0.34, 0.43), 0.56 * sky + 0.37 * edge);
		rough = 0.18;
		spec = 0.9;
		role = 0.0;
	}
	if (role > 0.5) {
		float seed = wear.w;
		float n1 = vnoise(v_pos.xz * 1.7 + vec2(seed * 17.0, seed * 5.0));
		float n2 = vnoise(v_pos.xz * 7.0 + vec2(seed * 31.0, seed * 11.0));
		float low = 1.0 - smoothstep(0.15, 0.9, v_pos.y);
		if (role > 2.5) {
			float lum = dot(col, vec3(0.299, 0.587, 0.114));
			vec3 faded = mix(vec3(lum), vec3(0.82), 0.3);
			col = mix(col, faded, clamp(wear.z * 0.8, 0.0, 1.0));
			float rust = smoothstep(0.58, 0.78, n1 * 0.7 + n2 * 0.5) * wear.y * (0.6 + 0.8 * low);
			col = mix(col, vec3(0.42, 0.19, 0.07), clamp(rust * 2.0, 0.0, 1.0));
		}
		float dirt = clamp(wear.x * (0.45 + 0.9 * low) * (0.6 + 0.8 * n2), 0.0, 1.0);
		col = mix(col, col * vec3(0.55, 0.47, 0.38), dirt);
	}
	if (v_up > 0.5) {
		float e = abs(v_pos.x) / max(dims.x, 0.05);
		col *= 1.0 - 0.35 * clamp((e - 0.8) / 0.2, 0.0, 1.0);
	}
	col = mix(col, vec3(0.22, 0.2, 0.19), dims.z);
	rough = mix(rough, 0.9, dims.z);
	metal *= 1.0 - dims.z;
	ALBEDO = to_lin(clamp(col, vec3(0.0), vec3(1.0)));
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
}
