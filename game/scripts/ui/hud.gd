class_name Hud
extends CanvasLayer

var player: Player
var streamer: WorldStreamer
var bus_driver: RouteDriver

var _place: Label
var _road: Label
var _speed: Label
var _info: Label
var _credit: Label
var _help: Label
var _timer := 0.0


func _ready() -> void:
	_place = _label(24, 20, 30)
	_road = _label(24, 58, 20)
	_speed = _label(0, 0, 34)
	_speed.anchor_left = 1.0
	_speed.anchor_right = 1.0
	_speed.anchor_top = 1.0
	_speed.anchor_bottom = 1.0
	_speed.offset_left = -260
	_speed.offset_top = -70
	_speed.offset_right = -24
	_speed.offset_bottom = -20
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_info = _label(24, 92, 16)
	_credit = _label(0, 0, 13)
	_credit.anchor_top = 1.0
	_credit.anchor_bottom = 1.0
	_credit.offset_left = 12
	_credit.offset_top = -26
	_credit.modulate = Color(1, 1, 1, 0.7)
	_help = _label(0, 0, 14)
	_help.anchor_left = 1.0
	_help.anchor_right = 1.0
	_help.offset_left = -420
	_help.offset_top = 16
	_help.offset_right = -20
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_help.modulate = Color(1, 1, 1, 0.75)
	_help.text = "WASD move / drive   Shift run   F enter / exit\nSpace handbrake   Mouse wheel zoom   Hold F3 debug"


func _label(x: float, y: float, size: int) -> Label:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l


func set_credit(text: String) -> void:
	_credit.text = text


func _process(delta: float) -> void:
	if player == null:
		return
	if player.vehicle:
		_speed.text = "%d km/h" % int(round(absf(player.vehicle.speed()) * 3.6))
	else:
		_speed.text = ""
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.4
	if streamer:
		var pl := streamer.nearest_place(player.global_position)
		_place.text = pl.get("name", "")
		var rd := streamer.nearest_road(player.global_position, 25.0)
		var nm: String = rd.get("edge", {}).get("name", "") if not rd.is_empty() else ""
		_road.text = nm
	var lines := []
	if OS.is_debug_build() and Input.is_key_pressed(KEY_F3):
		var p := player.global_position
		lines.append("pos %.1f, %.1f   fps %d" % [p.x, p.z, Engine.get_frames_per_second()])
	if bus_driver:
		var st := "Bus %s" % bus_driver.route_name
		if bus_driver.waiting > 0.0:
			st += " at stop: %s" % bus_driver.current_stop_name
		lines.append(st)
	_info.text = "\n".join(lines)
