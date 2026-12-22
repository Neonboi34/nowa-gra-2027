float room_hash(vec2 cell, float k) {
	return fract(sin(dot(vec3(cell, k), vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float room_bar(float v, float half_size, float w) {
	return 1.0 - smoothstep(half_size - w, half_size + w, abs(v));
}

float room_box(vec2 p, vec2 c, vec2 half_size, float w) {
	return room_bar(p.x - c.x, half_size.x, w) * room_bar(p.y - c.y, half_size.y, w);
}

vec3 room_dye(float h) {
	return 0.48 + 0.4 * cos(vec3(0.0, 2.1, 4.2) + 6.28 * h);
}

vec4 window_room(vec2 entry, vec3 ray, float half_w, bool shop, vec2 cell, float seed, float px) {
	float kind = floor(room_hash(cell * vec2(0.0, 1.0), seed + 61.0) * 3.0);
	float depth = shop ? 0.8 : 1.0;
	float rx = max(half_w * 1.15, 0.75);
	float floor_y = shop ? -0.08 : -0.45;
	float ceil_y = 1.18;
	vec3 wall = shop ? mix(vec3(0.5, 0.47, 0.4), vec3(0.3, 0.4, 0.42), room_hash(cell, seed + 62.0)) : mix(vec3(0.55, 0.46, 0.34), vec3(0.36, 0.44, 0.42), room_hash(cell, seed + 62.0));
	if (!shop && room_hash(cell, seed + 63.0) < 0.3) {
		wall = vec3(0.52, 0.32, 0.27);
	}
	vec3 start = vec3(clamp(entry.x, -rx + 0.001, rx - 0.001), clamp(entry.y, floor_y + 0.001, ceil_y - 0.001), 0.0);
	float tx = ((ray.x >= 0.0 ? rx : -rx) - start.x) / (abs(ray.x) < 0.0001 ? 0.0001 : ray.x);
	float ty = ((ray.y >= 0.0 ? ceil_y : floor_y) - start.y) / (abs(ray.y) < 0.0001 ? 0.0001 : ray.y);
	float tz = depth / ray.z;
	float t = min(min(tx, ty), tz);
	vec3 hit = start + ray * t;
	float w = max(px, 0.006);
	vec3 c = wall;
	float glow = 0.0;
	if (t == tz) {
		if (shop) {
			float shelf = floor((hit.y - floor_y) / 0.26);
			float in_y = fract((hit.y - floor_y) / 0.26) * 0.26;
			float slot = floor(hit.x / 0.13);
			float sx = (fract(hit.x / 0.13) - 0.5) * 0.13;
			float high = 0.08 + 0.13 * room_hash(vec2(slot, shelf), seed);
			float item = room_box(vec2(sx, in_y), vec2(0.0, 0.035 + high * 0.5), vec2(0.045 + 0.012 * room_hash(vec2(shelf, slot), seed), high * 0.5), w);
			item *= step(0.18, room_hash(vec2(slot, shelf), seed + 5.0)) * step(shelf, 3.0);
			c = mix(wall * 0.55, room_dye(room_hash(vec2(slot, shelf), seed + 9.0)), item);
			c = mix(c, vec3(0.3, 0.2, 0.12), room_bar(in_y - 0.018, 0.018, w) * step(shelf, 4.0));
			if (kind > 1.5) {
				float poster = room_box(hit.xy, vec2(0.0, 0.62), vec2(rx * 0.55, 0.34), w);
				vec3 art = mix(room_dye(room_hash(cell, seed + 64.0)), vec3(0.92, 0.88, 0.76), room_bar(length((hit.xy - vec2(-0.12, 0.68)) * vec2(1.0, 1.3)) , 0.16, w));
				art = mix(art, vec3(0.1, 0.1, 0.13), room_bar(hit.y - 0.38, 0.035, w));
				c = mix(c, art, poster);
			}
		} else {
			float px0 = (room_hash(cell, seed + 65.0) - 0.5) * rx;
			c = mix(c, vec3(0.22, 0.14, 0.09), room_box(hit.xy, vec2(px0, 0.66), vec2(0.17, 0.13), w));
			c = mix(c, room_dye(room_hash(cell, seed + 66.0)), room_box(hit.xy, vec2(px0, 0.66), vec2(0.13, 0.09), w));
			float side = px0 > 0.0 ? -1.0 : 1.0;
			c = mix(c, vec3(0.23, 0.14, 0.08), room_box(hit.xy, vec2(side * rx * 0.62, floor_y + 0.55), vec2(rx * 0.24, 0.55), w));
			c = mix(c, vec3(0.5, 0.35, 0.2), room_bar(fract((hit.y - floor_y) / 0.25) - 0.5, 0.04, w * 4.0) * room_box(hit.xy, vec2(side * rx * 0.62, floor_y + 0.55), vec2(rx * 0.2, 0.5), w));
		}
	} else if (t == ty) {
		if (ray.y < 0.0) {
			vec2 tile = hit.xz * (shop ? 4.0 : 7.0);
			float check = shop ? mod(floor(tile.x) + floor(tile.y), 2.0) : room_hash(vec2(floor(tile.x), 0.0), seed) ;
			c = shop ? mix(vec3(0.17, 0.16, 0.15), vec3(0.37, 0.35, 0.31), mix(0.5, check, 1.0 - smoothstep(0.03, 0.09, px))) : vec3(0.34, 0.21, 0.11) * (0.8 + 0.45 * check);
			if (!shop) {
				c = mix(c, room_dye(room_hash(cell, seed + 67.0)) * 0.6, room_box(hit.xz, vec2(0.0, 0.55), vec2(rx * 0.6, 0.3), w));
			}
		} else {
			c = vec3(0.66, 0.64, 0.58);
			glow = room_box(hit.xz, vec2(0.0, 0.45), vec2(rx * 0.5, 0.12), w);
			c = mix(c, vec3(1.0, 0.95, 0.8), glow);
		}
	} else {
		c = wall * 0.72;
		if (shop) {
			c = mix(c, vec3(0.3, 0.2, 0.12), room_bar(fract((hit.y - floor_y) / 0.26) - 0.1, 0.07, w * 3.8) * step(0.25, hit.z));
		}
	}
	c *= 1.0 - 0.34 * clamp(hit.z / depth, 0.0, 1.0);
	float nearest = t;
	float plane_t = (shop ? 0.42 : 0.58) / ray.z;
	vec3 q = start + ray * plane_t;
	if (plane_t < nearest) {
		float a = 0.0;
		vec3 pc = vec3(0.0);
		if (shop && kind > 0.5 && kind < 1.5) {
			float n = max(1.0, floor(rx / 0.38));
			float slot = floor((q.x / rx * 0.5 + 0.5) * n);
			vec2 m = vec2(q.x - ((slot + 0.5) / n * 2.0 - 1.0) * rx, q.y);
			float head = 1.0 - smoothstep(0.065 - w, 0.065 + w, length(m - vec2(0.0, 0.79)));
			float torso = room_bar(m.x, mix(0.075, 0.155, clamp((m.y - 0.36) / 0.34, 0.0, 1.0)), w) * room_bar(m.y - 0.53, 0.18, w);
			float legs = room_bar(abs(m.x) - 0.045, 0.03, w) * room_bar(m.y - 0.19, 0.17, w);
			a = max(head, max(torso, legs));
			pc = mix(vec3(0.78, 0.7, 0.6), room_dye(room_hash(vec2(slot, cell.x), seed + 68.0)), max(torso, legs * 0.6));
		} else if (shop) {
			float cx = (room_hash(cell, seed + 69.0) - 0.5) * rx;
			a = room_box(q.xy, vec2(cx, floor_y + 0.22), vec2(0.34, 0.22), w);
			pc = mix(vec3(0.34, 0.2, 0.12), vec3(0.75, 0.66, 0.46), room_bar(q.y - floor_y - 0.43, 0.035, w));
			float till = room_box(q.xy, vec2(cx - 0.14, floor_y + 0.51), vec2(0.09, 0.07), w);
			pc = mix(pc, vec3(0.13, 0.15, 0.17), till);
			a = max(a, till);
		} else {
			float cx = (room_hash(cell, seed + 69.0) - 0.5) * rx * 1.2;
			float seat = room_box(q.xy, vec2(cx, floor_y + 0.24), vec2(0.34, 0.13), w);
			float back = room_box(q.xy, vec2(cx, floor_y + 0.45), vec2(0.3, 0.14), w);
			float lx = cx > 0.0 ? cx - 0.52 : cx + 0.52;
			float stem = room_box(q.xy, vec2(lx, 0.05), vec2(0.014, 0.3), w);
			float shade = room_bar(q.x - lx, 0.07 + (0.45 - q.y) * 0.4, w) * room_bar(q.y - 0.39, 0.075, w);
			a = max(max(seat, back), max(stem, shade));
			pc = room_dye(room_hash(cell, seed + 70.0)) * (0.5 + 0.12 * seat);
			pc = mix(pc, vec3(0.1), stem);
			pc = mix(pc, vec3(1.0, 0.82, 0.5), shade);
			glow = max(glow * (1.0 - a), shade);
		}
		if (a > 0.001) {
			c = mix(c, pc * 0.9, a);
			nearest = a > 0.5 ? plane_t : nearest;
		}
	}
	if (shop && ray.y < 0.0) {
		float top_y = floor_y + 0.2;
		float st = (start.y - top_y) / -ray.y;
		vec3 s = start + ray * st;
		if (st > 0.0 && st < nearest && s.z > 0.05 && s.z < 0.32) {
			float slot = floor(s.x / 0.2);
			vec2 d = vec2((fract(s.x / 0.2) - 0.5) * 0.2, s.z - 0.2);
			float item = room_box(d, vec2(0.0), vec2(0.07, 0.055), w);
			c = mix(vec3(0.46, 0.37, 0.25), vec3(0.16, 0.12, 0.09), item);
			nearest = st;
		}
		float gt = 0.2 / ray.z;
		vec3 g = start + ray * gt;
		if (gt < nearest && !(kind > 0.5 && kind < 1.5)) {
			float slot = floor(g.x / 0.2);
			float gx = (fract(g.x / 0.2) - 0.5) * 0.2;
			float high = 0.06 + 0.15 * room_hash(vec2(slot, cell.x), seed + 73.0);
			float narrow = 0.045 + 0.04 * room_hash(vec2(slot, 7.0), seed + 74.0);
			float item = room_box(vec2(gx, g.y), vec2(0.0, top_y + high * 0.5), vec2(narrow, high * 0.5), w) * step(0.3, room_hash(vec2(slot, cell.x), seed + 72.0));
			vec3 dye = mix(vec3(0.5, 0.42, 0.3), room_dye(room_hash(vec2(slot, 2.0), seed + 71.0)), 0.7);
			c = mix(c, dye * (0.75 + 0.35 * step(gx, -narrow * 0.3)), item);
			nearest = item > 0.5 ? gt : nearest;
		}
		float ft = 0.05 / ray.z;
		vec3 fp = start + ray * ft;
		if (ft < nearest && fp.y < top_y) {
			c = vec3(0.36, 0.24, 0.15) * (0.85 + 0.3 * room_bar(fract(fp.x * 3.0) - 0.5, 0.4, w * 3.0));
		}
	}
	return vec4(c, glow);
}
