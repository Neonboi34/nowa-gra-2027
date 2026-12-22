class_name Hud
extends CanvasLayer

const LABEL_LAYER := 1 << 19
const NOTE_TOP := 124.0
const FLASH_TIME := 3.0
const FADE_TIME := 0.5

static var inst: Hud

var player: Player
var streamer: WorldStreamer
var bus_driver: RouteDriver
var traffic: TrafficManager
var camera: TopDownCamera
var minimap: Minimap
var atmosphere: Atmosphere

var _place: Label
var _road: Label
var _speed: Label
var _gear: Label
var _radio: Label
var _rpm_bar: ProgressBar
var _info: Label
var _clock: Label
var _place_t := 0.0
var _road_t := 0.0
var _radio_t := 0.0
var _info_t := 0.0
var _money_t := 0.0
var _money_seen := -1
var _stop_seen := ""
var _debug: Label
var _credit: Label
var _timer := 0.0
var _debug_on := false
var _worst_proc := 0.0
var _worst_phys := 0.0
var _overlay: Control
var _font: Font
var _toasts: Array = []
var _big := ""
var _big_sub := ""
var _big_t := 0.0
var _star_blink := 0.0
var _big_col := Color(0.85, 0.12, 0.1)
var _lines: Array = []
var _line_t := 0.0
var job_status := ""
var phone_unread := 0
var objective := ""
var mission_time := -1.0
var hint := ""
var prompt := ""
var work := -1.0
var _ny := 0.0


func _enter_tree() -> void:
	inst = self


func _exit_tree() -> void:
	if inst == self:
		inst = null


static func tag_label(lb: Label3D) -> void:
	lb.layers = LABEL_LAYER
	lb.add_to_group("world_labels")


func toast(text: String) -> void:
	if text.is_empty():
		return
	_toasts.append([text, 3.5])
	while _toasts.size() > 4:
		_toasts.pop_front()


func show_big(title: String, sub: String, t: float, col := Color(0.85, 0.12, 0.1)) -> void:
	_big = title
	_big_sub = sub
	_big_t = t
	_big_col = col


func say(speaker: String, text: String, t := -1.0) -> void:
	var dur := t if t > 0.0 else clampf(1.4 + text.length() * 0.055, 2.5, 7.0)
	_lines.append([speaker, text, dur])


func talking() -> bool:
	return not _lines.is_empty()


func clear_lines() -> void:
	_lines.clear()
	_line_t = 0.0


func _ready() -> void:
	layer = 1
	_place = _label(24, 20, 30)
	_road = _label(24, 58, 20)
	_info = _label(24, 92, 16)
	_place.text = ""
	_debug = _label(24, 130, 14)
	_debug.modulate = Color(0.8, 1.0, 0.8)
	_debug.visible = false
	_speed = _label(0, 0, 34)
	_corner(_speed, -300, -96, -24, -50)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gear = _label(0, 0, 16)
	_corner(_gear, -300, -50, -24, -24)
	_gear.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_radio = _label(0, 0, 18)
	_corner(_radio, -460, -170, -24, -144)
	_radio.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_radio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rpm_bar = ProgressBar.new()
	_rpm_bar.show_percentage = false
	_rpm_bar.max_value = 1.0
	_corner(_rpm_bar, -300, -18, -24, -10)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.95, 0.75, 0.25)
	_rpm_bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	_rpm_bar.add_theme_stylebox_override("background", bg)
	add_child(_rpm_bar)
	_font = ThemeDB.fallback_font
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	minimap = Minimap.new()
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.offset_left = -250
	minimap.offset_top = 16
	minimap.offset_right = -16
	minimap.offset_bottom = 250
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(minimap)
	_clock = _label(24, 130, 24)
	_clock.visible = false
	_credit = _label(0, 0, 13)
	_credit.anchor_top = 1.0
	_credit.anchor_bottom = 1.0
	_credit.offset_left = 12
	_credit.offset_top = -26
	_credit.modulate = Color(1, 1, 1, 0.7)
	_credit.visible = false


func _corner(c: Control, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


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



func set_radio_text(text: String) -> void:
	if text != _radio.text:
		_radio_t = FLASH_TIME
	_radio.text = text


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action("toggle_debug") and event.is_action_pressed("toggle_debug"):
		_debug_on = not _debug_on
		_debug.visible = _debug_on
	elif event.is_action_pressed("toggle_map"):
		set_big_map(not minimap.big)


func set_big_map(on: bool) -> void:
	minimap.big = on
	if on:
		minimap.anchor_left = 0.0
		minimap.anchor_right = 1.0
		minimap.anchor_bottom = 1.0
		minimap.offset_left = 0
		minimap.offset_top = 0
		minimap.offset_right = 0
		minimap.offset_bottom = 0
	else:
		minimap.anchor_left = 1.0
		minimap.anchor_right = 1.0
		minimap.anchor_bottom = 0.0
		minimap.offset_left = -250
		minimap.offset_top = 16
		minimap.offset_right = -16
		minimap.offset_bottom = 250


func _process(delta: float) -> void:
	var t0 := Prof.t()
	_hud_step(delta)
	Prof.add(&"hud", t0)


func _hud_step(delta: float) -> void:
	if player == null:
		return
	_big_t = maxf(0.0, _big_t - delta)
	_star_blink += delta
	for t in _toasts:
		t[1] = float(t[1]) - delta
	while not _toasts.is_empty() and float(_toasts[0][1]) <= 0.0:
		_toasts.pop_front()
	if not _lines.is_empty():
		_line_t += delta
		if _line_t >= float(_lines[0][2]):
			_lines.pop_front()
			_line_t = 0.0
	if mission_time > 0.0:
		mission_time = maxf(0.0, mission_time - delta)
	_overlay.queue_redraw()
	_place_t = maxf(0.0, _place_t - delta)
	_road_t = maxf(0.0, _road_t - delta)
	_radio_t = maxf(0.0, _radio_t - delta)
	_info_t = maxf(0.0, _info_t - delta)
	_money_t = maxf(0.0, _money_t - delta)
	if player.money != _money_seen:
		if _money_seen >= 0:
			_money_t = FLASH_TIME
		_money_seen = player.money
	_fade(_place, _place_t)
	_fade(_road, _road_t)
	_fade(_radio, _radio_t)
	_clock.visible = atmosphere != null and (minimap.big or player.phone_input_locked or mission_time >= 0.0)
	if _clock.visible:
		_clock.text = atmosphere.clock_text()
	_credit.visible = minimap.big
	var v := player.vehicle
	_rpm_bar.visible = v != null
	if v is Aircraft:
		var ac := v as Aircraft
		_speed.text = "%d km/h" % int(round(ac.airspeed * 3.6))
		_gear.text = ac.gear_label()
		_rpm_bar.value = clampf(ac.lever, 0.0, 1.0)
	elif v:
		_speed.text = "%d km/h" % int(round(absf(v.speed()) * 3.6))
		_gear.text = v.gear_label()
		_rpm_bar.value = clampf(v.rpm / v.redline, 0.0, 1.0)
	else:
		_speed.text = ""
		_gear.text = ""
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.3
	if streamer:
		var here := String(streamer.nearest_place(player.global_position).get("name", ""))
		if here != _place.text:
			_place.text = here
			_place_t = FLASH_TIME
		var rd := streamer.nearest_road(player.global_position, 25.0)
		var road_name := String(rd.get("edge", {}).get("name", "")) if not rd.is_empty() else ""
		if not road_name.is_empty() and road_name != _road.text:
			_road.text = road_name
			_road_t = FLASH_TIME
	var lines := []
	if player.riding and bus_driver and player.riding == bus_driver.vehicle:
		var stop := bus_driver.next_stop_name()
		if stop != _stop_seen:
			_stop_seen = stop
			_info_t = FLASH_TIME
		if _info_t > 0.0:
			lines.append("Next: %s" % stop)
		if player.can_alight():
			lines.append("[G] Get off")
	elif player.vehicle == null and player.boardable_bus() != null:
		lines.append("[G] Board bus")
	_info.text = "\n".join(lines)
	if _debug_on:
		var p := player.global_position
		var dl := ["pos %.1f, %.1f   fps %d" % [p.x, p.z, Engine.get_frames_per_second()]]
		var t_proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var t_phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_worst_proc = maxf(_worst_proc * 0.995, t_proc)
		_worst_phys = maxf(_worst_phys * 0.995, t_phys)
		dl.append("process %.1f ms (peak %.1f)   physics %.1f ms (peak %.1f)" % [t_proc, _worst_proc, t_phys, _worst_phys])
		dl.append("vehicles %d  nodes %d  draw calls %d" % [get_tree().get_nodes_in_group("vehicles").size(),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
		if camera:
			dl.append("zoom %.2f" % camera.zoom)
		if traffic:
			dl.append("traffic %d  signals %d" % [traffic.cars.size(), traffic.net.signals.size()])
		var peds := get_tree().get_nodes_in_group("pedestrians").size()
		dl.append("pedestrians %d" % peds)
		if PerfTracker.inst:
			dl.append("perf log %s   F4 marker (%d)" % [PerfTracker.inst.dir, PerfTracker.inst.marks])
		if v:
			dl.append("surface %s  grip %.2f  slide %.2f  steer %.2f" % [v.surface_name, v.surface_grip, v.sliding, v.steer])
			dl.append("gear %s  rpm %d  throttle %.2f  brake %.2f" % [v.gear_label(), int(v.rpm), v.throttle, v.brake])
		_debug.text = "\n".join(dl)


func _fade(label: Label, left: float) -> void:
	label.visible = left > 0.0
	label.modulate.a = clampf(left / FADE_TIME, 0.0, 1.0)


func _draw_overlay() -> void:
	var c := _overlay
	var vp := c.get_size()
	if player.hurt_t > 0.0:
		var a := player.hurt_t / 0.35 * 0.35
		c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.7, 0.0, 0.0, a * 0.5))
	_draw_world_labels(vp)
	_ny = NOTE_TOP
	var x := 24.0
	var y := vp.y - 40.0
	if player.rifle_selected():
		_draw_shells(Vector2(x, y))
		y -= 46.0
	if _money_t > 0.0:
		_text(Vector2(x, y + 4.0), "%s zł" % _thousands(player.money), 24, Color(0.55, 1.0, 0.55, clampf(_money_t / FADE_TIME, 0.0, 1.0)))
		y -= 30.0
	if player.stamina < 100.0:
		_bar(Vector2(x, y), 200.0, 4.0, player.stamina / 100.0, Color(0.9, 0.85, 0.4))
		y -= 10.0
	if player.armor > 0.0 and player.armor < 100.0:
		_bar(Vector2(x, y - 2.0), 220.0, 7.0, player.armor / 100.0, Color(0.3, 0.5, 1.0))
		y -= 13.0
	if player.hp < player.max_hp:
		_bar(Vector2(x, y - 6.0), 240.0, 11.0, player.hp / player.max_hp, Color(0.85, 0.15, 0.12))
		y -= 18.0
	_draw_stars(vp)
	_draw_vehicle_bars(vp)
	_draw_work()
	_draw_mission(vp)
	_draw_notices(vp)
	if phone_unread > 0:
		_text(Vector2(x, y - 12.0), "[P] Messages", 16, Color(0.55, 0.9, 1.0))
	for t in _toasts:
		var a2 := clampf(float(t[1]) / 0.5, 0.0, 1.0)
		_note(String(t[0]), 20, Color(1, 1, 0.9, a2))
	if _big_t > 0.0:
		var a3 := clampf(_big_t / 0.6, 0.0, 1.0)
		_note(_big, 34, Color(_big_col, a3))
		_note(_big_sub, 18, Color(1, 1, 1, a3))
	if not player.dead and not player.phone_input_locked and player.rifle_selected() and player.aiming:
		var mp := c.get_local_mouse_position()
		var col2 := Color(1, 1, 1, 0.35 + 0.5 * player.gun_aim)
		var gap := 5.0 + player.bloom * 11.0 + (1.0 - player.gun_aim) * 8.0 - player.focus * 3.0
		for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			c.draw_line(mp + side * gap, mp + side * (gap + 8.0), Color(0, 0, 0, col2.a), 3.5)
			c.draw_line(mp + side * gap, mp + side * (gap + 8.0), col2, 1.5)


func _draw_shells(at: Vector2) -> void:
	var inv := player.inventory
	var size := int(WeaponDefs.get_def(inv.current)["mag"])
	for i in size:
		var base := at + Vector2(i * 17.0, -6.0)
		var full := i < inv.mag[inv.current]
		var loading := i == inv.mag[inv.current] and inv.reload_t > 0.0
		_overlay.draw_rect(Rect2(base + Vector2(-1.5, -24.0), Vector2(13.0, 31.0)), Color(0, 0, 0, 0.6))
		if full or loading:
			var k := 1.0 if full else inv.reload_progress()
			_overlay.draw_rect(Rect2(base + Vector2(0.0, 5.0 - 19.0 * k), Vector2(10.0, 19.0 * k)), Color(0.86, 0.66, 0.29, 1.0 if full else 0.6))
		if full:
			_overlay.draw_colored_polygon(PackedVector2Array([base + Vector2(1.0, -14.0), base + Vector2(3.0, -20.0),
				base + Vector2(5.0, -22.0), base + Vector2(7.0, -20.0), base + Vector2(9.0, -14.0)]), Color(0.72, 0.74, 0.78))
	_text(at + Vector2(size * 17.0 + 8.0, 1.0), str(inv.ammo[inv.current]), 22, Color(1, 1, 1))


func _draw_world_labels(vp: Vector2) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	var cp := camera.global_position
	var tan_h := tan(deg_to_rad(camera.fov) * 0.5)
	var screen := Rect2(Vector2(-80, -40), vp + Vector2(160, 80))
	for n in get_tree().get_nodes_in_group("world_labels"):
		var lb := n as Label3D
		if lb == null or lb.text.is_empty() or not lb.is_visible_in_tree():
			continue
		var wp := lb.global_position
		var depth := (cp - wp).dot(camera.global_basis.z)
		if depth <= 0.5:
			continue
		var sp := camera.unproject_position(wp)
		if not screen.has_point(sp):
			continue
		var m_per_px := 2.0 * depth * tan_h / vp.y
		var size := clampi(roundi(lb.font_size * lb.pixel_size / m_per_px), 15, 40)
		var col := lb.modulate
		var lines := lb.text.split(char(10))
		var y := sp.y - (lines.size() - 1) * size * 0.5 + size * 0.35
		for l in lines:
			_text_center(Vector2(sp.x, y), l, size, col)
			y += size


func _draw_work() -> void:
	if work < 0.0 or camera == null or not is_instance_valid(camera):
		return
	var at := camera.unproject_position(player.global_position + Vector3(0, 2.3, 0))
	_bar(at - Vector2(30, 0), 60.0, 5.0, work, Color(0.9, 0.85, 0.4))


func _draw_vehicle_bars(vp: Vector2) -> void:
	var v := player.vehicle
	if v == null:
		return
	var x := vp.x - 300.0
	var y := vp.y - 132.0
	if v is Aircraft:
		_draw_flight(vp, v as Aircraft)
	if v.uses_fuel:
		_text(Vector2(x, y + 9), "FUEL", 12, Color(1, 1, 1, 0.8))
		var fr := v.fuel_ratio()
		var fcol := Color(0.95, 0.6, 0.15) if fr > 0.15 else (Color(1.0, 0.2, 0.15) if fmod(_star_blink, 0.6) < 0.3 else Color(0.5, 0.1, 0.1))
		_bar(Vector2(x + 44, y), 232.0, 9.0, fr, fcol)
	var hr := v.health_ratio()
	_bar(Vector2(x + 44, y + 16), 232.0, 9.0, hr, Color(0.35, 0.8, 0.35).lerp(Color(0.9, 0.2, 0.1), 1.0 - hr))
	if v.systems:
		var warn := v.systems.warnings()
		if not warn.is_empty():
			_text(Vector2(x, y + 41), warn, 11, Color(1.0, 0.55, 0.3, 0.9))
	if v.uses_fuel and v.fuel <= 0.0:
		_text(Vector2(x, y - 14), "Out of fuel", 20, Color(1.0, 0.5, 0.3))
	elif v.systems and not v.systems.alive():
		_text(Vector2(x, y - 14), "Engine destroyed", 20, Color(1.0, 0.5, 0.3))
	elif v.systems and v.systems.hp[CarSystems.GEARBOX] <= 0.0:
		_text(Vector2(x, y - 14), "Gearbox destroyed", 20, Color(1.0, 0.5, 0.3))


func _horizon_poly(radius: float, off: float, bank: float, centre: Vector2) -> PackedVector2Array:
	var n := 48
	var out := PackedVector2Array()
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var p0 := Vector2(cos(a0), sin(a0)) * radius
		var p1 := Vector2(cos(a1), sin(a1)) * radius
		var in0 := p0.y >= off
		var in1 := p1.y >= off
		if in0:
			out.append(centre + p0.rotated(-bank))
		if in0 != in1:
			var t := (off - p0.y) / (p1.y - p0.y)
			out.append(centre + p0.lerp(p1, t).rotated(-bank))
	return out


func _draw_flight(vp: Vector2, ac: Aircraft) -> void:
	var c := Vector2(vp.x - 168.0, vp.y - 292.0)
	var r := 56.0
	_overlay.draw_circle(c, r + 3.0, Color(0, 0, 0, 0.7))
	_overlay.draw_circle(c, r, Color(0.35, 0.58, 0.86))
	var pitch_deg := rad_to_deg(ac.flight.pitch)
	var off := clampf(pitch_deg * (r / 40.0), -r * 1.2, r * 1.2)
	var poly := _horizon_poly(r, off, ac.flight.bank, c)
	if poly.size() >= 3:
		_overlay.draw_colored_polygon(poly, Color(0.45, 0.33, 0.2))
	var h0 := c + Vector2(-r, off).rotated(-ac.flight.bank)
	var h1 := c + Vector2(r, off).rotated(-ac.flight.bank)
	if absf(off) < r:
		_overlay.draw_line(h0.lerp(h1, 0.02), h0.lerp(h1, 0.98), Color(1, 1, 1, 0.9), 2.0)
	_overlay.draw_arc(c, r, 0.0, TAU, 40, Color(1, 1, 1, 0.8), 2.0)
	_overlay.draw_line(c + Vector2(-22, 0), c + Vector2(-8, 0), Color(1.0, 0.85, 0.2), 3.0)
	_overlay.draw_line(c + Vector2(8, 0), c + Vector2(22, 0), Color(1.0, 0.85, 0.2), 3.0)
	_overlay.draw_circle(c, 2.5, Color(1.0, 0.85, 0.2))
	var tx := vp.x - 300.0
	var ty := vp.y - 224.0
	_text(Vector2(tx, ty + 17.0), "ALT %d m" % roundi(maxf(ac.altitude, 0.0)), 14, Color(1, 1, 1, 0.9))
	_text(Vector2(tx, ty + 34.0), "CLIMB %+.1f m/s" % ac.climb, 14, Color(1, 1, 1, 0.9))
	_overlay.draw_rect(Rect2(vp.x - 292.0, vp.y - 278.0, 12.0, 70.0), Color(0, 0, 0, 0.6))
	_overlay.draw_rect(Rect2(vp.x - 292.0, vp.y - 208.0 - 70.0 * ac.lever, 12.0, 70.0 * ac.lever), Color(0.95, 0.75, 0.2))
	if ac.stall_warn and fmod(_star_blink, 0.4) < 0.24:
		_text(Vector2(tx, ty - 22.0), "STALL", 22, Color(1.0, 0.3, 0.2))
	if ac.flight.is_grounded() and ac.ground_speed() < 1.0 and ac.lever < 0.02:
		_text(Vector2(tx, ty - 44.0), "[W] Throttle", 12, Color(1, 1, 0.85, 0.8))


func _note(t: String, size: int, col: Color) -> void:
	if t.is_empty():
		return
	_text(Vector2(24.0, _ny + float(size)), t, size, col)
	_ny += float(size) + 8.0


func _draw_notices(_vp: Vector2) -> void:
	_note(prompt, 22, Color(1.0, 1.0, 0.85))
	_note(hint, 20, Color(0.8, 1.0, 1.0))
	_note(objective, 20, Color(1.0, 0.92, 0.6))
	if mission_time >= 0.0:
		var s := int(ceil(mission_time))
		_note("%d:%02d" % [s / 60, s % 60], 26, Color(1, 1, 1) if mission_time > 15.0 else Color(1.0, 0.35, 0.3))
	_note(job_status, 20, Color(0.55, 0.9, 1.0))


func _draw_mission(vp: Vector2) -> void:
	if _lines.is_empty():
		return
	var ln: Array = _lines[0]
	var a := clampf(minf(_line_t / 0.2, (float(ln[2]) - _line_t) / 0.3), 0.0, 1.0)
	var spk := String(ln[0])
	var txt := String(ln[1])
	var w := minf(vp.x * 0.7, 900.0)
	var rows := _wrap(txt, 22, w - 40.0)
	var h := 44.0 + rows.size() * 28.0
	var top := vp.y - 190.0 - h
	_overlay.draw_rect(Rect2(vp.x * 0.5 - w * 0.5, top, w, h), Color(0, 0, 0, 0.6 * a))
	if not spk.is_empty():
		_text(Vector2(vp.x * 0.5 - w * 0.5 + 20, top + 28), spk, 18, Color(1.0, 0.8, 0.35, a))
	var ly := top + 56.0
	for l in rows:
		_text(Vector2(vp.x * 0.5 - w * 0.5 + 20, ly), l, 22, Color(1, 1, 1, a))
		ly += 28.0


func _wrap(t: String, size: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for word in t.split(" "):
		var test := word if cur.is_empty() else cur + " " + word
		if not cur.is_empty() and _font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			out.append(cur)
			cur = word
		else:
			cur = test
	if not cur.is_empty():
		out.append(cur)
	return out


func _draw_stars(vp: Vector2) -> void:
	if Wanted.inst == null:
		return
	var n := Wanted.inst.stars()
	if n == 0:
		return
	var cx := vp.x * 0.5 - 2.0 * 34.0
	var blink := not Wanted.inst.seen and n > 0 and fmod(_star_blink, 0.8) < 0.4
	for i in 5:
		var on := i < n
		var col := Color(1.0, 0.85, 0.2) if on else Color(0.2, 0.2, 0.2, 0.55)
		if on and blink:
			col = Color(0.6, 0.5, 0.15)
		_star(Vector2(cx + i * 34.0, 34.0), 14.0, col)


func _star(p: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + k * PI / 5.0
		var rr := r if k % 2 == 0 else r * 0.45
		pts.append(p + Vector2(cos(a), sin(a)) * rr)
	var outline := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + k * PI / 5.0
		var rr := (r + 2.5) if k % 2 == 0 else (r + 2.5) * 0.45
		outline.append(p + Vector2(cos(a), sin(a)) * rr)
	_overlay.draw_colored_polygon(outline, Color(0, 0, 0, 0.8))
	_overlay.draw_colored_polygon(pts, col)


func _bar(p: Vector2, w: float, h: float, k: float, col: Color) -> void:
	_overlay.draw_rect(Rect2(p, Vector2(w, h)), Color(0, 0, 0, 0.6))
	_overlay.draw_rect(Rect2(p, Vector2(w * clampf(k, 0.0, 1.0), h)), col)


func _text(p: Vector2, t: String, size: int, col: Color) -> void:
	_overlay.draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.8 * col.a))
	_overlay.draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _text_center(p: Vector2, t: String, size: int, col: Color) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(p - Vector2(w * 0.5, 0), t, size, col)


func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
