class_name AtmosphereGrade
extends RefCounted

enum K { HOUR, SUN_COLOR, SUN_ENERGY, AMB_COLOR, AMB_ENERGY, HAZE_COLOR, HAZE_K, SAT, CON, LIFT, GAIN, GAMMA, GREEN, CURVE }

const KEYS: Array = [
	[0.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.2, 0.29, 0.56), 0.36, Color(0.04, 0.06, 0.13), 1.0, 0.86, 1.05, Color(0.002, 0.007, 0.024), Color(0.95, 0.99, 1.07), 1.02, 0.9, 0.08],
	[2.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.14, 0.22, 0.5), 0.31, Color(0.022, 0.036, 0.09), 0.9, 0.84, 1.05, Color(0.001, 0.005, 0.022), Color(0.93, 0.98, 1.09), 1.01, 0.9, 0.08],
	[3.5, Color(0.7, 0.76, 0.9), 0.0, Color(0.18, 0.26, 0.52), 0.35, Color(0.045, 0.065, 0.13), 1.2, 0.86, 1.04, Color(0.002, 0.007, 0.022), Color(0.95, 0.99, 1.07), 1.02, 0.92, 0.07],
	[4.5, Color(0.7, 0.76, 0.9), 0.0, Color(0.27, 0.34, 0.56), 0.4, Color(0.11, 0.14, 0.24), 1.7, 0.88, 1.03, Color(0.004, 0.009, 0.024), Color(0.97, 0.99, 1.05), 1.03, 0.95, 0.06],
	[5.5, Color(1.0, 0.62, 0.48), 0.12, Color(0.36, 0.44, 0.64), 0.42, Color(0.46, 0.52, 0.64), 2.4, 0.9, 1.02, Color(0.01, 0.015, 0.03), Color(0.98, 0.99, 1.02), 1.06, 1.0, 0.08],
	[6.5, Color(1.0, 0.74, 0.5), 2.3, Color(0.5, 0.58, 0.88), 0.4, Color(0.92, 0.78, 0.68), 2.2, 1.06, 1.05, Color(0.01, 0.01, 0.02), Color(1.03, 1.0, 0.98), 1.08, 0.95, 0.14],
	[8.0, Color(1.0, 0.88, 0.72), 1.45, Color(0.62, 0.7, 0.84), 0.36, Color(0.78, 0.78, 0.74), 1.6, 1.0, 1.05, Color(0.01, 0.01, 0.012), Color(1.02, 1.0, 0.97), 1.04, 0.9, 0.15],
	[12.0, Color(1.0, 0.92, 0.78), 1.6, Color(0.5, 0.63, 0.9), 0.34, Color(0.7, 0.76, 0.8), 0.9, 1.04, 1.07, Color(0.0, 0.004, 0.012), Color(1.02, 1.0, 0.98), 1.02, 0.94, 0.24],
	[16.0, Color(1.0, 0.86, 0.64), 1.65, Color(0.52, 0.6, 0.86), 0.36, Color(0.82, 0.76, 0.64), 1.0, 1.06, 1.06, Color(0.004, 0.005, 0.014), Color(1.02, 1.0, 0.97), 1.03, 0.96, 0.2],
	[17.5, Color(1.0, 0.76, 0.44), 2.7, Color(0.46, 0.54, 0.88), 0.34, Color(0.98, 0.72, 0.5), 1.1, 1.1, 1.07, Color(0.004, 0.006, 0.02), Color(1.03, 1.0, 0.97), 1.03, 0.98, 0.24],
	[18.3, Color(1.0, 0.69, 0.45), 3.3, Color(0.4, 0.46, 0.88), 0.35, Color(0.98, 0.64, 0.5), 1.1, 1.12, 1.08, Color(0.004, 0.005, 0.026), Color(1.04, 0.99, 0.97), 1.04, 0.98, 0.26],
	[19.0, Color(1.0, 0.5, 0.36), 2.2, Color(0.4, 0.45, 0.76), 0.42, Color(0.8, 0.46, 0.56), 1.3, 1.1, 1.06, Color(0.006, 0.005, 0.032), Color(1.03, 0.98, 1.0), 1.05, 1.0, 0.18],
	[19.6, Color(0.6, 0.45, 0.7), 0.0, Color(0.34, 0.4, 0.62), 0.48, Color(0.36, 0.31, 0.44), 1.4, 0.98, 1.02, Color(0.01, 0.01, 0.036), Color(0.98, 0.98, 1.04), 1.05, 1.0, 0.08],
	[20.7, Color(0.7, 0.76, 0.9), 0.0, Color(0.26, 0.33, 0.62), 0.44, Color(0.12, 0.13, 0.25), 1.1, 0.92, 1.03, Color(0.003, 0.007, 0.026), Color(0.96, 0.98, 1.06), 1.04, 0.94, 0.07],
	[22.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.23, 0.31, 0.58), 0.4, Color(0.06, 0.08, 0.16), 1.0, 0.88, 1.04, Color(0.003, 0.007, 0.024), Color(0.95, 0.99, 1.07), 1.03, 0.92, 0.08],
]

enum Place { RURAL, VILLAGE, TOWN, CITY }

const CITY_AMB := Color(0.56, 0.42, 0.36)
const CITY_HAZE := Color(0.4, 0.24, 0.16)


static func night_depth(hour: float) -> float:
	var x := absf(fposmod(hour + 10.0, 24.0) - 12.0)
	return 1.0 - smoothstep(0.8, 4.2, x)


static func sun_warm(hour: float) -> float:
	var h := fposmod(hour, 24.0)
	var eve := smoothstep(16.6, 18.1, h) * (1.0 - smoothstep(19.0, 19.9, h))
	var morn := smoothstep(5.2, 6.2, h) * (1.0 - smoothstep(7.0, 8.4, h)) * 0.55
	return maxf(eve, morn)


static func sun_pitch(hour: float, elev: float) -> float:
	var pitch := lerpf(9.0, 62.0, clampf(elev, 0.0, 1.0))
	if hour > 12.0:
		var low := lerpf(24.0, 5.0, smoothstep(17.6, 19.5, hour))
		pitch = lerpf(pitch, low, smoothstep(16.6, 18.1, hour))
	return pitch


static func place_glow(g: Array, depth: float, pollution: float) -> Array:
	var out := g.duplicate()
	var w := clampf(pollution, 0.0, 1.0)
	var amb: Color = g[K.AMB_COLOR]
	out[K.AMB_COLOR] = amb.lerp(CITY_AMB, w * 0.6)
	out[K.AMB_ENERGY] = float(g[K.AMB_ENERGY]) * (1.0 + w * lerpf(0.4, 1.4, depth))
	var haze: Color = g[K.HAZE_COLOR]
	out[K.HAZE_COLOR] = haze.lerp(CITY_HAZE, w * lerpf(0.5, 0.75, depth))
	out[K.HAZE_K] = float(g[K.HAZE_K]) * (1.0 + w * 0.5)
	out[K.SAT] = float(g[K.SAT]) + w * 0.12
	return out


static func sample(hour: float) -> Array:
	var h := fposmod(hour, 24.0)
	var n := KEYS.size()
	var a: Array = KEYS[n - 1]
	var b: Array = KEYS[0]
	var ha: float = float(a[0]) - 24.0
	var hb: float = float(b[0])
	for i in n:
		var k: Array = KEYS[i]
		if float(k[0]) <= h:
			a = k
			ha = float(k[0])
			b = KEYS[(i + 1) % n]
			hb = float(b[0]) + (24.0 if i == n - 1 else 0.0)
	var t := smoothstep(0.0, 1.0, (h - ha) / maxf(hb - ha, 0.001))
	var out: Array = []
	for j in a.size():
		var va: Variant = a[j]
		var vb: Variant = b[j]
		if va is Color:
			out.append((va as Color).lerp(vb as Color, t))
		else:
			out.append(lerpf(float(va), float(vb), t))
	out[0] = h
	return out
