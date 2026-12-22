class_name ItemDefs
extends RefCounted

const ITEMS := {
	"ammo_lever": {"name": "Rifle rounds", "size": Vector2i(1, 1), "stack": 20, "kg": 0.03, "use": "ammo", "value": 0, "tint": Color("d8a94f")},
	"bandage": {"name": "Bandage", "size": Vector2i(1, 1), "stack": 5, "kg": 0.1, "use": "heal", "heal": 25.0, "value": 0, "tint": Color("e8e4d6")},
	"medkit": {"name": "First aid kit", "size": Vector2i(2, 2), "stack": 1, "kg": 1.2, "use": "heal", "heal": 80.0, "value": 0, "tint": Color("c9453c")},
	"bread": {"name": "Bread", "size": Vector2i(2, 1), "stack": 3, "kg": 0.5, "use": "heal", "heal": 12.0, "food": true, "value": 0, "tint": Color("c98f4a")},
	"sausage": {"name": "Sausage", "size": Vector2i(2, 1), "stack": 3, "kg": 0.4, "use": "heal", "heal": 16.0, "food": true, "value": 0, "tint": Color("a5503a")},
	"water": {"name": "Water", "size": Vector2i(1, 2), "stack": 2, "kg": 0.8, "use": "stamina", "value": 0, "tint": Color("6fb4d8")},
	"cash_roll": {"name": "Money roll", "size": Vector2i(1, 1), "stack": 10, "kg": 0.05, "use": "money", "value": 100, "tint": Color("7fb36a")},
	"watch": {"name": "Watch", "size": Vector2i(1, 1), "stack": 1, "kg": 0.1, "use": "sell", "value": 180, "tint": Color("c9c2ae")},
	"ring": {"name": "Gold ring", "size": Vector2i(1, 1), "stack": 4, "kg": 0.02, "use": "sell", "value": 120, "tint": Color("f0c84e")},
	"wrench": {"name": "Wrench", "size": Vector2i(1, 3), "stack": 1, "kg": 1.6, "use": "sell", "value": 30, "tint": Color("9aa4ab")},
	"papers": {"name": "Documents", "size": Vector2i(2, 2), "stack": 1, "kg": 0.2, "use": "", "value": 0, "tint": Color("d9cba4")},
}


static func has(id: String) -> bool:
	return ITEMS.has(id)


static func def(id: String) -> Dictionary:
	return ITEMS.get(id, {})


static func size_of(id: String, turned: bool) -> Vector2i:
	var size: Vector2i = ITEMS[id]["size"]
	return Vector2i(size.y, size.x) if turned else size


static func stack_of(id: String) -> int:
	return int(ITEMS[id]["stack"])


static func draw_icon(to: CanvasItem, id: String, box: Rect2, turned: bool, zoom := 1.0) -> void:
	var tint: Color = ITEMS[id]["tint"]
	var dark := tint.darkened(0.55)
	var light := tint.lightened(0.35)
	var size := box.size / zoom
	if turned:
		size = Vector2(size.y, size.x)
	to.draw_set_transform(box.get_center(), PI * 0.5 if turned else 0.0, Vector2.ONE * zoom)
	var w := size.x * 0.4
	var h := size.y * 0.4
	match id:
		"ammo_lever":
			for i in 3:
				var x := (i - 1) * w * 0.66
				to.draw_rect(Rect2(x - w * 0.2, -h * 0.25, w * 0.4, h * 1.15), tint)
				to.draw_circle(Vector2(x, -h * 0.28), w * 0.2, Color("b5773f"))
				to.draw_rect(Rect2(x - w * 0.23, h * 0.78, w * 0.46, h * 0.14), dark)
		"bandage":
			to.draw_circle(Vector2.ZERO, w * 0.92, tint)
			to.draw_arc(Vector2.ZERO, w * 0.55, 0.0, TAU, 20, dark, 2.0)
			to.draw_rect(Rect2(w * 0.35, h * 0.35, w * 0.55, h * 0.45), tint)
		"medkit":
			to.draw_rect(Rect2(-w, -h * 0.75, w * 2.0, h * 1.65), tint)
			to.draw_arc(Vector2(0, -h * 0.75), w * 0.35, PI, TAU, 10, dark, 4.0)
			to.draw_rect(Rect2(-w * 0.16, -h * 0.4, w * 0.32, h * 0.95), Color.WHITE)
			to.draw_rect(Rect2(-w * 0.48, -h * 0.08, w * 0.96, h * 0.32), Color.WHITE)
		"bread":
			to.draw_circle(Vector2(-w * 0.55, 0), h * 0.85, tint)
			to.draw_circle(Vector2(w * 0.55, 0), h * 0.85, tint)
			to.draw_rect(Rect2(-w * 0.55, -h * 0.85, w * 1.1, h * 1.7), tint)
			for i in 3:
				to.draw_line(Vector2((i - 1) * w * 0.45 - 4, h * 0.3), Vector2((i - 1) * w * 0.45 + 6, -h * 0.55), light, 3.0)
		"sausage":
			to.draw_polyline(PackedVector2Array([Vector2(-w * 0.85, -h * 0.25), Vector2(-w * 0.35, h * 0.25),
				Vector2(w * 0.35, h * 0.25), Vector2(w * 0.85, -h * 0.25)]), tint, h * 0.8, true)
			to.draw_circle(Vector2(-w * 0.85, -h * 0.25), h * 0.4, tint)
			to.draw_circle(Vector2(w * 0.85, -h * 0.25), h * 0.4, tint)
		"water":
			to.draw_rect(Rect2(-w * 0.75, -h * 0.55, w * 1.5, h * 1.55), tint)
			to.draw_rect(Rect2(-w * 0.3, -h * 0.85, w * 0.6, h * 0.35), tint)
			to.draw_rect(Rect2(-w * 0.34, -h, w * 0.68, h * 0.18), dark)
			to.draw_rect(Rect2(-w * 0.75, -h * 0.05, w * 1.5, h * 0.42), light)
		"cash_roll":
			to.draw_rect(Rect2(-w, -h * 0.55, w * 2.0, h * 1.1), tint)
			to.draw_rect(Rect2(-w * 0.2, -h * 0.55, w * 0.4, h * 1.1), Color("d8c58c"))
			to.draw_arc(Vector2(-w * 0.62, 0), h * 0.24, 0.0, TAU, 12, dark, 2.0)
			to.draw_arc(Vector2(w * 0.62, 0), h * 0.24, 0.0, TAU, 12, dark, 2.0)
		"watch":
			to.draw_rect(Rect2(-w * 0.3, -h, w * 0.6, h * 2.0), dark)
			to.draw_circle(Vector2.ZERO, w * 0.66, tint)
			to.draw_circle(Vector2.ZERO, w * 0.48, Color("263238"))
			to.draw_line(Vector2.ZERO, Vector2(0, -w * 0.36), Color.WHITE, 2.0)
			to.draw_line(Vector2.ZERO, Vector2(w * 0.26, 0), Color.WHITE, 2.0)
		"ring":
			to.draw_arc(Vector2(0, h * 0.2), w * 0.55, 0.0, TAU, 24, tint, w * 0.26)
			to.draw_circle(Vector2(0, -h * 0.5), w * 0.24, Color("9fe0ee"))
		"wrench":
			to.draw_rect(Rect2(-w * 0.2, -h * 0.72, w * 0.4, h * 1.45), tint)
			to.draw_arc(Vector2(0, -h * 0.76), w * 0.42, PI * 1.72, PI * 3.28, 14, tint, w * 0.3)
			to.draw_arc(Vector2(0, h * 0.8), w * 0.34, 0.0, TAU, 14, tint, w * 0.24)
		"papers":
			to.draw_rect(Rect2(-w * 0.62, -h * 0.9, w * 1.36, h * 1.7), tint.darkened(0.2))
			to.draw_rect(Rect2(-w * 0.78, -h * 0.76, w * 1.36, h * 1.7), tint)
			for i in 4:
				to.draw_rect(Rect2(-w * 0.58, -h * 0.45 + i * h * 0.3, w * (0.95 if i < 3 else 0.5), 3.0), dark)
	to.draw_set_transform(Vector2.ZERO)
