shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/unmarked.gdshaderinc"
#include "res://shaders/aa_lines.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/egg_inc.gdshaderinc"
#include "res://shaders/window_lights.gdshaderinc"
#include "res://shaders/window_room.gdshaderinc"

global uniform float night;
global uniform vec4 sun_glow;
global uniform vec3 sun_dir;
global uniform float wetness;

varying vec3 wpos;
varying flat vec2 info;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float bh(float seed, float k) {
	return fract(sin(seed * 12.9898 + k * 78.233) * 43758.5453);
}


void panel_surface(int ptype, vec2 uv, vec3 wp, vec3 tint, float seed, float grain, vec3 base, out vec3 alb, out float rough, out float spec, out vec3 emis) {
	float along = wp.x + wp.z;
	vec3 c = base;
	rough = 0.8;
	spec = 0.3;
	emis = vec3(0.0);
	if (ptype == 0) {
		float slat = fract(wp.y * 9.0);
		c = tint * (0.78 + 0.22 * mix(0.73, smoothstep(0.0, 0.5, slat) * (1.0 - 0.3 * smoothstep(0.85, 1.0, slat)), aa_keep(wp.y * 9.0)));
		c *= 0.9 + 0.1 * grain;
		rough = 0.5;
		spec = 0.5;
	} else if (ptype == 1) {
		float sec = fract(wp.y * 2.2);
		float groove = 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.05, sec)) ;
		float rib = 0.94 + 0.06 * step(0.5, fract(sec * 4.0));
		c = tint * groove * rib * (0.92 + 0.1 * grain);
		rough = 0.45;
		spec = 0.45;
	} else if (ptype == 6) {
		float slat = fract(wp.y*9.5);
		c = tint * mix(0.52, 1.0, mix(0.88, smoothstep(0.0,0.24,slat), aa_keep(wp.y*9.5)));
		float cut = abs(uv.x-0.5) + 1.4*abs(uv.y-0.53);
		c *= mix(0.16,1.0,smoothstep(0.12,0.14,cut));
	} else if (ptype == 8 || ptype == 9) {
		float seam = aa_line(uv.x*3.0, 0.034);
		c = tint * mix(0.93,0.48,seam);
		if (ptype == 8) {
			c += vec3(0.04,0.08,0.12) * (1.0 + 0.6*sin(wp.x+wp.z+wp.y*2.0));
			rough = 0.16;
			spec = 0.75;
		}
	} else if (ptype == 2 || ptype == 3) {
		float h = clamp(uv.y * 0.5 + 0.2, 0.0, 1.0);
		vec3 gl = mix(vec3(0.09, 0.11, 0.14), vec3(0.34, 0.4, 0.46), h);
		if (ptype == 3) {
			gl = mix(vec3(0.2, 0.28, 0.33), vec3(0.55, 0.65, 0.72), h);
		}
		
		float bar = aa_line(uv.x * (ptype == 3 ? 4.0 : 3.0), 0.06) + step(abs(fract(wp.y * 0.55) - 0.5), 0.015);
		c = mix(gl, tint * 0.8, clamp(bar, 0.0, 1.0));
		rough = 0.12;
		spec = 0.8;
	} else {
		float pl = floor(along * 3.2);
		float edge = 1.0 - aa_line(along * 3.2, 0.06);
		c = tint * (0.8 + 0.3 * hash(vec3(pl, 0.0, seed))) * mix(0.6, 1.0, edge);
		float br = step(abs(fract(wp.y * 0.6) - 0.5), 0.03);
		c = mix(c, tint * 0.6, br);
	}
	alb = c;
}

vec3 facade_finish(int fin, int kd, vec3 base, vec3 vcol, vec3 wp, vec2 uv, float seed, float grain, float along) {
	vec3 c = base;
	if (fin == 1) {
		float brow = floor(wp.y * 4.0);
		float boff = 0.5 * mod(brow, 2.0);
		float bu = along * 1.1 + boff;
		float mortar = min(aa_line(wp.y * 4.0, 0.1) + aa_line(bu, 0.05), 1.0);
		vec3 g = vcol * (0.8 + 0.3 * mix(0.5, hash(vec3(floor(bu), brow, seed)), aa_keep(wp.y * 6.0))) * (0.9 + 0.15 * grain);
		c = mix(g, g * 0.62 + vec3(0.03), mortar);
	} else if (fin == 2) {
		float brow = floor(wp.y * 12.0);
		float bu = along * 3.6 + 0.5 * mod(brow, 2.0);
		float mortar = min(aa_line(wp.y * 12.0, 0.14) + aa_line(bu, 0.07), 1.0);
		vec3 b = vcol * (0.74 + 0.4 * mix(0.5, hash(vec3(floor(bu), brow, seed)), aa_keep(wp.y * 6.0))) * (0.9 + 0.12 * grain);
		c = mix(b, vec3(0.66, 0.64, 0.58) * (0.9 + 0.1 * grain), mortar);
	} else if (fin == 3) {
		vec2 pc = floor(vec2(along * 0.3, wp.y * 0.45));
		float cover = 0.35 + 0.5 * bh(seed, 24.0);
		float on = step(hash(vec3(pc, seed + 3.0)), cover);
		vec3 foam = vec3(0.92, 0.91, 0.86);
		if (bh(seed, 25.0) < 0.3) {
			foam = vec3(0.9, 0.84, 0.62);
		} else if (bh(seed, 25.0) < 0.5) {
			foam = vec3(0.8, 0.86, 0.9);
		}
		float seam = min(aa_line(along * 1.0, 0.03) + aa_line(wp.y * 2.0, 0.04), 1.0);
		vec2 dw = fract(vec2(along * 2.0, wp.y * 2.0)) - 0.5;
		float dowel = 1.0 - smoothstep(0.03, 0.06, length(dw));
		vec3 fc = foam * (0.9 + 0.1 * grain) * (1.0 - 0.1 * seam);
		fc = mix(fc, fc * 0.7, dowel * 0.5);
		c = mix(base * 0.93, fc, on);
	} else if (fin == 4) {
		float lowzone = 1.0 - step(1.0, uv.y);
		vec3 t2 = vec3(0.45, 0.32, 0.26);
		float tr = bh(seed, 21.0);
		if (tr >= 0.25 && tr < 0.5) {
			t2 = vec3(0.3, 0.42, 0.5);
		} else if (tr >= 0.5 && tr < 0.72) {
			t2 = vec3(0.35, 0.45, 0.33);
		} else if (tr >= 0.72) {
			t2 = vec3(0.55, 0.52, 0.48);
		}
		float line = step(abs(uv.y - 1.0), 0.03);
		c = mix(base, t2 * (0.9 + 0.15 * grain), lowzone * 0.82);
		c = mix(c, vec3(0.9, 0.89, 0.85), line * 0.8);
	} else if (fin == 5) {
		float dado = 1.0 - step(0.3, uv.y);
		vec2 tp = floor(vec2(along * 7.0, wp.y * 7.0));
		float th = hash(vec3(tp, seed));
		vec3 tcol = th < 0.34 ? vec3(0.72, 0.6, 0.38) : (th < 0.67 ? vec3(0.45, 0.5, 0.52) : vec3(0.8, 0.78, 0.72));
		tcol *= 1.0 - 0.18 * aa_line(along * 7.0, 0.1) - 0.18 * aa_line(wp.y * 7.0, 0.1);
		c = mix(base, tcol, dado);
		float band = step(abs(uv.y - 0.9), 0.05);
		vec2 bp = floor(vec2(along * 9.0, wp.y * 9.0));
		float bt = hash(vec3(bp, seed + 5.0));
		vec3 bcol = bt < 0.5 ? vec3(0.2, 0.42, 0.55) : vec3(0.88, 0.84, 0.7);
		c = mix(c, bcol, band * 0.9);
	} else if (fin == 6) {
		float board = fract(wp.y * 5.5);
		float edge = mix(0.9, smoothstep(0.0, 0.12, board) * (1.0 - 0.25 * smoothstep(0.85, 1.0, board)), aa_keep(wp.y * 5.5));
		float lane = floor(wp.y * 5.5);
		float plank = 0.82 + 0.28 * mix(0.5, hash(vec3(lane, floor(along * 0.45), seed)), aa_keep(wp.y * 5.5));
		c = base * plank * mix(0.7, 1.0, edge) * (0.9 + 0.2 * grain);
	} else if (fin == 7) {
		float col_i = floor(uv.x);
		float pr = hash(vec3(col_i, 3.0, seed));
		vec3 t1 = vec3(0.95, 0.78, 0.6);
		vec3 t2 = vec3(0.7, 0.84, 0.72);
		vec3 t3 = vec3(0.7, 0.78, 0.92);
		float pick = bh(seed, 26.0);
		if (pick > 0.5) {
			t1 = vec3(0.92, 0.72, 0.75);
			t2 = vec3(0.95, 0.88, 0.6);
			t3 = vec3(0.82, 0.82, 0.9);
		}
		vec3 panel = pr < 0.34 ? t1 : (pr < 0.67 ? t2 : t3);
		float band = aa_line(uv.y, 0.14);
		float field = mod(floor(uv.y / 2.0)+floor(uv.x/3.0),3.0);
		panel = mix(panel, vcol*0.68, step(1.5,field)*0.74);
		c = mix(base, panel * (0.9 + 0.12 * grain), 0.75);
		c = mix(c, base * 0.8, band * 0.5 * step(0.5, bh(seed, 27.0)));
	} else if (fin == 8) {
		float rib = 0.82 + 0.2 * (1.0 - aa_line(along * 4.0, 0.5)) + 0.06 * sin(along * 25.0) * aa_keep(along * 4.0);
		c = vcol * rib * (0.92 + 0.12 * grain);
		float lap = aa_line(wp.y * 0.4, 0.02);
		c = mix(c, c * 0.7, lap);
	} else if (fin == 9) {
		float stone = 1.0 - step(0.35, uv.y + 0.2 * (grain - 0.5));
		vec2 sp = floor(vec2(along * 3.0, wp.y * 4.0 + 0.5 * mod(floor(along * 3.0), 2.0)));
		vec3 sc = vec3(0.5, 0.48, 0.45) * (0.7 + 0.5 * hash(vec3(sp, seed)));
		c = mix(base, sc, stone);
	}
	return c;
}

float texture_noise(vec3 wp, float along) {
	vec2 q = vec2(along * 0.8, wp.y * 0.9);
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(vec3(i, 1.0));
	float b = hash(vec3(i + vec2(1.0, 0.0), 1.0));
	float c = hash(vec3(i + vec2(0.0, 1.0), 1.0));
	float d = hash(vec3(i + vec2(1.0, 1.0), 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 facade_wear(int wear, vec3 base, vec3 wp, vec2 uv, float seed, float grain, float along, float streak) {
	vec3 c = base;
	if (wear <= 0) {
		return c;
	}
	if ((wear & 1) != 0) {
		float edge = uv.y + 0.28 * (grain - 0.5);
		float damp = 1.0 - smoothstep(0.1, 0.62, edge);
		c = mix(c, c * 0.5 + vec3(0.0, 0.025, 0.0), damp * 0.7);
	}
	if ((wear & 2) != 0) {
		float lane = floor(along * 0.8);
		float on = step(0.7, hash(vec3(lane, 1.0, seed)));
		float w = step(abs(fract(along * 0.8) - 0.5), 0.07 + 0.05 * hash(vec3(lane, 2.0, seed)));
		float fade = smoothstep(0.0, 1.2, uv.y) * (0.5 + 0.5 * streak);
		c = mix(c, vec3(0.42, 0.24, 0.14), on * w * fade * 0.7);
	}
	if ((wear & 4) != 0) {
		float soot = 0.78 + 0.22 * streak;
		float patch = smoothstep(0.62, 0.7, texture_noise(wp, along));
		float shell = smoothstep(0.71,0.78,texture_noise(wp,along)+0.31*(grain-0.5));
		float row = floor(wp.y*10.0);
		float joint = min(aa_line(wp.y*10.0, 0.11) + aa_line(along*3.25+mod(row,2.0)*0.5, 0.07),1.0);
		c = mix(c * soot, vec3(0.37, 0.31, 0.25), patch * 0.49);
		c = mix(c,vec3(0.33,0.13,0.08)+joint*0.15,shell*0.8);
	}
	if ((wear & 8) != 0) {
		float moss = smoothstep(0.58, 0.68, texture_noise(wp * 1.7 + vec3(7.0), along * 1.7));
		float low = 1.0 - smoothstep(0.0, 2.0, uv.y);
		c = mix(c, vec3(0.2, 0.32, 0.14), moss * (0.3 + 0.6 * low) * 0.7);
	}
	return c;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	info = UV2;
}

void fragment() {
	egg_cut(wpos, FRAGCOORD.xy);
	if (info.x < 0.0) {
		ivec2 pixel = clamp(ivec2(UV * vec2(5.0,7.0)),ivec2(0),ivec2(4,6));
		int bit = 5*pixel.y + 4-pixel.x;
		int word = bit < 20 ? int(-info.x)-1 : (int(info.y) & 32767);
		if (((word >> (bit % 20)) & 1) == 0) {
			discard;
		}
		int mode = int(info.y) >> 15;
		ALBEDO = COLOR.rgb;
		ROUGHNESS = 0.54;
		EMISSION = COLOR.rgb * (0.17 + smoothstep(0.1,0.6,night)*(mode==1 ? 0.36 : (mode==2 ? 2.4 : 1.45)));
	} else {
	int kdc = int(info.x + 0.5);
	int wear = kdc / 32;
	kdc -= wear * 32;
	bool gable = kdc >= 16;
	if (gable) {
		kdc -= 16;
	}
	int kd = kdc;
	bool nowin = kd >= 8;
	if (nowin) {
		kd -= 8;
	}
	float st = info.y;
	float code = floor(st / 10.0);
	st -= code * 10.0;
	float winf = floor(code / 10.0);
	int fin = int(code - winf * 10.0 + 0.5);
	int winv = int(winf + 0.5);
	vec2 cell = floor(UV);
	vec2 f = fract(UV);
	float along = wpos.x + wpos.z;
	float grain = texture(tex, vec2(along, wpos.y) * 0.35).r;
	float streak = texture(tex, vec2(along * 0.9, wpos.y * 0.04)).r;
	float seed = floor(COLOR.a * 997.0);
	int light_seed = int(round(COLOR.a * 255.0));
	vec3 base = COLOR.rgb * (0.88 + 0.16 * grain) * (0.92 + 0.12 * streak);
	if (kd == 5) {
		if (int(st+0.5)==7 && fract(UV.x*14.0)>0.21) {
			discard;
		}
		vec3 p_alb;
		float p_rough;
		float p_spec;
		vec3 p_emis;
		panel_surface(int(st + 0.5), UV, wpos, COLOR.rgb, seed, grain, base, p_alb, p_rough, p_spec, p_emis);
		ALBEDO = p_alb;
		ROUGHNESS = unmarked(p_rough);
		SPECULAR = p_spec;
		EMISSION = p_emis;
		float plit = window_random(ivec3(int(floor(wpos.x + wpos.z)), 4, light_seed)) >= 40 ? 1.0 : 0.0;
		if (int(st + 0.5) == 2 || int(st + 0.5) == 3) {
			EMISSION = vec3(1.0, 0.72, 0.4) * plit * smoothstep(0.15, 0.6, night) * 0.7;
		}
	} else {
	bool wallsurf = !nowin || gable;
	if (wallsurf && (kd != 7 || floor(st)==3.0 || floor(st)==4.0)) {
		base = facade_finish(fin, kd, base, COLOR.rgb, wpos, UV, seed, grain, along);
		base = facade_wear(wear, base, wpos, UV, seed, grain, along, streak);
	}
	float dirt = 1.0 - smoothstep(0.0, 1.5, UV.y);
	base *= 1.0 - 0.2 * dirt * (0.4 + grain);
	base *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.7, UV.y)) * (0.8 + 0.4 * grain);

	if (kd == 1 && !nowin && fin == 0) {
		float seam = min(aa_line(UV.x, 0.025) + aa_line(UV.y, 0.03), 1.0);
		base *= 1.0 - 0.28 * seam;
	}
	if (kd == 4) {
		base *= 0.88 + 0.14 * (0.5 + 0.5 * sin(along * 14.0) * aa_keep(along * 2.3));
	}
	if (kd == 6 && (fin == 0 || fin == 6)) {
		float plank = floor(along * 3.0);
		float edge = 1.0 - aa_line(along * 3.0, 0.07);
		base *= (0.82 + 0.3 * hash(vec3(plank, 0.0, seed))) * mix(0.65, 1.0, edge);
	}

	if (kd == 0 && st < 1.95 && fin == 0) {
		float cl = bh(seed, 8.0);
		if (cl < 0.1) {
			float bd = fract(wpos.y * 4.5);
			base *= mix(0.8, 1.0, smoothstep(0.0, 0.18, bd)) * (0.95 + 0.08 * hash(vec3(floor(wpos.y * 4.5), seed, 1.0)));
		} else if (cl < 0.16) {
			float pk = floor(along * 3.0);
			float pe = 1.0 - aa_line(along * 3.0, 0.05);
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
	float fwk = 1.0;
	vec3 fover = vec3(-1.0);
	bool shut = false;
	bool nadok = false;
	bool xbar = false;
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
	if (winv > 0 && (kd == 0 || kd == 1) && !rynek && !shopwin) {
		if (winv == 1) {
			ww *= 0.62;
			wh *= 1.3;
		} else if (winv == 2) {
			ww *= 1.45;
			wh *= 0.7;
			sill += 0.08;
		} else if (winv == 3) {
			ww *= 1.25;
			wh *= 1.25;
		} else if (winv == 4) {
			ww *= 1.3;
			xbar = true;
		} else if (winv == 5) {
			fover = vec3(0.3, 0.19, 0.1);
			fwk = 1.5;
		} else if (winv == 6) {
			fover = vec3(0.96, 0.96, 0.94);
			fwk = 1.9;
		} else if (winv == 7) {
			shut = true;
		} else if (winv == 8) {
			nadok = true;
			fwk = 1.2;
		} else if (winv == 9) {
			arch = true;
		}
	}
	if (winv == 10) {
		ww = 0.89;
		wh = 0.90;
		sill = 0.05;
		arch = false;
		xbar = kd == 2;
		fover = COLOR.rgb;
	} else if (winv == 11) {
		ww = 0.78;
		wh = 0.72;
		sill = 0.06;
		xbar = true;
	} else if (winv == 12) {
		ww = 0.96;
		wh = 0.94;
		sill = 0.04;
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
	float fw = (0.035 + 0.012 * bh(seed, 2.0)) * fwk;
	bool deco = winv < 10 && !rynek && !shopwin && (kd == 0 || kd == 2);
	float mull = 0.0;
	if (can) {
		inwin = step(wx, hwin) * step(0.0, wy) * step(wy, wh);
		float fo = step(wx, hwin + fw) * step(-fw, wy) * step(wy, wh + fw);
		frame = fo * (1.0 - inwin);
		if (kd == 0 || kd == 2 || kd == 1) {
			float mk = winv == 10 ? 0.1 : bh(seed, 3.0);
			float vbar = step(wx, 0.012) * step(mk, 0.45);
			float hbar = step(abs(wy - wh * 0.68), 0.012) * step(0.45, mk) * step(mk, 0.7);
			mull = inwin * max(vbar, hbar);
			if (xbar) {
				mull = inwin * max(step(wx, 0.014), step(abs(wy - wh * 0.55), 0.014));
			}
		}
		if (shopwin) {
			mull = inwin * max(step(wx, 0.008), step(abs(wy - wh * 0.8), 0.011));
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
			float mortar = min(step(bx, 0.08) + aa_line(wpos.y * 7.0, 0.12), 1.0);
			pc = mix(vec3(0.5, 0.26, 0.2) * (0.78 + 0.4 * mix(0.5, hash(vec3(bcol, brow, seed)), aa_keep(wpos.y * 7.0))), vec3(0.62, 0.6, 0.55), mortar);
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
	if (fover.r >= 0.0) {
		frame_col = fover;
	}
	if (kd == 7) {
		frame_col = vec3(0.92, 0.9, 0.84);
	}
	if (rynek && !shopwin) {
		frame_col = vec3(0.95, 0.94, 0.9);
	}
	col = mix(col, frame_col, max(frame * 0.9, mull));
	if (can && nadok) {
		float nr = bh(seed, 22.0);
		vec3 ncol = vec3(0.94, 0.93, 0.88);
		if (nr >= 0.4 && nr < 0.65) {
			ncol = vec3(0.3, 0.5, 0.74);
		} else if (nr >= 0.65 && nr < 0.82) {
			ncol = vec3(0.24, 0.5, 0.38);
		} else if (nr >= 0.82) {
			ncol = vec3(0.55, 0.3, 0.2);
		}
		float side = step(hwin + fw, wx) * step(wx, hwin + fw + 0.075) * step(-0.05, wy) * step(wy, wh + 0.04);
		float crown = step(wx, hwin + fw + 0.1) * step(wh + fw, wy) * step(wy, wh + fw + 0.12 - 0.5 * wx * wx * 3.0);
		float sillb = step(wx, hwin + fw + 0.09) * step(-0.07, wy) * step(wy, -0.02);
		col = mix(col, ncol * (0.92 + 0.1 * grain), max(max(side, crown), sillb));
	}
	if (can && deco) {
		float wcell = hash(vec3(cell, seed + 21.0));
		if (kd == 0 && (bh(seed, 4.0) < 0.3 || shut)) {
			float sx = step(hwin + fw, wx) * step(wx, hwin + fw + 0.1);
			float sy = step(-0.02, wy) * step(wy, wh + 0.02);
			float sh = sx * sy;
			float sr = shut ? bh(seed, 23.0) : bh(seed, 5.0);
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
	float curtain = step(0.6, hash(vec3(cell, seed + 7.0)));
	vec3 ccol = mix(vec3(0.62, 0.54, 0.4), vec3(0.42, 0.52, 0.5), hash(vec3(cell, seed + 11.0)));
	float pane_y = clamp(wy / max(0.01,wh),0.0,1.0);
	float pane_x = (f.x-0.5)/ww;
	float room = hash(vec3(cell,seed+31.0));

	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 tan_view = (VIEW_MATRIX * vec4(normalize(cross(vec3(0.0, 1.0, 0.0), wn) + vec3(0.000001, 0.0, 0.0)), 0.0)).xyz;
	vec3 up_view = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec2 run_t = vec2(dot(dpx, tan_view), dot(dpy, tan_view));
	vec2 run_u = vec2(dFdx(UV.x), dFdy(UV.x));
	vec2 run_h = vec2(dot(dpx, up_view), dot(dpy, up_view));
	vec2 run_v = vec2(dFdx(UV.y), dFdy(UV.y));
	float cell_w = length(run_t) / max(length(run_u), 0.000001);
	float cell_h = length(run_h) / max(length(run_v), 0.000001);
	float win_m = max(wh * cell_h, 0.05);
	float px = max(length(dpx), length(dpy)) / win_m;
	float keep = 1.0 - smoothstep(0.05, 0.11, px);
	bool roomy = shopwin || (kd != 4 && lk != 3 && lk != 8);
	float glow = 0.0;
	float cover = 0.0;
	if (roomy && inwin > 0.0) {
		vec3 flat_room = shopwin ? vec3(0.34, 0.3, 0.25) : vec3(0.27, 0.23, 0.19);
		vec3 inside = flat_room;
		if (keep > 0.0) {
			vec3 ray = vec3(dot(-VIEW, tan_view) * sign(dot(run_t, run_u)), dot(-VIEW, up_view), max(dot(VIEW, NORMAL), 0.12));
			vec2 entry = vec2((f.x - 0.5) * cell_w / win_m, pane_y);
			float half_w = hwin * cell_w / win_m;
			vec4 seen = window_room(entry, ray, half_w, shopwin, cell, seed, px);
			inside = mix(flat_room, seen.rgb, keep);
			glow = seen.a * keep;
			if (!shopwin) {
				float soft = max(px, 0.008);
				vec2 cp = entry + ray.xy * (0.13 / ray.z);
				float drape = curtain * smoothstep(-soft, soft, abs(cp.x) - half_w * (0.62 - 0.16 * cp.y * (1.0 - cp.y) * 4.0));
				inside = mix(inside, ccol * (0.82 + 0.18 * cos(cp.x * 42.0) * keep), drape * keep);
				vec2 bp = entry + ray.xy * (0.06 / ray.z);
				float drop = 0.45 + 0.4 * hash(vec3(cell, seed + 20.0));
				float blind = step(0.8, hash(vec3(cell, seed + 33.0))) * smoothstep(-soft, soft, bp.y - drop);
				float slat = mix(0.86, 0.7 + 0.3 * smoothstep(0.1, 0.4, fract(bp.y * 14.0)), keep);
				inside = mix(inside, vec3(0.74, 0.72, 0.64) * slat, blind);
				cover = max(drape * 0.5, blind * 0.75) * keep;
			}
		}
		float sheen = 0.1 + 0.2 * pane_y + 0.12 * smoothstep(0.1, 0.0, abs(fract((pane_x * ww * cell_w / win_m + pane_y) * 0.55 + hash(vec3(cell, seed + 75.0))) - 0.5) - 0.09) * keep;
		glass = mix(inside * (shopwin ? 0.82 : 0.66), vec3(0.34, 0.43, 0.54), sheen);
	}
	float pot = (shopwin ? 0.0 : 1.0)*step(room,0.17)*step(abs(pane_x+0.19),0.072)*step(pane_y,0.13);
	float leaves = (shopwin ? 0.0 : 1.0)*step(room,0.17)*step(length(vec2(pane_x+0.19,pane_y-0.17)),0.09+0.03*sin(pane_x*93.0));
	glass = mix(glass,vec3(0.31,0.11,0.05),pot);
	glass = mix(glass,vec3(0.065,0.21,0.055),leaves);
	float gt = bh(seed, 12.0);
	glass *= vec3(0.9 + 0.2 * gt, 1.0, 1.1 - 0.2 * gt);
	inwin *= 1.0 - mull;
	float recess = 1.0;
	if (frame + inwin > 0.0) {
		float side_gap = hwin - wx;
		float head_gap = wh - wy;
		float border = min(side_gap, min(head_gap, wy));
		float bevel = smoothstep(-fw, 0.0, border);
		col *= mix(1.0, 1.12 - 0.52 * bevel, frame);
		float contact = smoothstep(0.0, fw * 1.35, border);
		float shade = smoothstep(0.0, fw * 2.8, min(head_gap, side_gap * 1.8));
		recess = (0.48 + 0.52 * contact) * (0.62 + 0.38 * shade);
		glass *= recess;
	}
	col = mix(col, glass, inwin);

	ALBEDO = col * (1.0 - 0.12 * wetness);
	ROUGHNESS = unmarked(mix(0.9, 0.25, inwin));
	SPECULAR = mix(0.3, 0.6, inwin);

	float lit = window_random(ivec3(ivec2(cell), light_seed)) >= (shopwin ? 35 : 55) ? 1.0 : 0.0;
	bool cool = window_random(ivec3(ivec2(cell.yx), 3)) >= 93;
	vec3 lamp = cool ? vec3(0.62, 0.8, 1.0) : mix(vec3(1.0, 0.5, 0.17), vec3(1.0, 0.68, 0.3), hash(vec3(cell, seed + 41.0)));
	lamp *= 0.55 + 0.6 * hash(vec3(cell, seed + 43.0));
	float tv = step(0.71,room)*step(room,0.81)*(0.55+0.45*sin(TIME*9.2+seed)*sin(TIME*3.8));
	lamp = mix(lamp,vec3(0.28,0.54,1.0),tv*0.84);
	if (roomy) {
		vec3 shown = glass / max(recess, 0.05);
		lamp *= 0.1 + shown * 1.25 + glow * 0.6;
	}
	EMISSION = lamp * recess * inwin * lit * smoothstep(0.15, 0.6, night) * (1.0 - 0.67*cover) * (1.0-max(pot,leaves));
	vec3 wnorm = wn;
	float refl_sun = pow(clamp(dot(wnorm, normalize(vec3(sun_dir.x, 0.0, sun_dir.z) + vec3(0.0001))), 0.0, 1.0), 2.5);
	EMISSION += sun_glow.rgb * sun_glow.a * recess * inwin * refl_sun * (shopwin ? 0.5 : 0.8) * (1.0 - lit * smoothstep(0.15, 0.6, night));
	}
}
}
