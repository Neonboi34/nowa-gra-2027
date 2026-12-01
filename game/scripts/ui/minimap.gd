class_name Minimap
extends Control

signal teleport_requested(world: Vector2)

var tex: Texture2D
var origin := Vector2.ZERO
var mpp := 2.0
var player: Player
var markers: Array = []
var labels: Array = []
var big := false
var view_m := 420.0
var font: Font
var overlay_roads: Array = []
var debug_teleport := false


func setup(region_dir: String, region: Dictionary) -> void:
	var mm: Dictionary = region.get("minimap", {})
	if mm.is_empty():
		return
	var path := region_dir.path_join("minimap.png")
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img:
			tex = ImageTexture.create_from_image(img)
	origin = Vector2(mm["origin"][0], mm["origin"][1])
	mpp = mm["mpp"]
	for c in region.get("centers", []):
		if c["kind"] != "village":
			labels.append([c["name"], Vector2(c["pos"][0], c["pos"][1]), c["kind"]])
	font = ThemeDB.fallback_font


func _process(_delta: float) -> void:
	queue_redraw()


func _world_to_tex(p: Vector2) -> Vector2:
	return (p - origin) / mpp


func _big_area() -> Rect2:
	var vp := get_viewport_rect().size
	var ts := tex.get_size()
	var k := minf((vp.x - 80) / ts.x, (vp.y - 80) / ts.y)
	return Rect2((vp - ts * k) * 0.5, ts * k)


func _screen_to_world(sp: Vector2) -> Vector2:
	var area := _big_area()
	return origin + (sp - area.position) / area.size * tex.get_size() * mpp


func _input(event: InputEvent) -> void:
	if not big or not debug_teleport or tex == null:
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
	if tex == null or player == null:
		return
	var pp := Vector2(player.global_position.x, player.global_position.z)
	var area: Rect2
	var src: Rect2
	if big:
		var vp := get_viewport_rect().size
		area = _big_area()
		src = Rect2(Vector2.ZERO, tex.get_size())
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.75))
	else:
		area = Rect2(Vector2.ZERO, size)
		var half := view_m / mpp * 0.5
		var c := _world_to_tex(pp)
		src = Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0)
		draw_rect(area.grow(3), Color(0.05, 0.05, 0.06, 0.85))
	draw_texture_rect_region(tex, area, src, Color(1, 1, 1, 0.95))
	var to_screen := func(world: Vector2) -> Vector2:
		var t := _world_to_tex(world)
		return area.position + (t - src.position) / src.size * area.size
	for pl: PackedVector2Array in overlay_roads:
		for i in pl.size() - 1:
			var s0: Vector2 = to_screen.call(pl[i])
			var s1: Vector2 = to_screen.call(pl[i + 1])
			if big or (area.has_point(s0) and area.has_point(s1)):
				draw_line(s0, s1, Color(0.97, 0.95, 0.85, 0.95), 3.0 if big else 2.0)
	if big:
		for l in labels:
			var sp: Vector2 = to_screen.call(l[1])
			var fs := 22 if l[2] == "city" else 15
			var tw := font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string_outline(font, sp - Vector2(tw * 0.5, 0), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.8))
			draw_string(font, sp - Vector2(tw * 0.5, 0), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 0.92))
	for m in markers:
		var node: Node3D = m[0]
		if not is_instance_valid(node):
			continue
		var sp: Vector2 = to_screen.call(Vector2(node.global_position.x, node.global_position.z))
		var edge: bool = m.size() < 3 or bool(m[2])
		if not big and not area.has_point(sp):
			if not edge:
				continue
			sp = area.get_center() + (sp - area.get_center()).limit_length(area.size.x * 0.5 - 6)
		var r := 1.0 if edge else 0.8
		draw_circle(sp, (6.0 if big else 5.0) * r, Color(0, 0, 0, 0.8))
		draw_circle(sp, (4.5 if big else 3.5) * r, m[1])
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
		draw_string_outline(font, Vector2(4, size.y + 18), "M: map", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(4, size.y + 18), "M: map", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.75))
