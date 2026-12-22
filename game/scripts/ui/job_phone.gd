class_name JobPhone
extends CanvasLayer

enum Page { CONTACTS, MESSAGES, JOBS }

var jobs: OddJobs
var _root: Control
var _body: VBoxContainer
var _contacts_tab: Button
var _messages_tab: Button
var _page := Page.CONTACTS
var _reply := ""
var _reading: Dictionary = {}


func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shell := UiKit.panel(_root, 460)
	UiKit.title(shell, "PHONE", 26)
	var tabs := HBoxContainer.new()
	shell.add_child(tabs)
	_contacts_tab = UiKit.button(tabs, "Contacts", _show.bind(Page.CONTACTS), 17)
	_messages_tab = UiKit.button(tabs, "Messages", _show.bind(Page.MESSAGES), 17)
	UiKit.button(tabs, "Jobs", _show.bind(Page.JOBS), 17)
	for child in tabs.get_children():
		(child as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body = VBoxContainer.new()
	_body.custom_minimum_size = Vector2(0, 254)
	shell.add_child(_body)
	UiKit.button(shell, "Close  [P / Esc]", close, 17)
	jobs.changed.connect(_refresh)
	_root.hide()


func _process(_delta: float) -> void:
	if _root.visible and get_tree().paused:
		close()


func _input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("phone"):
		if _root.visible:
			close()
		elif not jobs.player.dead and not jobs.player.browsing and not jobs.hud.minimap.big:
			jobs.player.phone_input_locked = true
			_reply = ""
			_root.show()
			_show(Page.CONTACTS)
			_contacts_tab.grab_focus()
		get_viewport().set_input_as_handled()
	elif _root.visible and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(_event: InputEvent) -> void:
	if _root.visible:
		get_viewport().set_input_as_handled()


func close() -> void:
	_root.hide()
	jobs.player.phone_input_locked = false


func _show(page: Page) -> void:
	_page = page
	_reading.clear()
	_refresh()


func _refresh() -> void:
	if not _root.visible:
		return
	_messages_tab.text = "Messages (%d)" % jobs.inbox.unread if jobs.inbox.unread > 0 else "Messages"
	UiKit.clear(_body)
	match _page:
		Page.CONTACTS:
			for kind: JobProgress.Kind in OddJobs.CONTACTS:
				UiKit.button(_body, "Call " + String(OddJobs.CONTACTS[kind]), _call.bind(kind), 17)
			UiKit.label(_body, _reply, 16)
		Page.MESSAGES:
			_build_messages()
		Page.JOBS:
			for kind: JobProgress.Kind in OddJobs.DESCRIPTIONS:
				UiKit.label(_body, String(OddJobs.CONTACTS[kind]), 18)
				UiKit.label(_body, String(OddJobs.DESCRIPTIONS[kind]), 15)
			UiKit.label(_body, "Total earned %d   |   Best taxi streak %d" % [
				jobs.progress.total_earnings, jobs.progress.best_taxi_streak], 16)
			if jobs.progress.kind != JobProgress.Kind.NONE:
				UiKit.button(_body, "End current job", _cancel_job, 16)


func _build_messages() -> void:
	if not _reading.is_empty():
		UiKit.title(_body, String(_reading["sender"]), 20)
		UiKit.label(_body, String(_reading["body"]), 18)
		UiKit.button(_body, "Back to inbox", _show.bind(Page.MESSAGES), 17)
		return
	if jobs.inbox.messages.is_empty():
		UiKit.label(_body, "No messages yet.", 18)
		return
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 250
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for index in jobs.inbox.messages.size():
		var message := jobs.inbox.messages[index]
		var prefix := "" if message["read"] else "[New] "
		var title := "%s%s  |  %s" % [prefix, message["sender"], String(message["body"]).left(25)]
		UiKit.button(list, title, _read.bind(index), 15)


func _read(index: int) -> void:
	_reading = jobs.inbox.read(index)
	jobs.hud.phone_unread = jobs.inbox.unread
	_refresh()


func _call(kind: JobProgress.Kind) -> void:
	_reply = jobs.call_contact(kind)
	_refresh()


func _cancel_job() -> void:
	jobs.cancel("Assignment canceled.")
