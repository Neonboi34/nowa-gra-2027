shader_type spatial;

instance uniform vec3 paint = vec3(0.6, 0.1, 0.1);
instance uniform vec3 paint2 = vec3(0.1, 0.1, 0.1);
instance uniform vec4 wear = vec4(0.0);
instance uniform vec4 arches = vec4(0.0);
instance uniform vec4 visual_arch = vec4(0.0);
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

float fbm(vec2 p) {
	const mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float total = 0.5 * vnoise(p);
	p = turn * p * 2.07 + vec2(17.3, 5.1);
	total += 0.27 * vnoise(p);
	p = turn * p * 2.13 + vec2(3.7, 29.9);
	total += 0.15 * vnoise(p);
	p = turn * p * 2.09 + vec2(11.9, 7.7);
	return total + 0.08 * vnoise(p);
}

void vertex() {
	v_col = COLOR;
	v_pos = VERTEX;
	v_up = NORMAL.y;
}

void fragment() {
	vec4 arch = visual_arch.z > 0.0 ? visual_arch : arches;
	float dz = min(abs(v_pos.z - arch.x), abs(v_pos.z - arch.y));
	float radius = length(vec2(dz, max(v_pos.y - arch.z, 0.0)));
	if (arch.z > 0.0 && abs(v_pos.x) > arch.w) {
		if (radius < arch.z + 0.027) {
			discard;
		}
	}
	vec3 n = normalize(NORMAL);
	float reflection_y = (mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n)).y;
	float fresnel = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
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
		col = vc.rgb * mix(vec3(0.39, 0.36, 0.33), vec3(0.95, 1.0, 1.08), smoothstep(-0.2, 0.16, reflection_y));
		rough = 0.21;
		metal = 0.6;
		role = 2.0;
	} else if (vc.a > 0.5) {
		vec3 base = vc.b > 0.5 ? paint2 : paint;
		if (vc.b > 0.35 && vc.b < 0.45 && wear.w > 54.0) {
			base = dot(paint, vec3(0.3,0.59,0.11)) < 0.35 ? vec3(0.85,0.83,0.78) : vec3(0.13,0.15,0.18);
		}
		if (vc.b > 0.2 && vc.b < 0.3 && wear.y > 0.38 && wear.w < 28.0 && v_pos.x < 0.0) {
			base = paint.b > paint.r ? vec3(0.46,0.18,0.16) : vec3(0.23,0.33,0.41);
		}
		col = base * (vc.r * 2.0);
		col = mix(col, vec3(1.0), vc.g);
		float polish = 1.0 - clamp(wear.x + wear.z, 0.0, 1.0);
		float sky = smoothstep(-0.09, 0.24, reflection_y);
		col = mix(col, vec3(0.71, 0.82, 0.94), polish * sky * (0.055 + fresnel * 0.24));
		rough = mix(0.58, 0.35, polish);
		spec = 0.31;
		role = 3.0;
	} else {
		discard;
	}
	if (role > 2.5) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, mix(vec3(lum), vec3(0.82), 0.19), wear.z * 0.53);
		float low = 1.0 - smoothstep(0.33, 0.78, v_pos.y);
		float side = smoothstep(0.76, 0.92, abs(v_pos.x) / max(dims.x, 0.1));
		float lip = abs(radius - arch.z - 0.032);
		float band = max(1.0 - smoothstep(0.39, 0.49, v_pos.y), 1.0 - smoothstep(0.015, 0.077, lip));
		if (wear.y > 0.0 && side * band > 0.0 && arch.z > 0.0) {
			float spots = fbm(v_pos.zy * 31.0 + wear.w);
			float rust = side * band * smoothstep(0.67, 0.78, spots) * wear.y;
			col = mix(col, vec3(0.34, 0.17, 0.105), rust);
			rough = mix(rough, 0.9, rust);
		}
		float dust = low * wear.x * (0.12 + 0.19 * vnoise(v_pos.zy * 6.0 + wear.w));
		col = mix(col, vec3(0.54, 0.54, 0.51), dust);
		rough = mix(rough, 0.82, dust);
	}
	if (v_up > 0.0) {
		float e = abs(v_pos.x) / max(dims.x, 0.05);
		col *= 1.0 - 0.18 * smoothstep(0.0, 0.85, v_up) * clamp((e - 0.8) / 0.2, 0.0, 1.0);
	}
	col = mix(col, vec3(0.22, 0.2, 0.19), dims.z);
	rough = mix(rough, 0.9, dims.z);
	metal *= 1.0 - dims.z;
	ALBEDO = to_lin(clamp(col, vec3(0.0), vec3(1.0)));
	ROUGHNESS = abs(rough - 0.4314) < 0.022 ? 0.455 : rough;
	METALLIC = metal;
	SPECULAR = spec;
}
