class_name TrainAudio
extends RefCounted

const RATE := 22050

static var _cache: Dictionary = {}


static func _wav(data: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = data.size()
	return wav


static func _tone(out: PackedFloat32Array, start: float, length: float, hz: float, gain: float, decay: float, harmonics := 0.3) -> void:
	var a := int(start * RATE)
	var n := int(length * RATE)
	for i in n:
		var j := a + i
		if j >= out.size():
			break
		var t := float(i) / RATE
		var env := exp(-t * decay) * minf(1.0, t * 400.0)
		var v := sin(TAU * hz * t) + sin(TAU * hz * 2.0 * t) * harmonics
		out[j] += v * env * gain


static func chime() -> AudioStreamWAV:
	if _cache.has("chime"):
		return _cache["chime"]
	var out := PackedFloat32Array()
	out.resize(int(1.4 * RATE))
	_tone(out, 0.0, 0.7, 988.0, 0.45, 4.0)
	_tone(out, 0.38, 0.9, 740.0, 0.45, 3.5)
	_cache["chime"] = _wav(out, false)
	return _cache["chime"]


static func warning() -> AudioStreamWAV:
	if _cache.has("warning"):
		return _cache["warning"]
	var out := PackedFloat32Array()
	out.resize(int(1.5 * RATE))
	for k in 5:
		_tone(out, k * 0.28, 0.16, 1320.0, 0.4, 12.0, 0.1)
	_cache["warning"] = _wav(out, false)
	return _cache["warning"]


static func horn() -> AudioStreamWAV:
	if _cache.has("horn"):
		return _cache["horn"]
	var out := PackedFloat32Array()
	var n := int(1.8 * RATE)
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t * 12.0) * minf(1.0, (1.8 - t) * 5.0)
		var v := 0.0
		for hz: float in [311.0, 392.0]:
			var ph := fmod(hz * t, 1.0)
			v += (ph * 2.0 - 1.0) * 0.5 + sin(TAU * hz * t) * 0.5
		out[i] = v * env * 0.4
	_cache["horn"] = _wav(out, false)
	return _cache["horn"]


static func bell() -> AudioStreamWAV:
	if _cache.has("bell"):
		return _cache["bell"]
	var out := PackedFloat32Array()
	out.resize(int(0.8 * RATE))
	_tone(out, 0.0, 0.38, 1760.0, 0.4, 9.0, 0.5)
	_tone(out, 0.4, 0.38, 1480.0, 0.4, 9.0, 0.5)
	_cache["bell"] = _wav(out, true)
	return _cache["bell"]


static func rumble() -> AudioStreamWAV:
	if _cache.has("rumble"):
		return _cache["rumble"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := int(2.0 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.06
		lp2 += (lp - lp2) * 0.2
		var clack := 0.0
		var t := float(i) / RATE
		var ph := fmod(t * 4.0, 1.0)
		if ph < 0.03:
			clack = (1.0 - ph / 0.03) * 0.35 * rng.randf_range(0.6, 1.0)
		out[i] = lp2 * 0.9 + clack * lp
	var edge := 400
	for i in edge:
		var k := float(i) / edge
		out[i] = lerpf(out[n - edge + i], out[i], k)
	_cache["rumble"] = _wav(out, true)
	return _cache["rumble"]
