class_name SaveGame
extends RefCounted

const VERSION := 1
const DIR := "user://saves"

static var world := ""


static func _dir() -> String:
	return DIR if world.is_empty() else DIR.path_join(world)


static func path(slot: int) -> String:
	return _dir().path_join("slot%d.json" % slot)


static func exists(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))


static func write(slot: int, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(_dir())
	data["version"] = VERSION
	data["saved_at"] = Time.get_datetime_string_from_system()
	var f := FileAccess.open(path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


static func valid_player(data: Dictionary) -> bool:
	if not data.get("player") is Dictionary:
		return false
	var player: Dictionary = data["player"]
	var pos: Variant = player.get("pos")
	if not pos is Array or pos.size() != 2:
		return false
	for coord in pos:
		if typeof(coord) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(coord)):
			return false
	for field in ["hp", "armor", "money", "stamina"]:
		if player.has(field) and typeof(player[field]) not in [TYPE_INT, TYPE_FLOAT]:
			return false
	var inv: Variant = player.get("inventory", {})
	if not inv is Dictionary:
		return false
	for key in ["ammo", "mag", "owned"]:
		if not inv.get(key, []) is Array:
			return false
		for value in inv.get(key, []):
			if typeof(value) not in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT]:
				return false
	return typeof(inv.get("current", 0)) in [TYPE_INT, TYPE_FLOAT]


static func read(slot: int) -> Dictionary:
	if not exists(slot):
		return {}
	var txt := FileAccess.get_file_as_string(path(slot))
	var d: Variant = JSON.parse_string(txt)
	if d is Dictionary:
		return d
	return {}
