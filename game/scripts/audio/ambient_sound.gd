class_name AmbientSound
extends Node

const RATE := 22050
const CHIRP_VARIANTS := 8
const CHIRP_VOICES := 4
const DENSITY_REFRESH := 0.5
const URBAN_DENSITY := 1.5

var player: Player
var traffic: TrafficManager

var _rng := RandomNumberGenerator.new()
var _wind := AudioStreamPlayer.new()
var _rain := AudioStreamPlayer.new()
var _traffic := AudioStreamPlayer.new()
var _crickets := AudioStreamPlayer.new()
var _chirps: Array[AudioStreamWAV] = []
var _hoot: AudioStreamWAV
var _voices: Array[AudioStreamPlayer] = []
var _room := AudioStreamPlayer.new()
var _muffle := 0.0
var _lowpass: AudioEffectLowPassFilter
var _gain := {"wind": 0.0, "rain": 0.0, "traffic": 0.0, "crickets": 0.0, "room": 0.0}
var _urban := 0.0
var _urban_timer := 0.0
var _chirp_timer := 2.0
var _hoot_timer := 20.0


func _ready() -> void:
	_rng.randomize()
	_wind.stream = _loop_noise(4.0, 0.07, 0.0, 0.0, 0.0)
	_rain.stream = _loop_noise(3.0, 0.75, 0.35, 0.0, 0.0)
	_traffic.stream = _loop_noise(4.0, 0.025, 0.0, 0.5, 4.0)
	_crickets.stream = _make_crickets()
	_room.stream = _loop_noise(4.0, 0.03, 0.0, 0.35, 50.0)
	for p: AudioStreamPlayer in [_wind, _rain, _traffic, _crickets, _room]:
		p.bus = Settings.AMBIENT_BUS
		p.volume_db = -80.0
		add_child(p)
	for i in CHIRP_VARIANTS:
		_chirps.append(_make_chirp(_rng.randf_range(-0.9, 0.9)))
	_hoot = _make_hoot()
	for i in CHIRP_VOICES:
		var v := AudioStreamPlayer.new()
		v.bus = Settings.AMBIENT_BUS
		add_child(v)
		_voices.append(v)


func _process(delta: float) -> void:
	_urban_timer -= delta
	if _urban_timer <= 0.0 and player != null and traffic != null:
		_urban_timer = DENSITY_REFRESH
		var pos := player.global_position
		_urban = clampf(traffic.pedestrian_density_at(Vector2(pos.x, pos.z)) / URBAN_DENSITY, 0.0, 1.0)
	var night := clampf(Atmosphere.night, 0.0, 1.0)
	var rain := clampf(Atmosphere.rain, 0.0, 1.0)
	var in_car := player != null and is_instance_valid(player.vehicle)
	var indoor_goal := 1.0 if InteriorState.active else 0.0
	_muffle = move_toward(_muffle, indoor_goal, delta * 2.5)
	_update_lowpass()
	var carry := (0.55 if in_car else 1.0) * lerpf(1.0, 0.3, _muffle)
	var wn := sqrt(WindField.shader_norm())
	var gust := 0.7 + 0.5 * WindField.gust()
	var calm := 1.0 - rain
	var target := {
		"wind": ((0.04 + 0.8 * wn * gust) * lerpf(1.0, 0.7, night) * (1.0 - 0.5 * _urban) + rain * 0.1) * carry,
		"rain": rain * 0.6 * carry,
		"traffic": _urban * lerpf(0.5, 0.3, night) * carry,
		"crickets": night * calm * (1.0 - _urban) * (1.0 - _urban) * 0.3 * carry,
		"room": 0.05 * _muffle,
	}
	var k := 1.0 - exp(-delta * 1.5)
	_wind.pitch_scale = 0.85 + 0.5 * wn * wn + 0.2 * WindField.gust() * wn
	_apply("wind", _wind, target, k)
	_apply("rain", _rain, target, k)
	_apply("traffic", _traffic, target, k)
	_apply("crickets", _crickets, target, k)
	_apply("room", _room, target, k)
	var birds := (1.0 - night) * calm * (1.0 - 0.7 * _urban)
	_chirp_timer -= delta
	if _chirp_timer <= 0.0:
		_chirp_timer = _rng.randf_range(1.5, 6.0) / maxf(birds, 0.05)
		if birds > 0.1:
			_play_one(_chirps[_rng.randi() % _chirps.size()], _rng.randf_range(0.9, 1.15), birds * carry * 0.8)
	var owl := night * calm * (1.0 - _urban)
	_hoot_timer -= delta
	if _hoot_timer <= 0.0:
		_hoot_timer = _rng.randf_range(20.0, 50.0)
		if owl > 0.5:
			_play_one(_hoot, _rng.randf_range(0.9, 1.1), 0.5 * carry)


func _update_lowpass() -> void:
	var bus := AudioServer.get_bus_index(Settings.AMBIENT_BUS)
	if bus < 0:
		return
	if _lowpass == null:
		_lowpass = AudioEffectLowPassFilter.new()
		_lowpass.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(bus, _lowpass)
	_lowpass.cutoff_hz = lerpf(20000.0, 700.0, _muffle)


func _exit_tree() -> void:
	if _lowpass != null:
		var bus := AudioServer.get_bus_index(Settings.AMBIENT_BUS)
		for i in AudioServer.get_bus_effect_count(bus) if bus >= 0 else 0:
			if AudioServer.get_bus_effect(bus, i) == _lowpass:
				AudioServer.remove_bus_effect(bus, i)
				break


func _apply(key: String, p: AudioStreamPlayer, target: Dictionary, k: float) -> void:
	var g: float = lerpf(_gain[key], target[key], k)
	_gain[key] = g
	if g < 0.003:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(g)
	if not p.playing:
		p.play()


func _play_one(stream: AudioStreamWAV, pitch: float, gain: float) -> void:
	for v in _voices:
		if not v.playing:
			v.stream = stream
			v.pitch_scale = pitch
			v.volume_db = linear_to_db(maxf(gain, 0.001))
			v.play()
			return


func _to_wav(data: PackedFloat32Array, stereo: bool, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = stereo
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = data.size() / (2 if stereo else 1)
	return wav


func _loop_noise(seconds: float, low: float, high: float, hum: float, hum_hz: float) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var fade := int(0.25 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var a := 0.0
	var b := 0.0
	var h := 0.0
	for i in n + fade:
		var x := _rng.randf_range(-1.0, 1.0)
		a = lerpf(a, x, low)
		b = lerpf(b, a, low if low < 0.2 else 1.0)
		h = lerpf(h, a, high) if high > 0.0 else 0.0
		raw[i] = (a - h) if high > 0.0 else b
	var out := PackedFloat32Array()
	out.resize(n)
	var peak := 0.0001
	for i in n:
		var v := raw[i]
		if i < fade:
			v = lerpf(raw[n + i], raw[i], float(i) / fade)
		out[i] = v
		peak = maxf(peak, absf(v))
	for i in n:
		var v := out[i] / peak * 0.9
		if hum > 0.0:
			var t := float(i) / n
			v = v * (1.0 - hum * 0.5) + hum * 0.4 * (sin(TAU * hum_hz * 14.0 * t) + 0.6 * sin(TAU * hum_hz * 21.0 * t))
		out[i] = v
	return _to_wav(out, false, true)


func _make_crickets() -> AudioStreamWAV:
	var n := RATE
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / n
		var s := 0.0
		s += _cricket_voice(t, 4000.0, 40.0, 2.0, 0.0)
		s += _cricket_voice(t, 4600.0, 32.0, 3.0, 0.31)
		out[i] = s * 0.4
	return _to_wav(out, false, true)


func _cricket_voice(t: float, carrier: float, rate: float, groups: float, offset: float) -> float:
	var g := fposmod(t * groups + offset, 1.0)
	if g > 0.6:
		return 0.0
	var p := fposmod(t * rate + offset, 1.0)
	if p > 0.4:
		return 0.0
	var env := sin(p / 0.4 * PI)
	return sin(TAU * carrier * t) * env


func _make_chirp(pan: float) -> AudioStreamWAV:
	var mono := PackedFloat32Array()
	var notes := _rng.randi_range(2, 5)
	var base := _rng.randf_range(2400.0, 5000.0)
	var phase := 0.0
	for ni in notes:
		var dur := _rng.randf_range(0.04, 0.11)
		var f0 := base * _rng.randf_range(0.85, 1.2)
		var f1 := f0 * _rng.randf_range(0.7, 1.45)
		var vib := _rng.randf_range(0.0, 60.0)
		var count := int(dur * RATE)
		for i in count:
			var t := float(i) / count
			var f := lerpf(f0, f1, t) + sin(t * 40.0) * vib
			phase += TAU * f / RATE
			mono.append(sin(phase + 0.6 * sin(phase * 0.5)) * sin(t * PI) * 0.5)
		for i in int(_rng.randf_range(0.03, 0.09) * RATE):
			mono.append(0.0)
	var lg := cos((pan + 1.0) * PI / 4.0)
	var rg := sin((pan + 1.0) * PI / 4.0)
	var st := PackedFloat32Array()
	st.resize(mono.size() * 2)
	for i in mono.size():
		st[i * 2] = mono[i] * lg
		st[i * 2 + 1] = mono[i] * rg
	return _to_wav(st, true, false)


func _make_hoot() -> AudioStreamWAV:
	var mono := PackedFloat32Array()
	var phase := 0.0
	var lengths: Array[float] = [0.18, 0.18, 0.5]
	for len_s: float in lengths:
		var count := int(len_s * RATE)
		for i in count:
			var t := float(i) / count
			phase += TAU * (420.0 - 40.0 * t) / RATE
			var env := minf(t * 8.0, 1.0) * minf((1.0 - t) * 5.0, 1.0)
			mono.append((sin(phase) + 0.3 * sin(phase * 2.0)) * env * 0.45)
		for i in int(0.14 * RATE):
			mono.append(0.0)
	return _to_wav(mono, false, false)
