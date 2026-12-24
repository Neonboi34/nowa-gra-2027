class_name MapEditor
extends Node3D

const REGION_DIR := "res://data/worlds/normal/podlasie_south"
const HISTORY_CAP := 100

var streamer: WorldStreamer
var edits: MapEdits
var cam: TopDownCamera
var cursor: Node3D
var ui: EditorUi
var draw: EditorDraw
var tools: EditorTools
var atmosphere: Atmosphere
var hover := Vector2.ZERO
var preview: Array = []
var dirty := false
var show_graph := true

var _undo: Array = []
var _redo: Array = []
var _pending: Dictionary = {}
var _focus_timer := 0.0
var _msg := ""
var _msg_t := 0.0
var _panning := false


func _ready() -> void:
	InputSetup.ensure()
	Settings.load_all()
	atmosphere = Atmosphere.new()
	atmosphere.name = "Atmosphere"
	atmosphere.start_hour = 12.0
	atmosphere.day_minutes = 1000000.0
	add_child(atmosphere)
	streamer = WorldStreamer.new()
	streamer.name = "World"
	streamer.load_radius = 650.0
	streamer.unload_radius = 900.0
	streamer.keep_src = true
	add_child(streamer)
	if not streamer.load_region(REGION_DIR):
		return
	edits = streamer.edits
	var sp: Array = streamer.region["spawn"]
	cursor = Node3D.new()
	cursor.name = "Cursor"
	add_child(cursor)
	cursor.global_position = Terrain.at(Vector3(sp[0], 0, sp[1]))
	cam = TopDownCamera.new()
	cam.iso_yaw = 0.0
	cam.target = cursor
	cam.zoom_max = 8.0
	cam.zoom_min = 0.3
	cam.follow_sharpness = 30.0
	add_child(cam)
	cam.far = 3000.0
	cam.snap()
	var pixel := PixelFilter.new()
	pixel.name = "PixelFilter"
	pixel.camera = cam
	add_child(pixel)
	var outline := OutlinePass.new()
	outline.name = "Outline"
	outline.pixel = pixel
	cam.add_child(outline)
	atmosphere.camera = cam
	draw = EditorDraw.new()
	draw.name = "Draw"
	add_child(draw)
	ui = EditorUi.new()
	ui.name = "Ui"
	add_child(ui)
	tools = EditorTools.new(self)
	ui.tool_selected.connect(tools.set_tool)
	ui.save_pressed.connect(save)
	ui.undo_pressed.connect(undo)
	ui.redo_pressed.connect(redo)
	ui.play_pressed.connect(play)
	ui.graph_toggled.connect(func(on: bool) -> void: show_graph = on)
	ui.prop_changed.connect(tools.on_prop_changed)
	tools.set_tool(EditorTools.Tool.SELECT)
	ui.set_history(false, false)
	streamer.update_focus(cursor.global_position)


func cam_height() -> float:
	return cam.global_position.y - cursor.global_position.y


func base_edge(key: String) -> Dictionary:
	for e in streamer.roads_base["edges"]:
		if MapEdits.edge_key(e["pts"]) == key:
			return e
	return {}


func say(text: String) -> void:
	_msg = text
	_msg_t = 6.0


func edit_begin() -> void:
	if _pending.is_empty():
		_pending = {"snap": edits.snapshot(), "touched": {}}


func touch(keys: Array) -> void:
	if _pending.is_empty():
		return
	for k in keys:
		_pending["touched"][k] = true


func touch_points(points: Array, grow: float) -> void:
	touch(MapEdits.chunks_for_points(points, grow))


func edit_end(roads_changed: bool) -> void:
	if _pending.is_empty():
		return
	_undo.append(_pending)
	if _undo.size() > HISTORY_CAP:
		_undo.pop_front()
	_redo.clear()
	var keys: Array = (_pending["touched"] as Dictionary).keys()
	_pending = {}
	dirty = true
	_apply(roads_changed, keys)
	ui.set_history(true, false)


func edit_cancel() -> void:
	if _pending.is_empty():
		return
	edits.restore(_pending["snap"])
	var keys: Array = (_pending["touched"] as Dictionary).keys()
	_pending = {}
	preview = []
	_apply(true, keys)


func _apply(roads_changed: bool, keys: Array) -> void:
	if roads_changed:
		streamer.reload_edits()
	streamer.rebuild_chunks(keys)


func undo() -> void:
	if _undo.is_empty() or not _pending.is_empty():
		return
	var e: Dictionary = _undo.pop_back()
	_redo.append({"snap": edits.snapshot(), "touched": e["touched"]})
	edits.restore(e["snap"])
	_after_history(e)


func redo() -> void:
	if _redo.is_empty() or not _pending.is_empty():
		return
	var e: Dictionary = _redo.pop_back()
	_undo.append({"snap": edits.snapshot(), "touched": e["touched"]})
	edits.restore(e["snap"])
	_after_history(e)


func _after_history(e: Dictionary) -> void:
	dirty = true
	tools.sel = {}
	tools.pts.clear()
	tools.refresh_panel()
	_apply(true, (e["touched"] as Dictionary).keys())
	ui.set_history(not _undo.is_empty(), not _redo.is_empty())


func save() -> void:
	if edits.save():
		dirty = false
		say("Saved to " + edits.last_path)
	else:
		say("Saving failed: " + edits.save_path())


func play() -> void:
	if dirty:
		save()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func pick_world(m: Vector2) -> Vector3:
	var o := cam.project_ray_origin(m)
	var dv := cam.project_ray_normal(m)
	if not Terrain.loaded():
		var t := -o.y / dv.y if absf(dv.y) > 0.0001 else 0.0
		return o + dv * t
	var lo := 0.0
	var step := 8.0
	var t := 0.0
	for i in 800:
		t += step
		var p := o + dv * t
		if p.y <= Terrain.height(p.x, p.z):
			var hi := t
			lo = t - step
			for j in 14:
				var mid := (lo + hi) * 0.5
				var q := o + dv * mid
				if q.y <= Terrain.height(q.x, q.z):
					hi = mid
				else:
					lo = mid
			return o + dv * hi
	return o + dv * t


func _process(delta: float) -> void:
	if cam == null:
		return
	atmosphere.raining = false
	var ctrl := Input.is_key_pressed(KEY_CTRL)
	if not ctrl:
		var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var speed := cam_height() * 1.1 * (3.0 if Input.is_action_pressed("run") else 1.0)
		cursor.global_position += Vector3(v.x, 0.0, v.y) * speed * delta
	_clamp_cursor()
	_focus_timer -= delta
	if _focus_timer <= 0.0:
		_focus_timer = 0.25
		streamer.update_focus(cursor.global_position)
	var mp := get_viewport().get_mouse_position()
	var hit := pick_world(mp)
	hover = Vector2(hit.x, hit.z)
	if _msg_t > 0.0:
		_msg_t -= delta
	_draw_all()
	var txt := "%s    X %.1f  Z %.1f" % [tools.hint(), hover.x, hover.y]
	if dirty:
		txt += "    [modified]"
	if _msg_t > 0.0:
		txt += "    " + _msg
	ui.status.text = txt


func _clamp_cursor() -> void:
	var b := streamer.bounds.grow(200.0)
	var p := cursor.global_position
	p.x = clampf(p.x, b.position.x, b.end.x)
	p.z = clampf(p.z, b.position.y, b.end.y)
	p.y = Terrain.height(p.x, p.z)
	cursor.global_position = p


func _input(event: InputEvent) -> void:
	if cam == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if ui.is_over_ui(mb.position):
				return
			var ph := pick_world(mb.position)
			hover = Vector2(ph.x, ph.z)
			if mb.button_index == MOUSE_BUTTON_MIDDLE:
				_panning = true
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if mb.alt_pressed and tools.tool == EditorTools.Tool.OBJECT:
					tools.rotate_object(1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
					get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				tools.on_press(mb.button_index, hover)
		else:
			if mb.button_index == MOUSE_BUTTON_MIDDLE:
				_panning = false
			tools.on_release(mb.button_index)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var mh := pick_world(mm.position)
		hover = Vector2(mh.x, mh.z)
		if _panning:
			var mpp := 2.0 * cam_height() * tan(deg_to_rad(cam.fov) * 0.5) / get_viewport().get_visible_rect().size.y
			cursor.global_position += Vector3(-mm.relative.x, 0.0, -mm.relative.y) * mpp
			cam.global_position.x = cursor.global_position.x
			cam.global_position.z = cursor.global_position.z
		tools.on_motion(hover)


func _unhandled_input(event: InputEvent) -> void:
	if cam == null or not event is InputEventKey:
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if k.ctrl_pressed:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y:
				redo()
			KEY_S:
				save()
		return
	if k.keycode >= KEY_1 and k.keycode <= KEY_6:
		tools.set_tool(k.keycode - KEY_1)
		return
	tools.on_key(k)


func _draw_all() -> void:
	draw.unit = clampf(cam_height() * 0.006, 0.4, 3.0)
	draw.begin()
	var here := Vector2(cursor.global_position.x, cursor.global_position.z)
	if show_graph:
		_draw_graph(here)
	for b in edits.items("buildings"):
		draw.polyline(MapEdits._pack(b["ring"]), Color(0.4, 0.9, 0.4, 0.8), true)
	for p in edits.items("props"):
		draw.circle(Vector2(float(p["x"]), float(p["z"])), 0.8 + draw.unit * 0.5, Color(0.4, 0.9, 0.4, 0.8), 10)
	for m in edits.items("markers"):
		var col := Color(0.2, 1.0, 0.3) if m["type"] == "player_spawn" else Color(1.0, 0.3, 0.9)
		draw.pin(Vector2(float(m["x"]), float(m["z"])), col)
	tools.draw(draw)
	draw.finish()


func _draw_graph(here: Vector2) -> void:
	var radius := clampf(cam_height() * 1.0, 60.0, 450.0)
	var nodes: Array = streamer.roads["nodes"]
	var edges: Array = streamer.roads["edges"]
	var seen := {}
	var count := 0
	for ei in streamer.edges_near(here, radius):
		var e: Dictionary = edges[ei]
		var ov: bool = e.get("ov", false)
		var col := Color(1.0, 0.6, 0.15, 0.95) if ov else Color(0.25, 0.8, 1.0, 0.8)
		draw.polyline(MapEdits._pack(e["pts"]), col)
		for end in ["a", "b"]:
			var ni := int(e[end])
			if not seen.has(ni):
				seen[ni] = true
				draw.cross(MapEdits.v2(nodes[ni]), draw.unit * 0.8, col)
		count += 1
		if count > 2500:
			break
