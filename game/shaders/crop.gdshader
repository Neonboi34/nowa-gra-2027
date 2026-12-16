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

void vertex() {
	if (plants) {
		int kind = clamp(int(INSTANCE_CUSTOM.x + 0.5), 0, 11);
		float blade = UV.x;
		float point = UV.y;
		bool head = point >= 4.0;
		bool leafy = kind == 4 || kind == 8 || kind == 10 || kind == 11;
		vec3 dir = vec3(cos(blade * 1.047198), 0.0, sin(blade * 1.047198));
		float height = 0.78 + 0.22 * sin(blade * 2.4 + 1.0);
		vec3 anchor = dir * 0.66 + vec3(0.0, 1.0, 0.0);
		vec3 wiggle = VERTEX - anchor;
		if (kind == 3) {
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
			VERTEX = flowering || grain ? anchor * vec3(0.8, height, 0.8) + wiggle : vec3(0.0);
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
				(kind == 9 ? vec3(0.85, 0.73, 0.76) : plant_color * 1.47);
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
		ALBEDO = plant_color * mix(0.55, 1.14, smoothstep(0.0, 0.9, plant_height));
		ROUGHNESS = 1.0;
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

	if (crop <= 2) {
		col *= 0.9 + 0.2 * n2 + 0.1 * (streak - 0.5);
		float pv = mod(q.y + sv * 18.0, 18.0);
		float tl = max(band(pv, 6.0, 0.13, fwy), band(pv, 7.8, 0.13, fwy));
		col = mix(col, col * 0.68, tl * 0.85);
		wind_k = 1.0;
	} else if (crop == 3) {
		float r = rows(q.y / 0.85, 0.62, fwy / 0.85);
		col *= 0.88 + 0.24 * n2;
		col = mix(soil_col * (0.9 + 0.2 * n2), col, r);
		wind_k = 0.25;
		wet_k = 0.8;
	} else if (crop == 4) {
		float r = rows(q.y / 0.85, 0.48, fwy / 0.85);
		col *= 0.88 + 0.24 * n2;
		col = mix(soil_col * (0.95 + 0.2 * n2), col, r);
		wet_k = 1.0;
	} else if (crop == 10) {
		float r = rows(q.y / 0.85, 0.58, fwy / 0.85);
		col *= 0.88 + 0.24 * n2;
		col = mix(soil_col * (0.9 + 0.2 * n2), col, r);
		wet_k = 0.9;
	} else if (crop == 6) {
		float fv = q.y / 0.7 + sv * 5.0;
		float tri = abs(fract(fv) - 0.5) * 2.0;
		float fade = clamp(1.0 - fwy / 0.7 * 1.5, 0.0, 1.0);
		col *= mix(0.92, 0.66 + 0.5 * (1.0 - tri), fade);
		col *= 0.85 + 0.3 * n2;
		wet_k = 1.2;
	} else if (crop == 7) {
		col *= 0.82 + 0.34 * streak;
		col *= 0.95 + 0.1 * n2;
	} else if (crop == 5) {
		col *= 0.82 + 0.34 * streak;
		float rg = smoothstep(0.45, 0.7, n3);
		col = mix(col, vec3(0.26, 0.4, 0.15) * (0.9 + 0.2 * n2), rg * 0.6);
	} else if (crop == 8) {
		col *= 0.88 + 0.22 * n2;
		wind_k = 0.4;
		wet_k = 0.5;
	} else if (crop == 9) {
		float fl = dots(p * 5.5, 0.55, 0.3, fwp * 5.5);
		col *= 0.9 + 0.2 * n2;
		col = mix(col, vec3(0.92, 0.84, 0.86), fl * 0.85);
		wind_k = 0.7;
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
