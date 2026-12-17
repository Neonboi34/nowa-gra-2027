class_name InteriorAudio
extends RefCounted

const RATE := 22050
static var _radio: AudioStreamWAV
static var _water: AudioStreamWAV


static func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = data.size()
	return w


static func radio() -> AudioStreamWAV:
	if _radio != null:
		return _radio
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var scale := [0, 2, 4, 7, 9, 12, 14, 16]
	var notes := 16
	var step := 0.5
	var n := int(float(notes) * step * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var root := 196.0
	for k in notes:
		var f := root * pow(2.0, float(scale[rng.randi() % scale.size()]) / 12.0)
		var pad := root * 0.5 * pow(2.0, float(scale[(k / 4) * 2 % scale.size()]) / 12.0)
		var s0 := int(float(k) * step * RATE)
		var len := int(step * RATE)
		for i in len:
			var t := float(i) / RATE
			var env := exp(-t * 5.0) * minf(t * 80.0, 1.0)
			var v := (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * env * 0.22
			v += sin(TAU * pad * (float(s0 + i) / RATE)) * 0.06
			out[s0 + i] += v
	return _wav(out)


static func water() -> AudioStreamWAV:
	if _water != null:
		return _water
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var n := RATE * 2
	var out := PackedFloat32Array()
	out.resize(n)
	var a := 0.0
	for i in n:
		a = lerpf(a, rng.randf_range(-1.0, 1.0), 0.35)
		out[i] = a * 0.5
	var fade := 600
	for i in fade:
		var k := float(i) / fade
		out[i] = lerpf(out[n - fade + i], out[i], k)
	return _wav(out)
