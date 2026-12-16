class_name AtmosphereGrade
extends RefCounted

enum K { HOUR, SUN_COLOR, SUN_ENERGY, AMB_COLOR, AMB_ENERGY, HAZE_COLOR, HAZE_K, SAT, CON, LIFT, GAIN, GAMMA, GREEN, CURVE }

const KEYS: Array = [
	[0.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.27, 0.3, 0.4), 0.34, Color(0.06, 0.07, 0.1), 1.0, 0.62, 1.02, Color(0.004, 0.008, 0.016), Color(0.97, 0.99, 1.03), 1.0, 1.0, 0.05],
	[4.5, Color(0.7, 0.76, 0.9), 0.0, Color(0.28, 0.31, 0.42), 0.36, Color(0.08, 0.09, 0.14), 1.6, 0.66, 1.02, Color(0.004, 0.008, 0.018), Color(0.97, 0.99, 1.03), 1.02, 1.0, 0.05],
	[5.5, Color(1.0, 0.62, 0.48), 0.12, Color(0.36, 0.44, 0.64), 0.42, Color(0.46, 0.52, 0.64), 2.4, 0.9, 1.02, Color(0.01, 0.015, 0.03), Color(0.98, 0.99, 1.02), 1.06, 1.0, 0.08],
	[6.5, Color(1.0, 0.72, 0.46), 1.5, Color(0.6, 0.62, 0.78), 0.42, Color(0.9, 0.74, 0.6), 2.6, 1.05, 1.03, Color(0.03, 0.018, 0.008), Color(1.04, 1.0, 0.94), 1.1, 0.95, 0.1],
	[8.0, Color(1.0, 0.88, 0.72), 1.45, Color(0.62, 0.7, 0.84), 0.36, Color(0.78, 0.78, 0.74), 1.6, 1.0, 1.05, Color(0.01, 0.01, 0.012), Color(1.02, 1.0, 0.97), 1.04, 0.9, 0.15],
	[12.0, Color(1.0, 0.9, 0.78), 1.4, Color(0.56, 0.66, 0.84), 0.32, Color(0.74, 0.72, 0.66), 1.0, 0.94, 1.06, Color(0.0, 0.005, 0.015), Color(1.0, 1.0, 1.0), 1.0, 0.86, 0.22],
	[16.0, Color(1.0, 0.86, 0.68), 1.4, Color(0.6, 0.66, 0.8), 0.34, Color(0.74, 0.68, 0.58), 1.0, 1.0, 1.05, Color(0.005, 0.005, 0.012), Color(1.02, 1.0, 0.96), 1.02, 0.9, 0.18],
	[17.5, Color(1.0, 0.8, 0.54), 1.5, Color(0.64, 0.64, 0.74), 0.4, Color(0.9, 0.7, 0.54), 1.1, 1.1, 1.03, Color(0.015, 0.012, 0.012), Color(1.03, 1.0, 0.96), 1.05, 1.2, 0.1],
	[18.3, Color(1.0, 0.66, 0.44), 1.0, Color(0.62, 0.56, 0.68), 0.44, Color(0.7, 0.52, 0.5), 1.2, 1.04, 1.02, Color(0.015, 0.012, 0.022), Color(1.02, 0.99, 0.98), 1.05, 1.3, 0.08],
	[19.2, Color(0.6, 0.45, 0.7), 0.0, Color(0.46, 0.42, 0.6), 0.4, Color(0.44, 0.34, 0.46), 1.2, 0.92, 1.0, Color(0.01, 0.012, 0.035), Color(0.97, 0.98, 1.04), 1.04, 1.0, 0.06],
	[20.5, Color(0.7, 0.76, 0.9), 0.0, Color(0.3, 0.33, 0.44), 0.38, Color(0.13, 0.14, 0.2), 1.1, 0.7, 1.02, Color(0.004, 0.008, 0.018), Color(0.97, 0.99, 1.03), 1.02, 1.0, 0.05],
	[22.0, Color(0.7, 0.76, 0.9), 0.0, Color(0.27, 0.3, 0.4), 0.34, Color(0.07, 0.08, 0.11), 1.0, 0.62, 1.02, Color(0.004, 0.008, 0.016), Color(0.97, 0.99, 1.03), 1.0, 1.0, 0.05],
]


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
