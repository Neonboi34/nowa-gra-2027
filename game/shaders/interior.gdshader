shader_type spatial;
render_mode cull_back;

#include "res://shaders/unmarked.gdshaderinc"

varying vec2 info;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	info = UV2;
}

void fragment() {
	int pat = int(info.x + 0.5);
	float par = info.y;
	vec3 c = COLOR.rgb;
	vec2 uv = UV;
	float rough = 0.9;
	float spec = 0.2;
	if (pat == 1) {
		float cw = 0.42;
		float col = floor(uv.x / cw);
		float lx = fract(uv.x / cw) * cw;
		float side = mod(col, 2.0);
		float d = (uv.y + mix(lx, cw - lx, side)) / 0.2;
		float id = h21(vec2(col, floor(d)));
		c *= 0.86 + 0.3 * id;
		c *= 0.96 + 0.08 * vnoise(vec2(uv.x * 3.0, d * 9.0));
		if (fract(d) < 0.08 || lx < 0.015) {
			c *= 0.66;
		}
		rough = 0.55;
	} else if (pat == 2) {
		float row = floor(uv.x / 0.27);
		float off = h21(vec2(row, 3.0)) * 2.0;
		float seg = floor((uv.y + off) / 2.1);
		c *= 0.84 + 0.3 * h21(vec2(row, seg));
		c *= 0.93 + 0.14 * vnoise(vec2(uv.x * 30.0, uv.y * 2.0));
		if (fract(uv.x / 0.27) < 0.06 || fract((uv.y + off) / 2.1) < 0.008) {
			c *= 0.6;
		}
		rough = 0.65;
	} else if (pat == 3) {
		float s = h21(floor(uv * 11.0));
		c *= 0.95 + 0.1 * vnoise(uv * 3.0);
		if (s > 0.86) {
			c = mix(c, vec3(0.92, 0.9, 0.84), 0.32);
		} else if (s < 0.1) {
			c = mix(c, vec3(0.2, 0.17, 0.15), 0.28);
		} else if (s < 0.17) {
			c = mix(c, vec3(0.62, 0.3, 0.22), 0.26);
		}
		vec2 g = fract(uv / 1.5);
		if (g.x < 0.012 || g.y < 0.012) {
			c *= 0.6;
		}
		rough = 0.4;
	} else if (pat == 4) {
		vec2 cell = floor(uv / 0.4);
		if (par > 0.5 && mod(cell.x + cell.y, 2.0) > 0.5) {
			c *= 0.55;
		}
		c *= 0.94 + 0.1 * h21(cell);
		vec2 g = fract(uv / 0.4);
		if (g.x < 0.04 || g.y < 0.04) {
			c = c * 0.6 + vec3(0.06);
		}
		rough = 0.35;
		spec = 0.35;
	} else if (pat == 5) {
		vec2 cell = floor(uv / 0.6);
		c *= mod(cell.x + cell.y, 2.0) > 0.5 ? 0.9 : 1.03;
		c *= 0.94 + 0.12 * h21(floor(uv * 22.0));
		rough = 0.5;
	} else if (pat == 6) {
		c *= 0.82 + 0.26 * vnoise(uv * 0.9) + 0.1 * vnoise(uv * 7.0);
	} else if (pat == 7) {
		float s = fract(uv.x / 0.36);
		if (s < 0.45) {
			c *= 0.87;
		}
		if (abs(s - 0.72) < 0.035) {
			c = mix(c, vec3(0.95, 0.88, 0.62), 0.45);
		}
	} else if (pat == 8) {
		vec2 g = uv / vec2(0.46, 0.5);
		g.x += mod(floor(g.y), 2.0) * 0.5;
		vec2 f = (fract(g) - 0.5) * vec2(0.46, 0.5);
		float r = length(f);
		float a = atan(f.y, f.x);
		if (r < 0.085 * (0.75 + 0.25 * cos(a * 5.0))) {
			c = mix(c, vec3(0.72, 0.28, 0.24), 0.5);
		}
		if (r < 0.026) {
			c = vec3(0.92, 0.74, 0.3);
		}
		if (length(f - vec2(0.09, -0.07)) < 0.04) {
			c = mix(c, vec3(0.3, 0.45, 0.24), 0.55);
		}
	} else if (pat == 9) {
		vec2 f = abs(fract(uv / vec2(0.5, 0.66)) - 0.5);
		float d = f.x + f.y;
		if (abs(d - 0.34) < 0.05) {
			c *= 0.72;
		} else if (d < 0.14) {
			c = mix(c, vec3(0.86, 0.68, 0.32), 0.5);
		}
	} else if (pat == 10) {
		if (uv.y < par) {
			c *= 0.97 + 0.05 * vnoise(uv * 5.0);
			rough = 0.35;
			spec = 0.4;
		} else {
			c = vec3(0.86, 0.82, 0.71) * (0.95 + 0.08 * vnoise(uv * 2.0));
		}
		if (abs(uv.y - par) < 0.04) {
			c *= 0.4;
		}
	} else if (pat == 11) {
		if (uv.y < par) {
			vec2 g = fract(uv / vec2(0.3, 0.3));
			c = vec3(0.86, 0.88, 0.86) * (0.95 + 0.08 * h21(floor(uv / 0.3)));
			if (abs(floor(uv.y / 0.3) - floor(par / 0.3) + 1.0) < 0.5) {
				c = COLOR.rgb * 0.8;
			}
			if (g.x < 0.05 || g.y < 0.05) {
				c *= 0.7;
			}
			rough = 0.25;
			spec = 0.5;
		}
	} else if (pat == 12) {
		if (uv.y < par) {
			float b = floor(uv.x / 0.17);
			c = vec3(0.56, 0.35, 0.17) * (0.82 + 0.34 * h21(vec2(b, 1.0)));
			c *= 0.9 + 0.2 * vnoise(vec2(uv.x * 40.0, uv.y * 3.0));
			if (fract(uv.x / 0.17) < 0.1) {
				c *= 0.55;
			}
			rough = 0.45;
		}
		if (abs(uv.y - par) < 0.05) {
			c = vec3(0.32, 0.19, 0.09);
		}
	} else if (pat == 13) {
		float row = floor(uv.y / 0.16);
		float x = uv.x / 0.42 + mod(row, 2.0) * 0.5;
		c *= 0.75 + 0.45 * h21(vec2(floor(x), row));
		c *= 0.9 + 0.2 * vnoise(uv * 14.0);
		if (fract(uv.y / 0.16) < 0.13 || fract(x) < 0.045) {
			c = vec3(0.62, 0.58, 0.5);
		}
	} else if (pat == 14) {
		float g = vnoise(vec2((uv.x + uv.y) * 3.0, (uv.y - uv.x) * 22.0));
		c *= 0.92 + 0.15 * g;
		rough = 0.45;
		spec = 0.3;
	} else if (pat == 15) {
		c *= 0.9 + 0.2 * h21(floor(uv * 26.0));
		rough = 1.0;
		spec = 0.05;
	} else if (pat == 16) {
		vec2 p = uv - 0.5;
		float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
		vec3 alt = par > 0.5 ? vec3(0.86, 0.76, 0.52) : vec3(0.12, 0.14, 0.26);
		if (edge < 0.035) {
			c *= 0.55;
		} else if (edge < 0.11) {
			c = mix(c, alt, 0.75);
			if (fract((uv.x + uv.y) * 22.0) < 0.3 && edge > 0.055 && edge < 0.09) {
				c = COLOR.rgb;
			}
		} else {
			vec2 f = abs(fract(uv * vec2(4.0, 3.0)) - 0.5);
			if (abs(f.x + f.y - 0.36) < 0.07) {
				c = mix(c, alt, 0.6);
			}
			float m = abs(p.x) * 1.5 + abs(p.y) * 1.9;
			if (m < 0.42) {
				c = mix(COLOR.rgb, alt, fract(m * 9.0) < 0.45 ? 0.8 : 0.15);
			}
		}
		c *= 0.9 + 0.18 * h21(floor(uv * 90.0));
		rough = 1.0;
		spec = 0.03;
	} else if (pat == 17) {
		vec2 g = fract(uv / 0.22);
		float a = step(0.5, g.x);
		float b = step(0.5, g.y);
		c = mix(c, vec3(0.93, 0.91, 0.85), (a + b) * 0.36);
	} else if (pat == 18) {
		rough = 0.22;
		spec = 0.55;
	} else if (pat == 19) {
		rough = 0.4;
		spec = 0.6;
		METALLIC = 0.45;
	} else {
		c *= 0.965 + 0.07 * vnoise(uv * 3.0);
	}
	ALBEDO = pow(c, vec3(1.9));
	ROUGHNESS = unmarked(rough);
	SPECULAR = spec;
}
