class_name DebugSnap
extends CanvasLayer

const LOG_KEEP := 80
const DIR_NAME := "debug_snaps"

static var inst: DebugSnap

var state_provider: Callable
var dir := ""
var count := 0

var _root: Control
var _edit: LineEdit
var _info: Label
var _open := false
var _was_paused := false
var _image: Image
var _state: Dictionary = {}
var _stamp := ""
var _logger: SnapLogger


class SnapLogger extends Logger:
	var lines: PackedStringArray = PackedStringArray()
	var mutex := Mutex.new()

	func _push(text: String) -> void:
		mutex.lock()
		lines.append("[%.2f] %s" % [Time.get_ticks_msec() / 1000.0, text.strip_edges()])
		if lines.size() > LOG_KEEP:
			lines = lines.slice(lines.size() - LOG_KEEP)
		mutex.unlock()

	func _log_message(message: String, error: bool) -> void:
		_push(("ERR " if error else "") + message)

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		var kind: String = ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"][clampi(error_type, 0, 3)]
		_push("%s %s (%s:%d %s)" % [kind, rationale if not rationale.is_empty() else code, file, line, function])

	func snapshot() -> PackedStringArray:
		mutex.lock()
		var out := lines.duplicate()
		mutex.unlock()
		return out


static func root_dir() -> String:
	var res := ProjectSettings.globalize_path("res://")
	if OS.has_feature("editor") and not res.is_empty() and not res.begins_with("res://"):
		return res.path_join("../" + DIR_NAME).simplify_path()
	return OS.get_executable_path().get_base_dir().path_join(DIR_NAME)


static func vec(v: Vector3, step := 0.01) -> Array:
	return [snappedf(v.x, step), snappedf(v.y, step), snappedf(v.z, step)]


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	inst = self
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	dir = root_dir()
	_logger = SnapLogger.new()
	OS.add_logger(_logger)
	_build_ui()


func _exit_tree() -> void:
	if _logger:
		OS.remove_logger(_logger)
		_logger = null
	if inst == self:
		inst = null


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var box := UiKit.panel(_root, 640)
	UiKit.title(box, "DEBUG SNAPSHOT", 28)
	_info = UiKit.label(box, "", 15)
	UiKit.label(box, "What is wrong? Why are you taking this snapshot?", 18)
	_edit = LineEdit.new()
	_edit.add_theme_font_size_override("font_size", 20)
	_edit.custom_minimum_size = Vector2(0, 40)
	_edit.placeholder_text = "e.g. car falls through the bridge"
	box.add_child(_edit)
	UiKit.label(box, "Enter: save    Esc: discard", 15)


func _input(event: InputEvent) -> void:
	if _open:
		var k := event as InputEventKey
		if k and k.pressed and not k.echo:
			if k.keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				_close()
			elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
				get_viewport().set_input_as_handled()
				_save(_edit.text.strip_edges())
				_close()
		return
	if event.is_action_pressed("debug_snap"):
		get_viewport().set_input_as_handled()
		_capture()


func _capture() -> void:
	_image = get_viewport().get_texture().get_image()
	_stamp = Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	_stamp += "_%03d" % (Time.get_ticks_msec() % 1000)
	_state = _collect()
	_was_paused = get_tree().paused
	get_tree().paused = true
	_open = true
	_root.visible = true
	_info.text = "Picture and game state captured at %s.\nSaved to %s" % [_stamp, dir]
	_edit.text = ""
	_edit.grab_focus()


func _close() -> void:
	_open = false
	_root.visible = false
	_edit.release_focus()
	get_tree().paused = _was_paused
	_image = null
	_state = {}


func _collect() -> Dictionary:
	var vp := get_viewport()
	var d := {
		"time": Time.get_datetime_string_from_system(false, true),
		"session_s": snappedf(Time.get_ticks_msec() / 1000.0, 0.01),
		"engine": Engine.get_version_info().get("string", ""),
		"os": OS.get_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"window": [vp.get_visible_rect().size.x, vp.get_visible_rect().size.y],
		"mouse": [vp.get_mouse_position().x, vp.get_mouse_position().y],
		"paused_before": get_tree().paused,
		"fps": Engine.get_frames_per_second(),
		"perf": {
			"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
			"physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
			"static_mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
			"video_mem_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
			"phys_active": int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		},
	}
	if PerfTracker.inst:
		d["perf_session"] = PerfTracker.inst.dir
		d["gauges"] = PerfTracker.inst.gauge_values()
		d["recent_perf_events"] = Array(PerfTracker.inst.recent)
	if state_provider.is_valid():
		var g: Variant = state_provider.call()
		if g is Dictionary:
			d["game"] = g
	if _logger:
		d["log_tail"] = Array(_logger.snapshot())
	return d


func _save(note: String) -> void:
	if _image == null:
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var png := dir.path_join(_stamp + ".png")
	var err := _image.save_png(png)
	var desc := note if not note.is_empty() else "(no description)"
	var out := {"description": desc, "screenshot": _stamp + ".png"}
	out.merge(_state)
	var jf := FileAccess.open(dir.path_join(_stamp + ".json"), FileAccess.WRITE)
	if jf:
		jf.store_string(JSON.stringify(out, "  ", false))
		jf.close()
	var idx_path := dir.path_join("index.txt")
	var idx := FileAccess.open(idx_path, FileAccess.READ_WRITE if FileAccess.file_exists(idx_path) else FileAccess.WRITE)
	if idx:
		idx.seek_end()
		var game: Dictionary = _state.get("game", {})
		var world: Dictionary = game.get("world", {})
		idx.store_line("%s | %s | %s" % [_stamp, String(world.get("place", "")), desc])
		idx.close()
	count += 1
	if Hud.inst:
		if err == OK and jf:
			Hud.inst.toast("Debug snapshot %d saved" % count)
		else:
			Hud.inst.toast("Debug snapshot failed (%s)" % error_string(err))
