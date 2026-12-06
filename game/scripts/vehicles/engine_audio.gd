class_name EngineAudio
extends AudioStreamPlayer

const RATE := 22050.0

var vehicle: Vehicle
var cylinders := 4
var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _sub := 0.0
var _lp := 0.0
var _lp2 := 0.0
var _squeal := 0.0
var _sq_phase := 0.0
var _rng := RandomNumberGenerator.new()
var _rpm_s := 900.0
var _thr_s := 0.0
var _on := 1.0
var sound := "petrol"


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.12
	stream = gen
	volume_db = -9.0
	if vehicle:
		cylinders = vehicle.engine_cyl
		sound = vehicle.engine_sound
	if sound == "none":
		volume_db = -80.0
	play()
	_playback = get_stream_playback()


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_engine_audio_step(delta)
	Prof.add(&"engine_audio", t0)


func _engine_audio_step(delta: float) -> void:
	if vehicle == null or _playback == null:
		return
	var k := 1.0 - exp(-14.0 * delta)
	_rpm_s = lerpf(_rpm_s, vehicle.rpm, k)
	_thr_s = lerpf(_thr_s, maxf(vehicle.throttle, vehicle.brake if vehicle.gear < 0 else 0.0), k)
	var frames := _playback.get_frames_available()
	if sound == "none":
		return
	var diesel := sound == "diesel"
	var stroke := sound == "two_stroke"
	var fire := _rpm_s / 60.0 * cylinders * (1.0 if stroke else 0.5)
	var cutoff := lerpf(0.06, 0.22, _thr_s) + _rpm_s / 40000.0
	if diesel:
		cutoff *= 0.7
	elif stroke:
		cutoff *= 1.5
	var rattle := 2.2 if diesel else 1.0
	var on_t := 0.0 if not vehicle.engine_running() else (0.2 if vehicle.systems and vehicle.systems.misfire > 0.0 else 1.0)
	_on = lerpf(_on, on_t, 1.0 - exp(-(20.0 if on_t < _on else 6.0) * delta))
	var load_amp := lerpf(0.35, 0.75, _thr_s) * _on
	var squeal_target := clampf((vehicle.sliding - 0.25) * 1.6, 0.0, 1.0) * clampf(absf(vehicle.speed()) / 6.0, 0.0, 1.0)
	for i in frames:
		_phase = fmod(_phase + fire / RATE, 1.0)
		_sub = fmod(_sub + fire * 0.5 / RATE, 1.0)
		var pulse := pow(1.0 - _phase, 6.0) * 2.0 - 0.3
		var body := sin(_sub * TAU) * 0.35
		var noise := (_rng.randf() * 2.0 - 1.0) * (0.08 + 0.25 * _thr_s * pow(1.0 - _phase, 3.0)) * rattle
		var raw := (pulse + body + noise) * load_amp
		_lp += (raw - _lp) * cutoff
		_lp2 += (_lp - _lp2) * cutoff
		_squeal = lerpf(_squeal, squeal_target, 0.0005)
		_sq_phase = fmod(_sq_phase + (900.0 + _rng.randf() * 120.0) / RATE, 1.0)
		var sq := sin(_sq_phase * TAU) * 0.12 * _squeal + (_rng.randf() * 2.0 - 1.0) * 0.05 * _squeal
		var s := clampf(_lp2 * 0.6 + sq, -1.0, 1.0)
		_playback.push_frame(Vector2(s, s))
