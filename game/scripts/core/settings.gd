class_name Settings
extends RefCounted

const PATH := "user://settings.cfg"
const RADIO_BUS := &"Radio"
const AMBIENT_BUS := &"Ambient"
const PIXEL_PRESETS: Array[int] = [0, 480, 360, 270]

enum Difficulty { EASY, NORMAL, HARD }
enum CamMode { TOP, ISO, CHASE, COUNT }
enum WalkMode { STEADY, CHARACTER, COUNT }

const CAM_REV := 3

static var pixel := 0
static var style := LookStyle.INK
static var volume := 0.8
static var radio_volume := 0.4
static var ambient_volume := 0.6
static var fullscreen := false
static var vsync := true
static var outline := true
static var char_read := 2
static var char_ring := false
static var look := true
static var grass_quality := 2
static var sight := true
static var iso_view := false
static var cam_mode := CamMode.CHASE
static var walk_mode := WalkMode.STEADY
static var iso_auto_rotate := false
static var iso_tilt := 0.0
static var iso_auto_tilt := true
static var sun_beams := true
static var adaptive_difficulty := true
static var difficulty := Difficulty.NORMAL


static func load_all() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		fullscreen = bool(cf.get_value("video", "fullscreen", fullscreen))
		vsync = bool(cf.get_value("video", "vsync", vsync))
		look = bool(cf.get_value("video", "look", look))
		grass_quality = clampi(int(cf.get_value("video", "grass", grass_quality)), 0, 3)
		sight = bool(cf.get_value("video", "sight", sight))
		iso_auto_rotate = bool(cf.get_value("video", "iso_auto_rotate", iso_auto_rotate))
		iso_tilt = clampf(float(cf.get_value("video", "iso_tilt", iso_tilt)), 0.0, 1.0)
		iso_auto_tilt = bool(cf.get_value("video", "iso_auto_tilt", iso_auto_tilt))
		sun_beams = bool(cf.get_value("video", "sun_beams", sun_beams))
		if int(cf.get_value("video", "cam_rev", 0)) < 1:
			iso_auto_rotate = false
			iso_auto_tilt = true
		cam_mode = CamMode.CHASE
		iso_view = true
		volume = clampf(float(cf.get_value("audio", "volume", volume)), 0.0, 1.0)
		radio_volume = clampf(float(cf.get_value("audio", "radio_volume", radio_volume)), 0.0, 1.0)
		ambient_volume = clampf(float(cf.get_value("audio", "ambient_volume", ambient_volume)), 0.0, 1.0)
		adaptive_difficulty = bool(cf.get_value("gameplay", "adaptive_difficulty", true))
		walk_mode = clampi(int(cf.get_value("gameplay", "walk_mode", WalkMode.STEADY)), 0, WalkMode.COUNT - 1) as WalkMode
		var preset: Variant = cf.get_value("gameplay", "difficulty", Difficulty.NORMAL)
		difficulty = preset as Difficulty if preset is int and Difficulty.values().has(preset) else Difficulty.NORMAL
	style = LookStyle.INK
	pixel = 0
	outline = true
	char_read = 2
	apply()


static func cam_mode_label(m: int) -> String:
	return ["Top-down", "Isometric", "Chase"][clampi(m, 0, CamMode.COUNT - 1)]


static func walk_mode_label(m: int) -> String:
	return ["Steady view", "A/D turn the character"][clampi(m, 0, WalkMode.COUNT - 1)]


static func save_all() -> void:
	var cf := ConfigFile.new()
	cf.set_value("video", "pixel", pixel)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("video", "vsync", vsync)
	cf.set_value("video", "style", style)
	cf.set_value("video", "style_rev", 1)
	cf.set_value("video", "cam_rev", CAM_REV)
	cf.set_value("video", "outline", outline)
	cf.set_value("video", "char_read", char_read)
	cf.set_value("video", "look", look)
	cf.set_value("video", "grass", grass_quality)
	cf.set_value("video", "sight", sight)
	cf.set_value("video", "iso_auto_rotate", iso_auto_rotate)
	cf.set_value("video", "iso_tilt", iso_tilt)
	cf.set_value("video", "iso_auto_tilt", iso_auto_tilt)
	cf.set_value("video", "sun_beams", sun_beams)
	cf.set_value("audio", "volume", volume)
	cf.set_value("audio", "radio_volume", radio_volume)
	cf.set_value("audio", "ambient_volume", ambient_volume)
	cf.set_value("gameplay", "adaptive_difficulty", adaptive_difficulty)
	cf.set_value("gameplay", "difficulty", difficulty)
	cf.set_value("gameplay", "walk_mode", walk_mode)
	cf.save(PATH)


static func apply_look() -> void:
	RenderingServer.global_shader_parameter_set("look", 1.0 if look else 0.0)


static func apply() -> void:
	apply_look()
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.001)
	apply_radio_volume()
	apply_ambient_volume()
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


static func apply_radio_volume() -> void:
	var index := AudioServer.get_bus_index(RADIO_BUS)
	if index == -1:
		index = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, RADIO_BUS)
		AudioServer.set_bus_send(index, &"Master")
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(radio_volume, 0.0001)))
	AudioServer.set_bus_mute(index, radio_volume <= 0.001)


static func apply_ambient_volume() -> void:
	var index := AudioServer.get_bus_index(AMBIENT_BUS)
	if index == -1:
		index = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(index, AMBIENT_BUS)
		AudioServer.set_bus_send(index, &"Master")
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(ambient_volume, 0.0001)))
	AudioServer.set_bus_mute(index, ambient_volume <= 0.001)


static func char_read_label(mode: int) -> String:
	match mode:
		1:
			return "Ink outline"
		2:
			return "Ink + crisp"
	return "Off"


static func grass_label(q: int) -> String:
	return ["Off", "Low", "Medium", "High"][clampi(q, 0, 3)]


static func pixel_label(h: int) -> String:
	return "Off" if h <= 0 else "%dp" % h
