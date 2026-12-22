extends RefCounted

const HI := 44100
const LO := 22050
const SPACES := ["field", "street", "room"]
const VARIANTS := 3

static var _cache: Dictionary = {}


static func build() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var rng := RandomNumberGenerator.new()
	for v in VARIANTS:
		rng.seed = 4100 + v * 17
		_cache["lever_shot%d" % v] = _wav(_shot(rng, v), HI)
	for i in SPACES.size():
		rng.seed = 5200 + i * 31
		_cache["tail_" + SPACES[i]] = _wav(_tail(rng, SPACES[i]), LO)
	rng.seed = 6300
	_cache["lever_open"] = _wav(_clicks(rng, 0.2, [[0.004, 1900.0, 0.5], [0.07, 1250.0, 0.35], [0.105, 2700.0, 0.4]], 0.02, 0.13), HI)
	_cache["lever_close"] = _wav(_clicks(rng, 0.19, [[0.004, 950.0, 0.6], [0.045, 2100.0, 0.55], [0.06, 620.0, 0.45]], 0.0, 0.05), HI)
	_cache["shell_in"] = _wav(_clicks(rng, 0.24, [[0.115, 3100.0, 0.35], [0.14, 820.0, 0.45]], 0.005, 0.11), HI)
	_cache["dry_click"] = _wav(_clicks(rng, 0.09, [[0.002, 2400.0, 0.55], [0.011, 1500.0, 0.3]], 0.0, 0.0), HI)
	_cache["draw"] = _wav(_clicks(rng, 0.55, [[0.36, 1100.0, 0.25], [0.43, 2000.0, 0.2]], 0.01, 0.42), HI)
	_cache["brass"] = _wav(_clicks(rng, 0.2, [[0.001, 4200.0, 0.3], [0.05, 5100.0, 0.16], [0.09, 4600.0, 0.09]], 0.0, 0.0), HI)
	return _cache


static func _noise(rng: RandomNumberGenerator) -> float:
	return rng.randf() * 2.0 - 1.0


static func _shot(rng: RandomNumberGenerator, v: int) -> PackedFloat32Array:
	var n := int(0.62 * HI)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var rumble := 0.0
	var ph := 0.0
	var prev := 0.0
	var base := 46.0 + v * 3.0
	var blast := 0.32 + v * 0.05
	for i in n:
		var t := float(i) / HI
		var w := _noise(rng)
		var crack := (w - prev) * 0.75 * exp(-t * 420.0)
		prev = w
		lp += (w - lp) * (0.05 + blast * exp(-t * 16.0))
		rumble += (w - rumble) * 0.014
		ph += (base + 46.0 * exp(-t * 13.0)) / HI
		var thump := sin(ph * TAU) * exp(-t * 7.5) * minf(t * 900.0, 1.0)
		var m := maxf(t - 0.014, 0.0)
		var mech := (sin(m * TAU * 2350.0) + sin(m * TAU * 3900.0) * 0.6) * exp(-m * 85.0) * 0.09 if m > 0.0 else 0.0
		var mix := crack * 2.2 + lp * 2.1 * exp(-t * 13.0) + thump * 0.85 + rumble * 2.4 * exp(-t * 8.0) + mech
		out[i] = tanh(mix * 1.7) * 0.97 * minf((n - i) / 900.0, 1.0)
	return out


static func _tail(rng: RandomNumberGenerator, space: String) -> PackedFloat32Array:
	var length := 2.6 if space == "field" else (1.3 if space == "street" else 1.0)
	var n := int(length * LO)
	var out := PackedFloat32Array()
	out.resize(n)
	var a := 0.0
	var b := 0.0
	var ph := 0.0
	var combs: Array[PackedFloat32Array] = []
	for d: float in [0.0131, 0.0197, 0.0293]:
		var line := PackedFloat32Array()
		line.resize(int(d * LO))
		combs.append(line)
	for i in n:
		var t := float(i) / LO
		var w := _noise(rng)
		var s := 0.0
		if space == "field":
			a += (w - a) * (0.03 + 0.12 * exp(-t * 3.0))
			b += (a - b) * 0.25
			ph += 52.0 / LO
			var roll := 0.0
			for echo: Array in [[0.11, 0.55, 6.0], [0.42, 0.42, 4.5], [0.93, 0.26, 3.0]]:
				var u := t - float(echo[0])
				if u > 0.0:
					roll += float(echo[1]) * minf(u * 14.0, 1.0) * exp(-u * float(echo[2]))
			s = b * 2.6 * (roll + 0.22 * exp(-t * 1.6) * minf(t * 6.0, 1.0)) + sin(ph * TAU) * roll * 0.07
		elif space == "street":
			a += (w - a) * 0.3
			b += (a - b) * 0.5
			var slap := 0.0
			for echo: Array in [[0.075, 0.85], [0.17, 0.6], [0.3, 0.4]]:
				var u := t - float(echo[0])
				if u > 0.0:
					slap += float(echo[1]) * exp(-u * 30.0)
			s = b * (slap * 1.2 + 0.22 * exp(-t * 4.0) * minf(t * 20.0, 1.0))
		else:
			a += (w - a) * 0.45
			var dry := a * exp(-t * 9.0) * minf(t * 90.0, 1.0)
			var wet := 0.0
			for c in combs.size():
				var line := combs[c]
				var at := i % line.size()
				var back := line[at]
				line[at] = dry * 0.5 + back * 0.68
				combs[c] = line
				wet += back
			b += (wet - b) * 0.5
			s = dry * 0.5 + b * 0.75
		out[i] = clampf(s, -0.9, 0.9) * minf((n - i) / 2000.0, 1.0)
	return out


static func _clicks(rng: RandomNumberGenerator, length: float, hits: Array, from: float, to: float) -> PackedFloat32Array:
	var n := int(length * HI)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / HI
		var w := _noise(rng)
		lp += (w - lp) * 0.18
		var s := 0.0
		if to > from and t > from and t < to:
			s = lp * 0.55 * sin(PI * (t - from) / (to - from))
		for hit: Array in hits:
			var u := t - float(hit[0])
			if u >= 0.0:
				var f := float(hit[1])
				s += (sin(u * TAU * f) * 0.6 + sin(u * TAU * f * 1.53) * 0.3 + w * 0.5 * exp(-u * 500.0)) * float(hit[2]) * exp(-u * 75.0)
		out[i] = clampf(s, -0.95, 0.95) * minf((n - i) / 300.0, 1.0)
	return out


static func _wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32400.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
