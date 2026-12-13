class_name CarRadio
extends Node

const BUFFER_SECONDS := 0.35
const PREFETCH_FRAMES := RadioSynth.RATE * 5
const SWITCH_FADE_FRAMES := 64
const SWITCH_FADE_OUT_FRAMES := 256
const RING_CAPACITY := RadioSynth.RATE * 150

class FrameRing extends RefCounted:
	const COPY_FRAMES := 2048

	var _frames := PackedFloat32Array()
	var _head := 0
	var _size := 0
	var _generation := 0
	var _mutex := Mutex.new()

	func _init(capacity: int) -> void:
		_frames.resize(capacity)

	func available() -> int:
		_mutex.lock()
		var result := _size
		_mutex.unlock()
		return result

	func capacity() -> int:
		return _frames.size()

	func generation() -> int:
		_mutex.lock()
		var result := _generation
		_mutex.unlock()
		return result

	func reset() -> void:
		_mutex.lock()
		_generation += 1
		_head = 0
		_size = 0
		_mutex.unlock()

	func append(samples: PackedFloat32Array, generation_id: int) -> void:
		var offset := 0
		while offset < samples.size():
			_mutex.lock()
			if generation_id != _generation:
				_mutex.unlock()
				return
			var capacity := _frames.size()
			var count := mini(mini(COPY_FRAMES, samples.size() - offset), capacity - _size)
			var tail := (_head + _size) % capacity
			for i in count:
				_frames[tail] = samples[offset + i]
				tail = (tail + 1) % capacity
			_size += count
			_mutex.unlock()
			assert(count > 0, "Radio ring must fit a full song and its prefetch lead")
			if count == 0:
				return
			offset += count

	func read(output: PackedVector2Array) -> int:
		var copied := 0
		while copied < output.size():
			_mutex.lock()
			var count := mini(mini(COPY_FRAMES, output.size() - copied), _size)
			var capacity := _frames.size()
			for i in count:
				var sample := _frames[_head]
				output[copied + i] = Vector2(sample, sample)
				_head = (_head + 1) % capacity
			_size -= count
			_mutex.unlock()
			copied += count
			if count < COPY_FRAMES:
				break
		for i in range(copied, output.size()):
			output[i] = Vector2.ZERO
		return copied


class TrackJob extends RefCounted:
	var _ring: FrameRing
	var _generation: int
	var _mutex := Mutex.new()
	var _cancelled := false

	func _init(ring: FrameRing) -> void:
		_ring = ring
		_generation = ring.generation()

	func cancel() -> void:
		_mutex.lock()
		_cancelled = true
		_mutex.unlock()

	func is_cancelled() -> bool:
		_mutex.lock()
		var result := _cancelled
		_mutex.unlock()
		return result

	func render(station: int, seed_value: int) -> void:
		RadioSynth.render(station, seed_value, 0.0, is_cancelled, _ring.append.bind(_generation))


var player: Player
var hud: Hud
var _audio := AudioStreamPlayer.new()
var _rng := RandomNumberGenerator.new()
var _vehicle_id := 0
var _station := RadioStations.OFF
var _ring := FrameRing.new(RING_CAPACITY)
var _job: TrackJob
var _task := -1
var _playback: AudioStreamGeneratorPlayback
var _capacity := 0
var _read_frames := 0
var _submitted_frames := 0
var _track_start := 0
var _caption_frame := 0
var _track_name := ""
var _queued_caption := ""
var _display_time := 0.0
var _fade_frames := 0
var _fade_out_remaining := 0
var _fade_out_start := Vector2.ZERO
var _last_output := Vector2.ZERO
var _output_latency_frames := 0


func _ready() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate_mode = AudioStreamGenerator.MIX_RATE_CUSTOM
	generator.mix_rate = RadioSynth.RATE
	generator.buffer_length = BUFFER_SECONDS
	_audio.stream = generator
	_audio.bus = Settings.RADIO_BUS
	add_child(_audio)
	player.vehicle_changed.connect(_vehicle_changed)
	_sync_vehicle()


func _exit_tree() -> void:
	if _task != -1:
		_job.cancel()
		WorkerThreadPool.wait_for_task_completion(_task)


func _vehicle_changed(_vehicle: Vehicle) -> void:
	_sync_vehicle()


func _sync_vehicle() -> void:
	var vehicle_id := player.vehicle.get_instance_id() if is_instance_valid(player.vehicle) else 0
	if vehicle_id == _vehicle_id:
		return
	_vehicle_id = vehicle_id
	_tune(RadioStations.OFF if vehicle_id == 0 else RadioStations.tune(player.vehicle, _rng))


func _unhandled_input(event: InputEvent) -> void:
	var direction := 0
	if event.is_action_pressed("radio_next"):
		direction = 1
	elif event.is_action_pressed("radio_prev"):
		direction = -1
	if direction == 0 or not is_instance_valid(player.vehicle):
		return
	_sync_vehicle()
	_tune(RadioStations.retune(player.vehicle, direction))
	get_viewport().set_input_as_handled()


func _tune(station: int) -> void:
	if _fade_out_remaining == 0 and _last_output != Vector2.ZERO:
		_fade_out_start = _last_output
		_fade_out_remaining = SWITCH_FADE_OUT_FRAMES
	_ring.reset()
	if _job != null:
		_job.cancel()
	_station = station
	_read_frames = 0
	_track_name = ""
	_queued_caption = ""
	_fade_frames = SWITCH_FADE_FRAMES
	_show(RadioStations.NAMES[station] if _vehicle_id != 0 else "", 1.6)


func _show(message: String, seconds: float) -> void:
	hud.set_radio_text(message)
	_display_time = seconds


func _process(delta: float) -> void:
	_sync_vehicle()
	if _display_time > 0.0:
		_display_time -= delta
		if _display_time <= 0.0:
			_show("", 0.0)

	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_job = null
	var buffered := _ring.available()
	if _station != RadioStations.OFF and _task == -1 and buffered < PREFETCH_FRAMES:
		var seed_value := _rng.randi()
		_track_start = _read_frames + buffered
		_track_name = "" if _station == RadioStations.SCANNER else RadioStations.track_name(seed_value)
		_job = TrackJob.new(_ring)
		_task = WorkerThreadPool.add_task(_job.render.bind(_station, seed_value))
	if _playback == null and buffered > 0:
		_audio.play()
		_playback = _audio.get_stream_playback() as AudioStreamGeneratorPlayback
		_capacity = _playback.get_frames_available()
		_output_latency_frames = roundi(AudioServer.get_output_latency() * RadioSynth.RATE)
	if _playback != null:
		_feed_playback()


static func fade_out_sample(last_sample: Vector2, frame: int) -> Vector2:
	return last_sample * (1.0 - float(frame) / (SWITCH_FADE_OUT_FRAMES - 1))


func _feed_playback() -> void:
	var available := _playback.get_frames_available()
	var mixed_frames := _submitted_frames - (_capacity - available)
	if not _queued_caption.is_empty() and mixed_frames > _caption_frame + _output_latency_frames:
		_show(_queued_caption, 3.5)
		_queued_caption = ""

	if available == 0:
		return
	var ramp_count := mini(available, _fade_out_remaining)
	if ramp_count > 0:
		var ramp := PackedVector2Array()
		ramp.resize(ramp_count)
		var ramp_start := SWITCH_FADE_OUT_FRAMES - _fade_out_remaining
		for i in ramp_count:
			ramp[i] = fade_out_sample(_fade_out_start, ramp_start + i)
		_submit(ramp)
		_fade_out_remaining -= ramp_count
		available -= ramp_count
		if available == 0:
			return
	var output := PackedVector2Array()
	output.resize(available)
	var count := _ring.read(output)
	if not _track_name.is_empty() and _track_start < _read_frames + count:
		_caption_frame = _submitted_frames + _track_start - _read_frames
		_queued_caption = _track_name
		_track_name = ""
	var fade_count := mini(count, _fade_frames)
	for i in fade_count:
		output[i] *= 1.0 - float(_fade_frames) / SWITCH_FADE_FRAMES
		_fade_frames -= 1
	_submit(output)
	_read_frames += count


func _submit(output: PackedVector2Array) -> void:
	_playback.push_buffer(output)
	_submitted_frames += output.size()
	_last_output = output[output.size() - 1]
