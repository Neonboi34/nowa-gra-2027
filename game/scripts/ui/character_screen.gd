class_name CharacterScreen
extends CanvasLayer

var player: Player
var hud: Hud
var open := false
var _root: Control


func _ready() -> void:
	layer = 21
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)


func available() -> bool:
	if Growth.inst == null or player == null or player.dead or player.browsing or player.phone_input_locked:
		return false
	if hud != null and hud.minimap.big:
		return false
	return not get_tree().paused


func show_screen() -> void:
	open = true
	get_tree().paused = true
	_root.visible = true
	_build()


func close() -> void:
	open = false
	_root.visible = false
	get_tree().paused = false
	_clear_page()


func _input(event: InputEvent) -> void:
	if open and (event.is_action_pressed("character") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		close()


func _unhandled_input(event: InputEvent) -> void:
	if not open and event.is_action_pressed("character") and available():
		get_viewport().set_input_as_handled()
		show_screen()


func _clear_page() -> void:
	for c in _root.get_children():
		if c is CenterContainer:
			_root.remove_child(c)
			c.queue_free()


func _heading(list: VBoxContainer, text: String) -> void:
	UiKit.label(list, text, 22).add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))


func _meter(list: VBoxContainer, text: String, at: float, top: float) -> void:
	var bar := ProgressBar.new()
	bar.max_value = top
	bar.value = at
	bar.show_percentage = false
	UiKit.row(list, text, bar)
	bar.custom_minimum_size = Vector2(320, 18)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _build() -> void:
	_clear_page()
	var g := Growth.inst
	var data := Growth.data()
	var box := UiKit.panel(_root, 760)
	UiKit.title(box, "CHARACTER")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	var capped := g.level >= Growth.level_cap()
	_meter(list, "Level %d" % g.level, 1.0 if capped else g.xp, 1.0 if capped else Growth.xp_need(g.level))
	if not g.traits.is_empty():
		var names := g.traits.map(func(t: String) -> String: return String(Growth.info("traits", t)["name"]))
		UiKit.label(list, "Traits: " + ", ".join(PackedStringArray(names)))
	_heading(list, "Skills")
	for s: String in data["skills"]:
		_meter(list, "%s %d" % [data["skills"][s]["name"], Growth.skill(s)], Growth.skill(s), Growth.SKILL_MAX)
	var first: Button = null
	if g.ability_picks > 0:
		_heading(list, "Choose an ability (%d)" % g.ability_picks)
		for id: String in data["abilities"]:
			if id in g.abilities:
				continue
			var row: Dictionary = data["abilities"][id]
			var b := UiKit.button(list, String(row["name"]), _take_ability.bind(id), 20)
			UiKit.label(list, String(row["desc"]), 15)
			if first == null:
				first = b
	if g.perk_picks > 0:
		_heading(list, "Choose a perk (%d)" % g.perk_picks)
		for id: String in data["perks"]:
			if id in g.perks:
				continue
			var row: Dictionary = data["perks"][id]
			var text := String(row["name"])
			var ready := g.perk_ready(id)
			if not ready:
				var needs: Array[String] = []
				for s: String in row.get("needs", {}):
					needs.append("%s %d" % [data["skills"][s]["name"], int(row["needs"][s])])
				text += "  (requires %s)" % ", ".join(needs)
			var b := UiKit.button(list, text, _take_perk.bind(id), 20)
			b.disabled = not ready
			UiKit.label(list, String(row["desc"]), 15)
			if first == null and ready:
				first = b
	_owned(list, "Perks", "perks", g.perks)
	_owned(list, "Abilities", "abilities", g.abilities)
	if OS.is_debug_build():
		_test_row(box)
	var done := UiKit.button(box, "Close", close)
	(first if first != null else done).grab_focus.call_deferred()


func _owned(list: VBoxContainer, heading: String, section: String, ids: Array[String]) -> void:
	if ids.is_empty():
		return
	_heading(list, heading)
	for id in ids:
		var row := Growth.info(section, id)
		UiKit.label(list, "%s: %s" % [row["name"], row["desc"]], 16)


func _test_row(box: VBoxContainer) -> void:
	var h := HBoxContainer.new()
	box.add_child(h)
	var tag := Label.new()
	tag.text = "TEST"
	h.add_child(tag)
	_small(h, "+1 level", func() -> void:
		Growth.inst.add_xp(Growth.xp_need(Growth.inst.level) - Growth.inst.xp)
		_build())
	var skills: Dictionary = Growth.data()["skills"]
	for s: String in skills:
		_small(h, "+10 %s" % skills[s]["name"], _raise.bind(s))


func _small(h: HBoxContainer, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	h.add_child(b)


func _raise(id: String) -> void:
	for i in 10:
		Growth.gain(id, Growth.skill_cost(Growth.skill(id)) - float(Growth.inst.fraction.get(id, 0.0)) + 0.001)
	_build()


func _take_ability(id: String) -> void:
	Growth.inst.pick_ability(id)
	_build()


func _take_perk(id: String) -> void:
	Growth.inst.pick_perk(id)
	_build()


func _exit_tree() -> void:
	if open:
		get_tree().paused = false
