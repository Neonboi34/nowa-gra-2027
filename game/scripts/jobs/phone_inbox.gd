class_name PhoneInbox
extends RefCounted

signal received(sender: String)

var messages: Array[Dictionary] = []
var unread := 0


func push(sender: String, body: String) -> void:
	messages.push_front({"sender": sender, "body": body, "read": false})
	unread += 1
	received.emit(sender)


func read(index: int) -> Dictionary:
	if index < 0 or index >= messages.size():
		return {}
	var message := messages[index]
	if not message["read"]:
		message["read"] = true
		unread -= 1
	return message.duplicate()


func to_dict() -> Dictionary:
	return {"messages": messages.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	messages.clear()
	unread = 0
	var entries: Variant = data.get("messages", [])
	if not entries is Array:
		return
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var seen := bool(entry.get("read", false))
		messages.append({"sender": String(entry.get("sender", "")),
			"body": String(entry.get("body", "")), "read": seen})
		if not seen:
			unread += 1
