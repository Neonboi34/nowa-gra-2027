class_name Footsteps
extends Node

const RATE := 22050
const VARIANTS := 4
const PED_RANGE := 20.0
const PED_VOICES := 6
const PLAYER_VOICES := 2
const WET_MIN := 0.35

static var inst: Footsteps

var player: Player
var streamer: WorldStreamer

var _rng := RandomNumberGenerator.new()
var _streams: Dictionary = {}
var _ped_pool: Array[AudioStreamPlayer] = []
var _player_pool: Array[AudioStreamPlayer] = []
var _ped_next := 0
var _player_next := 0


func _enter_tree() -> void:
	inst = self


func _exit_tree() -> void:
	if inst == self:
		inst = null


func _ready() -> void:
	_rng.randomize()
	_build()
	for i in PED_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_ped_pool.append(p)
	for i in PLAYER_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_player_pool.append(p)


static func step(body: CharBody, side: int, run: float) -> void:
	if inst:
		inst._step(body, side, run)


func _step(body: CharBody, side: int, run: float) -> void:
	if player == null or not is_instance_valid(player) or streamer == null:
		return
	var is_player := player.body == body
	if is_player and is_instance_valid(player.vehicle):
		return
	var pos := body.global_position
	var dist := 0.0
	if not is_player:
		dist = Vector2(pos.x - player.global_position.x, pos.z - player.global_position.z).length()
		if dist > PED_RANGE:
			return
	var kind := "wood"
	if not InteriorState.active:
		var depth := WaterState.depth_at(pos.x, pos.z)
		if depth > WaterState.SWIM_OUT:
			return
		kind = "water" if depth > WaterState.WADE_IN else _kind(String(streamer.surface_at(pos)["name"]))
	var vol := lerpf(-9.0, -3.0, run)
	if not is_player:
		vol = lerpf(-17.0, -12.0, run) - dist * 0.35
	var pitch := _rng.randf_range(0.9, 1.1) * (1.0 + 0.04 * float(side)) * lerpf(1.0, 1.08, run)
	_voice(kind, vol + _rng.randf_range(-1.5, 1.5), pitch, is_player)
	if kind == "hard" and Atmosphere.wetness > WET_MIN:
		_voice("wet", vol - 4.0 + (Atmosphere.wetness - WET_MIN) * 6.0, pitch, is_player)


func _kind(surface: String) -> String:
	match surface:
		"asphalt", "road", "concrete", "sidewalk", "plaza", "parking":
			return "hard"
		"gravel", "dirt", "sand", "mud", "forest", "rail":
			return "gravel"
		"wood", "bridge", "deck":
			return "wood"
		"grass", "yard", "field", "marsh", "flower":
			return "grass"
	return "hard"


func _voice(kind: String, vol: float, pitch: float, is_player: bool) -> void:
	var p: AudioStreamPlayer
	if is_player:
		p = _player_pool[_player_next]
		_player_next = (_player_next + 1) % PLAYER_VOICES
	else:
		p = _ped_pool[_ped_next]
		_ped_next = (_ped_next + 1) % PED_VOICES
	p.stream = _streams[kind][_rng.randi() % VARIANTS]
	p.volume_db = vol
	p.pitch_scale = pitch
	p.play()


func _build() -> void:
	var kinds := ["hard", "gravel", "grass", "wood", "water", "wet"]
	for kind: String in kinds:
		var list: Array[AudioStreamWAV] = []
		for v in VARIANTS:
			list.append(_make(kind, v))
		_streams[kind] = list


func _make(kind: String, variant: int) -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind) + variant * 7919
	var length := 0.1
	match kind:
		"gravel":
			length = 0.17
		"grass":
			length = 0.15
		"wood":
			length = 0.13
		"water":
			length = 0.3
		"wet":
			length = 0.09
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var base := r.randf_range(0.85, 1.2)
	var lp := 0.0
	var lp2 := 0.0
	var ph := 0.0
	var grains: Array[float] = []
	for g in 6:
		grains.append(r.randf_range(0.0, length * 0.7))
	for i in n:
		var t := float(i) / RATE
		var nz := r.randf() * 2.0 - 1.0
		var s := 0.0
		match kind:
			"hard":
				lp += (nz - lp) * 0.35
				ph += 210.0 * base * exp(-t * 14.0) / RATE
				s = lp * exp(-t * 90.0) * 0.8 + sin(ph * TAU) * exp(-t * 45.0) * 0.5
			"gravel":
				var e := 0.0
				for gt: float in grains:
					var d := t - gt
					if d > 0.0:
						e += exp(-d * 120.0)
				lp += (nz - lp) * 0.7
				s = lp * minf(e, 1.0) * 0.55 + nz * exp(-t * 60.0) * 0.2
			"grass":
				lp += (nz - lp) * 0.12
				lp2 += (lp - lp2) * 0.3
				s = lp2 * 2.4 * sin(minf(t / length, 1.0) * PI) * exp(-t * 6.0)
			"wood":
				ph += 150.0 * base / RATE
				s = sin(ph * TAU) * exp(-t * 38.0) * 0.6 + sin(t * TAU * 330.0 * base) * exp(-t * 70.0) * 0.25 + nz * exp(-t * 150.0) * 0.25
			"water":
				lp += (nz - lp) * 0.3
				lp2 += (lp - lp2) * 0.4
				ph += (320.0 + t * 1800.0 * base) / RATE
				var bub := sin(ph * TAU) * exp(-t * 22.0) * 0.18 * (1.0 if fmod(t, 0.09) < 0.04 else 0.3)
				s = lp2 * 1.6 * sin(minf(t / 0.05, 1.0) * PI * 0.5) * exp(-t * 9.0) + bub
			"wet":
				lp += (nz - lp) * 0.85
				s = (nz - lp) * exp(-t * 70.0) * 1.1
		var fade := 1.0
		if i > n - 60:
			fade = float(n - i) / 60.0
		data.encode_s16(i * 2, int(clampf(s * fade, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
