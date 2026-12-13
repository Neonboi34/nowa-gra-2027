extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL ", message)


func _run() -> void:
	const SECONDS := 6.0
	for station in range(RadioStations.SCANNER + 1):
		var start := Time.get_ticks_usec()
		var samples := RadioSynth.render(station, 58123, SECONDS)
		var elapsed := maxf(0.000001, (Time.get_ticks_usec() - start) / 1000000.0)
		var peak := 0.0
		var finite := true
		for sample in samples:
			finite = finite and is_finite(sample)
			peak = maxf(peak, absf(sample))
		var label := RadioStations.NAMES[station]
		print("%s | %.3f s for %.1f s | %.1fx real time | peak %.3f" % [label, elapsed, SECONDS, SECONDS / elapsed, peak])
		_check(samples.size() == roundi(SECONDS * RadioSynth.RATE), label + " sample count")
		_check(finite and peak > 0.01 and peak <= 1.0, label + " finite, audible, normalized samples")
		_check(elapsed < SECONDS * 0.25, label + " generation at least 4x real time")
	_check(RadioSynth.render(RadioStations.OFF, 58).is_empty(), "Off has no audio")
	var caption := RadioStations.track_name(58123)
	var parts := caption.split(" - ")
	_check(caption == RadioStations.track_name(58123), "seeded track names repeat")
	_check(parts.size() == 2 and parts[0] in RadioStations.ARTISTS and parts[1] in RadioStations.TITLES, "artist and title format")
	_check(caption != RadioStations.track_name(58124), "different seeds vary the caption")
	_test_tuning()
	_test_ring_reuse()
	_test_fade_out()
	_test_worker()
	print("PASS radio" if _failures == 0 else "FAIL radio (%d failures)" % _failures)
	quit(0 if _failures == 0 else 1)


func _test_tuning() -> void:
	for police in [false, true]:
		var expected := range(RadioStations.STYLES.size())
		if police:
			expected.append(RadioStations.SCANNER)
		expected.append(RadioStations.OFF)
		var station := RadioStations.OFF
		for next in expected:
			var previous := station
			station = RadioStations.cycle(station, 1, police)
			_check(station == next, "forward station order")
			_check(RadioStations.cycle(station, -1, police) == previous, "reverse station order")

	var rng := RandomNumberGenerator.new()
	rng.seed = 58
	var first := Vehicle.new()
	var second := Vehicle.new()
	second.police = true
	var first_station := RadioStations.tune(first, rng)
	_check(first_station >= 0 and first_station < RadioStations.SCANNER, "new civilian car starts on music")
	_check(RadioStations.tune(second, rng) == RadioStations.SCANNER, "new police car starts on scanner")
	_check(RadioStations.retune(second, 1) == RadioStations.OFF, "police can turn the radio off")
	_check(RadioStations.tune(first, rng) == first_station, "civilian station remembered after switching cars")
	_check(RadioStations.tune(second, rng) == RadioStations.OFF, "Off remembered after switching cars")
	first.free()
	second.free()


func _test_ring_reuse() -> void:
	var radio := CarRadio.new()
	var player := Player.new()
	var hud := Hud.new()
	hud._radio = Label.new()
	hud.add_child(hud._radio)
	radio.player = player
	radio.hud = hud
	root.add_child(radio)
	var ring := radio._ring
	var capacity := ring.capacity()
	radio._tune(0)
	var stale_generation := ring.generation()
	ring.append(PackedFloat32Array([0.25, 0.5]), stale_generation)
	var output := PackedVector2Array([Vector2.ZERO])
	ring.read(output)
	var first_reused := radio._ring == ring and ring.capacity() == capacity
	radio._tune(1)
	var reused := first_reused and radio._ring == ring and ring.capacity() == capacity
	reused = reused and capacity == CarRadio.RING_CAPACITY
	_check(reused, "consecutive station changes reuse the ring and backing capacity")
	if reused:
		print("PASS station changes reuse the ring and its %d-frame backing array" % capacity)

	var cleared := ring.available() == 0
	ring.append(PackedFloat32Array([0.75]), stale_generation)
	var ignored := ring.available() == 0
	ring.append(PackedFloat32Array([-0.5]), ring.generation())
	var accepted := ring.read(output) == 1 and output[0] == Vector2(-0.5, -0.5)
	_check(cleared and ignored and accepted, "ring reset clears queued audio and rejects stale frames")
	if cleared and ignored and accepted:
		print("PASS ring reset rejects stale frames and accepts current frames")
	radio.free()
	hud.free()
	player.free()


func _test_fade_out() -> void:
	var last_sample := Vector2(-0.75, 0.5)
	var previous := CarRadio.fade_out_sample(last_sample, 0)
	var valid := previous == last_sample
	for frame in range(1, CarRadio.SWITCH_FADE_OUT_FRAMES):
		var sample := CarRadio.fade_out_sample(last_sample, frame)
		valid = valid and absf(sample.x) <= absf(previous.x) and absf(sample.y) <= absf(previous.y)
		previous = sample
	valid = valid and previous == Vector2.ZERO
	_check(valid, "fade-out starts at the last stereo sample and decreases to zero")
	if valid:
		print("PASS %d-frame fade-out decreases monotonically from the last sample to zero" % CarRadio.SWITCH_FADE_OUT_FRAMES)


func _test_worker() -> void:
	var ring := CarRadio.FrameRing.new(CarRadio.RING_CAPACITY)
	var job := CarRadio.TrackJob.new(ring)
	var task := WorkerThreadPool.add_task(job.render.bind(RadioStations.SCANNER, 58))
	WorkerThreadPool.wait_for_task_completion(task)
	_check(ring.available() == 13 * RadioSynth.RATE, "worker publishes the full scanner stream")

	var cancelled_ring := CarRadio.FrameRing.new(1)
	var cancelled := CarRadio.TrackJob.new(cancelled_ring)
	cancelled.cancel()
	task = WorkerThreadPool.add_task(cancelled.render.bind(0, 58))
	WorkerThreadPool.wait_for_task_completion(task)
	_check(cancelled_ring.available() == 0, "cancelled station does not publish audio")

	var clips: Array[PackedFloat32Array] = []
	task = WorkerThreadPool.add_task(func() -> void: RadioSynth.render(3, 58, 0.0, Callable(), clips.append))
	WorkerThreadPool.wait_for_task_completion(task)
	_check(clips.size() == 7, "worker publishes a 42-bar song in seven clips")
	if clips.size() != 7:
		return
	var duration := 0.0
	for clip in clips:
		duration += float(clip.size()) / RadioSynth.RATE
	var first_bar := float(clips[0].size()) / RadioSynth.RATE
	_check(first_bar > 1.0 and first_bar < 2.0, "music starts with a one-bar clip")
	_check(duration > 55.0 and duration < 63.0, "worker publishes the complete 42-bar song in order")
	_test_join("First bar to rest of song", clips[0], clips[1])

	var next_clips: Array[PackedFloat32Array] = []
	RadioSynth.render(3, 59, 2.0, Callable(), next_clips.append)
	_test_join("End of song to next song", clips.back(), next_clips[0])


func _test_join(label: String, previous: PackedFloat32Array, next: PackedFloat32Array) -> void:
	const EDGE := 256
	var ring := CarRadio.FrameRing.new(EDGE * 2)
	var output := PackedVector2Array()
	output.resize(EDGE + 128)
	if previous.size() < EDGE or next.size() < EDGE:
		_check(false, label + " has enough samples on both sides")
		return
	var generation := ring.generation()
	ring.append(previous.slice(0, output.size()), generation)
	ring.read(output)
	ring.append(previous.slice(previous.size() - EDGE), generation)
	ring.append(next.slice(0, EDGE), generation)
	_check(ring.read(output) == output.size(), label + " fills a playback batch across the join")
	var run := 0
	var longest := 0
	var exact := true
	for i in range(EDGE - 64, output.size()):
		var expected := previous[previous.size() - EDGE + i] if i < EDGE else next[i - EDGE]
		exact = exact and output[i] == Vector2(expected, expected)
		run = run + 1 if absf(output[i].x) < 0.0001 else 0
		longest = maxi(longest, run)
	_check(exact, label + " keeps the original samples in order")
	_check(ring.read(output) == EDGE - 128 and output[output.size() - 1] == Vector2.ZERO, label + " fills an underrun with silence")
	print("%s | longest near-zero run: %d samples (limit 32)" % [label, longest])
	_check(longest <= 32, label + " has no audible gap")
