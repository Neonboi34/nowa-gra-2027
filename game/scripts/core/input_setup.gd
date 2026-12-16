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
	_key("perf_mark", [KEY_F4])
	_key("debug_snap", [KEY_F12])
	_key("toggle_map", [KEY_M])
	_key("phone", [KEY_P])
	_key("board_bus", [KEY_G])
	_key("time_skip", [KEY_T])
	_key("toggle_rain", [KEY_Y])
	_key("wind_cycle", [KEY_X, KEY_HOME])
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_key("fire", [KEY_CTRL])
	_mouse("aim", MOUSE_BUTTON_RIGHT)
	_key("reload", [KEY_R])
	_key("weapon_next", [KEY_E])
	_key("weapon_prev", [KEY_Q])
	for i in WeaponDefs.COUNT:
		_key("weapon_%d" % (i + 1), [KEY_1 + i])
	_key("dodge", [KEY_SPACE])
	_key("quick_save", [KEY_F5])
	_key("quick_load", [KEY_F9])
	_key("pixel_filter", [KEY_F8, KEY_O])
	_key("style_cycle", [KEY_F1, KEY_I])
	_key("toggle_outline", [KEY_F7, KEY_L])
	_key("char_readability", [KEY_F2, KEY_K])
	_key("toggle_look", [KEY_F6])
	_key("toggle_sight", [KEY_F10])
	_key("toggle_view", [KEY_V])
	_key("rotate_view_left", [KEY_Z])
	_key("rotate_view_right", [KEY_C])
	_key("tilt_up", [KEY_U])
	_key("tilt_down", [KEY_J])
	_key("toggle_auto_tilt", [KEY_N])
	_key("pause", [KEY_ESCAPE])
	_pad_button("pause", JOY_BUTTON_START)
	_key("horn", [KEY_H])
	_key("radio_next", [KEY_PERIOD])
	_key("radio_prev", [KEY_COMMA])
	_pad_button("horn", JOY_BUTTON_LEFT_STICK)
	_pad_axis("aim_left", JOY_AXIS_RIGHT_X, -1.0)
	_pad_axis("aim_right", JOY_AXIS_RIGHT_X, 1.0)
	_pad_axis("aim_up", JOY_AXIS_RIGHT_Y, -1.0)
	_pad_axis("aim_down", JOY_AXIS_RIGHT_Y, 1.0)
	_pad_axis("fire", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_pad_button("weapon_next", JOY_BUTTON_RIGHT_SHOULDER)
	_pad_button("weapon_prev", JOY_BUTTON_LEFT_SHOULDER)
	_pad_button("reload", JOY_BUTTON_B)
	_pad_button("dodge", JOY_BUTTON_A)
	_pad_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_pad_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_pad_button("handbrake", JOY_BUTTON_A)
	_pad_button("enter_vehicle", JOY_BUTTON_Y)
	_pad_button("board_bus", JOY_BUTTON_X)
	_key("signal_left", [KEY_BRACKETLEFT])
	_key("signal_right", [KEY_BRACKETRIGHT])
	_key("hazard_lights", [KEY_BACKSLASH])
	_pad_button("signal_left", JOY_BUTTON_DPAD_LEFT)
	_pad_button("signal_right", JOY_BUTTON_DPAD_RIGHT)
	_pad_button("hazard_lights", JOY_BUTTON_DPAD_UP)
	_key("plane_pitch_up", [KEY_SPACE])
	_key("plane_pitch_down", [KEY_SHIFT])
	_pad_button("plane_pitch_up", JOY_BUTTON_A)
	_pad_axis("plane_pitch_down", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_key("throw_crumbs", [KEY_B])
	_pad_button("throw_crumbs", JOY_BUTTON_RIGHT_STICK)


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
