class_name EditorUi
extends CanvasLayer

signal tool_selected(index: int)
signal save_pressed
signal undo_pressed
signal redo_pressed
signal play_pressed
signal graph_toggled(on: bool)
signal prop_changed(key: String, value: Variant)

const TOOL_NAMES := ["Select (1)", "Road (2)", "Building (3)", "Object (4)", "Marker (5)", "Delete (6)"]

var status: Label
var _top: PanelContainer
var _left: PanelContainer
var _right: PanelContainer
var _bottom: PanelContainer
var _props: VBoxContainer
var _tool_buttons: Array[Button] = []
var _undo_btn: Button
var _redo_btn: Button
var _labels: Dictionary = {}


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_top = _panel(root)
	_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 8)
	_top.add_child(tb)
	var title := Label.new()
	title.text = "MAP EDITOR"
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	tb.add_child(title)
	_small_button(tb, "Save (Ctrl+S)", func() -> void: save_pressed.emit())
	_undo_btn = _small_button(tb, "Undo", func() -> void: undo_pressed.emit())
	_redo_btn = _small_button(tb, "Redo", func() -> void: redo_pressed.emit())
	_small_button(tb, "Play", func() -> void: play_pressed.emit())
	var graph := CheckBox.new()
	graph.text = "Show graph"
	graph.button_pressed = true
	graph.focus_mode = Control.FOCUS_NONE
	graph.toggled.connect(func(on: bool) -> void: graph_toggled.emit(on))
	tb.add_child(graph)

	_left = _panel(root)
	_left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_left.position = Vector2(0, 48)
	var lb := VBoxContainer.new()
	_left.add_child(lb)
	for i in TOOL_NAMES.size():
		var b := Button.new()
		b.text = TOOL_NAMES[i]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(120, 34)
		b.pressed.connect(func() -> void: tool_selected.emit(i))
		lb.add_child(b)
		_tool_buttons.append(b)

	_right = _panel(root)
	_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_right.offset_left = -300
	_right.offset_right = 0
	_right.offset_top = 48
	_right.offset_bottom = 48
	_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_right.custom_minimum_size = Vector2(300, 0)
	_props = VBoxContainer.new()
	_props.add_theme_constant_override("separation", 8)
	_right.add_child(_props)

	_bottom = _panel(root)
	_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status = Label.new()
	status.add_theme_font_size_override("font_size", 15)
	_bottom.add_child(status)


func _panel(parent: Control) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.9)
	sb.border_color = Color(0.85, 0.7, 0.3, 0.6)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	return pc


func _small_button(box: Container, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	box.add_child(b)
	return b


func is_over_ui(pos: Vector2) -> bool:
	for p in [_top, _left, _right, _bottom]:
		if (p as Control).get_global_rect().has_point(pos):
			return true
	return false


func set_active_tool(index: int) -> void:
	for i in _tool_buttons.size():
		_tool_buttons[i].set_pressed_no_signal(i == index)


func set_history(can_undo: bool, can_redo: bool) -> void:
	_undo_btn.disabled = not can_undo
	_redo_btn.disabled = not can_redo


func set_props(title: String, fields: Array) -> void:
	UiKit.clear(_props)
	_labels.clear()
	UiKit.title(_props, title, 20)
	for f: Dictionary in fields:
		_add_field(f)
	_right.reset_size.call_deferred()


func set_label(key: String, text: String) -> void:
	if _labels.has(key):
		(_labels[key] as Label).text = text


func _add_field(f: Dictionary) -> void:
	var key: String = f["key"]
	var type: String = f["type"]
	if type == "label":
		var l := UiKit.label(_props, String(f["label"]), 15)
		l.modulate = Color(0.8, 0.8, 0.85)
		if key != "":
			_labels[key] = l
		return
	var ctrl: Control
	match type:
		"option":
			var ob := OptionButton.new()
			var opts: Array = f["options"]
			for o in opts:
				ob.add_item(String(o))
			ob.selected = maxi(0, opts.find(f["value"]))
			ob.focus_mode = Control.FOCUS_NONE
			ob.item_selected.connect(func(i: int) -> void: prop_changed.emit(key, opts[i]))
			ctrl = ob
		"spin":
			var sp := SpinBox.new()
			sp.min_value = float(f["min"])
			sp.max_value = float(f["max"])
			sp.step = float(f.get("step", 0.5))
			sp.value = float(f["value"])
			sp.value_changed.connect(func(v: float) -> void: prop_changed.emit(key, v))
			ctrl = sp
		"check":
			var cb := CheckBox.new()
			cb.button_pressed = bool(f["value"])
			cb.focus_mode = Control.FOCUS_NONE
			cb.toggled.connect(func(on: bool) -> void: prop_changed.emit(key, on))
			ctrl = cb
		_:
			var le := LineEdit.new()
			le.text = String(f["value"])
			le.text_submitted.connect(func(t: String) -> void:
				prop_changed.emit(key, t)
				le.release_focus())
			le.focus_exited.connect(func() -> void: prop_changed.emit(key, le.text))
			ctrl = le
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = String(f["label"])
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	ctrl.custom_minimum_size = Vector2(150, 30)
	h.add_child(ctrl)
	_props.add_child(h)
