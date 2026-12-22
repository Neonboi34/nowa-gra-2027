extends Control

const GOLD := Color("efc67d")
const INK := Color(0.06, 0.09, 0.1, 0.9)
const CELL := 46.0
const PAD := 8.0
const BAR := 26.0
var inv: Inventory
var user: Player
var dragging := -1
var turned := false
var grab := Vector2i.ZERO
var hover := -1
var mouse := Vector2.ZERO


func setup(source: Inventory, player: Player) -> void:
	inv = source
	user = player
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	inv.changed.connect(queue_redraw)
	hide()


func open() -> void:
	dragging = -1
	hover = -1
	show()
	queue_redraw()


func panel() -> Rect2:
	var want := Vector2(Inventory.GRID) * CELL + Vector2(PAD * 2.0, PAD * 2.0 + BAR)
	var k := _zoom()
	return Rect2(Vector2(size.x - (want.x + 24.0) * k, (size.y - want.y * k) * 0.5), want * k)


func _zoom() -> float:
	return clampf(size.y / 900.0, 0.7, 2.0)


func cell_center(cell: Vector2i) -> Vector2:
	return panel().position + (Vector2(PAD, PAD) + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL) * _zoom()


func _cell(at: Vector2) -> Vector2i:
	return Vector2i(((at - panel().position) / _zoom() - Vector2(PAD, PAD)).floor() / CELL)


func _stack_button() -> Rect2:
	var k := _zoom()
	var box := panel()
	return Rect2(box.end - Vector2(PAD + 30.0, PAD + 20.0) * k, Vector2(30, 20) * k)


func handle(event: InputEvent) -> void:
	if event is InputEventMouse:
		mouse = event.position
		hover = inv.item_at(_cell(mouse)) if panel().has_point(mouse) else -1
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _stack_button().has_point(mouse):
					inv.quick_stack()
				elif hover >= 0:
					if event.double_click:
						use(hover)
					else:
						dragging = hover
						turned = inv.items[hover]["turned"]
						grab = _cell(mouse) - (inv.items[hover]["at"] as Vector2i)
			elif dragging >= 0:
				_release()
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			if dragging >= 0:
				dragging = -1
			elif hover >= 0:
				use(hover)
		elif event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
			inv.quick_stack()
	elif event.is_action_pressed("reload") and dragging >= 0:
		turned = not turned
		grab = Vector2i(grab.y, grab.x)
	queue_redraw()


func _release() -> void:
	var index := dragging
	dragging = -1
	if index >= inv.items.size():
		return
	if panel().has_point(mouse):
		inv.move_item(index, _cell(mouse) - grab, turned)
	else:
		drop(index)


func drop(index: int) -> void:
	if Pickups.inst == null:
		return
	var id: String = inv.items[index]["id"]
	var n := inv.take_item(index, int(inv.items[index]["n"]))
	Pickups.inst.drop_item(user.global_position, id, n)
	hover = -1


func use(index: int) -> bool:
	if index < 0 or index >= inv.items.size():
		return false
	var id: String = inv.items[index]["id"]
	var def := ItemDefs.def(id)
	var count := 1
	match String(def["use"]):
		"heal":
			if user.hp >= user.max_hp:
				return false
			var k := Growth.mod("food_heal" if def.get("food", false) else "medicine_heal")
			user.hp = minf(user.max_hp, user.hp + float(def["heal"]) * k)
		"stamina":
			if user.stamina >= 100.0:
				return false
			user.stamina = 100.0
		"money":
			user.money += int(def["value"])
		"ammo":
			if not inv.owned[WeaponDefs.LEVER]:
				return false
			count = int(inv.items[index]["n"])
			inv.ammo[WeaponDefs.LEVER] += count
		_:
			return false
	inv.take_item(index, count)
	hover = -1
	if is_inside_tree():
		Sfx.play_at("pickup", user.global_position, -10.0)
	return true


func _text(at: Vector2, value: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(ThemeDB.fallback_font, at, value, align, width, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(ThemeDB.fallback_font, at, value, align, width, font_size, color)


func _item(item: Dictionary, rect: Rect2, edge: Color, side: bool) -> void:
	draw_rect(rect, edge.darkened(0.78))
	draw_rect(rect, edge, false, 1.5)
	var k := _zoom()
	ItemDefs.draw_icon(self, item["id"], rect, side, k)
	if int(item["n"]) > 1:
		_text(rect.end - Vector2(rect.size.x, 4.0 * k), str(item["n"]), int(14 * k), Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x - 3.0 * k)


func _draw() -> void:
	var k := _zoom()
	var box := panel()
	var origin := box.position + Vector2(PAD, PAD) * k
	draw_rect(box, INK)
	for y in Inventory.GRID.y:
		for x in Inventory.GRID.x:
			draw_rect(Rect2(origin + Vector2(x, y) * CELL * k, Vector2(CELL, CELL) * k).grow(-1.0), Color(1, 1, 1, 0.06))
	for i in inv.items.size():
		if i == dragging:
			continue
		var item := inv.items[i]
		var r := inv.item_rect(item)
		_item(item, Rect2(origin + Vector2(r.position) * CELL * k, Vector2(r.size) * CELL * k).grow(-2.0), GOLD if i == hover else Color("8fa6a6"), item["turned"])
	var bar := Rect2(box.position + Vector2(PAD, box.size.y / k - PAD - 12.0) * k, Vector2(120, 5) * k)
	draw_rect(bar, Color(1, 1, 1, 0.14))
	var load := clampf(inv.weight() / 12.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * load, bar.size.y)), GOLD if inv.weight() <= 4.0 else Color("e8804c"))
	var button := _stack_button()
	for i in 3:
		draw_rect(Rect2(button.position + Vector2(5.0 + i * 1.5, 3.0 + i * 6.0) * k, Vector2(20.0 - i * 3.0, 4.0) * k), Color("8fa6a6"))
	if dragging >= 0 and dragging < inv.items.size():
		var item := inv.items[dragging]
		var cells := ItemDefs.size_of(item["id"], turned)
		var at := _cell(mouse) - grab
		var ok := inv.fits_item(Rect2i(at, cells), dragging) or not box.has_point(mouse)
		var from := origin + Vector2(at) * CELL * k if box.has_point(mouse) else mouse - (Vector2(grab) + Vector2(0.5, 0.5)) * CELL * k
		_item(item, Rect2(from, Vector2(cells) * CELL * k).grow(-2.0), Color("80e5b3") if ok else Color("ff715c"), turned)
	elif hover >= 0 and hover < inv.items.size():
		_text(box.position + Vector2(0, -6.0 * k), str(ItemDefs.def(inv.items[hover]["id"])["name"]), int(17 * k), GOLD)
