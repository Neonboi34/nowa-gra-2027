class_name GameDate
extends RefCounted

enum { SPRING, SUMMER, AUTUMN, WINTER }

const SEASONS := ["spring", "summer", "autumn", "winter"]
const YEAR := 2027
const DEFAULT_START_DAY := 121
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

static var day := DEFAULT_START_DAY


static func set_day(value: int) -> void:
	day = posmod(value - 1, 365) + 1
	RenderingServer.global_shader_parameter_set(&"nature_season", season_index())


static func advance(days: int = 1) -> void:
	set_day(day + days)


static func month() -> int:
	var left := day
	for i in MONTH_DAYS.size():
		if left <= int(MONTH_DAYS[i]):
			return i + 1
		left -= int(MONTH_DAYS[i])
	return 12


static func day_of_month() -> int:
	var left := day
	for i in MONTH_DAYS.size():
		if left <= int(MONTH_DAYS[i]):
			return left
		left -= int(MONTH_DAYS[i])
	return left


static func season() -> String:
	return SEASONS[season_index()]


static func season_index() -> int:
	return floori(posmod(month() - 3, 12) / 3.0)


static func to_dict() -> Dictionary:
	return {"year": YEAR, "day": day}


static func from_dict(d: Dictionary) -> void:
	set_day(int(d.get("day", DEFAULT_START_DAY)))
