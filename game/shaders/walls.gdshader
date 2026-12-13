shader_type spatial;
render_mode cull_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/egg_inc.gdshaderinc"
#include "res://shaders/window_lights.gdshaderinc"

global uniform float night;
global uniform float wetness;

varying vec3 wpos;
varying flat vec2 info;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float bh(float seed, float k) {
	return fract(sin(seed * 12.9898 + k * 78.233) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	info = UV2;
}

void fragment() {
	egg_cut(wpos, FRAGCOORD.xy);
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
	int light_seed = int(round(COLOR.a * 255.0));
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

	if (kd == 0 && st < 1.95) {
		float cl = bh(seed, 8.0);
		if (cl < 0.1) {
			float bd = fract(wpos.y * 4.5);
			base *= mix(0.8, 1.0, smoothstep(0.0, 0.18, bd)) * (0.95 + 0.08 * hash(vec3(floor(wpos.y * 4.5), seed, 1.0)));
		} else if (cl < 0.16) {
			float pk = floor(along * 3.0);
			float pe = step(0.05, fract(along * 3.0));
			base *= (0.92 + 0.14 * hash(vec3(pk, 0.0, seed))) * mix(0.8, 1.0, pe);
		}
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
		if (kd == 3 || window_random(ivec3(int(cell.x), 5, light_seed)) < 70) {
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
	float fw = 0.035 + 0.012 * bh(seed, 2.0);
	bool deco = !rynek && !shopwin && (kd == 0 || kd == 2);
	float mull = 0.0;
	if (can) {
		inwin = step(wx, hwin) * step(0.0, wy) * step(wy, wh);
		float fo = step(wx, hwin + fw) * step(-fw, wy) * step(wy, wh + fw);
		frame = fo * (1.0 - inwin);
		if (kd == 0 || kd == 2 || kd == 1) {
			float mk = bh(seed, 3.0);
			float vbar = step(wx, 0.012) * step(mk, 0.45);
			float hbar = step(abs(wy - wh * 0.68), 0.012) * step(0.45, mk) * step(mk, 0.7);
			mull = inwin * max(vbar, hbar);
		}
	}

	vec3 col = base;
	float pl = 1.0 - smoothstep(0.17, 0.2, UV.y);
	if ((kd == 7 && lk < 8) || rynek) {
		col = mix(col, vec3(0.64, 0.62, 0.57) * (0.9 + 0.12 * grain), pl * (nowin ? 0.0 : 0.85));
	} else if ((kd == 0 || kd == 1 || kd == 2 || kd == 6) && !nowin) {
		float pr = bh(seed, 9.0);
		vec3 dark = col * 0.5 + vec3(0.04);
		vec3 pc = dark;
		if (pr >= 0.3 && pr < 0.5) {
			pc = vec3(0.46, 0.45, 0.43) * (0.8 + 0.4 * grain);
		} else if (pr >= 0.5 && pr < 0.65) {
			float brow = floor(wpos.y * 7.0);
			float bcol = floor(along * 2.6 + 0.5 * mod(brow, 2.0));
			float bx = fract(along * 2.6 + 0.5 * mod(brow, 2.0));
			float mortar = min(step(bx, 0.08) + step(fract(wpos.y * 7.0), 0.12), 1.0);
			pc = mix(vec3(0.5, 0.26, 0.2) * (0.78 + 0.4 * hash(vec3(bcol, brow, seed))), vec3(0.62, 0.6, 0.55), mortar);
		} else if (pr >= 0.65 && pr < 0.8) {
			pc = vec3(0.2, 0.18, 0.17) * (0.9 + 0.2 * grain);
		} else if (pr >= 0.8 && pr < 0.92) {
			pc = vec3(0.72, 0.71, 0.68) * (0.9 + 0.15 * grain);
		} else if (pr >= 0.92) {
			pc = vec3(0.86, 0.85, 0.8) * (0.92 + 0.1 * grain);
		}
		col = mix(col, pc, pl);
		float ledge = step(0.2, UV.y) * (1.0 - step(0.235, UV.y));
		col = mix(col, col * 1.12 + vec3(0.02), ledge * 0.5 * step(0.3, pr));
	} else {
		col = mix(col, col * 0.5 + vec3(0.04), pl * (nowin ? 0.0 : 1.0));
	}
	float fr = bh(seed, 1.0);
	vec3 fcol = vec3(0.9, 0.9, 0.87);
	if (fr >= 0.5 && fr < 0.75) {
		fcol = vec3(0.32, 0.2, 0.12);
	} else if (fr >= 0.75 && fr < 0.9) {
		fcol = vec3(0.2, 0.21, 0.23);
	} else if (fr >= 0.9) {
		fcol = vec3(0.66, 0.64, 0.58);
	}
	vec3 frame_col = shopwin ? vec3(0.16, 0.16, 0.17) : fcol;
	if (kd == 7) {
		frame_col = vec3(0.92, 0.9, 0.84);
	}
	if (rynek && !shopwin) {
		frame_col = vec3(0.95, 0.94, 0.9);
	}
	col = mix(col, frame_col, max(frame * 0.9, mull));
	if (can && deco) {
		float wcell = hash(vec3(cell, seed + 21.0));
		if (kd == 0 && bh(seed, 4.0) < 0.3) {
			float sx = step(hwin + fw, wx) * step(wx, hwin + fw + 0.1);
			float sy = step(-0.02, wy) * step(wy, wh + 0.02);
			float sh = sx * sy;
			float sr = bh(seed, 5.0);
			vec3 scol = vec3(0.2, 0.4, 0.25);
			if (sr >= 0.3 && sr < 0.55) {
				scol = vec3(0.4, 0.26, 0.16);
			} else if (sr >= 0.55 && sr < 0.75) {
				scol = vec3(0.26, 0.38, 0.58);
			} else if (sr >= 0.75 && sr < 0.88) {
				scol = vec3(0.92, 0.91, 0.87);
			} else if (sr >= 0.88) {
				scol = vec3(0.5, 0.2, 0.15);
			}
			scol *= 0.82 + 0.18 * step(0.5, fract(wy * 18.0));
			col = mix(col, scol, sh);
		}
		bool fbox = (kd == 0 && bh(seed, 6.0) < 0.22) || (kd == 2 && bh(seed, 6.0) < 0.15);
		if (fbox && wcell < 0.75) {
			float fb = step(wx, hwin + 0.03) * step(-0.1, wy) * step(wy, -0.01);
			float up = step(-0.05, wy);
			vec3 bloom = vec3(0.78, 0.18, 0.2);
			float fl = bh(seed, 7.0);
			if (fl >= 0.35 && fl < 0.6) {
				bloom = vec3(0.85, 0.45, 0.65);
			} else if (fl >= 0.6 && fl < 0.8) {
				bloom = vec3(0.9, 0.78, 0.2);
			} else if (fl >= 0.8) {
				bloom = vec3(0.92, 0.92, 0.88);
			}
			vec3 leaf = mix(vec3(0.16, 0.3, 0.12), bloom, step(0.55, hash(vec3(floor(f.x * 22.0), cell.y, seed))));
			col = mix(col, mix(vec3(0.34, 0.22, 0.14), leaf, up), fb);
		} else if (bh(seed, 11.0) < 0.5) {
			float sb = step(wx, hwin + 0.05) * step(-0.03, wy) * step(wy, 0.0);
			col = mix(col, vec3(0.82, 0.81, 0.77), sb);
		}
	}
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
	float gt = bh(seed, 12.0);
	glass *= vec3(0.9 + 0.2 * gt, 1.0, 1.1 - 0.2 * gt);
	col = mix(col, glass, inwin);

	ALBEDO = col * (1.0 - 0.12 * wetness);
	ROUGHNESS = mix(0.9, 0.25, inwin);
	SPECULAR = mix(0.3, 0.6, inwin);

	float lit = window_random(ivec3(ivec2(cell), light_seed)) >= (shopwin ? 35 : 55) ? 1.0 : 0.0;
	bool cool = window_random(ivec3(ivec2(cell.yx), 3)) >= 86;
	vec3 lamp = cool ? vec3(0.8, 0.88, 1.0) : vec3(1.0, 0.66, 0.34);
	EMISSION = lamp * inwin * lit * smoothstep(0.15, 0.6, night) * 1.0;
}
