shader_type spatial;

instance uniform vec3 paint = vec3(0.6, 0.1, 0.1);
instance uniform vec3 paint2 = vec3(0.1, 0.1, 0.1);
instance uniform vec4 wear = vec4(0.0);
instance uniform vec4 arches = vec4(0.0);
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
	if (arches.z > 0.0 && abs(v_pos.x) > arches.w) {
		float dz = min(abs(v_pos.z - arches.x), abs(v_pos.z - arches.y));
		vec2 radial = vec2(dz, max(v_pos.y - arches.z, 0.0));
		if (length(radial) < arches.z + 0.027) {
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
		col = base * (vc.r * 2.0);
		col = mix(col, vec3(1.0), vc.g);
		float polish = 1.0 - clamp(wear.x + wear.z, 0.0, 1.0);
		float sky = smoothstep(-0.09, 0.24, reflection_y);
		col = mix(col, vec3(0.71, 0.82, 0.94), polish * sky * (0.055 + fresnel * 0.24));
		rough = mix(0.57, 0.245, polish);
		role = 3.0;
	} else {
		float edge = fresnel;
		spec = 0.9;
		if (vc.g > 0.95) {
			float h = vc.b;
			float rim = min(h, 1.0 - h);
			float seal = smoothstep(0.018, 0.055, rim);
			float shadow = smoothstep(0.0, 0.22, 1.0 - h);
			float horizon = smoothstep(0.32, 0.65, h + 0.22 * reflection_y);
			vec3 cabin = vc.r < 0.06 ? vec3(0.035, 0.10, 0.13) : vec3(0.09, 0.13, 0.18);
			col = mix(cabin, vec3(0.37, 0.49, 0.60), (0.44 * horizon + 0.42 * edge) * (vc.r < 0.06 ? 0.55 : 1.0));
			col = mix(vec3(0.035), col * (0.54 + 0.46 * shadow), seal);
			spec *= seal;
			rough = mix(0.65, 0.18, seal);
		} else {
			float sky = smoothstep(-0.15, 0.33, reflection_y + 0.45 * (v_pos.y - 1.28));
			col = mix(vc.rgb * 0.72, vec3(0.35, 0.47, 0.59), 0.68 * sky + 0.37 * edge);
			float height = smoothstep(0.82, 1.65, v_pos.y);
			col *= 0.68 + height * 0.48;
			rough = 0.18;
		}
		role = 0.0;
	}
	if (role > 0.5) {
		vec2 grime = v_pos.xz + vec2(v_pos.y * 0.63, v_pos.y * 0.41) + vec2(wear.w * 0.37, wear.w * 0.19);
		float broad = fbm(grime * 1.9);
		float fine = fbm(grime.yx * 5.3 + vec2(7.0));
		float low = 1.0 - smoothstep(0.15, 0.95, v_pos.y);
		if (role > 2.5) {
			float lum = dot(col, vec3(0.299, 0.587, 0.114));
			col = mix(col, mix(vec3(lum), vec3(0.82), 0.22), clamp(wear.z * 0.62, 0.0, 0.5));
			float spread = wear.y * (0.12 + 0.24 * low);
			float rust = smoothstep(0.7 - spread, 0.78 - spread, broad * 0.62 + fine * 0.38);
			rust *= clamp(wear.y * 3.0, 0.0, 0.92);
			col = mix(col, mix(vec3(0.42, 0.19, 0.07), vec3(0.27, 0.12, 0.06), fine), rust);
			rough = mix(rough, 0.86, rust);
		}
		float dirt = clamp(wear.x * (0.18 + 1.05 * low) * (0.7 + 0.6 * broad), 0.0, 0.85);
		col = mix(col, col * vec3(0.55, 0.47, 0.38), dirt);
		rough = mix(rough, 0.8, dirt * 0.7);
		metal *= 1.0 - dirt * 0.6;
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
