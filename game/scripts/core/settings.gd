class_name Settings
extends RefCounted

const PATH := "user://settings.cfg"
const PIXEL_PRESETS: Array[int] = [0, 480, 360, 270]

static var pixel := 360
static var volume := 0.8
static var fullscreen := false
static var vsync := true
static var show_help := true
static var outline := true
static var look := true
static var sight := true


static func load_all() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		pixel = int(cf.get_value("video", "pixel", pixel))
		fullscreen = bool(cf.get_value("video", "fullscreen", fullscreen))
		vsync = bool(cf.get_value("video", "vsync", vsync))
		outline = bool(cf.get_value("video", "outline", outline))
		look = bool(cf.get_value("video", "look", look))
		sight = bool(cf.get_value("video", "sight", sight))
		volume = clampf(float(cf.get_value("audio", "volume", volume)), 0.0, 1.0)
		show_help = bool(cf.get_value("ui", "show_help", show_help))
	if not PIXEL_PRESETS.has(pixel):
		pixel = 360
	apply()


static func save_all() -> void:
	var cf := ConfigFile.new()
	cf.set_value("video", "pixel", pixel)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("video", "vsync", vsync)
	cf.set_value("video", "outline", outline)
	cf.set_value("video", "look", look)
	cf.set_value("video", "sight", sight)
	cf.set_value("audio", "volume", volume)
	cf.set_value("ui", "show_help", show_help)
	cf.save(PATH)


static func apply_look() -> void:
	RenderingServer.global_shader_parameter_set("look", 1.0 if look else 0.0)


static func apply() -> void:
	apply_look()
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.001)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


static func pixel_label(h: int) -> String:
	return "Off" if h <= 0 else "%dp" % h
