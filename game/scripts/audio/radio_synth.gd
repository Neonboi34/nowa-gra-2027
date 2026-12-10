class_name RadioSynth
extends RefCounted

const RATE := 22050
const BARS := 42
const S := RadioStations.Style
const MAJOR := [0, 2, 4, 5, 7, 9, 11]
const MINOR := [0, 2, 3, 5, 7, 8, 10]
const MAJOR_PROGS := [[0, 7, 9, 5], [0, 5, 7, 5], [0, 9, 5, 7], [0, 4, 5, 7]]
const MINOR_PROGS := [[0, 8, 3, 10], [0, 5, 8, 7], [0, 10, 8, 7], [0, 3, 8, 10]]
const KICKS: Array[int] = [0x1111, 0x0481, 0x5111, 0x1111, 0x0401, 0x1111, 0x0201, 0x1111]
const HATS: Array[int] = [0x5555, 0x5555, 0xffff, 0x4444, 0x9999, 0x5555, 0x5555, 0x4444]
const BASS_WAVES: Array[int] = [2, 4, 1, 2, 3, 2, 4, 2]


static func _midi(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


static func _motif(rng: RandomNumberGenerator, density: int, chorus: bool) -> PackedInt32Array:
	var notes := PackedInt32Array()
	var prev := 4 if chorus else 0
	for i in 32:
		var note := -99
		var accent := 15 if chorus else (30 if i % 4 == 0 else 0)
		if (i % 2 == 0 or rng.randi_range(0, 99) < (30 if chorus else 20)) and rng.randi_range(0, 99) < density + accent:
			prev = clampi(prev + rng.randi_range(-2, 2), 0 if chorus else -3, 11 if chorus else 9)
			note = prev
		notes.append(note)
	return notes


static func _wave(phase: float, shape: int) -> float:
	var p := phase - floorf(phase)
	match shape:
		0: return 1.0 if p < 0.25 else -1.0
		1: return 0.8 if p < 0.5 else -0.8
		2: return 2.0 * p - 1.0
		3: return 1.0 - 4.0 * absf(p - 0.5)
		4: return sin(p * TAU)
		_: return sin(p * TAU + 1.5 * sin(p * TAU * 2.0))


static func _section(bar: int) -> int:
	if bar < 4:
		return 0
	if (bar >= 12 and bar < 20) or (bar >= 32 and bar < 40):
		return 2
	if bar >= 20 and bar < 24:
		return 3
	return 1 if bar < 40 else 4


static func render(station: int, seed_value: int, seconds := 0.0, cancelled := Callable(), publish := Callable()) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if station == RadioStations.SCANNER:
		var scan := _scanner(rng, seconds if seconds > 0.0 else 13.0, cancelled)
		if publish.is_valid():
			publish.call(scan)
			return PackedFloat32Array()
		return scan
	if station == RadioStations.OFF:
		return PackedFloat32Array()
	var style := RadioStations.STYLES[station]
	var bpm := RadioStations.BPM[station] + rng.randi_range(-8, 8)
	var minor := rng.randf() < RadioStations.MINOR[station]
	var root := 40 + rng.randi_range(0, 7)
	var scale: Array = MINOR if minor else MAJOR
	var progs: Array = MINOR_PROGS if minor else MAJOR_PROGS
	var verse: Array = progs[rng.randi_range(0, 3)]
	var chorus: Array = progs[rng.randi_range(0, 3)]
	var density := 35 if style in [S.JAZZ, S.LOFI] else (70 if style in [S.PUNK, S.HARDBASS] else 55)
	var verse_notes := _motif(rng, density, false)
	var chorus_notes := _motif(rng, density, true)
	var lead_wave := rng.randi_range(0, 5)
	var bass_pattern := rng.randi() & 0x7777 | 0x1111
	var step_frames := roundi(RATE * 15.0 / bpm)
	var total := step_frames * BARS * 16
	if seconds > 0.0:
		total = mini(total, roundi(seconds * RATE))
	var out := PackedFloat32Array()
	var chunk_start := 0
	var bar_frames := step_frames * 16
	out.resize(mini(total, bar_frames) if publish.is_valid() else total)
	var echo := style in [S.JAZZ, S.SYNTHWAVE, S.LOFI]
	var delay := PackedFloat32Array()
	delay.resize(step_frames * 3)
	var delay_index := 0
	var previous_noise := 0.0
	var bass_filter := 0.0
	var mix_filter := 0.0
	var bass_phase := 0.0
	var lead_phase := 0.0
	var pad_phase := Vector3.ZERO
	var arp_phase := 0.0
	var swing := roundi(step_frames * 0.18) if style in [S.JAZZ, S.LOFI] else 0
	for start in range(0, total, step_frames):
		if cancelled.is_valid() and cancelled.call():
			return PackedFloat32Array()
		@warning_ignore("integer_division")
		var step := start / step_frames
		@warning_ignore("integer_division")
		var bar := step / 16
		var beat := step % 16
		var section := _section(bar)
		var chord := root + int((chorus if section == 2 else verse)[bar % 4])
		var mask := 1 << beat
		var kick := section != 3 and (KICKS[style] & mask) != 0
		var snare := section != 3 and beat == 8 if style == S.DRILL else section != 3 and (beat == 4 or beat == 12)
		var hat := section != 3 and ((HATS[style] & mask) != 0 or (style == S.DRILL and bar % 2 == 1 and beat > 11))
		var fill := section != 3 and bar % 8 == 7 and beat >= 12 and style != S.LOFI
		var bass_note := chord
		var bass_on := (bass_pattern & mask) != 0
		match style:
			S.PUNK, S.DISCO, S.SYNTHWAVE:
				bass_on = beat % 2 == 0
				if style == S.DISCO and beat % 4 == 2:
					bass_note += 12
			S.JAZZ:
				bass_on = beat % 4 == 0
				@warning_ignore("integer_division")
				bass_note += [0, 4, 7, 9][beat / 4]
			S.HARDBASS:
				bass_on = beat % 4 == 2
		bass_on = bass_on and (section != 3 or style == S.DRILL)
		var bass_rate := _midi(bass_note) / RATE
		var note := (chorus_notes if section == 2 else verse_notes)[step % 32]
		var lead_on := note != -99 and (section in [1, 2] or (section == 3 and style >= S.JAZZ))
		var lead_note := root + 24 + int(scale[posmod(note, 7)]) + floori(note / 7.0) * 12
		if section == 2 and style == S.LOFI:
			lead_note += 12
		var lead_rate := _midi(lead_note) / RATE
		var pad_on := section == 3 or style in [S.POP, S.DISCO, S.JAZZ, S.SYNTHWAVE, S.LOFI]
		var pad_rate := Vector3(_midi(chord + 12), _midi(chord + (15 if minor else 16)), _midi(chord + 19)) / RATE
		var arp_on := section == 2 and style in [S.POP, S.DISCO, S.SYNTHWAVE, S.HARDBASS]
		var arp_first := _midi(chord + 24 + (0 if step % 2 == 0 else 12)) / RATE
		var arp_second := _midi(chord + 24 + (7 if step % 2 == 0 else (15 if minor else 16))) / RATE
		var kick_phase := 0.0
		var swing_frames := swing if beat % 2 == 1 else 0
		for i in mini(step_frames, total - start):
			var t := maxf(0.0, float(i - swing_frames) / RATE)
			var attack := clampf(float(i - swing_frames) / 48.0, 0.0, 1.0)
			var gate := attack * clampf(float(step_frames - i) / 100.0, 0.0, 1.0)
			var mix := 0.0
			if bass_on:
				bass_phase += bass_rate
				bass_filter += (_wave(bass_phase, BASS_WAVES[style]) - bass_filter) * 0.16
				mix += bass_filter * exp(-t * (3.0 if style == S.LOFI else 7.0)) * gate * (0.62 if style == S.DRILL else 0.44)
			var melody := 0.0
			if lead_on:
				lead_phase += lead_rate
				melody += _wave(lead_phase, lead_wave) * exp(-t * (4.0 if style == S.JAZZ else 7.0)) * gate * (0.17 if section == 2 else 0.13)
			if arp_on:
				arp_phase += arp_first if i * 2 < step_frames else arp_second
				melody += _wave(arp_phase, 1) * gate * 0.045
			if echo:
				var tail := delay[delay_index]
				delay[delay_index] = melody + tail * 0.45
				delay_index = (delay_index + 1) % delay.size()
				melody += tail * 0.35
			mix += melody
			if pad_on:
				pad_phase += pad_rate
				mix += (_wave(pad_phase.x, 3) + _wave(pad_phase.y, 3) + _wave(pad_phase.z, 3)) * gate * 0.035
			if kick:
				kick_phase += (150.0 * exp(-t * 25.0) + 45.0) / RATE
				var kick_level := 1.0 if style == S.HARDBASS else (0.55 if echo else 0.75)
				mix += sin(kick_phase * TAU) * exp(-t * 12.0) * gate * kick_level
			var noise := rng.randf_range(-1.0, 1.0)
			if snare:
				mix += (noise * 0.55 + sin(t * 190.0 * TAU) * 0.25) * exp(-t * 20.0) * gate * (0.3 if style == S.LOFI else 0.5)
			if hat:
				mix += (noise - previous_noise) * exp(-t * 55.0) * gate * (0.1 if style == S.LOFI else 0.18)
			if fill:
				mix += noise * exp(-t * 20.0) * gate * 0.2
			previous_noise = noise
			if style == S.LOFI:
				mix += noise * 0.012
				mix_filter += (mix - mix_filter) * 0.25
				mix = mix_filter
			var frame := start + i
			out[frame - chunk_start] = tanh(mix * 0.9) * 0.8
		if publish.is_valid() and start + step_frames >= chunk_start + out.size():
			publish.call(out)
			chunk_start += out.size()
			out = PackedFloat32Array()
			out.resize(mini(total - chunk_start, bar_frames * (3 if chunk_start == bar_frames else 8)))
	return out


static func _scanner(rng: RandomNumberGenerator, seconds: float, cancelled: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(roundi(seconds * RATE))
	var slow := 0.0
	var fast := 0.0
	var start := 0
	while start < out.size():
		if cancelled.is_valid() and cancelled.call():
			return PackedFloat32Array()
		var duration := rng.randf_range(0.45, 1.5)
		var frames := mini(roundi(duration * RATE), out.size() - start)
		var syllables := rng.randf_range(4.0, 8.0)
		var tone := rng.randf_range(1050.0, 1700.0)
		for i in frames:
			var t := float(i) / RATE
			var edge := clampf(minf(t, float(frames - i - 1) / RATE) * 150.0, 0.0, 1.0)
			var noise := rng.randf_range(-1.0, 1.0)
			fast += (noise - fast) * 0.42
			slow += (noise - slow) * 0.07
			var chatter := (fast - slow) * (0.08 + 0.30 * maxf(0.0, sin(t * syllables * TAU)))
			var beep := 0.14 * sin(t * tone * TAU) if t < 0.055 or t > duration - 0.055 else 0.0
			out[start + i] = (chatter + beep) * edge
		start += frames + roundi(rng.randf_range(0.55, 2.3) * RATE)
	return out
