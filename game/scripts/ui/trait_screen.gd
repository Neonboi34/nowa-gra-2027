class_name TraitScreen
extends CanvasLayer

signal load_requested

const GOOD := Color(0.55, 0.95, 0.55)
const BAD := Color(1.0, 0.45, 0.4)

var open := false
var _root: Control
var _picked: Array[String] = []
var _toggles := {}


static func wanted() -> bool:
	return DisplayServer.get_name() != "headless" and not Bench.wanted() and not JitterProbe.wanted() and not ShotTour.wanted()


func _ready() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)


func show_screen() -> void:
	open = true
	get_tree().paused = true
	_root.visible = true
	_picked.clear()
	_build()


func close() -> void:
	open = false
	_root.visible = false
	get_tree().paused = false


func _build() -> void:
	_toggles.clear()
	var box := UiKit.panel(_root, 760)
	UiKit.title(box, "WHO ARE YOU?")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	_section(list, "Past (one or none)", "past")
	_section(list, "Quirks (up to %d)" % int(Growth.data()["quirk_limit"]), "quirk")
	var first := UiKit.button(box, "Start", _confirm)
	if SaveGame.exists(1):
		UiKit.button(box, "Load game", func() -> void: load_requested.emit())
	first.grab_focus.call_deferred()


func _section(list: VBoxContainer, heading: String, kind: String) -> void:
	UiKit.label(list, heading, 22).add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	var rows: Dictionary = Growth.data()["traits"]
	for id: String in rows:
		var row: Dictionary = rows[id]
		if String(row["kind"]) != kind:
			continue
		var b := UiKit.button(list, "[ ] " + String(row["name"]), func() -> void: pass, 20)
		b.toggle_mode = true
		b.toggled.connect(_toggle.bind(id))
		_toggles[id] = b
		UiKit.label(list, String(row["good"]), 16).add_theme_color_override("font_color", GOOD)
		UiKit.label(list, String(row["bad"]), 16).add_theme_color_override("font_color", BAD)


func _mark(id: String, on: bool) -> void:
	(_toggles[id] as Button).text = ("[x] " if on else "[ ] ") + String(Growth.info("traits", id)["name"])


func _toggle(on: bool, id: String) -> void:
	_picked.erase(id)
	_mark(id, on)
	if not on:
		return
	var kind := String(Growth.info("traits", id)["kind"])
	var same := _picked.filter(func(o: String) -> bool: return String(Growth.info("traits", o)["kind"]) == kind)
	if kind == "past":
		for o: String in same:
			(_toggles[o] as Button).button_pressed = false
	elif same.size() >= int(Growth.data()["quirk_limit"]):
		(_toggles[id] as Button).set_pressed_no_signal(false)
		_mark(id, false)
		return
	_picked.append(id)


func _confirm() -> void:
	if Growth.inst:
		Growth.inst.choose_traits(_picked)
	close()


func _input(event: InputEvent) -> void:
	if not open:
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_load"):
		get_viewport().set_input_as_handled()
		load_requested.emit()


func _exit_tree() -> void:
	if open:
		get_tree().paused = false
