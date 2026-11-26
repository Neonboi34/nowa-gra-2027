class_name InputSetup
extends RefCounted


static func ensure() -> void:
	_key("move_up", [KEY_W, KEY_UP])
	_key("move_down", [KEY_S, KEY_DOWN])
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_key("run", [KEY_SHIFT])
	_key("handbrake", [KEY_SPACE])
	_key("enter_vehicle", [KEY_F, KEY_ENTER])
	_mouse("zoom_in", MOUSE_BUTTON_WHEEL_UP)
	_mouse("zoom_out", MOUSE_BUTTON_WHEEL_DOWN)
	_key("zoom_in", [KEY_EQUAL, KEY_KP_ADD, KEY_PAGEUP])
	_key("zoom_out", [KEY_MINUS, KEY_KP_SUBTRACT, KEY_PAGEDOWN])
	_key("toggle_debug", [KEY_F3])
	_key("toggle_map", [KEY_M])
	_key("board_bus", [KEY_G])
	_key("time_skip", [KEY_T])
	_key("toggle_rain", [KEY_Y])
	_pad_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_pad_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_pad_button("handbrake", JOY_BUTTON_A)
	_pad_button("enter_vehicle", JOY_BUTTON_Y)
	_pad_button("board_bus", JOY_BUTTON_X)


static func _add(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


static func _key(action: String, keys: Array) -> void:
	_add(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


static func _mouse(action: String, button: MouseButton) -> void:
	_add(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


static func _pad_axis(action: String, axis: JoyAxis, value: float) -> void:
	_add(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


static func _pad_button(action: String, button: JoyButton) -> void:
	_add(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
