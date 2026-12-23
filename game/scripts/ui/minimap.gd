class_name Minimap
extends Control

signal teleport_requested(world: Vector2)

const LABEL_MERGE_DISTANCE := 2.0
const RAIL_RUN := 32

var player: Player
var markers: Array = []
var labels: Array = []
var big := false
var view_m := 420.0
var font: Font
var overlay_roads: Array = []
var rail: TrainSystem
var debug_teleport := false

var _pieces: Array[MapPiece] = []
var _bounds := Rect2()
var _rail_line: RailLine
var _rail_runs: Array[PackedVector2Array] = []
var _rail_boxes: Array[Rect2] = []


func setup(region_dir: String, region: Dictionary) -> void:
	setup_pieces([{"dir": region_dir, "info": region}])


func setup_pieces(pieces: Array) -> void:
	_pieces.clear()
	_bounds = Rect2()
	labels.clear()
	font = ThemeDB.fallback_font
	var prior_ownership: Array[Rect2] = []
	for entry: Dictionary in pieces:
		var region: Dictionary = entry["info"]
		_append_labels(region)
		var piece := _load_piece(entry, prior_ownership)
		if piece != null:
			_pieces.append(piece)
			for clip in piece.clips:
				_bounds = _bounds.merge(clip) if _bounds.has_area() else clip
		if entry.has("own"):
			prior_ownership.append(entry["own"])


func _append_labels(region: Dictionary) -> void:
	for center: Dictionary in region.get("centers", []):
		if center["kind"] == "village":
			continue
		var point := MapEdits.v2(center["pos"])
		var duplicate := labels.any(func(label: Array) -> bool:
			return label[0] == center["name"] and point.distance_to(label[1]) <= LABEL_MERGE_DISTANCE)
		if not duplicate:
			labels.append([center["name"], point, center["kind"]])


static func _load_piece(entry: Dictionary, prior_ownership: Array[Rect2]) -> MapPiece:
	var mm: Dictionary = entry["info"].get("minimap", {})
	if mm.is_empty() or float(mm["mpp"]) <= 0.0:
		return null
	var texture: Texture2D = entry.get("texture")
	if texture == null:
		var path: String = entry["dir"].path_join("minimap.png")
		if ResourceLoader.exists(path):
			texture = load(path) as Texture2D
		else:
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			if img != null:
				texture = ImageTexture.create_from_image(img)
	if texture == null:
		return null
	var piece := MapPiece.new()
	piece.tex = texture
	piece.origin = MapEdits.v2(mm["origin"])
	piece.mpp = float(mm["mpp"])
	var bounds := Rect2(piece.origin, texture.get_size() * piece.mpp)
	var own: Rect2 = entry.get("own", bounds)
	var clip := bounds.intersection(own)
	if clip.has_area():
		piece.clips.append(clip)
	for prior in prior_ownership:
		var remaining: Array[Rect2] = []
		for part in piece.clips:
			_subtract_rect(part, prior, remaining)
		piece.clips = remaining
	return piece


static func _subtract_rect(rect: Rect2, cut: Rect2, result: Array[Rect2]) -> void:
	var overlap := rect.intersection(cut)
	if not overlap.has_area():
		result.append(rect)
		return
	var strips: Array[Rect2] = [
		Rect2(rect.position, Vector2(rect.size.x, overlap.position.y - rect.position.y)),
		Rect2(rect.position.x, overlap.end.y, rect.size.x, rect.end.y - overlap.end.y),
		Rect2(rect.position.x, overlap.position.y, overlap.position.x - rect.position.x, overlap.size.y),
		Rect2(overlap.end.x, overlap.position.y, rect.end.x - overlap.end.x, overlap.size.y),
	]
	for strip in strips:
		if strip.has_area():
			result.append(strip)


func apply_road_edits(edit: Dictionary) -> bool:
	if not _bounds.has_area():
		return false
	if edit.is_empty():
		return true
	var success := true
	for piece in _pieces:
		if not piece.clips.is_empty() and not piece.apply_road_edits(edit):
			success = false
	return success


func _process(_delta: float) -> void:
	if big or Engine.get_process_frames() % 2 == 0:
		queue_redraw()


func _big_area() -> Rect2:
	var vp := get_viewport_rect().size
	var k := minf((vp.x - 80) / _bounds.size.x, (vp.y - 80) / _bounds.size.y)
	return Rect2((vp - _bounds.size * k) * 0.5, _bounds.size * k)


func _screen_to_world(sp: Vector2) -> Vector2:
	var area := _big_area()
	return _bounds.position + (sp - area.position) / area.size * _bounds.size


func _input(event: InputEvent) -> void:
	if not big or not debug_teleport or not _bounds.has_area():
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT and _big_area().has_point(mb.position):
		get_viewport().set_input_as_handled()
		teleport_requested.emit(_screen_to_world(mb.position))


func _draw() -> void:
	var t0 := Prof.t()
	_minimap_draw()
	Prof.add(&"minimap", t0)


func _minimap_draw() -> void:
	if not _bounds.has_area() or player == null:
		return
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var area: Rect2
	var world_view: Rect2
	if big:
		var vp := get_viewport_rect().size
		area = _big_area()
		world_view = _bounds
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.75))
	else:
		area = Rect2(Vector2.ZERO, size)
		var extent := Vector2(view_m, view_m)
		world_view = Rect2(pp - extent * 0.5, extent)
		draw_rect(area.grow(3), Color(0.05, 0.05, 0.06, 0.85))
	var scale_to_screen := area.size / world_view.size
	for piece in _pieces:
		for clip in piece.clips:
			var visible := clip.intersection(world_view)
			if not visible.has_area():
				continue
			var dest := Rect2(area.position + (visible.position - world_view.position) * scale_to_screen,
				visible.size * scale_to_screen)
			var pixels := Rect2(piece._world_to_tex(visible.position), visible.size / piece.mpp)
			draw_texture_rect_region(piece.tex, dest, pixels, Color(1, 1, 1, 0.95))
	var to_screen := func(world: Vector2) -> Vector2:
		return area.position + (world - world_view.position) * scale_to_screen
	for pl: PackedVector2Array in overlay_roads:
		for i in pl.size() - 1:
			var s0: Vector2 = to_screen.call(pl[i])
			var s1: Vector2 = to_screen.call(pl[i + 1])
			if big or (area.has_point(s0) and area.has_point(s1)):
				draw_line(s0, s1, Color(0.97, 0.95, 0.85, 0.95), 3.0 if big else 2.0)
	if rail != null and rail.net != null:
		_draw_rail(to_screen, area, world_view, scale_to_screen)
	if big:
		for l in labels:
			var sp: Vector2 = to_screen.call(l[1])
			var fs := 22 if l[2] == "city" else 15
			var tw := font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string_outline(font, sp - Vector2(tw * 0.5, 0), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.8))
			draw_string(font, sp - Vector2(tw * 0.5, 0), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 0.92))
	for m in markers:
		if not is_instance_valid(m[0]):
			continue
		var node: Node3D = m[0]
		var sp: Vector2 = to_screen.call(Vector2(node.global_position.x, node.global_position.z))
		var edge: bool = m.size() < 3 or bool(m[2])
		if not big and not area.has_point(sp):
			if not edge:
				continue
			sp = area.get_center() + (sp - area.get_center()).limit_length(area.size.x * 0.5 - 6)
		var r := 1.0 if edge else 0.8
		draw_circle(sp, (6.0 if big else 5.0) * r, Color(0, 0, 0, 0.8))
		draw_circle(sp, (4.5 if big else 3.5) * r, m[1])
		if big and m.size() > 3 and m[3] is String:
			draw_string_outline(font, sp + Vector2(8, -6), m[3], 0, -1, 15, 4, Color.BLACK)
			draw_string(font, sp + Vector2(8, -6), m[3], 0, -1, 15, m[1])
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25
	for n in get_tree().get_nodes_in_group("police_cars"):
		var pv := n as Vehicle
		if not pv.siren:
			continue
		var cp: Vector2 = to_screen.call(Vector2(pv.global_position.x, pv.global_position.z))
		if not big and not area.has_point(cp):
			continue
		draw_circle(cp, 5.0, Color(0, 0, 0, 0.8))
		draw_circle(cp, 3.8, Color(0.3, 0.5, 1.0) if blink else Color(1.0, 0.25, 0.2))
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if not f.alive or not f.hostile() or f.sight_hidden:
			continue
		var fp: Vector2 = to_screen.call(f.pos2())
		if not big and not area.has_point(fp):
			continue
		draw_circle(fp, 2.6, Color(0.35, 0.55, 1.0) if f.team == "police" else Color(1.0, 0.35, 0.25))
	var me: Vector2 = to_screen.call(pp)
	var heading := Vector2(0, -1)
	var src_node: Node3D = player.vehicle if player.vehicle else player
	var f := -src_node.global_transform.basis.z
	heading = Vector2(f.x, f.z).normalized()
	var side := Vector2(-heading.y, heading.x)
	var s := 9.0 if big else 7.0
	var tri := PackedVector2Array([me + heading * s, me - heading * s * 0.6 + side * s * 0.6, me - heading * s * 0.6 - side * s * 0.6])
	draw_colored_polygon(tri, Color(1, 0.25, 0.2))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0, 0, 0), 1.5)
	var view_cam := player.camera as TopDownCamera
	if view_cam != null and view_cam.iso_blend() > 0.5:
		var vd := view_cam.view_forward()
		draw_line(me + vd * (s + 4.0), me + vd * (s + 11.0), Color(0, 0, 0, 0.8), 5.0)
		draw_line(me + vd * (s + 4.0), me + vd * (s + 11.0), Color(1, 0.9, 0.35), 3.0)
	if big and debug_teleport:
		var mp := get_local_mouse_position()
		var hint := "DEBUG: right-click to teleport"
		if area.has_point(mp):
			var w := _screen_to_world(mp)
			hint += "   (%d, %d)" % [roundi(w.x), roundi(w.y)]
			draw_line(mp - Vector2(10, 0), mp + Vector2(10, 0), Color(1, 0.3, 1), 2.0)
			draw_line(mp - Vector2(0, 10), mp + Vector2(0, 10), Color(1, 0.3, 1), 2.0)
		draw_string_outline(font, Vector2(24, 34), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(24, 34), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.55, 1))
	if not big:
		draw_string(font, Vector2(size.x * 0.5 - 4, 14), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.8))


func _split_rail(line: RailLine) -> void:
	_rail_line = line
	_rail_runs.clear()
	_rail_boxes.clear()
	var run := PackedVector2Array()
	for i in range(0, line.points.size(), 3):
		run.append(Vector2(line.points[i].x, line.points[i].z))
		if run.size() == RAIL_RUN + 1 or i + 3 >= line.points.size():
			var box := Rect2(run[0], Vector2.ZERO)
			for q in run:
				box = box.expand(q)
			_rail_runs.append(run)
			_rail_boxes.append(box.grow(1.0))
			run = PackedVector2Array([run[run.size() - 1]])


func _draw_rail(to_screen: Callable, area: Rect2, view: Rect2, k: Vector2) -> void:
	var line := rail.net.line
	if line != _rail_line:
		_split_rail(line)
	for r in _rail_runs.size():
		if not big and not view.intersects(_rail_boxes[r]):
			continue
		var run := _rail_runs[r]
		for i in range(1, run.size()):
			if not big and not view.has_point(run[i]) and not view.has_point(run[i - 1]):
				continue
			var from := area.position + (run[i - 1] - view.position) * k
			var to := area.position + (run[i] - view.position) * k
			draw_line(from, to, Color(0.12, 0.12, 0.14, 0.95), 4.0 if big else 3.0)
			draw_line(from, to, Color(0.92, 0.9, 0.82, 0.95) if i % 2 == 0 else Color(0.2, 0.2, 0.24, 0.95), 2.0 if big else 1.4)
	for st: Dictionary in rail.net.stations:
		var q := line.pos(float(st["s"]))
		var sp: Vector2 = to_screen.call(Vector2(q.x, q.z))
		if not big and not area.has_point(sp):
			continue
		draw_rect(Rect2(sp - Vector2(4, 4), Vector2(8, 8)), Color(0.05, 0.1, 0.2, 0.95))
		draw_rect(Rect2(sp - Vector2(3, 3), Vector2(6, 6)), Color(0.95, 0.95, 0.9))
		if big:
			var nm: String = st["name"]
			draw_string_outline(font, sp + Vector2(8, -6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(0, 0, 0, 0.85))
			draw_string(font, sp + Vector2(8, -6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.85, 0.95, 1.0))
	for m in rail.train_marks():
		var sp: Vector2 = to_screen.call(m)
		if not big and not area.has_point(sp):
			continue
		draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), Color(0, 0, 0, 0.85))
		draw_rect(Rect2(sp - Vector2(3.5, 3.5), Vector2(7, 7)), Color(1.0, 0.62, 0.15))


class MapPiece:
	const ROAD_RGB := Color8(232, 228, 216)
	const BG_RGB := Color8(88, 112, 66)

	var tex: Texture2D
	var origin: Vector2
	var mpp: float
	var clips: Array[Rect2] = []

	func _world_to_tex(p: Vector2) -> Vector2:
		return (p - origin) / mpp


	func apply_road_edits(edit: Dictionary) -> bool:
		var src := tex.get_image()
		if src == null:
			return false
		var img := src.duplicate() as Image
		if img.is_compressed():
			img.decompress()
		var keeps: Array = edit.get("keep_roads", [])
		for r in edit.get("del_roads", []):
			_erase_road(img, r["pts"], float(r["w"]) * 0.5 + 1.5, keeps)
		for e in (edit["merged"] as Dictionary).get("edges", []):
			if e.get("ov", false):
				_paint_road(img, MapEdits._pack(e["pts"]), float(e["w"]) * 0.5)
		tex = ImageTexture.create_from_image(img)
		return true


	func _px_range(a: Vector2, b: Vector2, grow: float, img: Image) -> Rect2i:
		var r := Rect2(a, Vector2.ZERO).expand(b).grow(grow)
		var lo := Vector2i(_world_to_tex(r.position).floor())
		var hi := Vector2i(_world_to_tex(r.end).ceil())
		var mx := img.get_size() - Vector2i.ONE
		lo = lo.clamp(Vector2i.ZERO, mx)
		hi = hi.clamp(Vector2i.ZERO, mx)
		return Rect2i(lo, hi - lo)


	func _px_world(px: int, py: int) -> Vector2:
		return origin + (Vector2(px, py) + Vector2(0.5, 0.5)) * mpp


	static func _roadish(c: Color) -> bool:
		return absf(c.r - ROAD_RGB.r) + absf(c.g - ROAD_RGB.g) + absf(c.b - ROAD_RGB.b) < 0.2


	static func _covered(p: Vector2, keeps: Array) -> bool:
		for r in keeps:
			if not (r["box"] as Rect2).has_point(p):
				continue
			var pts: PackedVector2Array = r["pts"]
			var lim := float(r["w"]) * 0.5 + 0.75
			for j in pts.size() - 1:
				if Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1]).distance_to(p) <= lim:
					return true
		return false


	func _sample_out(img: Image, q: Vector2, dir: Vector2, half: float) -> Color:
		var mx := img.get_size()
		for sgn in [1.0, -1.0]:
			var dist := half + mpp
			while dist < half + 14.0:
				var t := Vector2i(_world_to_tex(q + dir * dist * sgn).floor())
				if t.x >= 0 and t.y >= 0 and t.x < mx.x and t.y < mx.y:
					var c := img.get_pixelv(t)
					if not _roadish(c):
						return c
				dist += mpp
		return BG_RGB


	func _erase_road(img: Image, pts: PackedVector2Array, half: float, keeps: Array) -> void:
		var near: Array = []
		var box := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			box = box.expand(p)
		box = box.grow(half + 2.0)
		for r in keeps:
			if (r["box"] as Rect2).intersects(box):
				near.append(r)
		for j in pts.size() - 1:
			var a := pts[j]
			var b := pts[j + 1]
			var rr := _px_range(a, b, half, img)
			for py in range(rr.position.y, rr.end.y + 1):
				for px in range(rr.position.x, rr.end.x + 1):
					var w := _px_world(px, py)
					var q := Geometry2D.get_closest_point_to_segment(w, a, b)
					if q.distance_to(w) > half or not _roadish(img.get_pixel(px, py)) or _covered(w, near):
						continue
					var dir := (w - q).normalized() if w.distance_to(q) > 0.01 else (b - a).orthogonal().normalized()
					img.set_pixel(px, py, _sample_out(img, q, dir, half))


	func _paint_road(img: Image, pts: PackedVector2Array, half: float) -> void:
		for j in pts.size() - 1:
			var a := pts[j]
			var b := pts[j + 1]
			var rr := _px_range(a, b, half, img)
			for py in range(rr.position.y, rr.end.y + 1):
				for px in range(rr.position.x, rr.end.x + 1):
					var w := _px_world(px, py)
					if Geometry2D.get_closest_point_to_segment(w, a, b).distance_to(w) <= half:
						img.set_pixel(px, py, ROAD_RGB)
