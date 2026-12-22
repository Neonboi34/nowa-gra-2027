extends Node3D

const Track = preload("res://scripts/world/test_track.gd")
const BAY := Track.STATION + Vector2(13, -2)
const MODEL_NAMES := {
	"zuk_a": "Bąk", "brzdac": "Brzdąc", "polo": "Klin II", "klin": "Klin VII",
	"szlak": "Szlak 5 Kombi", "szlak_s": "Szlak 5 Sedan", "szlak_x": "Szlak 9 Kombi",
	"morawa": "Morawa 2008", "morawa_rs": "Morawa RS 2026", "luk": "Łuk",
	"grot": "Grot III", "zar": "Żar 79", "zar_am": "Żar AM", "bawaria": "Bawaria Touring 2013",
	"step": "Step 2.7 D", "zajac": "Zając 79", "stolica_gt": "Stolica GT",
	"van_small": "Brygada Mixto", "van": "Trasa III", "high_van": "Goniec 2017",
	"pickup": "Tur 2016", "moto_old": "Jastrząb", "junak": "Zuch 350",
	"tractor_old": "Niedźwiedź", "bus": "Solina 12", "sport": "Mewa Sport",
	"szostka": "Szóstka", "bursztyn": "Bursztyn F", "wektor": "Wektor II",
}

var offset := Vector2.ZERO
var player: Player
var hook: Callable
var current: Vehicle
var menu := CanvasLayer.new()
var choices := ItemList.new()
var status := Label.new()
var sign := Label3D.new()
var rng := RandomNumberGenerator.new()

func setup(p: Player, on_spawn: Callable, center := Track.CENTER) -> void:
	player = p
	hook = on_spawn
	offset = center - Track.CENTER
	global_position = Terrain.at2(Track.STATION + offset)
	add_child(sign)
	sign.position.y = 2.4
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.no_depth_test = true
	sign.modulate = Color.GOLD
	sign.pixel_size = 0.024
	sign.visibility_range_end = 90
	sign.text = "TOR TESTOWY\n[Y] Wybierz pojazd\n↙ Próby fizyki"
	for i in Track.LANES.size():
		var label := Label3D.new()
		add_child(label)
		label.global_position = Terrain.at2(center + Vector2(-82, Track.LANES[i]), 1.6)
		label.text = Track.TITLES[i] + "  →"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.011
		label.modulate = Color.GOLD
		label.visibility_range_end = 48
	menu.layer = 19
	menu.visible = false
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu)
	var panel := PanelContainer.new()
	menu.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -210
	panel.offset_right = 210
	panel.offset_top = -225
	panel.offset_bottom = 225
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "TOR TESTOWY   /   Wybierz pojazd"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.modulate = Color.GOLD
	box.add_child(title)
	choices.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(choices)
	var menu_rows: Array = []
	for id in VehicleModels.ids():
		var title_model: String = MODEL_NAMES.get(id, id.capitalize())
		menu_rows.append([title_model, id, ""])
		for liv: String in VehicleModels.spec(id)["liv"]:
			menu_rows.append([title_model + "  /  " + liv.capitalize(), id, liv])
	menu_rows.append(["Samolot  /  na prostej startowej", "aircraft", ""])
	menu_rows.sort_custom(func(a: Array, b: Array) -> bool:
		return _sort_key(a[0]).naturalnocasecmp_to(_sort_key(b[0])) < 0)
	for row: Array in menu_rows:
		_add(row[1], row[2], row[0])
	choices.item_activated.connect(_spawn)
	box.add_child(status)
	var button := Button.new()
	button.text = "Wydaj pojazd  [Enter]"
	button.pressed.connect(func() -> void: _spawn(choices.get_selected_items()[0]))
	box.add_child(button)
	var cancel := Button.new()
	cancel.text = "Zamknij  [Esc]"
	cancel.pressed.connect(_close)
	box.add_child(cancel)
	choices.select(0)
	process_mode = Node.PROCESS_MODE_ALWAYS

static func _sort_key(label: String) -> String:
	var key := label.to_lower()
	var letters := "ąćęłńóśźż"
	for i in letters.length():
		key = key.replace(letters[i], "acelnoszz"[i] + ("~~" if letters[i] == "ż" else "~"))
	return key

func _add(id: String, liv: String, title: String) -> void:
	var index := choices.add_item(title)
	choices.set_item_metadata(index, [id, liv])

func _input(event: InputEvent) -> void:
	if menu.visible:
		if event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			_close()
		return
	if get_tree().paused or not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	if event.keycode != KEY_Y or player.dead or player.browsing or player.phone_input_locked or player.vehicle or player.riding:
		return
	if player.global_position.distance_to(global_position) > 7.0:
		return
	get_viewport().set_input_as_handled()
	status.text = "Nowy pojazd zastąpi poprzedni testowy."
	menu.visible = true
	get_tree().paused = true
	choices.grab_focus()

func _close() -> void:
	menu.visible = false
	get_tree().paused = false

func _spawn(index: int) -> void:
	var entry: Array = choices.get_item_metadata(index)
	var plane: bool = entry[0] == "aircraft"
	var pad := (Track.PAD if plane else BAY) + offset
	if is_instance_valid(current) and current.driver:
		status.text = "Poprzedni pojazd jest w użyciu."
		return
	for other: Vehicle in get_tree().get_nodes_in_group("vehicles"):
		if other == current:
			continue
		var pos := Vector2(other.global_position.x, other.global_position.z)
		if pos.distance_to(pad) < 9.0 + other.length * 0.5:
			status.text = "Miejsce zajęte. Przestaw pojazd."
			return
	if is_instance_valid(current):
		current.queue_free()
	current = Aircraft.new() if plane else VehicleFactory.make(entry[0], rng, entry[1])
	current.process_mode = Node.PROCESS_MODE_PAUSABLE
	current.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	current.freeze = true
	add_child(current)
	var lift := AircraftMesh.CG_Y * AircraftMesh.S if plane else 0.0
	current.global_transform = Transform3D(Basis(Vector3.UP, -PI/2), Terrain.at2(pad, lift))
	current.handbrake = true
	current.fuel = current.fuel_capacity
	hook.call(current)
	_close()
