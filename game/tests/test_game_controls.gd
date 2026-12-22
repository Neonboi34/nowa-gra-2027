extends SceneTree


func _initialize() -> void:
	InputSetup.ensure()
	var dev := OS.get_cmdline_user_args().has("--dev-tools") and OS.is_debug_build()
	var free := [KEY_F6, KEY_F7, KEY_F8, KEY_F10, KEY_Y]
	if not dev:
		free.append(KEY_F4)
	for action in InputMap.get_actions():
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and not event.get_modifiers_mask() and (event.physical_keycode in free or event.keycode in free):
				push_error("Unexpected shortcut for %s" % action)
				quit(1)
				return
	var bindings := {"toggle_debug": KEY_F3, "debug_snap": KEY_F12, "time_skip": KEY_T, "inventory": KEY_I}
	if dev:
		bindings["perf_mark"] = KEY_F4
	for action in bindings:
		var key := InputEventKey.new()
		key.physical_keycode = bindings[action]
		if not InputMap.has_action(action) or not key.is_action(action):
			push_error("Missing shortcut for %s" % action)
			quit(1)
			return
	print("Controls OK, dev tools = ", dev)
	quit()
