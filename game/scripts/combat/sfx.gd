class_name Sfx
extends Node

const RATE := 22050
const POOL := 18
const RifleSounds := preload("res://scripts/combat/rifle_sfx.gd")
const DUCK_DB := -13.0
const DUCK_TIME := 1.6

enum Hit { SOLID, WOOD, PERSON, SCRAPE }

static var inst: Sfx

var listener: Node3D
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _siren: AudioStreamPlayer
var _seed := 1
var _duck := 0.0
var _duck_fx: AudioEffectAmplify


func _enter_tree() -> void:
	inst = self


func _exit_tree() -> void:
	if _duck_fx != null:
		var bus := AudioServer.get_bus_index(Settings.AMBIENT_BUS)
		for i in AudioServer.get_bus_effect_count(bus) if bus >= 0 else 0:
			if AudioServer.get_bus_effect(bus, i) == _duck_fx:
				AudioServer.remove_bus_effect(bus, i)
				break
		_duck_fx = null
	if inst == self:
		inst = null


func _ready() -> void:
	_build()
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_siren = AudioStreamPlayer.new()
	_siren.stream = _streams["siren"]
	_siren.volume_db = -80.0
	add_child(_siren)


static func stream(name_s: String) -> AudioStream:
	if inst and inst._streams.has(name_s):
		return inst._streams[name_s]
	return null


static func crash_name(strength: float, what: Hit) -> String:
	if strength < 1.0:
		return ""
	match what:
		Hit.SCRAPE:
			return "crash_scrape"
		Hit.PERSON:
			return "crash_body"
		Hit.WOOD:
			return "crash_wood"
	if strength < 3.5:
		return "crash_knock"
	return "crash_crunch" if strength < 8.0 else "crash_smash"


static func hit_of(collider: Object, prop: Breakables.Prop) -> Hit:
	if collider is Pedestrian or collider is CharacterBody3D:
		return Hit.PERSON
	if prop != null:
		var kind: Variant = prop.kind
		if (kind is String and kind in ["small_tree", "power_wood", "light_fence"]) or prop.profile.x == Breakables.MaterialClass.SOFT:
			return Hit.WOOD
	return Hit.SOLID


static func play_at(name_s: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if inst:
		inst._play(name_s, pos, volume_db, pitch)


func _play(name_s: String, pos: Vector3, volume_db: float, pitch: float) -> void:
	if not _streams.has(name_s):
		return
	var d := 0.0
	if listener and is_instance_valid(listener):
		var lp := listener.global_position
		d = Vector2(pos.x - lp.x, pos.z - lp.z).length()
	if d > 90.0:
		return
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _streams[name_s]
	p.volume_db = volume_db - d * 0.32 - 4.0
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.play()


static func shot(pos: Vector3, space: String) -> void:
	if inst == null:
		return
	inst._play("lever_shot%d" % randi_range(0, RifleSounds.VARIANTS - 1), pos, 1.0, 1.0)
	inst._play("tail_" + space, pos, -0.5, 1.0)
	inst._duck_ambient()


func _duck_ambient() -> void:
	var bus := AudioServer.get_bus_index(Settings.AMBIENT_BUS)
	if bus < 0:
		return
	if _duck_fx == null:
		_duck_fx = AudioEffectAmplify.new()
		AudioServer.add_bus_effect(bus, _duck_fx)
	_duck = 1.0
	_duck_fx.volume_db = DUCK_DB


func _process(delta: float) -> void:
	if _duck > 0.0:
		_duck = maxf(0.0, _duck - delta / DUCK_TIME)
		_duck_fx.volume_db = DUCK_DB * smoothstep(0.0, 0.75, _duck)


func set_siren(distance: float) -> void:
	if distance > 120.0:
		if _siren.playing:
			_siren.stop()
		return
	if not _siren.playing:
		_siren.play()
	_siren.volume_db = -10.0 - distance * 0.25


func _build() -> void:
	_streams.merge(RifleSounds.build())
	_streams["pistol"] = _make(0.22, func(t: float, st: Dictionary) -> float:
		st["ph"] += maxf(180.0 - t * 500.0, 40.0) / RATE
		st["lp"] += (_rnd() - st["lp"]) * 0.5
		return (st["lp"] * exp(-t * 28.0) * 0.9 + sin(st["ph"] * TAU) * exp(-t * 18.0) * 0.7) * 0.8)
	_streams["rifle"] = _make(0.26, func(t: float, st: Dictionary) -> float:
		st["ph"] += maxf(140.0 - t * 420.0, 35.0) / RATE
		st["lp"] += (_rnd() - st["lp"]) * 0.45
		return (st["lp"] * exp(-t * 22.0) * 1.0 + sin(st["ph"] * TAU) * exp(-t * 16.0) * 0.8) * 0.8)
	_streams["smg"] = _make(0.09, func(t: float, st: Dictionary) -> float:
		st["ph"] += maxf(260.0 - t * 1200.0, 60.0) / RATE
		return (_rnd() * 0.8 + _sq(st["ph"]) * 0.4) * exp(-t * 50.0) * 0.7)
	_streams["shotgun"] = _make(0.45, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.25
		st["ph"] += (90.0 - t * 100.0) / RATE
		return (st["lp"] * 2.2 * exp(-t * 9.0) + sin(st["ph"] * TAU) * exp(-t * 10.0) * 0.8) * 0.8)
	_streams["boom"] = _make(1.6, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.12
		st["lp2"] += (st["lp"] - st["lp2"]) * 0.2
		st["ph"] += (70.0 * exp(-t * 2.0) + 25.0) / RATE
		var e := exp(-t * 3.0)
		return tanh((st["lp2"] * 4.0 + sin(st["ph"] * TAU) * 0.9) * e) * 0.95)
	_streams["door_latch"] = _make(0.09, func(t: float, st: Dictionary) -> float:
		var second := maxf(t - 0.036, 0.0)
		return sin(t * TAU * 410.0) * exp(-t * 95.0) * 0.31 + sin(second * TAU * 760.0) * exp(-second * 135.0) * 0.16)
	_streams["door_close"] = _make(0.18, func(t: float, st: Dictionary) -> float:
		return sin(t * TAU * (118.0 - t * 160.0)) * exp(-t * 29.0) * 0.55 + sin(t * TAU * 515.0) * exp(-t * 85.0) * 0.21)
	_streams["punch"] = _make(0.14, func(t: float, st: Dictionary) -> float:
		st["ph"] += maxf(140.0 - t * 600.0, 30.0) / RATE
		return (sin(st["ph"] * TAU) * 0.9 + _rnd() * 0.3) * exp(-t * 30.0))
	_streams["pickup"] = _make(0.32, func(t: float, st: Dictionary) -> float:
		var notes := [72.0, 76.0, 79.0, 84.0]
		st["ph"] += _midi(notes[mini(int(t / 0.07), 3)]) / RATE
		return _sq(st["ph"]) * 0.25 * (1.0 - t / 0.32))
	_streams["splat"] = _make(0.3, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * maxf(0.6 - t * 1.5, 0.05)
		return st["lp"] * 1.6 * exp(-t * 10.0))
	_streams["crash"] = _make(0.35, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.4
		return (st["lp"] * 1.5 + _rnd() * 0.4 * exp(-t * 40.0)) * exp(-t * 9.0))
	_streams.merge(_build_crashes())
	_streams["click"] = _make(0.035, func(t: float, st: Dictionary) -> float:
		st["ph"] += 900.0 / RATE
		return _sq(st["ph"]) * 0.12 * (1.0 - t / 0.035))
	_streams["tick"] = _make(0.04, func(t: float, _st: Dictionary) -> float:
		return (sin(t * TAU * 1500.0) * 0.5 + _rnd() * 0.25) * exp(-t * 130.0) * 0.22)
	_streams["tock"] = _make(0.04, func(t: float, _st: Dictionary) -> float:
		return (sin(t * TAU * 1050.0) * 0.5 + _rnd() * 0.2) * exp(-t * 120.0) * 0.2)
	_streams["fail"] = _make(1.4, func(t: float, st: Dictionary) -> float:
		var notes := [67.0, 66.0, 65.0, 64.0]
		var n: float = notes[mini(int(t / 0.3), 3)]
		st["ph"] += _midi(n - 12.0) * (1.0 + sin(t * 30.0) * 0.01) / RATE
		return _saw(st["ph"]) * 0.3 * (1.0 - t / 1.4))
	_streams["ricochet"] = _make(0.18, func(t: float, st: Dictionary) -> float:
		st["ph"] += (2400.0 - t * 6000.0) / RATE
		return (sin(st["ph"] * TAU) * 0.3 + _rnd() * 0.25) * exp(-t * 22.0))
	_streams["throw"] = _make(0.3, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * minf(0.05 + t * 1.5, 0.9)
		return st["lp"] * 1.2 * sin(t * PI / 0.3))
	var wail := func(t: float, st: Dictionary) -> float:
		var k := sin(t * TAU * 0.5) * 0.5 + 0.5
		st["ph"] += (650.0 + k * 500.0) / RATE
		return (_tri(st["ph"]) * 0.6 + _sq(st["ph"]) * 0.1) * 0.35
	var honk := func(t: float, st: Dictionary) -> float:
		st["ph"] += 392.0 / RATE
		st["ph2"] += 494.0 / RATE
		return (_sq(st["ph"]) + _sq(st["ph2"])) * 0.16
	var horn := _make(0.5, honk, false)
	horn.loop_mode = AudioStreamWAV.LOOP_FORWARD
	horn.loop_begin = 0
	horn.loop_end = int(0.5 * RATE)
	_streams["horn"] = horn
	var whoop := func(t: float, st: Dictionary) -> float:
		var f := 0.0
		if t < 1.2:
			f = 700.0 + fposmod(t, 0.3) / 0.3 * 900.0
		else:
			f = 1180.0 if fposmod(t, 0.24) < 0.12 else 880.0
		st["ph"] += f / RATE
		return (_sq(st["ph"]) * 0.55 + _tri(st["ph"]) * 0.45) * 0.3
	var alarm := _make(2.4, whoop, false)
	alarm.loop_mode = AudioStreamWAV.LOOP_FORWARD
	alarm.loop_begin = 0
	alarm.loop_end = int(2.4 * RATE)
	_streams["alarm"] = alarm
	_streams["cash"] = _make(0.4, func(t: float, st: Dictionary) -> float:
		var notes := [84.0, 88.0, 91.0]
		st["ph"] += _midi(notes[mini(int(t / 0.08), 2)]) / RATE
		return sin(st["ph"] * TAU) * 0.35 * (1.0 - t / 0.4))
	_streams["pass"] = _make(1.6, func(t: float, st: Dictionary) -> float:
		var notes := [60.0, 64.0, 67.0, 72.0, 72.0, 76.0]
		st["ph"] += _midi(notes[mini(int(t / 0.22), 5)]) / RATE
		return (_sq(st["ph"]) * 0.18 + _tri(st["ph"] * 0.5) * 0.15) * (1.0 - t / 1.6))
	var siren := _make(2.0, wail, false)
	siren.loop_mode = AudioStreamWAV.LOOP_FORWARD
	siren.loop_begin = 0
	siren.loop_end = int(2.0 * RATE)
	_streams["siren"] = siren
	var rotor := _make(1.0, func(t: float, _st: Dictionary) -> float:
		var pulse := pow(0.5 + 0.5 * cos(t * TAU * 13.0), 5.0)
		return pulse * (0.32 * sin(t * TAU * 65.0) + _rnd() * 0.22) + 0.07 * sin(t * TAU * 39.0), false)
	rotor.loop_mode = AudioStreamWAV.LOOP_FORWARD
	rotor.loop_end = RATE
	_streams["rotor"] = rotor


func _build_crashes() -> Dictionary:
	var out := {}
	out["crash_knock"] = _make(0.16, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.3
		return sin(t * TAU * (150.0 - t * 300.0)) * exp(-t * 34.0) * 0.7 + st["lp"] * exp(-t * 45.0) * 0.8)
	out["crash_crunch"] = _make(0.4, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.45
		if _rnd() > 0.992:
			st["ph2"] = 1.0
		st["ph2"] *= 0.992
		var folds: float = st["lp"] * (exp(-t * 9.0) * 0.9 + st["ph2"] * exp(-t * 5.0))
		return folds + sin(t * TAU * 92.0) * exp(-t * 16.0) * 0.55 + sin(t * TAU * 637.0) * exp(-t * 14.0) * 0.14)
	out["crash_smash"] = _make(0.7, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.35
		st["ph"] += maxf(85.0 - t * 160.0, 34.0) / RATE
		var body: float = sin(st["ph"] * TAU) * exp(-t * 7.0) * 0.85 + st["lp"] * exp(-t * 6.5) * 1.3
		if t > 0.08 and _rnd() > 0.996:
			st["ph2"] = 1.0
		st["ph2"] *= 0.985
		var glass: float = (sin(t * TAU * 3900.0) * 0.5 + _rnd() * 0.5) * st["ph2"] * exp(-t * 3.0) * 0.45
		return tanh(body + glass) * 0.95)
	out["crash_wood"] = _make(0.3, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.2
		return sin(t * TAU * 205.0) * exp(-t * 26.0) * 0.6 + sin(t * TAU * 530.0) * exp(-t * 55.0) * 0.3 + st["lp"] * exp(-t * 14.0) * 1.1)
	out["crash_body"] = _make(0.22, func(t: float, st: Dictionary) -> float:
		st["lp"] += (_rnd() - st["lp"]) * 0.08
		return sin(t * TAU * (95.0 - t * 200.0)) * exp(-t * 22.0) * 0.7 + st["lp"] * exp(-t * 18.0) * 1.8)
	out["crash_scrape"] = _make(0.36, func(t: float, st: Dictionary) -> float:
		var n := _rnd()
		st["lp"] += (n - st["lp"]) * 0.5
		st["lp2"] += (st["lp"] - st["lp2"]) * 0.12
		var grit: float = (st["lp"] - st["lp2"]) * (0.65 + 0.35 * sin(t * TAU * 43.0))
		return (grit * 0.9 + sin(t * TAU * 1180.0) * 0.05) * sin(minf(t / 0.36, 1.0) * PI))
	return out


func _make(length: float, f: Callable, fade := true) -> AudioStreamWAV:
	_seed += 7
	seed(_seed)
	var n := int(length * RATE)
	var st := {"ph": 0.0, "ph2": 0.0, "lp": 0.0, "lp2": 0.0}
	var data := PackedByteArray()
	data.resize(n * 2)
	var fade_n := int(0.004 * RATE)
	for i in n:
		var t := float(i) / RATE
		var s: float = f.call(t, st)
		if fade and i > n - fade_n:
			s *= float(n - i) / fade_n
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	randomize()
	return w


static func _rnd() -> float:
	return randf() * 2.0 - 1.0


static func _sq(p: float) -> float:
	return 1.0 if fposmod(p, 1.0) < 0.5 else -1.0


static func _saw(p: float) -> float:
	return fposmod(p, 1.0) * 2.0 - 1.0


static func _tri(p: float) -> float:
	var x := fposmod(p, 1.0)
	return x * 4.0 - 1.0 if x < 0.5 else 3.0 - x * 4.0


static func _midi(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69.0) / 12.0)
