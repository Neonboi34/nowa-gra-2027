class_name AtmosphereGrade
extends RefCounted

enum K { HOUR, SUN_COLOR, SUN_ENERGY, AMB_COLOR, AMB_ENERGY, HAZE_COLOR, HAZE_K, SAT, CON, LIFT, GAIN, GAMMA, GREEN, CURVE }

const KEYS: Array = [
	[0.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.23, 0.27, 0.41), 0.3, Color(0.05, 0.06, 0.1), 1.0, 0.6, 1.02, Color(0.004, 0.008, 0.017), Color(0.97, 0.99, 1.03), 1.0, 1.0, 0.05],
	[2.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.15, 0.21, 0.4), 0.26, Color(0.025, 0.036, 0.075), 0.9, 0.58, 1.03, Color(0.002, 0.006, 0.018), Color(0.95, 0.98, 1.06), 1.0, 1.0, 0.05],
	[3.5, Color(0.7, 0.76, 0.9), 0.0, Color(0.2, 0.25, 0.4), 0.3, Color(0.05, 0.065, 0.11), 1.2, 0.6, 1.02, Color(0.004, 0.008, 0.018), Color(0.97, 0.99, 1.03), 1.0, 1.0, 0.05],
	[4.5, Color(0.7, 0.76, 0.9), 0.0, Color(0.27, 0.32, 0.47), 0.36, Color(0.1, 0.12, 0.2), 1.7, 0.68, 1.02, Color(0.005, 0.01, 0.022), Color(0.97, 0.99, 1.03), 1.02, 1.0, 0.05],
	[5.5, Color(1.0, 0.62, 0.48), 0.12, Color(0.36, 0.44, 0.64), 0.42, Color(0.46, 0.52, 0.64), 2.4, 0.9, 1.02, Color(0.01, 0.015, 0.03), Color(0.98, 0.99, 1.02), 1.06, 1.0, 0.08],
	[6.5, Color(1.0, 0.72, 0.46), 1.5, Color(0.6, 0.62, 0.78), 0.42, Color(0.9, 0.74, 0.6), 2.6, 1.05, 1.03, Color(0.03, 0.018, 0.008), Color(1.04, 1.0, 0.94), 1.1, 0.95, 0.1],
	[8.0, Color(1.0, 0.88, 0.72), 1.45, Color(0.62, 0.7, 0.84), 0.36, Color(0.78, 0.78, 0.74), 1.6, 1.0, 1.05, Color(0.01, 0.01, 0.012), Color(1.02, 1.0, 0.97), 1.04, 0.9, 0.15],
	[12.0, Color(1.0, 0.9, 0.78), 1.4, Color(0.56, 0.66, 0.84), 0.32, Color(0.74, 0.72, 0.66), 1.0, 0.94, 1.06, Color(0.0, 0.005, 0.015), Color(1.0, 1.0, 1.0), 1.0, 0.86, 0.22],
	[16.0, Color(1.0, 0.86, 0.68), 1.4, Color(0.6, 0.66, 0.8), 0.34, Color(0.74, 0.68, 0.58), 1.0, 1.0, 1.05, Color(0.005, 0.005, 0.012), Color(1.02, 1.0, 0.96), 1.02, 0.9, 0.18],
	[17.5, Color(1.0, 0.76, 0.42), 1.75, Color(0.66, 0.62, 0.72), 0.4, Color(0.98, 0.7, 0.44), 1.3, 1.12, 1.04, Color(0.02, 0.012, 0.008), Color(1.04, 1.0, 0.94), 1.05, 1.2, 0.1],
	[18.3, Color(1.0, 0.56, 0.28), 2.1, Color(0.66, 0.54, 0.64), 0.42, Color(1.0, 0.62, 0.42), 1.35, 1.1, 1.03, Color(0.03, 0.012, 0.014), Color(1.05, 0.98, 0.93), 1.05, 1.25, 0.09],
	[19.0, Color(0.95, 0.38, 0.3), 0.9, Color(0.56, 0.42, 0.58), 0.4, Color(0.86, 0.46, 0.48), 1.5, 1.04, 1.02, Color(0.025, 0.01, 0.022), Color(1.03, 0.97, 0.99), 1.04, 1.1, 0.07],
	[19.6, Color(0.6, 0.45, 0.7), 0.0, Color(0.4, 0.35, 0.56), 0.4, Color(0.42, 0.28, 0.46), 1.4, 0.92, 1.0, Color(0.012, 0.012, 0.035), Color(0.97, 0.98, 1.04), 1.04, 1.0, 0.06],
	[20.7, Color(0.7, 0.76, 0.9), 0.0, Color(0.29, 0.33, 0.45), 0.38, Color(0.12, 0.13, 0.2), 1.1, 0.7, 1.02, Color(0.004, 0.008, 0.018), Color(0.97, 0.99, 1.03), 1.02, 1.0, 0.05],
	[22.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.26, 0.29, 0.4), 0.34, Color(0.07, 0.08, 0.11), 1.0, 0.63, 1.02, Color(0.004, 0.008, 0.016), Color(0.97, 0.99, 1.03), 1.0, 1.0, 0.05],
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
		var low := lerpf(13.0, 3.0, smoothstep(18.0, 19.6, hour))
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
