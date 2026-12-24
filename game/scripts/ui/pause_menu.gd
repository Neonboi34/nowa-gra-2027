class_name PauseMenu
extends CanvasLayer

signal cam_mode_changed(mode: int)

const CONTROLS := "WASD / arrows: move, drive (S brakes and reverses)\nShift: run (hold on a bicycle to sprint, less control)   Space: dodge / handbrake\nF / Enter: enter or exit a vehicle (jump out while moving)\nPlane: W / S throttle (S also brakes on the ground), A / D bank or steer, Space pull up, Shift push down, F exit on the ground\nH: horn   G: board or leave the bus\nMouse: aim   LMB / Ctrl: fire   RMB: aim   R: reload\nQ / E or 1 / 2: fists / rifle (RMB also draws the rifle; fire only while aiming)\nWheel or +/-: zoom   V: cycle camera view (chase / top-down / isometric)   Z / C: rotate view (on foot)   X: look where the character faces   U / J: tilt view toward top-down   N: auto tilt   M: map   P: phone\nF5: quick save   F9: quick load   T: +1 hour   F3: debug   F12: snapshot\nI: shoulder bag (stand still on foot)   I / Esc: close bag   K: hold to work   L: character\nEsc: this menu"

var open := false
var _root: Control


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if open:
			close()
		elif not get_tree().paused:
			show_menu()


func show_menu() -> void:
	open = true
	get_tree().paused = true
	_root.visible = true
	_main()


func close() -> void:
	open = false
	_root.visible = false
	get_tree().paused = false
	_clear_page()


func _clear_page() -> void:
	for c in _root.get_children():
		if c is CenterContainer:
			_root.remove_child(c)
			c.queue_free()


func _main() -> void:
	_clear_page()
	var box := UiKit.panel(_root, 420)
	UiKit.title(box, "PAUSED", 40)
	var first := UiKit.button(box, "Resume", close)
	UiKit.button(box, "Settings", _settings)
	UiKit.button(box, "Controls", _controls)
	UiKit.button(box, "Credits", _credits)
	UiKit.button(box, "Map Editor", _open_editor)
	UiKit.button(box, "Quit to desktop", func() -> void: get_tree().quit())
	UiKit.label(box, "Map data (c) OpenStreetMap contributors, ODbL", 13)
	first.grab_focus.call_deferred()


func _open_editor() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/map_editor.tscn")


func _settings() -> void:
	_clear_page()
	var box := UiKit.panel(_root, 560)
	UiKit.title(box, "SETTINGS")
	var iv := OptionButton.new()
	for m in Settings.CamMode.COUNT:
		iv.add_item(Settings.cam_mode_label(m), m)
	iv.selected = Settings.cam_mode
	iv.item_selected.connect(func(i: int) -> void:
		cam_mode_changed.emit(iv.get_item_id(i)))
	UiKit.row(box, "Camera view", iv)
	var wm := OptionButton.new()
	for m in Settings.WalkMode.COUNT:
		wm.add_item(Settings.walk_mode_label(m), m)
	wm.selected = Settings.walk_mode
	wm.item_selected.connect(func(i: int) -> void:
		Settings.walk_mode = wm.get_item_id(i) as Settings.WalkMode
		Settings.save_all())
	UiKit.row(box, "On-foot controls", wm)
	var ar := CheckButton.new()
	ar.button_pressed = Settings.iso_auto_rotate
	ar.toggled.connect(func(on: bool) -> void:
		Settings.iso_auto_rotate = on
		Settings.save_all())
	UiKit.row(box, "Auto-rotate view", ar)
	var at := CheckButton.new()
	at.button_pressed = Settings.iso_auto_tilt
	at.toggled.connect(func(on: bool) -> void:
		Settings.iso_auto_tilt = on
		Settings.save_all())
	UiKit.row(box, "Steeper view near tall buildings", at)
	var difficulty := OptionButton.new()
	difficulty.add_item("Easy", Settings.Difficulty.EASY)
	difficulty.add_item("Normal", Settings.Difficulty.NORMAL)
	difficulty.add_item("Hard", Settings.Difficulty.HARD)
	difficulty.select(difficulty.get_item_index(Settings.difficulty))
	difficulty.item_selected.connect(func(i: int) -> void:
		Settings.difficulty = difficulty.get_item_id(i) as Settings.Difficulty
		Settings.save_all())
	UiKit.row(box, "Difficulty", difficulty)
	var adaptive := CheckButton.new()
	adaptive.button_pressed = Settings.adaptive_difficulty
	adaptive.toggled.connect(func(on: bool) -> void:
		Settings.adaptive_difficulty = on
		Settings.save_all())
	UiKit.row(box, "Adaptive difficulty", adaptive)
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = Settings.volume
	vol.value_changed.connect(func(v: float) -> void:
		Settings.volume = v
		Settings.apply()
		Settings.save_all())
	UiKit.row(box, "Master volume", vol)
	var radio_vol := HSlider.new()
	radio_vol.max_value = 1.0
	radio_vol.step = 0.05
	radio_vol.value = Settings.radio_volume
	radio_vol.value_changed.connect(func(v: float) -> void:
		Settings.radio_volume = v
		Settings.apply_radio_volume()
		Settings.save_all())
	UiKit.row(box, "Radio volume", radio_vol)
	var ambient_vol := HSlider.new()
	ambient_vol.max_value = 1.0
	ambient_vol.step = 0.05
	ambient_vol.value = Settings.ambient_volume
	ambient_vol.value_changed.connect(func(v: float) -> void:
		Settings.ambient_volume = v
		Settings.apply_ambient_volume()
		Settings.save_all())
	UiKit.row(box, "Ambient volume", ambient_vol)
	var fs := CheckButton.new()
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply()
		Settings.save_all())
	UiKit.row(box, "Fullscreen", fs)
	var vs := CheckButton.new()
	vs.button_pressed = Settings.vsync
	vs.toggled.connect(func(on: bool) -> void:
		Settings.vsync = on
		Settings.apply()
		Settings.save_all())
	UiKit.row(box, "VSync", vs)
	var beams := CheckButton.new()
	beams.button_pressed = Settings.sun_beams
	beams.toggled.connect(func(on: bool) -> void:
		Settings.sun_beams = on
		Settings.save_all())
	UiKit.row(box, "Sun beams", beams)
	UiKit.button(box, "Back", _main).grab_focus.call_deferred()


func _controls() -> void:
	_clear_page()
	var box := UiKit.panel(_root, 640)
	UiKit.title(box, "CONTROLS")
	UiKit.label(box, CONTROLS, 18)
	UiKit.button(box, "Back", _main).grab_focus.call_deferred()


func _credits() -> void:
	_clear_page()
	var box := UiKit.panel(_root, 640)
	UiKit.title(box, "CREDITS")
	UiKit.label(box, "Nowa Gra 2027", 24)
	UiKit.label(box, "Map data (c) OpenStreetMap contributors, ODbL.\nhttps://www.openstreetmap.org/copyright", 18)
	UiKit.label(box, "Elevation and 3D buildings: GUGiK (geoportal.gov.pl).\nFallback elevation: Terrain Tiles (AWS Open Data), incl. EU-DEM produced using Copernicus data and information funded by the European Union.", 16)
	UiKit.label(box, "Made with Godot Engine (MIT license).\nhttps://godotengine.org/license", 18)
	UiKit.label(box, "Physics: Jolt Physics (MIT license).", 18)
	UiKit.button(box, "Back", _main).grab_focus.call_deferred()
