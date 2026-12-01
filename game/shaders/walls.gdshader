shader_type spatial;
render_mode cull_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float night;
global uniform float wetness;

varying vec3 wpos;
varying flat vec2 info;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	info = UV2;
}

void fragment() {
	int kd = int(info.x + 0.5);
	bool nowin = kd >= 8;
	if (nowin) {
		kd -= 8;
	}
	float st = info.y;
	vec2 cell = floor(UV);
	vec2 f = fract(UV);
	float along = wpos.x + wpos.z;
	float grain = texture(tex, vec2(along, wpos.y) * 0.35).r;
	float streak = texture(tex, vec2(along * 0.9, wpos.y * 0.04)).r;
	float seed = floor(COLOR.a * 997.0);
	vec3 base = COLOR.rgb * (0.88 + 0.16 * grain) * (0.92 + 0.12 * streak);
	float dirt = 1.0 - smoothstep(0.0, 1.5, UV.y);
	base *= 1.0 - 0.2 * dirt * (0.4 + grain);

	if (kd == 1 && !nowin) {
		float seam = min(step(f.x, 0.025) + step(f.y, 0.03), 1.0);
		base *= 1.0 - 0.1 * seam;
	}
	if (kd == 4) {
		base *= 0.88 + 0.14 * (0.5 + 0.5 * sin(along * 14.0));
	}
	if (kd == 6) {
		float plank = floor(along * 3.0);
		float edge = step(0.07, fract(along * 3.0));
		base *= (0.82 + 0.3 * hash(vec3(plank, 0.0, seed))) * mix(0.65, 1.0, edge);
	}

	float ww = 0.4 + 0.12 * fract(st * 7.13);
	float wh = 0.4 + 0.08 * fract(st * 3.71);
	float sill = 0.3;
	bool shopwin = false;
	if (kd == 1) {
		ww = 0.62 + 0.14 * fract(st * 7.13);
		wh = 0.42;
		sill = 0.34;
	} else if (kd == 2) {
		ww = 0.36 + 0.08 * fract(st * 7.13);
		wh = 0.5;
		sill = 0.26;
	} else if (kd == 3) {
		ww = 0.58 + 0.12 * fract(st * 7.13);
		wh = 0.42;
		sill = 0.3;
	} else if (kd == 4) {
		ww = 0.82;
		wh = 0.2;
		sill = 0.6;
	}
	bool arch = false;
	bool lmrow = true;
	int lk = 0;
	if (kd == 7) {
		lk = int(floor(st + 0.001));
		float sv = fract(st);
		if (lk == 3) {
			ww = 0.2;
			wh = 0.62;
			sill = 0.14;
			arch = true;
			lmrow = cell.y < 0.5;
		} else if (lk == 4) {
			ww = 0.5;
			wh = 0.5;
			sill = 0.25;
		} else if (lk == 7) {
			ww = 0.55;
			wh = 0.46;
			sill = 0.27;
		} else if (lk == 8) {
			ww = 0.26;
			wh = 0.5;
			sill = 0.25;
			arch = true;
		} else if (lk == 9) {
			ww = 0.5;
			wh = 0.74;
			sill = 0.1;
			arch = true;
		} else {
			ww = 0.4;
			wh = 0.58;
			sill = 0.2;
			arch = cell.y < 0.5 && sv < 0.5;
		}
	}
	bool ground = abs(cell.y) < 0.5;
	bool rynek = kd != 7 && st >= 1.95;
	if (rynek) {
		ww = 0.42 + 0.06 * fract(st * 7.13);
		wh = 0.62;
		sill = 0.15;
		arch = !ground && fract(st * 5.31) > 0.45;
	}
	if ((kd == 2 || kd == 3 || (rynek && kd == 1)) && ground) {
		if (kd == 3 || hash(vec3(cell.x, 5.0, seed)) < 0.7) {
			ww = 0.86;
			wh = 0.6;
			sill = 0.1;
			shopwin = true;
		}
	}
	bool can = !nowin && kd != 6 && cell.y > -0.5 && lmrow;
	if (kd == 4 && !ground) {
		can = false;
	}
	float wx = abs(f.x - 0.5);
	float wy = f.y - sill;
	float hwin = ww * 0.5;
	if (arch) {
		float at = clamp((wy - wh * 0.72) / (wh * 0.28), 0.0, 1.0);
		hwin *= sqrt(max(1.0 - at * at, 0.0));
	}
	float inwin = 0.0;
	float frame = 0.0;
	if (can) {
		inwin = step(wx, hwin) * step(0.0, wy) * step(wy, wh);
		float fo = step(wx, hwin + 0.035) * step(-0.035, wy) * step(wy, wh + 0.035);
		frame = fo * (1.0 - inwin);
	}

	vec3 col = base;
	float pl = 1.0 - smoothstep(0.17, 0.2, UV.y);
	if ((kd == 7 && lk < 8) || rynek) {
		col = mix(col, vec3(0.64, 0.62, 0.57) * (0.9 + 0.12 * grain), pl * (nowin ? 0.0 : 0.85));
	} else {
		col = mix(col, col * 0.5 + vec3(0.04), pl * (nowin ? 0.0 : 1.0));
	}
	vec3 frame_col = shopwin ? vec3(0.16, 0.16, 0.17) : vec3(0.66, 0.64, 0.58);
	if (kd == 7) {
		frame_col = vec3(0.92, 0.9, 0.84);
	}
	if (rynek && !shopwin) {
		frame_col = vec3(0.95, 0.94, 0.9);
	}
	col = mix(col, frame_col, frame * 0.9);
	if (rynek && !nowin && cell.y > 0.5) {
		col = mix(col, vec3(0.95, 0.94, 0.9), step(f.y, 0.045) * 0.8);
	}

	vec3 glass = mix(vec3(0.11, 0.14, 0.19), vec3(0.26, 0.31, 0.38), clamp((f.y - sill) / max(wh, 0.01), 0.0, 1.0));
	if (shopwin) {
		glass = mix(vec3(0.07, 0.08, 0.1), vec3(0.2, 0.23, 0.27), clamp((f.y - sill) / max(wh, 0.01), 0.0, 1.0));
	}
	float curtain = step(0.74, hash(vec3(cell, seed + 7.0)));
	vec3 ccol = mix(vec3(0.5, 0.44, 0.34), vec3(0.4, 0.46, 0.44), hash(vec3(cell, seed + 11.0)));
	glass = mix(glass, ccol, curtain * 0.8 * (shopwin ? 0.0 : 1.0));
	col = mix(col, glass, inwin);

	ALBEDO = col * (1.0 - 0.12 * wetness);
	ROUGHNESS = mix(0.9, 0.25, inwin);
	SPECULAR = mix(0.3, 0.6, inwin);

	float lit_thr = shopwin ? 0.35 : 0.55;
	float lit = step(lit_thr, hash(vec3(cell, seed)));
	float warm = hash(vec3(cell.yx, 3.0));
	vec3 lamp = mix(vec3(1.0, 0.66, 0.34), vec3(0.8, 0.88, 1.0), step(0.86, warm));
	EMISSION = lamp * inwin * lit * smoothstep(0.15, 0.6, night) * 1.0;
}
