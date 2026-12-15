class_name TyreSounds
extends Node

const RATE := 22050
const VOICES := 4
const RANGE := 30.0
const REFRESH := 0.2
const LAYERS := ["asphalt", "gravel", "grass", "spray", "scrub", "skid"]
const BASE_DB := {"asphalt": -14.0, "gravel": -12.0, "grass": -13.0, "spray": -16.0, "scrub": -12.0, "skid": -14.0}

var player: Player

var _rng := RandomNumberGenerator.new()
var _streams := {}
var _voices: Array[Dictionary] = []
var _timer := 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_rng.seed = 7771
	_streams["asphalt"] = _make_asphalt()
	_streams["gravel"] = _make_gravel()
	_streams["grass"] = _make_grass()
	_streams["spray"] = _make_spray()
	_streams["scrub"] = _make_scrub()
	_streams["skid"] = _make_skid()
	for i in VOICES:
		var players := {}
		var gains := {}
		for layer: String in LAYERS:
			var p := AudioStreamPlayer.new()
			p.stream = _streams[layer]
			p.volume_db = -80.0
			add_child(p)
			players[layer] = p
			gains[layer] = 0.0
		_voices.append({"vehicle": null, "players": players, "gains": gains, "weight": 0.0})


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH
		_assign()
	var k := 1.0 - exp(-8.0 * delta)
	for v in _voices:
		_update_voice(v, k)


func _assign() -> void:
	var own: Vehicle = player.vehicle if player != null and is_instance_valid(player.vehicle) else null
	var origin := player.global_position if player != null else Vector3.ZERO
	if own != null:
		origin = own.global_position
	var found: Array[Array] = []
	for n in get_tree().get_nodes_in_group("vehicles"):
		var veh := n as Vehicle
		if veh == null or veh == own or veh.wrecked or veh.flooded:
			continue
		var d := veh.global_position.distance_to(origin)
		if d > RANGE:
			continue
		if absf(veh.speed()) < 0.6 and veh.sliding < 0.05:
			continue
		found.append([d, veh])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var chosen: Array[Vehicle] = []
	if own != null:
		chosen.append(own)
	for f in found:
		if chosen.size() >= VOICES:
			break
		chosen.append(f[1])
	for v in _voices:
		var cur: Vehicle = v["vehicle"] if is_instance_valid(v["vehicle"]) else null
		if cur != null and chosen.has(cur):
			chosen.erase(cur)
		else:
			v["vehicle"] = null
	for v in _voices:
		if v["vehicle"] == null and not chosen.is_empty():
			v["vehicle"] = chosen.pop_front()
			for layer: String in LAYERS:
				v["gains"][layer] = 0.0
	for v in _voices:
		var veh: Vehicle = v["vehicle"] if is_instance_valid(v["vehicle"]) else null
		if veh == null:
			v["weight"] = 0.0
		elif veh == own:
			v["weight"] = 1.0
		else:
			v["weight"] = clampf(1.0 - veh.global_position.distance_to(origin) / RANGE, 0.0, 1.0)


func _update_voice(v: Dictionary, k: float) -> void:
	var veh: Vehicle = v["vehicle"] if is_instance_valid(v["vehicle"]) else null
	var target := {}
	var speed_f := 0.0
	if veh != null and not veh.flooded and not veh.wrecked:
		var spd := absf(veh.speed())
		speed_f = clampf(spd / 28.0, 0.0, 1.0)
		var surf := veh.surface_name
		var loose := surf != "asphalt"
		var size := 0.4 if (veh.kind == "bike" or veh.model == "scooter") else 1.0
		var wt: float = v["weight"] * size
		var ramp := clampf(spd / 3.0, 0.0, 1.0)
		var slip := veh.sliding
		if veh.handbrake and spd > 2.0:
			slip = maxf(slip, 0.6)
		var skid_f := clampf((slip - 0.25) * 1.6, 0.0, 1.0) * clampf(spd / 6.0, 0.0, 1.0)
		var scrub_f := clampf((slip - 0.15) * 1.5, 0.0, 1.0) * clampf(spd / 5.0, 0.0, 1.0)
		var roll := pow(speed_f, 0.7) * ramp * wt
		target["asphalt"] = roll if not loose else 0.0
		target["gravel"] = roll if surf == "yard" else 0.0
		target["grass"] = roll * (1.15 if surf == "forest" else 1.0) if (loose and surf != "yard") else 0.0
		target["spray"] = roll * Atmosphere.wetness * clampf((spd - 5.0) / 12.0, 0.0, 1.0) if not loose else 0.0
		target["scrub"] = scrub_f * wt if loose else 0.0
		var own_skid := veh == player.vehicle if player != null else false
		target["skid"] = 0.0 if (loose or own_skid) else skid_f * wt
	for layer: String in LAYERS:
		var g: float = lerpf(v["gains"][layer], target.get(layer, 0.0), k)
		v["gains"][layer] = g
		var p: AudioStreamPlayer = v["players"][layer]
		if g < 0.003:
			if p.playing:
				p.stop()
			continue
		p.volume_db = BASE_DB[layer] + linear_to_db(g)
		p.pitch_scale = 0.8 + 0.5 * speed_f if layer != "skid" else 1.0
		if not p.playing:
			p.play()


func _to_wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = data.size()
	return wav


func _loop(raw: PackedFloat32Array, n: int) -> AudioStreamWAV:
	var fade := raw.size() - n
	var out := PackedFloat32Array()
	out.resize(n)
	var peak := 0.0001
	for i in n:
		var x := raw[i]
		if i < fade:
			x = lerpf(raw[n + i], raw[i], float(i) / fade)
		out[i] = x
		peak = maxf(peak, absf(x))
	for i in n:
		out[i] = out[i] / peak * 0.9
	return _to_wav(out)


func _raw(seconds: float) -> PackedFloat32Array:
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE) + int(0.25 * RATE))
	return raw


func _make_asphalt() -> AudioStreamWAV:
	var n := int(2.0 * RATE)
	var raw := _raw(2.0)
	var a := 0.0
	var b := 0.0
	var c := 0.0
	for i in raw.size():
		var x := _rng.randf_range(-1.0, 1.0)
		a = lerpf(a, x, 0.16)
		b = lerpf(b, a, 0.3)
		c = lerpf(c, x, 0.02)
		raw[i] = b * 1.4 + c * 2.0
	return _loop(raw, n)


func _make_gravel() -> AudioStreamWAV:
	var n := int(2.0 * RATE)
	var raw := _raw(2.0)
	var a := 0.0
	var env := 0.0
	for i in raw.size():
		var x := _rng.randf_range(-1.0, 1.0)
		a = lerpf(a, x, 0.45)
		if _rng.randf() < 0.012:
			env = _rng.randf_range(0.5, 1.0)
		env *= 0.992
		raw[i] = a * (0.25 + env * 1.6)
	return _loop(raw, n)


func _make_grass() -> AudioStreamWAV:
	var n := int(2.5 * RATE)
	var raw := _raw(2.5)
	var low := 0.0
	var mid := 0.0
	var mid2 := 0.0
	for i in raw.size():
		var x := _rng.randf_range(-1.0, 1.0)
		low = lerpf(low, x, 0.025)
		mid = lerpf(mid, x, 0.22)
		mid2 = lerpf(mid2, x, 0.04)
		var swish := 0.6 + 0.4 * sin(float(i) / RATE * TAU * 2.0)
		raw[i] = low * 5.0 + (mid - mid2) * 1.2 * swish
	return _loop(raw, n)


func _make_spray() -> AudioStreamWAV:
	var n := int(2.0 * RATE)
	var raw := _raw(2.0)
	var a := 0.0
	var h := 0.0
	for i in raw.size():
		var x := _rng.randf_range(-1.0, 1.0)
		a = lerpf(a, x, 0.6)
		h = lerpf(h, a, 0.25)
		raw[i] = (a - h) * (0.7 + 0.3 * _rng.randf())
	return _loop(raw, n)


func _make_scrub() -> AudioStreamWAV:
	var n := int(2.0 * RATE)
	var raw := _raw(2.0)
	var a := 0.0
	var b := 0.0
	for i in raw.size():
		var x := _rng.randf_range(-1.0, 1.0)
		a = lerpf(a, x, 0.2)
		b = lerpf(b, x, 0.02)
		var wob := 0.7 + 0.3 * sin(float(i) / RATE * TAU * 7.0)
		raw[i] = (a - b) * wob
	return _loop(raw, n)


func _make_skid() -> AudioStreamWAV:
	var n := RATE
	var raw := _raw(1.0)
	var a := 0.0
	for i in raw.size():
		var t := float(i) / RATE
		var ph := 820.0 * t - 30.0 / TAU * cos(TAU * t)
		var x := _rng.randf_range(-1.0, 1.0)
		a = lerpf(a, x, 0.5)
		raw[i] = sin(TAU * ph) * 0.55 + sin(TAU * ph * 2.01) * 0.2 + a * 0.35
	return _loop(raw, n)
