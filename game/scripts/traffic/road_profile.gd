class_name RoadProfile
extends RefCounted

const NAMES: Array[String] = ["CITY", "TOWN", "VILLAGE", "RURAL", "WILD"]
const WILD_CLASSES: Array[String] = ["unclassified", "residential", "track"]
const BLEND := 90.0
const VILLAGE_STRETCH := 1.8

const DATA := {
	"CITY": {"density": 1.9, "limits": {"motorway": 22.0, "trunk": 19.0, "residential": 11.0, "": 13.9},
		"excess": Vector2(0.95, 1.08), "temper": Vector2(0.95, 1.1), "spacing": 18.0, "headway": 0.2, "overtake": 0.15,
		"group": 0.0, "honk": 2.2, "night": 0.65, "pull_aside": false},
	"TOWN": {"density": 1.25, "limits": {"motorway": 22.0, "trunk": 19.0, "residential": 11.0, "": 13.9},
		"excess": Vector2(0.95, 1.12), "temper": Vector2(0.9, 1.1), "spacing": 26.0, "headway": 0.45, "overtake": 0.35,
		"group": 0.0, "honk": 1.2, "night": 0.5, "pull_aside": false},
	"VILLAGE": {"density": 0.55, "limits": {"residential": 11.5, "": 13.9},
		"excess": Vector2(1.18, 1.38), "temper": Vector2(0.9, 1.1), "spacing": 40.0, "headway": 0.6, "overtake": 0.45,
		"group": 0.0, "honk": 0.6, "night": 0.3, "pull_aside": true},
	"RURAL": {"density": 0.8, "limits": {"motorway": 28.0, "trunk": 25.0, "primary": 25.0, "secondary": 23.0,
			"tertiary": 20.0, "residential": 14.0, "": 17.0},
		"excess": Vector2(0.95, 1.12), "temper": Vector2(0.95, 1.12), "spacing": 34.0, "headway": 0.55, "overtake": 0.9,
		"group": 0.3, "honk": 0.8, "night": 0.6, "pull_aside": false},
	"WILD": {"density": 0.22, "limits": {"residential": 19.0, "": 23.0},
		"excess": Vector2(0.68, 0.95), "temper": Vector2(0.85, 1.05), "spacing": 90.0, "headway": 0.9, "overtake": 0.2,
		"group": 0.65, "honk": 0.3, "night": 0.3, "pull_aside": true},
}

static var _cache: Dictionary = {}

var name := "TOWN"
var table := 1
var density := 1.0
var limits: Dictionary = {}
var excess := Vector2.ONE
var temper := Vector2.ONE
var spacing := 28.0
var headway := 0.4
var overtake := 0.4
var group := 0.0
var honk := 1.0
var night := 0.5
var pull_aside := false


static func of(profile: String) -> RoadProfile:
	var key := profile.to_upper()
	if not DATA.has(key):
		key = "TOWN"
	if not _cache.has(key):
		var out := RoadProfile.new()
		out.name = key
		out.table = NAMES.find(key)
		for field: String in DATA[key]:
			out.set(field, DATA[key][field])
		_cache[key] = out
	return _cache[key]


static func zone_at(zones: Array, p: Vector2) -> String:
	for zone: Dictionary in zones:
		if zone.has("rect"):
			var r: Array = zone["rect"]
			if p.x >= float(r[0]) and p.y >= float(r[1]) and p.x < float(r[2]) and p.y < float(r[3]):
				return String(zone["profile"])
		elif zone.has("polygon"):
			var flat: Array = zone["polygon"]
			var ring := PackedVector2Array()
			for i in range(0, flat.size() - 1, 2):
				ring.append(Vector2(float(flat[i]), float(flat[i + 1])))
			if Geometry2D.is_point_in_polygon(p, ring):
				return String(zone["profile"])
	return ""


static func resolve(mix: TrafficMix, zones: Array, p: Vector2, road_class: String) -> RoadProfile:
	var forced := zone_at(zones, p)
	if forced != "":
		return of(forced)
	var area := mix.area_at(p)
	if area == TrafficMix.RURAL:
		if mix.near_village(p, VILLAGE_STRETCH):
			area = TrafficMix.VILLAGE
		elif road_class in WILD_CLASSES:
			area = TrafficMix.WILD
	return of(NAMES[area])


static func blended_density(mix: TrafficMix, zones: Array, p: Vector2, road_class: String, dark: float) -> float:
	var total := 0.0
	for offset: Vector2 in [Vector2.ZERO, Vector2(BLEND, 0), Vector2(-BLEND, 0), Vector2(0, BLEND), Vector2(0, -BLEND)]:
		var at := resolve(mix, zones, p + offset, road_class)
		total += at.density * lerpf(1.0, at.night, dark)
	return total / 5.0


func limit_for(road_class: String) -> float:
	var cls := road_class.trim_suffix("_link")
	return float(limits.get(cls, limits[""]))


func driver_limit(road_class: String, boldness: float) -> float:
	return limit_for(road_class) * lerpf(excess.x, excess.y, boldness)
