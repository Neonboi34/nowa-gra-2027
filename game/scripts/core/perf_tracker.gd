class_name PerfTracker
extends Node

static var inst: PerfTracker

const SECTIONS: Array[StringName] = [&"stream_focus", &"chunk_apply", &"traffic", &"traffic_ai", &"police_ai",
	&"bus_ai", &"vehicle_phys", &"vehicle_forces", &"debris", &"peds_phys", &"peds_spawn", &"parking", &"player",
	&"fighters", &"combat", &"wanted", &"pickups", &"atmosphere", &"camera", &"engine_audio", &"hud", &"minimap", &"sight"]
const MONITORS := [
	["process_ms", Performance.TIME_PROCESS, 1000.0],
	["physics_ms", Performance.TIME_PHYSICS_PROCESS, 1000.0],
	["draw_calls", Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME, 1.0],
	["primitives", Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME, 1.0],
	["objects_drawn", Performance.RENDER_TOTAL_OBJECTS_IN_FRAME, 1.0],
	["nodes", Performance.OBJECT_NODE_COUNT, 1.0],
	["orphan_nodes", Performance.OBJECT_ORPHAN_NODE_COUNT, 1.0],
	["objects", Performance.OBJECT_COUNT, 1.0],
	["resources", Performance.OBJECT_RESOURCE_COUNT, 1.0],
	["static_mem_mb", Performance.MEMORY_STATIC, 1.0 / 1048576.0],
	["video_mem_mb", Performance.RENDER_VIDEO_MEM_USED, 1.0 / 1048576.0],
	["texture_mem_mb", Performance.RENDER_TEXTURE_MEM_USED, 1.0 / 1048576.0],
	["buffer_mem_mb", Performance.RENDER_BUFFER_MEM_USED, 1.0 / 1048576.0],
	["phys_active", Performance.PHYSICS_3D_ACTIVE_OBJECTS, 1.0],
	["phys_pairs", Performance.PHYSICS_3D_COLLISION_PAIRS, 1.0],
	["phys_islands", Performance.PHYSICS_3D_ISLAND_COUNT, 1.0],
]
const WINDOW := 1.0
const SPIKE_MS := 33.4
const HIST_STEP := 0.5
const HIST_N := 1000
const KEEP_SESSIONS := 30
const SUMMARY_EVERY := 30.0
const WORST_KEEP := 15
const RESUME_SKIP := 0.5

var dir := ""
var marks := 0
var recent: PackedStringArray = PackedStringArray()

var _gauges: Array = []
var _csv: FileAccess
var _log: FileAccess
var _header_done := false
var _closed := false
var _start_us := 0
var _last_us := 0
var _seen := 0
var _startup_ms := 0.0
var _phys_steps := 0
var _max_steps := 8
var _ema := 16.7
var _hist := PackedInt32Array()
var _frames := 0
var _sum_ms := 0.0
var _max_ms := 0.0
var _over33 := 0
var _over50 := 0
var _over100 := 0
var _maxed_steps := 0
var _sec_total: Dictionary = {}
var _sec_max: Dictionary = {}
var _sec_calls: Dictionary = {}
var _async_total: Dictionary = {}
var _async_n: Dictionary = {}
var _async_max: Dictionary = {}
var _worst: Array = []
var _peaks: Dictionary = {}
var _mark_list: PackedStringArray = PackedStringArray()
var _spike_count := 0
var _skip_t := 0.0

var _w_t := 0.0
var _w_frames := 0
var _w_sum := 0.0
var _w_max := 0.0
var _w_over := 0
var _w_steps := 0
var _w_events := 0
var _w_mark := ""
var _w_sec: Dictionary = {}
var _w_sec_max: Dictionary = {}
var _w_async: Array = [{}, {}, {}]
var _summary_t := 0.0


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000000
	_max_steps = int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame", 8))
	_hist.resize(HIST_N + 1)
	if not _open():
		return
	inst = self
	Prof.on = true
	_start_us = Time.get_ticks_usec()
	_last_us = _start_us


func _exit_tree() -> void:
	_close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_close()


func gauge(label: String, f: Callable) -> void:
	_gauges.append([label, f])


func _log_root() -> String:
	var res := ProjectSettings.globalize_path("res://")
	if OS.has_feature("editor") and not res.is_empty() and not res.begins_with("res://"):
		return res.path_join("../perf_logs").simplify_path()
	return OS.get_executable_path().get_base_dir().path_join("perf_logs")


func _open() -> bool:
	var root := _log_root()
	DirAccess.make_dir_recursive_absolute(root)
	_prune(root)
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	dir = root.path_join(stamp)
	DirAccess.make_dir_recursive_absolute(dir)
	_csv = FileAccess.open(dir.path_join("timeline.csv"), FileAccess.WRITE)
	_log = FileAccess.open(dir.path_join("events.log"), FileAccess.WRITE)
	if _csv == null or _log == null:
		push_warning("PerfTracker: cannot write to " + dir)
		return false
	_log.store_line("Perf session %s  %s  %s" % [stamp, OS.get_name(), Engine.get_version_info().get("string", "")])
	_log.store_line("GPU: %s  CPU: %s x%d" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(),
		OS.get_processor_count()])
	return true


func _prune(root: String) -> void:
	var names := Array(DirAccess.get_directories_at(root))
	names.sort()
	while names.size() >= KEEP_SESSIONS:
		var old := root.path_join(String(names.pop_front()))
		for f in DirAccess.get_files_at(old):
			DirAccess.remove_absolute(old.path_join(f))
		DirAccess.remove_absolute(old)


func _elapsed() -> float:
	return float(Time.get_ticks_usec() - _start_us) / 1000000.0


func _physics_process(_delta: float) -> void:
	_phys_steps += 1


func _unhandled_input(event: InputEvent) -> void:
	if inst != self or not event.is_action_pressed("perf_mark"):
		return
	marks += 1
	var t := _elapsed()
	var txt := "MARK %d at %.1f s  %s" % [marks, t, _gauge_text()]
	_mark_list.append(txt)
	_note("[%8.2f] %s" % [t, txt])
	_log.flush()
	_w_mark = "M%d" % marks
	if Hud.inst:
		Hud.inst.toast("Perf marker %d saved" % marks)


func _process(_delta: float) -> void:
	if inst != self:
		return
	var now := Time.get_ticks_usec()
	var ms := float(now - _last_us) / 1000.0
	_last_us = now
	var steps := _phys_steps
	_phys_steps = 0
	var fr := Prof.take_frame()
	var acc: Dictionary = fr[0]
	var calls: Dictionary = fr[1]
	var events: PackedStringArray = fr[2]
	_seen += 1
	if _seen <= 2:
		_startup_ms += ms
		return
	if get_tree().paused:
		_skip_t = RESUME_SKIP
		return
	if _skip_t > 0.0:
		_skip_t -= ms / 1000.0
		return
	_frames += 1
	_sum_ms += ms
	_max_ms = maxf(_max_ms, ms)
	_hist[mini(int(ms / HIST_STEP), HIST_N)] += 1
	if ms > 33.4:
		_over33 += 1
		_w_over += 1
	if ms > 50.0:
		_over50 += 1
	if ms > 100.0:
		_over100 += 1
	if steps >= _max_steps:
		_maxed_steps += 1
	for k in acc:
		var us := int(acc[k])
		_sec_total[k] = int(_sec_total.get(k, 0)) + us
		_sec_max[k] = maxi(int(_sec_max.get(k, 0)), us)
		_sec_calls[k] = int(_sec_calls.get(k, 0)) + int(calls.get(k, 0))
		_w_sec[k] = int(_w_sec.get(k, 0)) + us
		_w_sec_max[k] = maxi(int(_w_sec_max.get(k, 0)), us)
	_w_frames += 1
	_w_sum += ms
	_w_max = maxf(_w_max, ms)
	_w_steps = maxi(_w_steps, steps)
	_w_events += events.size()
	var t := _elapsed()
	if ms > maxf(SPIKE_MS, _ema * 2.5) and _frames > 30:
		_log_spike(t, ms, steps, acc, calls, events)
	elif not events.is_empty():
		_note("[%8.2f] %.1f ms  %s" % [t, ms, ", ".join(events)])
	_ema = lerpf(_ema, minf(ms, _ema * 3.0), 0.05)
	_w_t += ms / 1000.0
	if _w_t >= WINDOW:
		_write_row(t)
	_summary_t += ms / 1000.0
	if _summary_t >= SUMMARY_EVERY:
		_summary_t = 0.0
		_write_summary()


func _log_spike(t: float, ms: float, steps: int, acc: Dictionary, calls: Dictionary, events: PackedStringArray) -> void:
	_spike_count += 1
	var keys := acc.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(acc[a]) > int(acc[b]))
	var tracked := 0.0
	for k in keys:
		tracked += float(acc[k]) / 1000.0
	var parts := PackedStringArray()
	for i in mini(6, keys.size()):
		var k: StringName = keys[i]
		parts.append("%s %.2f ms x%d" % [k, float(acc[k]) / 1000.0, int(calls.get(k, 0))])
	var line := "[%8.2f] SPIKE %.1f ms  physics steps %d  scripts %.1f ms  untracked %.1f ms\n    top: %s\n    state: %s" % [
		t, ms, steps, tracked, maxf(0.0, ms - tracked), ", ".join(parts), _gauge_text()]
	if not events.is_empty():
		line += "\n    events: " + ", ".join(events)
	_note(line)
	var top := String(keys[0]) if not keys.is_empty() else "untracked"
	if not keys.is_empty() and float(acc[keys[0]]) / 1000.0 < (ms - tracked):
		top = "untracked (engine/render/physics)"
	_worst.append([ms, t, top, steps, _gauge_text()])
	_worst.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	if _worst.size() > WORST_KEEP:
		_worst.resize(WORST_KEEP)


func gauge_values() -> Dictionary:
	var out := {}
	for g in _gauges:
		out[g[0]] = _gauge_value(g[1])
	return out


func _note(line: String) -> void:
	_log.store_line(line)
	recent.append(line)
	if recent.size() > 40:
		recent = recent.slice(recent.size() - 40)


func _gauge_text() -> String:
	var parts := PackedStringArray()
	for g in _gauges:
		parts.append("%s=%s" % [g[0], _fmt(_gauge_value(g[1]))])
	return " ".join(parts)


func _gauge_value(f: Callable) -> float:
	if not f.is_valid():
		return 0.0
	var v: Variant = f.call()
	if v is bool:
		return 1.0 if v else 0.0
	if v is int or v is float:
		return float(v)
	return 0.0


func _fmt(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(v))
	return "%.2f" % v


func _peak(label: String, v: float) -> void:
	_peaks[label] = maxf(float(_peaks.get(label, -INF)), v)


func _write_row(t: float) -> void:
	var asy := Prof.take_async()
	for i in 3:
		var src: Dictionary = asy[i]
		var dst: Dictionary = _w_async[i]
		for k in src:
			if i == 2:
				dst[k] = maxi(int(dst.get(k, 0)), int(src[k]))
			else:
				dst[k] = int(dst.get(k, 0)) + int(src[k])
	if not _header_done:
		_header_done = true
		var h := PackedStringArray(["t_s", "fps", "frame_avg_ms", "frame_max_ms", "frames_over_33ms",
			"phys_steps_max", "events", "mark"])
		for m in MONITORS:
			h.append(m[0])
		for g in _gauges:
			h.append(g[0])
		for s in SECTIONS:
			h.append("%s_avg_ms" % s)
			h.append("%s_max_ms" % s)
		h.append_array(PackedStringArray(["chunk_builds", "chunk_build_avg_ms", "chunk_build_max_ms", "other_sections"]))
		_csv.store_line(",".join(h))
	var n := maxi(_w_frames, 1)
	var row := PackedStringArray([
		"%.2f" % t, "%.1f" % (1000.0 * float(_w_frames) / maxf(_w_sum, 0.001)), "%.2f" % (_w_sum / float(n)),
		"%.2f" % _w_max, str(_w_over), str(_w_steps), str(_w_events), _w_mark])
	for m in MONITORS:
		var v := Performance.get_monitor(m[1]) * float(m[2])
		_peak(m[0], v)
		row.append(_fmt(v) if float(m[2]) == 1.0 else "%.2f" % v)
	for g in _gauges:
		var v := _gauge_value(g[1])
		_peak(g[0], v)
		row.append(_fmt(v))
	for s in SECTIONS:
		row.append("%.3f" % (float(_w_sec.get(s, 0)) / 1000.0 / float(n)))
		row.append("%.2f" % (float(_w_sec_max.get(s, 0)) / 1000.0))
	var cb_n := int(_w_async[1].get(&"chunk_build", 0))
	row.append(str(cb_n))
	row.append("%.1f" % (float(_w_async[0].get(&"chunk_build", 0)) / 1000.0 / float(maxi(cb_n, 1))))
	row.append("%.1f" % (float(_w_async[2].get(&"chunk_build", 0)) / 1000.0))
	var other := PackedStringArray()
	for k in _w_sec:
		if not SECTIONS.has(k):
			other.append("%s=%.2f" % [k, float(_w_sec[k]) / 1000.0 / float(n)])
	row.append(";".join(other))
	_csv.store_line(",".join(row))
	_csv.flush()
	_log.flush()
	for k in _w_async[0]:
		_async_total[k] = int(_async_total.get(k, 0)) + int(_w_async[0][k])
	for k in _w_async[1]:
		_async_n[k] = int(_async_n.get(k, 0)) + int(_w_async[1][k])
	for k in _w_async[2]:
		_async_max[k] = maxi(int(_async_max.get(k, 0)), int(_w_async[2][k]))
	_w_t = 0.0
	_w_frames = 0
	_w_sum = 0.0
	_w_max = 0.0
	_w_over = 0
	_w_steps = 0
	_w_events = 0
	_w_mark = ""
	_w_sec = {}
	_w_sec_max = {}
	_w_async = [{}, {}, {}]


func _pct(p: float) -> float:
	var target := int(ceil(float(_frames) * p))
	var c := 0
	for i in _hist.size():
		c += _hist[i]
		if c >= target:
			return (float(i) + 0.5) * HIST_STEP
	return _max_ms


func _write_summary() -> void:
	if dir.is_empty():
		return
	var f := FileAccess.open(dir.path_join("summary.txt"), FileAccess.WRITE)
	if f == null:
		return
	var dur := _elapsed()
	var avg := _sum_ms / float(maxi(_frames, 1))
	f.store_line("Session length %d min %d s, %d frames, startup %.0f ms" % [int(dur) / 60, int(dur) % 60, _frames, _startup_ms])
	f.store_line("")
	f.store_line("FRAME TIME")
	f.store_line("  avg %.2f ms (%.1f fps)   max %.1f ms" % [avg, 1000.0 / maxf(avg, 0.001), _max_ms])
	var p99 := _pct(0.99)
	f.store_line("  p50 %.1f   p90 %.1f   p99 %.1f   p99.9 %.1f ms   1%% low ~%.0f fps" % [_pct(0.5), _pct(0.9), p99,
		_pct(0.999), 1000.0 / maxf(p99, 0.001)])
	var fr := float(maxi(_frames, 1))
	f.store_line("  frames over 33 ms: %d (%.2f%%)   over 50 ms: %d   over 100 ms: %d   spikes logged: %d" % [
		_over33, 100.0 * _over33 / fr, _over50, _over100, _spike_count])
	f.store_line("  frames that hit the physics step cap (%d): %d (%.2f%%)" % [_max_steps, _maxed_steps, 100.0 * _maxed_steps / fr])
	f.store_line("")
	f.store_line("SCRIPT SECTIONS (sorted by total time)")
	f.store_line("  %-16s %9s %8s %10s %10s %10s" % ["section", "total s", "% frame", "avg ms/fr", "max ms/fr", "calls/fr"])
	var keys := _sec_total.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(_sec_total[a]) > int(_sec_total[b]))
	var tracked := 0.0
	for k in keys:
		var tot := float(_sec_total[k]) / 1000.0
		tracked += tot
		f.store_line("  %-16s %9.2f %7.2f%% %10.3f %10.2f %10.1f" % [k, tot / 1000.0, 100.0 * tot / maxf(_sum_ms, 0.001),
			tot / fr, float(_sec_max[k]) / 1000.0, float(_sec_calls.get(k, 0)) / fr])
	f.store_line("  scripts tracked: %.1f%% of frame time; the rest is engine (render, physics solver, audio, idle/vsync)" % (
		100.0 * tracked / maxf(_sum_ms, 0.001)))
	var cbn := int(_async_n.get(&"chunk_build", 0))
	if cbn > 0:
		f.store_line("")
		f.store_line("WORKER THREAD")
		f.store_line("  chunk_build: %d builds, avg %.1f ms, max %.1f ms" % [cbn,
			float(_async_total.get(&"chunk_build", 0)) / 1000.0 / float(cbn), float(_async_max.get(&"chunk_build", 0)) / 1000.0])
	f.store_line("")
	f.store_line("WORST FRAMES")
	for w in _worst:
		f.store_line("  %.1f ms at %.1f s  steps %d  main cause: %s\n      %s" % [w[0], w[1], w[3], w[2], w[4]])
	f.store_line("")
	f.store_line("PEAKS (sampled once per second)")
	var pk := PackedStringArray()
	for k in _peaks:
		pk.append("%s %s" % [k, _fmt(float(_peaks[k]))])
	f.store_line("  " + "   ".join(pk))
	if not _mark_list.is_empty():
		f.store_line("")
		f.store_line("MARKERS (F4)")
		for m in _mark_list:
			f.store_line("  " + m)
	f.close()


func _close() -> void:
	if _closed or inst != self:
		return
	_closed = true
	_write_summary()
	if _csv:
		_csv.close()
	if _log:
		_log.close()
	Prof.on = false
	inst = null
