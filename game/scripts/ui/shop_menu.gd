class_name ShopMenu
extends CanvasLayer

var player: Player
var open := false
var _root: Control
var _items: Array = []
var _title := ""
var _money: Label
var _list: VBoxContainer


func _ready() -> void:
	layer = 19
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)


func _input(event: InputEvent) -> void:
	if open and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


func show_shop(title: String, items: Array) -> void:
	if open or get_tree().paused:
		return
	_title = title
	_items = items
	open = true
	get_tree().paused = true
	_root.visible = true
	_build()


func close() -> void:
	open = false
	_root.visible = false
	get_tree().paused = false
	for c in _root.get_children():
		if c is CenterContainer:
			_root.remove_child(c)
			c.queue_free()


func _build() -> void:
	var box := UiKit.panel(_root, 620)
	UiKit.title(box, _title)
	_money = UiKit.label(box, "", 22)
	_money.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	box.add_child(_list)
	UiKit.button(box, "Leave", close).grab_focus.call_deferred()
	_refresh()


func _refresh() -> void:
	UiKit.clear(_list)
	_money.text = "Cash: %d zł" % player.money
	for it in _items:
		var item: Dictionary = it
		var price := _price(item)
		var b := Button.new()
		b.add_theme_font_size_override("font_size", 19)
		b.custom_minimum_size = Vector2(0, 38)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var avail := _available(item)
		b.text = "%s   -   %d zł%s" % [_label(item), price, "" if avail else "   (full)"]
		b.disabled = not avail or player.money < price
		b.pressed.connect(_buy.bind(item))
		_list.add_child(b)
	var goods := _goods()
	if int(goods["value"]) > 0:
		var sell := Button.new()
		sell.add_theme_font_size_override("font_size", 19)
		sell.custom_minimum_size = Vector2(0, 38)
		sell.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sell.text = "Sell valuables   +%d zł" % int(goods["value"])
		sell.pressed.connect(sell_goods)
		_list.add_child(sell)


func _goods() -> Dictionary:
	var value := 0
	var rows: Array[int] = []
	for i in player.inventory.items.size():
		var it: Dictionary = player.inventory.items[i]
		var def := ItemDefs.def(String(it["id"]))
		if String(def.get("use", "")) == "sell":
			value += int(def["value"]) * int(it["n"])
			rows.append(i)
	return {"value": value, "rows": rows}


func sell_goods() -> void:
	var goods := _goods()
	var rows: Array = goods["rows"]
	rows.reverse()
	for i: int in rows:
		player.inventory.take_item(i, int(player.inventory.items[i]["n"]))
	player.money += int(goods["value"])
	Sfx.play_at("pickup", player.global_position, -4.0)
	if open:
		_refresh()


func _label(item: Dictionary) -> String:
	if String(item["type"]) == "armor":
		return "Body armor"
	var w: int = item["w"]
	var nm := String(WeaponDefs.get_def(w)["name"])
	if player.inventory.owned[w]:
		return "%s ammo x%d" % [nm, int(item["n"])]
	return "%s + %d rounds" % [nm, int(item["n"])]


func _price(item: Dictionary) -> int:
	if String(item["type"]) == "weapon" and player.inventory.owned[int(item["w"])]:
		return int(item.get("ammo_price", item["price"]))
	return int(item["price"])


func _available(item: Dictionary) -> bool:
	return String(item["type"]) != "armor" or player.armor < 100.0


func _buy(item: Dictionary) -> void:
	var price := _price(item)
	if player.money < price or not _available(item):
		return
	player.money -= price
	if String(item["type"]) == "armor":
		player.armor = 100.0
	else:
		player.inventory.give(int(item["w"]), int(item["n"]))
	Sfx.play_at("pickup", player.global_position, -4.0)
	_refresh()
