shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/plant_bend.gdshaderinc"
#include "res://shaders/wind.gdshaderinc"

uniform bool plants = false;
uniform vec4 plant_colors[12] : source_color;
global uniform int nature_season;

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 tone_ref = vec3(0.38, 0.44, 0.26);
uniform float contrast = 0.8;
uniform vec3 soil_col = vec3(0.3, 0.22, 0.15);
global uniform float wetness;

varying vec3 wpos;
varying vec3 wnrm;
varying vec2 ids;
varying vec3 plant_color;
varying float plant_height;
varying float plant_soft;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float band(float x, float c, float hw, float fw) {
	return 1.0 - smoothstep(hw, hw + fw + 0.001, abs(x - c));
}

float rows(float x, float duty, float fw) {
	float t = abs(fract(x) - 0.5);
	float m = 1.0 - smoothstep(duty * 0.5 - fw, duty * 0.5 + fw + 0.001, t);
	float fade = clamp(1.0 - fw * 1.6, 0.0, 1.0);
	return mix(duty, m, fade);
}

float dots(vec2 g, float density, float radius, float fw) {
	vec2 gc = floor(g);
	vec2 gf = fract(g) - 0.5;
	float h = hash(gc);
	vec2 off = (vec2(hash(gc + 1.7), hash(gc + 4.1)) - 0.5) * 0.5;
	float m = step(length(gf - off), radius) * step(1.0 - density, h);
	float fade = clamp(1.0 - fw * 1.2, 0.0, 1.0);
	return mix(density * 3.1416 * radius * radius, m, fade);
}

vec3 cereal_head(int kind, vec3 base) {
	if (nature_season == 0) {
		return vec3(0.46, 0.6, 0.2);
	}
	if (nature_season == 1) {
		return base * vec3(1.18, 1.16, 1.08);
	}
	return vec3(0.6, 0.5, 0.3);
}

void vertex() {
	if (plants) {
		int kind = clamp(int(INSTANCE_CUSTOM.x + 0.5), 0, 11);
		float blade = UV.x;
		float point = UV.y;
		bool head = point >= 4.0;
		bool leafy = kind == 4 || kind == 8 || kind == 10 || kind == 11;
		vec3 dir = vec3(cos(blade * 1.047198), 0.0, sin(blade * 1.047198));
		float height = 0.78 + 0.22 * sin(blade * 2.4 + 1.0);
		bool stalk = kind <= 2 || kind == 5;
		vec3 anchor = dir * (stalk ? 0.625 : 0.66) + vec3(0.0, 1.0, 0.0);
		vec3 wiggle = VERTEX - anchor;
		plant_soft = stalk ? 1.0 : 0.0;
		if (stalk && !head) {
			float st = point == 0.0 ? 0.0 : (point == 3.0 ? 1.0 : 0.55);
			float sx = point == 1.0 ? -1.0 : (point == 2.0 ? 1.0 : 0.0);
			vec3 sd = vec3(-dir.z, 0.0, dir.x);
			VERTEX = dir * (0.08 + 0.42 * st) + sd * sx * (kind == 5 ? 0.09 : 0.07) + vec3(0.0, st * height, 0.0);
		} else if (kind == 3) {
			if (blade < 2.0) {
				VERTEX.xz = (VERTEX.xz - dir.xz * (point == 0.0 ? 0.08 : (point == 3.0 ? 0.66 : 0.38))) * 0.43;
			} else {
				VERTEX.y = 0.21 + blade * 0.09 + 0.16 * sin(VERTEX.y * 2.6);
				VERTEX.xz *= 1.55;
			}
			if (head) {
				VERTEX = blade == 0.0 ? vec3(0.0, 1.0, 0.0) + wiggle * 0.95 : vec3(0.0);
			}
		} else if (head) {
			bool flowering = (kind == 5 && nature_season <= 1) || (kind == 9 && nature_season == 1);
			bool grain = kind <= 2 && blade < 4.0;
			vec3 hs = kind == 5 ? vec3(1.5, 1.0, 1.5) : vec3(1.0);
			vec3 sdh = vec3(-dir.z, 0.0, dir.x);
			if (grain) {
				wiggle = vec3(0.0, 1.1 * dot(wiggle, dir), 0.0) + sdh * dot(wiggle, sdh) * 0.45;
			}
			VERTEX = flowering || grain ? anchor * vec3(0.8, height, 0.8) + wiggle * hs : vec3(0.0);
		} else {
			VERTEX.y *= height;
			VERTEX.xz *= leafy ? 1.25 : 0.8;
			if (leafy && point == 3.0) {
				VERTEX.y *= 0.60;
			}
		}
		plant_height = VERTEX.y;
		plant_color = plant_colors[kind].rgb * mix(0.86, 1.14, INSTANCE_CUSTOM.y);
		if (head) {
			plant_color = kind == 5 ? vec3(0.94, 0.74, 0.035) :
				(kind == 9 ? vec3(0.85, 0.73, 0.76) : (kind <= 2 ? cereal_head(kind, plant_color) : plant_color * 1.47));
		} else if (kind <= 2 && nature_season == 0) {
			plant_color = mix(plant_color, vec3(0.27, 0.43, 0.085), 0.65);
		}
		vec3 root = MODEL_MATRIX[3].xyz;
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float push_w = wind_push(root.xz);
		float gust = 0.12 + push_w * 1.6 + wind_flutter(root.xz, TIME, 0.0) * (0.04 + push_w * 0.4);
		vec3 sway = vec3(wind_dir.x, 0.0, wind_dir.y) * gust * plant_height * plant_height * 0.14;
		vec3 bend = plant_bend(wp, wp.y - root.y, 0.93);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * (sway + bend);
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (wnrm.y < 0.0) {
		wnrm = -wnrm;
	}
	ids = UV2;
}

void fragment() {
	if (plants) {
		ALBEDO = plant_color * mix(plant_soft > 0.5 ? 0.92 : 0.72, 1.14, smoothstep(0.0, 0.9, plant_height));
		ROUGHNESS = plant_soft > 0.5 ? 0.0 : 1.0;
		SPECULAR = 0.08;
	} else {
	int crop = int(ids.x + 0.5);
	float sv = ids.y;
	vec2 q = UV;
	vec2 p = wpos.xz;
	float fwy = fwidth(q.y);
	float fwp = fwidth(p.x) + fwidth(p.y);
	float n1 = texture(detail, p * 0.02).r;
	float n2 = texture(detail, p * 0.31 + vec2(0.31, 0.77)).r;
	float n3 = texture(detail, p * 0.07 + vec2(0.7, 0.2)).r;
	float streak = texture(detail, vec2(q.x * 0.08 + sv * 7.0, q.y * 3.0 + sv * 3.0)).r;
	float gust = wind_front(p);
	float wave = (gust - 0.4) * (0.1 + wind_speed * 0.9) + 0.03 * wind_speed * sin(dot(p, vec2(0.7, 0.45)) + TIME * 1.6);

	vec3 col = COLOR.rgb;
	float patch_n = smoothstep(0.52, 0.72, n1);
	col *= 0.93 + 0.14 * n3;
	col = mix(col, col * 1.1, patch_n * 0.5);
	float wind_k = 0.0;
	float wet_k = 0.6;

	float fw1 = fwidth(q.y);
	float g1 = hash(floor(q * vec2(7.0, 9.0)) + sv * 31.0);
	float g2 = hash(floor(p * 11.0) + 3.3);
	float g3 = hash(floor(p * 23.0) + 8.1);
	float fine = 1.0 - clamp(fw1 * 5.0, 0.0, 1.0);
	float lodge = smoothstep(0.62, 0.8, n1 * 0.6 + n3 * 0.5);
	float pale = smoothstep(0.46, 0.2, n1 * 0.7 + n3 * 0.3);

	if (crop <= 2) {
		vec3 green = vec3(0.3, 0.46, 0.14) * (0.9 + 0.2 * n3);
		float ripe = nature_season == 1 ? 0.85 : (nature_season == 0 ? 0.0 : (nature_season == 2 ? 0.5 : 0.1));
		col = mix(green, col, ripe);
		float rv = q.y / 0.85;
		float ridge = 0.5 + 0.5 * cos(rv * 6.2832);
		float ridge_f = mix(0.5, ridge, clamp(1.0 - fwidth(rv) * 1.2, 0.0, 1.0));
		float ears = mix(0.5, g1, fine);
		float blot = mix(0.5, g2, fine);
		col *= 0.8 + 0.2 * n2 + 0.12 * (streak - 0.5);
		col *= mix(0.93, 1.07, ridge_f) * 1.1;
		col *= 0.94 + 0.12 * ears * 0.5 + 0.1 * blot * 0.4;
		col *= 0.9 + 0.2 * texture(detail, p * 0.9).r;
		col = mix(col, col * vec3(1.06, 0.98, 0.8), pale * 0.6);
		col = mix(col, col * vec3(0.82, 0.8, 0.72), lodge * 0.55);
		float pv = mod(q.y + sv * 18.0, 18.0);
		float tl = max(band(pv, 6.0, 0.16, fwy), band(pv, 7.8, 0.16, fwy));
		col = mix(col, soil_col * 1.15 * (0.85 + 0.3 * n2), tl * 0.55);
		wind_k = 2.6;
	} else if (crop == 3) {
		float rv = q.y / 0.85;
		float r = rows(rv, 0.8, fwy / 0.85);
		float cx = abs(fract(rv) - 0.5);
		float leaf = 0.6 + 0.4 * mix(0.5, g2, fine) + 0.25 * (texture(detail, p * vec2(0.9, 0.9)).r - 0.5);
		vec3 canopy = col * leaf * (0.78 + 0.4 * (1.0 - cx * 1.4));
		vec3 soil = mix(soil_col * (0.75 + 0.35 * n2), vec3(0.26, 0.38, 0.13) * (0.8 + 0.4 * n3), 0.45 * smoothstep(0.35, 0.6, n3 + 0.3 * n2)) * (0.55 + 0.45 * smoothstep(0.0, 0.5, cx * 1.3 + 0.1));
		col = mix(soil, canopy, r);
		wind_k = 0.7;
		wet_k = 0.8;
	} else if (crop == 4 || crop == 10) {
		float duty = crop == 4 ? 0.72 : 0.8;
		float rv = q.y / 0.75;
		float r = rows(rv, duty, fwidth(rv));
		float cx = abs(fract(rv) - 0.5);
		float leaf = 0.62 + 0.38 * mix(0.5, g3, fine) + 0.35 * (texture(detail, p * 1.3).r - 0.5);
		vec3 canopy = col * leaf * (0.72 + 0.5 * (1.0 - cx * 1.6));
		vec3 soil = mix(soil_col * (0.7 + 0.4 * n2), vec3(0.26, 0.38, 0.13) * (0.8 + 0.4 * n3), 0.4 * smoothstep(0.35, 0.6, n3 + 0.3 * n2)) * (0.5 + 0.5 * smoothstep(0.0, 0.45, cx * 1.5));
		col = mix(soil, canopy, r);
		wet_k = 1.0;
	} else if (crop == 6) {
		float fv = q.y / 0.7 + sv * 5.0;
		float tri = abs(fract(fv) - 0.5) * 2.0;
		float fade = clamp(1.0 - fwy / 0.7 * 1.5, 0.0, 1.0);
		float clod = mix(0.5, g3, fine) * 0.5 + mix(0.5, g2, fine) * 0.5;
		col *= mix(0.9, 0.55 + 0.6 * (1.0 - tri), fade);
		col *= 0.78 + 0.3 * n2 + 0.3 * (clod - 0.5);
		col = mix(col, col * 0.7, smoothstep(0.55, 0.8, n1) * 0.7);
		wet_k = 1.2;
	} else if (crop == 7) {
		float rv = q.y / 0.85 + sv * 3.0;
		float fr = mix(0.5, 0.5 + 0.5 * cos(rv * 6.2832), clamp(1.0 - fwidth(rv) * 1.2, 0.0, 1.0));
		float straw = texture(detail, vec2(q.x * 0.5, q.y * 6.0)).r;
		col *= 0.74 + 0.4 * streak + 0.3 * (straw - 0.5);
		col *= mix(0.8, 1.08, fr);
		col *= 0.9 + 0.2 * n2;
		col = mix(col, soil_col * 1.4, smoothstep(0.58, 0.74, n3) * 0.55);
		col = mix(col, vec3(0.34, 0.42, 0.15), smoothstep(0.55, 0.7, n1) * 0.45 * float(nature_season != 3));
	} else if (crop == 5) {
		float rv = q.y / 0.3 + sv * 2.0;
		float ridge = mix(0.5, 0.5 + 0.5 * cos(rv * 6.2832), clamp(1.0 - fwidth(rv) * 1.2, 0.0, 1.0));
		float bloom = mix(0.45, g2, fine);
		vec3 leaf = vec3(0.28, 0.42, 0.14) * (0.85 + 0.3 * n2);
		float yel = smoothstep(0.25, 0.7, bloom + 0.25 * (n2 - 0.5) + 0.15);
		vec3 petal = mix(vec3(0.82, 0.68, 0.06), vec3(0.96, 0.82, 0.12), g3);
		col = mix(leaf, petal, yel * 0.9);
		col *= mix(0.78, 1.1, ridge);
		col *= 0.9 + 0.2 * n3;
		float pv = mod(q.y + sv * 18.0, 18.0);
		float tl = max(band(pv, 6.0, 0.16, fwy), band(pv, 7.8, 0.16, fwy));
		col = mix(col, col * 0.6, tl * 0.6);
		wind_k = 0.8;
	} else if (crop == 8) {
		col *= 0.8 + 0.3 * n2 + 0.25 * (mix(0.5, g3, fine) - 0.5);
		wind_k = 1.2;
		wet_k = 0.5;
	} else if (crop == 9) {
		float fl = dots(p * 5.5, 0.55, 0.3, fwp * 5.5);
		col *= 0.85 + 0.25 * n2 + 0.2 * (mix(0.5, g3, fine) - 0.5);
		col = mix(col, vec3(0.92, 0.84, 0.86), fl * 0.85);
		wind_k = 1.0;
	} else {
		col *= 0.85 + 0.3 * n2;
		vec2 g = p * 2.4;
		float fl = dots(g, 0.28, 0.2, fwp * 2.4);
		float kind = hash(floor(g) + 9.3);
		vec3 fcol = vec3(0.55, 0.3, 0.65);
		if (kind < 0.33) {
			fcol = vec3(0.9, 0.78, 0.18);
		} else if (kind < 0.66) {
			fcol = vec3(0.92, 0.92, 0.86);
		}
		col = mix(col, fcol, fl * 0.9);
		wind_k = 0.3;
	}

	col *= 1.0 + wave * wind_k;
	col = tone_ref + (col - tone_ref) * contrast;
	float wet = clamp(wetness, 0.0, 1.0) * wet_k;
	col *= 1.0 - 0.3 * wet;
	ALBEDO = col;
	ROUGHNESS = 1.0 - 0.3 * wet;
	SPECULAR = 0.12;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wnrm), 0.0)).xyz);
	}
}
