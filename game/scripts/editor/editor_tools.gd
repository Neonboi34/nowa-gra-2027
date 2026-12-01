class_name EditorTools
extends RefCounted

enum Tool { SELECT, ROAD, BUILDING, OBJECT, MARKER, DELETE }

const ROAD_CLASSES := ["residential", "tertiary", "secondary", "primary", "unclassified", "trunk", "motorway"]
const ROAD_WIDTH := {"residential": 7.0, "tertiary": 8.0, "secondary": 9.0, "primary": 10.0, "unclassified": 6.0, "trunk": 12.0, "motorway": 20.0}
const BUILDING_KINDS := ["house", "farm", "barn", "kamienica", "blok", "shop", "hall", "industrial", "residential"]
const OBJECT_KINDS := ["bench", "street_lamp", "park_lamp", "bush", "flower_bed", "bin", "litter", "rock", "tuft", "wildflowers", "tree", "tree_alt",
	"grave", "gate", "fence", "wall", "grass", "trash_bag", "container", "hydrant", "shrine", "carpet_beater", "playground",
	"hay_bale", "woodpile", "power_pole", "sign", "pallet"]
const MARKER_TYPES := ["marker", "player_spawn"]
const HINTS := [
	"Select: LMB pick / drag, Del delete, Esc deselect. Drag road vertices to reshape.",
	"Road: LMB add point (Ctrl = no snap), RMB / Enter finish, Backspace remove last, Esc cancel.",
	"Building: LMB add corner, click first corner / RMB / Enter close, Backspace remove last, Esc cancel.",
	"Object: LMB place, Q / E or Alt+wheel rotate.",
	"Marker: LMB place (player spawn is unique).",
	"Delete: LMB delete the item under the cursor.",
]
const COL_ROAD := Color(1.0, 0.9, 0.2)
const COL_SEL := Color(1.0, 1.0, 0.3)
const COL_NEW := Color(0.3, 1.0, 0.5)
const COL_SNAP := Color(1.0, 0.4, 0.9)

var ed: MapEditor
var tool: int = Tool.SELECT
var road := {"cls": "residential", "w": 7.0, "ow": false, "name": ""}
var bld := {"k": "house", "h": 9.0}
var obj := {"kind": "bench", "yaw": 0.0, "s": 1.0}
var mark := {"type": "marker", "name": ""}
var pts: Array[Vector2] = []
var snap := {}
var sel := {}
var drag := {}


func _init(editor: MapEditor) -> void:
	ed = editor


func hint() -> String:
	return HINTS[tool]


func set_tool(t: int) -> void:
	tool = t
	pts.clear()
	snap = {}
	sel = {}
	drag = {}
	ed.ui.set_active_tool(t)
	refresh_panel()


func cancel() -> void:
	if not drag.is_empty() and drag.get("started", false):
		ed.edit_cancel()
	drag = {}
	pts.clear()
	sel = {}
	refresh_panel()


func pick_radius() -> float:
	return clampf(ed.cam_height() * 0.02, 1.5, 6.0)


func refresh_panel() -> void:
	match tool:
		Tool.ROAD:
			ed.ui.set_props("Road", [
				_opt("cls", "Class", ROAD_CLASSES, road["cls"]),
				_spin("w", "Width (m)", 3.0, 30.0, 0.5, road["w"]),
				_chk("ow", "One-way", road["ow"]),
				_txt("name", "Name", road["name"]),
			])
		Tool.BUILDING:
			ed.ui.set_props("Building", [
				_opt("k", "Kind", BUILDING_KINDS, bld["k"]),
				_spin("h", "Height (m)", 3.0, 80.0, 0.5, bld["h"]),
				_lbl(_floors_text(float(bld["h"])), "floors"),
			])
		Tool.OBJECT:
			ed.ui.set_props("Object", [
				_opt("kind", "Kind", OBJECT_KINDS, obj["kind"]),
				_spin("yaw", "Yaw (deg)", -180.0, 180.0, 5.0, rad_to_deg(float(obj["yaw"]))),
				_spin("s", "Scale", 0.3, 6.0, 0.1, obj["s"]),
			])
		Tool.MARKER:
			ed.ui.set_props("Marker", [
				_opt("type", "Type", MARKER_TYPES, mark["type"]),
				_txt("name", "Name", mark["name"]),
			])
		Tool.DELETE:
			ed.ui.set_props("Delete", [_lbl("Click an item to delete it.\nOSM items are hidden by the overlay, not removed from the source data.")])
		_:
			_show_selection()


func _opt(key: String, label: String, options: Array, value: Variant) -> Dictionary:
	return {"key": key, "label": label, "type": "option", "options": options, "value": value}


func _spin(key: String, label: String, lo: float, hi: float, step: float, value: float) -> Dictionary:
	return {"key": key, "label": label, "type": "spin", "min": lo, "max": hi, "step": step, "value": value}


func _chk(key: String, label: String, value: bool) -> Dictionary:
	return {"key": key, "label": label, "type": "check", "value": value}


func _txt(key: String, label: String, value: String) -> Dictionary:
	return {"key": key, "label": label, "type": "text", "value": value}


func _lbl(text: String, key := "") -> Dictionary:
	return {"key": key, "label": text, "type": "label"}


func _floors_text(h: float) -> String:
	return "Floors: %d" % maxi(1, roundi(h / 3.0))


func _selection_info() -> Dictionary:
	match sel["kind"]:
		"road":
			return road_info()
		"building":
			return building_info()
		"prop":
			return prop_info()
		"marker":
			return ed.edits.find("markers", sel["id"])
	return {"node": true}


func _show_selection() -> void:
	if sel.is_empty():
		ed.ui.set_props("Select", [_lbl("Nothing selected.\nOSM items become editable overlay copies when changed.")])
		return
	if _selection_info().is_empty():
		sel = {}
		_show_selection()
		return
	var src := "overlay" if sel["ov"] else "OSM"
	match sel["kind"]:
		"road":
			var r := road_info()
			ed.ui.set_props("Road (%s)" % src, [
				_opt("cls", "Class", ROAD_CLASSES, r["cls"]) if ROAD_CLASSES.has(r["cls"]) else _lbl("Class: %s" % r["cls"]),
				_spin("w", "Width (m)", 3.0, 30.0, 0.5, float(r["w"])),
				_chk("ow", "One-way", int(r.get("ow", 0)) != 0),
				_txt("name", "Name", String(r.get("name", ""))),
			])
		"building":
			var b := building_info()
			ed.ui.set_props("Building (%s)" % src, [
				_opt("k", "Kind", BUILDING_KINDS, b["k"]) if BUILDING_KINDS.has(b["k"]) else _lbl("Kind: %s" % b["k"]),
				_spin("h", "Height (m)", 3.0, 80.0, 0.5, float(b["h"])),
				_lbl(_floors_text(float(b["h"])), "floors"),
			])
		"prop":
			var p := prop_info()
			ed.ui.set_props("Object (%s)" % src, [
				_opt("kind", "Kind", OBJECT_KINDS, p["kind"]),
				_spin("yaw", "Yaw (deg)", -180.0, 180.0, 5.0, rad_to_deg(float(p["yaw"]))),
				_spin("s", "Scale", 0.3, 6.0, 0.1, float(p["s"])),
			])
		"marker":
			var m := ed.edits.find("markers", sel["id"])
			ed.ui.set_props("Marker", [
				_opt("type", "Type", MARKER_TYPES, m.get("type", "marker")),
				_txt("name", "Name", String(m.get("name", ""))),
			])
		"node":
			ed.ui.set_props("Road node", [_lbl("Node %d\nDrag to move it with all connected roads." % int(sel["node"]))])


func on_prop_changed(key: String, value: Variant) -> void:
	if tool == Tool.SELECT:
		_change_selection(key, value)
		return
	var dict: Dictionary
	match tool:
		Tool.ROAD:
			dict = road
		Tool.BUILDING:
			dict = bld
		Tool.OBJECT:
			dict = obj
		Tool.MARKER:
			dict = mark
		_:
			return
	if key == "yaw":
		value = deg_to_rad(float(value))
	if dict.get(key) == value:
		return
	dict[key] = value
	if tool == Tool.ROAD and key == "cls":
		road["w"] = ROAD_WIDTH[value]
		refresh_panel.call_deferred()
	elif tool == Tool.BUILDING and key == "h":
		ed.ui.set_label("floors", _floors_text(float(value)))


func _change_selection(key: String, value: Variant) -> void:
	if sel.is_empty() or key == "":
		return
	var k: String = sel["kind"]
	if k == "node":
		return
	var cur: Variant = _current_value(key)
	if key == "yaw":
		value = deg_to_rad(float(value))
		if is_equal_approx(float(cur), float(value)):
			return
	elif key == "ow":
		if (int(cur) != 0) == bool(value):
			return
		value = 1 if value else 0
	elif cur == value:
		return
	ed.edit_begin()
	_touch_selection()
	var item := ensure_overlay()
	item[key] = value
	_touch_selection()
	ed.edit_end(k == "road")
	if k == "building" and key == "h":
		ed.ui.set_label("floors", _floors_text(float(value)))


func _current_value(key: String) -> Variant:
	match sel["kind"]:
		"road":
			var r := road_info()
			return r.get(key, "")
		"building":
			return building_info().get(key, "")
		"prop":
			return prop_info().get(key, "")
		"marker":
			return ed.edits.find("markers", sel["id"]).get(key, "")
	return null


func road_info() -> Dictionary:
	if sel["ov"]:
		return ed.edits.find("roads", sel["id"])
	return ed.base_edge(sel["key"])


func building_info() -> Dictionary:
	if sel["ov"]:
		return ed.edits.find("buildings", sel["id"])
	return sel["data"]


func prop_info() -> Dictionary:
	if sel["ov"]:
		return ed.edits.find("props", sel["id"])
	return sel["data"]


func ensure_overlay() -> Dictionary:
	if sel["ov"]:
		var g := _group(sel["kind"])
		return ed.edits.find(g, sel["id"])
	var e := ed.edits
	match sel["kind"]:
		"road":
			var base := ed.base_edge(sel["key"])
			var arr: Array = []
			for p in base["pts"]:
				arr.append([float(p[0]), float(p[1])])
			e.mark_deleted("roads", sel["key"])
			sel["id"] = e.add_road(arr, float(base["w"]), String(base["cls"]), int(base.get("ow", 0)), String(base.get("name", "")))
		"building":
			var b: Dictionary = sel["data"]
			e.mark_deleted("buildings", sel["key"])
			sel["id"] = e.add_building((b["ring"] as Array).duplicate(true), float(b["h"]), String(b["k"]))
		"prop":
			var p: Dictionary = sel["data"]
			e.mark_deleted("props", sel["key"])
			sel["id"] = e.add_prop(float(p["x"]), float(p["z"]), float(p["yaw"]), String(p["kind"]), float(p["s"]))
	sel["ov"] = true
	return e.find(_group(sel["kind"]), sel["id"])


func _group(kind: String) -> String:
	match kind:
		"road":
			return "roads"
		"building":
			return "buildings"
		"prop":
			return "props"
	return "markers"


func _selection_points() -> Array:
	if sel.is_empty():
		return []
	match sel["kind"]:
		"road":
			var r := road_info()
			return r["pts"] if not r.is_empty() else []
		"building":
			var b := building_info()
			return b["ring"] if not b.is_empty() else []
		"prop":
			var p := prop_info()
			return [[p["x"], p["z"]]] if not p.is_empty() else []
	return []


func _touch_selection() -> void:
	var grow := 3.0
	if sel["kind"] == "road":
		grow = 26.0
	ed.touch_points(_selection_points(), grow)


func compute_snap(p: Vector2) -> Dictionary:
	var roads := ed.streamer.roads
	var nodes: Array = roads["nodes"]
	var edges: Array = roads["edges"]
	var best := 4.0
	var found := {}
	for ei in ed.streamer.edges_near(p, 8.0):
		for end in ["a", "b"]:
			var pos := MapEdits.v2(nodes[int(edges[ei][end])])
			var dist := pos.distance_to(p)
			if dist < best:
				best = dist
				found = {"kind": "node", "pos": pos}
	if not found.is_empty():
		return found
	var rd := ed.streamer.nearest_road(Vector3(p.x, 0.0, p.y), 3.0)
	if not rd.is_empty():
		return {"kind": "edge", "pos": rd["point"]}
	return {}


func on_motion(p: Vector2) -> void:
	if tool == Tool.ROAD:
		snap = {} if Input.is_key_pressed(KEY_CTRL) else compute_snap(p)
	if tool == Tool.SELECT and not drag.is_empty():
		_drag_to(p)


func on_press(button: int, p: Vector2) -> void:
	match tool:
		Tool.SELECT:
			if button == MOUSE_BUTTON_LEFT:
				_select_press(p)
			elif button == MOUSE_BUTTON_RIGHT:
				sel = {}
				refresh_panel()
		Tool.ROAD:
			if button == MOUSE_BUTTON_LEFT:
				var q: Vector2 = snap["pos"] if not snap.is_empty() else p
				if pts.is_empty() or pts[pts.size() - 1].distance_to(q) > 0.5:
					pts.append(q)
			elif button == MOUSE_BUTTON_RIGHT:
				finish_road()
		Tool.BUILDING:
			if button == MOUSE_BUTTON_LEFT:
				if pts.size() >= 3 and pts[0].distance_to(p) < pick_radius() * 1.5:
					finish_building()
				elif pts.is_empty() or pts[pts.size() - 1].distance_to(p) > 0.5:
					pts.append(p)
			elif button == MOUSE_BUTTON_RIGHT:
				finish_building()
		Tool.OBJECT:
			if button == MOUSE_BUTTON_LEFT:
				_place_object(p)
		Tool.MARKER:
			if button == MOUSE_BUTTON_LEFT:
				_place_marker(p)
		Tool.DELETE:
			if button == MOUSE_BUTTON_LEFT:
				sel = pick(p, false)
				delete_selected()


func on_release(button: int) -> void:
	if tool != Tool.SELECT or button != MOUSE_BUTTON_LEFT or drag.is_empty():
		return
	if drag.get("started", false):
		var roads_changed: bool = drag["mode"] in ["node", "vertex"]
		_touch_selection_after_drag()
		ed.edit_end(roads_changed)
		if drag["mode"] == "node":
			sel = {}
		refresh_panel()
	drag = {}


func on_key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if tool == Tool.ROAD:
				finish_road()
				return true
			if tool == Tool.BUILDING:
				finish_building()
				return true
		KEY_BACKSPACE:
			if not pts.is_empty():
				pts.remove_at(pts.size() - 1)
				return true
		KEY_ESCAPE:
			cancel()
			return true
		KEY_DELETE:
			if tool == Tool.SELECT:
				delete_selected()
				return true
		KEY_Q:
			if tool == Tool.OBJECT:
				rotate_object(-1.0)
				return true
		KEY_E:
			if tool == Tool.OBJECT:
				rotate_object(1.0)
				return true
	return false


func rotate_object(dir: float) -> void:
	obj["yaw"] = wrapf(float(obj["yaw"]) + dir * PI / 12.0, -PI, PI)
	refresh_panel()


func finish_road() -> void:
	if pts.size() < 2:
		pts.clear()
		return
	ed.edit_begin()
	var arr: Array = []
	for p in pts:
		arr.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	ed.edits.add_road(arr, float(road["w"]), String(road["cls"]), 1 if road["ow"] else 0, String(road["name"]))
	ed.touch_points(arr, float(road["w"]) + 26.0)
	pts.clear()
	ed.edit_end(true)


func finish_building() -> void:
	if pts.size() < 3:
		pts.clear()
		return
	ed.edit_begin()
	var arr: Array = []
	for p in pts:
		arr.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
	ed.edits.add_building(arr, float(bld["h"]), String(bld["k"]))
	ed.touch_points(arr, 3.0)
	pts.clear()
	ed.edit_end(false)


func _place_object(p: Vector2) -> void:
	ed.edit_begin()
	var x := snappedf(p.x, 0.1)
	var z := snappedf(p.y, 0.1)
	var s := float(obj["s"])
	if MapEdits.TREE_KINDS.has(obj["kind"]) and s < 1.0:
		s = 2.5
	ed.edits.add_prop(x, z, float(obj["yaw"]), String(obj["kind"]), s)
	ed.touch_points([[x, z]], 3.0)
	ed.edit_end(false)


func _place_marker(p: Vector2) -> void:
	ed.edit_begin()
	ed.edits.add_marker(String(mark["type"]), String(mark["name"]), snappedf(p.x, 0.1), snappedf(p.y, 0.1), 0.0)
	ed.edit_end(false)


func delete_selected() -> void:
	if sel.is_empty():
		return
	var k: String = sel["kind"]
	if k == "node":
		return
	ed.edit_begin()
	_touch_selection()
	var e := ed.edits
	if sel["ov"]:
		e.remove(_group(k), sel["id"])
	elif k != "marker":
		e.mark_deleted(_group(k), sel["key"])
	ed.edit_end(k == "road")
	sel = {}
	refresh_panel()


func pick(p: Vector2, with_nodes := true) -> Dictionary:
	var r := pick_radius()
	var best := {}
	var bd := r
	for m in ed.edits.items("markers"):
		var dist := Vector2(float(m["x"]), float(m["z"])).distance_to(p)
		if dist < bd:
			bd = dist
			best = {"kind": "marker", "ov": true, "id": m["id"]}
	for it in ed.edits.items("props"):
		var dist := Vector2(float(it["x"]), float(it["z"])).distance_to(p)
		if dist < bd:
			bd = dist
			best = {"kind": "prop", "ov": true, "id": it["id"]}
	var c := MapEdits.chunk_of(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := c + Vector2i(dx, dz)
			var src := ed.streamer.chunk_source(k)
			if src.is_empty():
				continue
			var org := Vector2(k) * MapEdits.CHUNK
			for pr in src["props"]:
				var dist := (org + Vector2(float(pr[0]), float(pr[1]))).distance_to(p)
				if dist < bd:
					var key := MapEdits.prop_key(k, float(pr[0]), float(pr[1]), "p%d" % int(pr[3]))
					if not ed.edits.is_deleted("props", key):
						bd = dist
						best = _osm_prop(k, pr, key, false)
			for tr in src["trees"]:
				var dist := (org + Vector2(float(tr[0]), float(tr[1]))).distance_to(p)
				if dist < bd:
					var key := MapEdits.prop_key(k, float(tr[0]), float(tr[1]), "t%d" % int(tr[3]))
					if not ed.edits.is_deleted("props", key):
						bd = dist
						best = _osm_prop(k, tr, key, true)
	if not best.is_empty():
		return best
	if with_nodes:
		var nodes: Array = ed.streamer.roads["nodes"]
		var edges: Array = ed.streamer.roads["edges"]
		var nbest := r * 1.3
		for ei in ed.streamer.edges_near(p, 8.0):
			for end in ["a", "b"]:
				var ni := int(edges[ei][end])
				var dist := MapEdits.v2(nodes[ni]).distance_to(p)
				if dist < nbest:
					nbest = dist
					best = {"kind": "node", "ov": false, "node": ni}
		if not best.is_empty():
			return best
	var rd := ed.streamer.nearest_road(Vector3(p.x, 0.0, p.y), 12.0)
	if not rd.is_empty() and float(rd["dist"]) <= float(rd["edge"]["w"]) * 0.5 + 0.5:
		var e: Dictionary = rd["edge"]
		if e.get("ov", false):
			return {"kind": "road", "ov": true, "id": e["id"]}
		var key: String = e.get("src_key", MapEdits.edge_key(e["pts"]))
		return {"kind": "road", "ov": false, "key": key}
	for b in ed.edits.items("buildings"):
		var ring := MapEdits._pack(b["ring"])
		if ring.size() >= 3 and Geometry2D.is_point_in_polygon(p, ring):
			return {"kind": "building", "ov": true, "id": b["id"]}
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := c + Vector2i(dx, dz)
			var src := ed.streamer.chunk_source(k)
			if src.is_empty():
				continue
			var org := Vector2(k) * MapEdits.CHUNK
			for b in src["buildings"]:
				var flat: Array = b["r"]
				var ring := PackedVector2Array()
				var world: Array = []
				for i in flat.size() / 2:
					var w := org + Vector2(float(flat[i * 2]), float(flat[i * 2 + 1]))
					ring.append(w)
					world.append([w.x, w.y])
				if ring.size() >= 3 and Geometry2D.is_point_in_polygon(p, ring):
					var key := MapEdits.building_key(k, flat)
					if not ed.edits.is_deleted("buildings", key):
						return {"kind": "building", "ov": false, "key": key,
							"data": {"ring": world, "h": float(b["h"]), "k": String(b["k"])}}
	return {}


func _osm_prop(k: Vector2i, pr: Array, key: String, is_tree: bool) -> Dictionary:
	var org := Vector2(k) * MapEdits.CHUNK
	var kind := "tree"
	var s := 1.0
	var yaw := 0.0
	if is_tree:
		kind = "tree" if int(pr[3]) == 0 else "tree_alt"
		s = float(pr[2])
	else:
		kind = "park_lamp"
		for name in MapEdits.PROP_KINDS:
			if MapEdits.PROP_KINDS[name] == int(pr[3]):
				kind = name
		yaw = float(pr[2])
	return {"kind": "prop", "ov": false, "key": key, "data": {"x": org.x + float(pr[0]), "z": org.y + float(pr[1]), "yaw": yaw, "kind": kind, "s": s}}


func _select_press(p: Vector2) -> void:
	if sel.get("kind", "") == "road" and not road_info().is_empty():
		var info := road_info()
		var rpts: Array = info["pts"]
		var r := pick_radius() * 1.3
		var bi := -1
		var bd := r
		for i in rpts.size():
			var dist := MapEdits.v2(rpts[i]).distance_to(p)
			if dist < bd:
				bd = dist
				bi = i
		if bi >= 0:
			if bi == 0 or bi == rpts.size() - 1:
				var nodes: Array = ed.streamer.roads["nodes"]
				var ni := _node_near(MapEdits.v2(rpts[bi]), nodes)
				if ni >= 0:
					sel = {"kind": "node", "ov": false, "node": ni}
					drag = {"mode": "node", "start": p, "started": false}
					refresh_panel()
					return
			drag = {"mode": "vertex", "start": p, "started": false, "vi": bi}
			return
	sel = pick(p)
	refresh_panel()
	if sel.is_empty():
		return
	if sel["kind"] == "node":
		drag = {"mode": "node", "start": p, "started": false}
	elif sel["kind"] != "road":
		drag = {"mode": "item", "start": p, "started": false}


func _node_near(pos: Vector2, nodes: Array) -> int:
	var best := -1
	var bd := 1.5
	for ei in ed.streamer.edges_near(pos, 8.0):
		var e: Dictionary = ed.streamer.roads["edges"][ei]
		for end in ["a", "b"]:
			var ni := int(e[end])
			var dist := MapEdits.v2(nodes[ni]).distance_to(pos)
			if dist < bd:
				bd = dist
				best = ni
	return best


func _drag_to(p: Vector2) -> void:
	var delta: Vector2 = p - drag["start"]
	if not drag["started"]:
		if delta.length() < 0.6:
			return
		_drag_begin()
	match drag["mode"]:
		"item":
			_move_item(delta)
		"vertex":
			var item := ed.edits.find("roads", sel["id"])
			var arr: Array = item["pts"]
			var o: Vector2 = drag["orig"]
			var q := o + delta
			arr[drag["vi"]] = [snappedf(q.x, 0.01), snappedf(q.y, 0.01)]
			ed.preview = [MapEdits._pack(arr)]
		"node":
			_move_node(delta)


func _drag_begin() -> void:
	drag["started"] = true
	ed.edit_begin()
	match drag["mode"]:
		"item":
			_touch_selection()
			ensure_overlay()
			drag["orig"] = _item_positions()
		"vertex":
			_touch_selection()
			ensure_overlay()
			var arr: Array = ed.edits.find("roads", sel["id"])["pts"]
			drag["orig"] = MapEdits.v2(arr[drag["vi"]])
		"node":
			var nodes: Array = ed.streamer.roads["nodes"]
			var npos := MapEdits.v2(nodes[int(sel["node"])])
			drag["npos"] = npos
			var ends: Array = []
			var done := {}
			for e in ed.streamer.roads["edges"]:
				if int(e["a"]) != int(sel["node"]) and int(e["b"]) != int(sel["node"]):
					continue
				if e.get("baked", false):
					continue
				var id := ""
				if e.get("ov", false):
					id = e["id"]
				else:
					var key := MapEdits.edge_key(e["pts"])
					if done.has(key):
						continue
					done[key] = true
					ed.touch_points(e["pts"], 26.0)
					var saved := sel
					sel = {"kind": "road", "ov": false, "key": key}
					ensure_overlay()
					id = sel["id"]
					sel = saved
				if not done.has(id):
					done[id] = true
					var item := ed.edits.find("roads", id)
					ed.touch_points(item["pts"], 26.0)
					ends.append(id)
			drag["ends"] = ends


func _item_positions() -> Variant:
	match sel["kind"]:
		"building":
			var out: Array = []
			for q in ed.edits.find("buildings", sel["id"])["ring"]:
				out.append(MapEdits.v2(q))
			return out
		"prop":
			var it := ed.edits.find("props", sel["id"])
			return [Vector2(float(it["x"]), float(it["z"]))]
		"marker":
			var m := ed.edits.find("markers", sel["id"])
			return [Vector2(float(m["x"]), float(m["z"]))]
	return []


func _move_item(delta: Vector2) -> void:
	var orig: Array = drag["orig"]
	match sel["kind"]:
		"building":
			var item := ed.edits.find("buildings", sel["id"])
			var ring: Array = []
			for q: Vector2 in orig:
				ring.append([snappedf(q.x + delta.x, 0.01), snappedf(q.y + delta.y, 0.01)])
			item["ring"] = ring
		"prop", "marker":
			var item := ed.edits.find(_group(sel["kind"]), sel["id"])
			var q: Vector2 = orig[0]
			item["x"] = snappedf(q.x + delta.x, 0.1)
			item["z"] = snappedf(q.y + delta.y, 0.1)


func _move_node(delta: Vector2) -> void:
	var npos: Vector2 = drag["npos"]
	var target := npos + delta
	var preview: Array = []
	for id in drag["ends"]:
		var item := ed.edits.find("roads", id)
		var arr: Array = item["pts"]
		var last := arr.size() - 1
		if MapEdits.v2(arr[0]).distance_to(npos) <= MapEdits.SNAP_NODE or drag.get("moved", {}).has(id + "0"):
			arr[0] = [snappedf(target.x, 0.01), snappedf(target.y, 0.01)]
			drag["moved"] = drag.get("moved", {})
			drag["moved"][id + "0"] = true
		if MapEdits.v2(arr[last]).distance_to(npos) <= MapEdits.SNAP_NODE or drag.get("moved", {}).has(id + "1"):
			arr[last] = [snappedf(target.x, 0.01), snappedf(target.y, 0.01)]
			drag["moved"] = drag.get("moved", {})
			drag["moved"][id + "1"] = true
		preview.append(MapEdits._pack(arr))
	ed.preview = preview


func _touch_selection_after_drag() -> void:
	match drag["mode"]:
		"item", "vertex":
			_touch_selection()
		"node":
			for id in drag["ends"]:
				ed.touch_points(ed.edits.find("roads", id)["pts"], 26.0)
	ed.preview = []


func draw(d: EditorDraw) -> void:
	var h := ed.hover
	match tool:
		Tool.ROAD:
			if not pts.is_empty():
				var line := PackedVector2Array(pts)
				line.append(snap["pos"] if not snap.is_empty() else h)
				d.polyline(line, COL_NEW, false, true)
				for p in pts:
					d.square(p, d.unit * 0.8, COL_NEW)
			if not snap.is_empty():
				d.circle(snap["pos"], d.unit * 2.0, COL_SNAP)
				d.cross(snap["pos"], d.unit * 2.0, COL_SNAP)
		Tool.BUILDING:
			if not pts.is_empty():
				var ring := PackedVector2Array(pts)
				ring.append(h)
				d.polyline(ring, COL_NEW, pts.size() >= 3, true)
				for p in pts:
					d.square(p, d.unit * 0.8, COL_NEW)
		Tool.OBJECT:
			d.circle(h, 1.0, COL_NEW)
			var yaw := float(obj["yaw"])
			d.line(h, h + Vector2(-sin(yaw), -cos(yaw)) * 2.5, COL_NEW)
		Tool.MARKER:
			d.pin(h, COL_NEW, 6.0)
	_draw_selection(d)
	for pl in ed.preview:
		d.polyline(pl, COL_SEL, false, true)


func _draw_selection(d: EditorDraw) -> void:
	if sel.is_empty():
		return
	match sel["kind"]:
		"road":
			var info := road_info()
			if info.is_empty():
				return
			var line := MapEdits._pack(info["pts"])
			d.polyline(line, COL_SEL, false, true)
			for p in line:
				d.square(p, d.unit * 1.0, COL_SEL)
		"building":
			var info := building_info()
			if not info.is_empty():
				d.polyline(MapEdits._pack(info["ring"]), COL_SEL, true, true)
		"prop":
			var info := prop_info()
			if not info.is_empty():
				var c := Vector2(float(info["x"]), float(info["z"]))
				d.circle(c, 1.4 + d.unit, COL_SEL)
				d.cross(c, 1.0 + d.unit, COL_SEL)
		"marker":
			var m := ed.edits.find("markers", sel["id"])
			if not m.is_empty():
				d.circle(Vector2(float(m["x"]), float(m["z"])), 2.6, COL_SEL)
		"node":
			var nodes: Array = ed.streamer.roads["nodes"]
			if int(sel["node"]) < nodes.size():
				var pos := MapEdits.v2(nodes[int(sel["node"])])
				d.circle(pos, d.unit * 2.0, COL_SEL)
				d.cross(pos, d.unit * 2.0, COL_SEL)
