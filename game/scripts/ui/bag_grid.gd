extends Control

const GOLD := Color("efc67d")
const INK := Color("10181b")
const CELL := 76
var inv: Inventory
var selected := 0
var moving := false
var preview := Rect2i()
var origin := Vector2.ZERO
var zoom := 1.0
var offset := Vector2i.ZERO


func setup(source: Inventory) -> void:
	inv = source
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	inv.changed.connect(queue_redraw)
	hide()


func open() -> void:
	selected = inv.current
	moving = false
	show()
	queue_redraw()


func handle(event: InputEvent) -> void:
	var cell := Vector2i(((get_local_mouse_position()-origin) / (CELL*zoom)).floor())
	if event is InputEventMouseMotion and moving:
		preview.position = cell - offset
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if moving:
				moving = false
			else:
				for w in inv.slots:
					if inv.slots[w].has_point(cell):
						selected = w
						break
				inv.select(selected)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if moving:
				if inv.fits(selected, preview):
					inv.slots[selected] = preview
					moving = false
					inv.changed.emit()
			else:
				selected = WeaponDefs.FISTS
				for w in inv.slots:
					if inv.slots[w].has_point(cell):
						selected = w
						preview = inv.slots[w]
						offset = cell - preview.position
						moving = true
						if event.double_click:
							moving = false
							inv.select(selected)
						break
	elif event.is_action_pressed("reload") and moving:
		offset = Vector2i(preview.size.y - 1 - offset.y, offset.x)
		preview.size = Vector2i(preview.size.y, preview.size.x)
		preview.position = cell - offset
	elif event.is_action_pressed("ui_accept") and not moving:
		inv.select(selected)
	else:
		return
	queue_redraw()


func _label(at: Vector2, value: String, font_size := 16, color := Color.WHITE) -> void:
	draw_string(ThemeDB.fallback_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _item(w: int, r: Rect2i, tint: Color) -> void:
	var rect := Rect2(Vector2(r.position)*CELL, Vector2(r.size)*CELL).grow(-3)
	draw_rect(rect, INK.lerp(tint,0.22))
	draw_rect(rect, tint, false, 2)
	var vertical := r.size.y > r.size.x
	draw_set_transform(origin + rect.get_center()*zoom, PI/2 if vertical else 0.0, Vector2.ONE*zoom)
	var length := maxf(rect.size.x,rect.size.y)
	var x := -length/2 + 10
	var title := str(WeaponDefs.get_def(w)["short"])
	if w == WeaponDefs.GRENADE:
		title = "G"
	if WeaponDefs.uses_ammo(w):
		title += "  %d" % inv.rounds_left(w)
	var height := minf(rect.size.x,rect.size.y)
	_label(Vector2(x,height/2-9),title,15,tint)
	var span := length * 0.39
	var top := Vector2(0,-12)
	match w:
		WeaponDefs.GRENADE:
			draw_circle(top,13,tint)
			draw_rect(Rect2(-5,-31,17,7),tint)
		WeaponDefs.BAT:
			draw_line(top + Vector2(-span,0),top + Vector2(span,0),tint,7)
			draw_line(top,top + Vector2(span,0),tint,17)
			draw_circle(top + Vector2(span,0),8.5,tint)
		_:
			var stock := w in [WeaponDefs.RIFLE, WeaponDefs.SHOTGUN]
			var grip := -span * (0.25 if stock else 0.8)
			draw_rect(Rect2(-span,-22,span*2,9),tint)
			draw_rect(Rect2(grip-10,-24,span*0.9,19),tint)
			if stock:
				draw_rect(Rect2(-span,-17,span*0.5,17),tint)
			if w != WeaponDefs.SHOTGUN:
				draw_line(Vector2(grip,-9),Vector2(grip-7,10),tint,13)
			if w in [WeaponDefs.SMG, WeaponDefs.RIFLE]:
				draw_line(Vector2(7,-9),Vector2(12,12),tint,14)
	draw_set_transform(origin,0,Vector2.ONE*zoom)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.01,0.02,0.03,0.74))
	zoom = minf(size.x/730,size.y/620)
	origin = (size - Vector2(608,380)*zoom)/2
	draw_set_transform(origin,0,Vector2.ONE*zoom)
	draw_rect(Rect2(-26,-83,660,563),INK)
	_label(Vector2(0,-38),"TORBA RAMIENNA",25,GOLD)
	_label(Vector2(451,-38),"[ I / ESC ]   Zamknij")
	_label(Vector2(0,-12),"Masz ją od początku gry. Zebrana broń trafia tu automatycznie.",16,Color("b8cdcb"))
	for y in Inventory.GRID.y:
		for x in Inventory.GRID.x:
			draw_rect(Rect2(x*CELL+1,y*CELL+1,CELL-2,CELL-2),Color("263237"))
	for w in inv.slots:
		if moving and w == selected:
			continue
		_item(w,inv.slots[w],GOLD if w == inv.current else Color("b8cdcb"))
	if moving:
		_item(selected,preview,Color("80e5b3") if inv.fits(selected,preview) else Color("ff715c"))
	var info := str(WeaponDefs.get_def(selected)["name"])
	if WeaponDefs.kind_of(selected) == WeaponDefs.Kind.GUN:
		info += "    %d / %d" % [inv.mag[selected],inv.ammo[selected]]
	if selected == inv.current:
		info += "     •  W dłoni"
	_label(Vector2(0,414),info,19,GOLD)
	_label(Vector2(0,453),"LPM  Odłóż     R  Obróć     PPM  Anuluj" if moving else "LPM  Przenieś     PPM  Wyposaż     Puste pole  Pięści")
	if inv.slots.is_empty():
		_label(Vector2(153,195),"Torba jest pusta. Zbierz broń.",20)
